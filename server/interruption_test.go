package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

const interruptedExit = 86

type recoveryTrial struct {
	Code, Replacement string
	BeforeCommit      string
}

// Only the test subprocess gets this input. Exit with the database, game
// loop and WSS connection still open, without running any cleanup hooks.
func TestAccountCheckpointWorker(t *testing.T) {
	if os.Getenv("BELLWATER_INTERRUPT_TEST") != "worker" {
		t.Skip("subprocess only")
	}
	var trial recoveryTrial
	if json.NewDecoder(os.Stdin).Decode(&trial) != nil || trial.Code == "" || trial.Replacement == "" {
		t.Fatal("missing test input")
	}
	if fi, err := os.Lstat("live.db"); err != nil || !fi.Mode().IsRegular() {
		t.Fatal("expected the supervisor's working copy")
	}
	if trial.BeforeCommit != "" {
		exitBeforeCommit(t, trial)
		t.Fatal("expected a worker exit")
	}
	connect, _ := secureVillage(t, "live.db")
	connect().recoveryCode(recoverFor("Fern", trial.Code, trial.Replacement), true)
	c := connect()
	if c.authenticate("login", "Fern", trial.Replacement).You != "Fern" {
		t.Fatal("replacement login")
	}
	c.send(`{"type":"accept","id":"frame"}`)
	c.until(func(r response) bool { return r.Quests[0].Status == "active" })
	c.send(`{"type":"gather","id":"t1"}`)
	c.until(func(r response) bool { return r.Inventory.Wood == 1 })
	c.send(`{"type":"gather","id":"r1"}`)
	c.until(func(r response) bool { return r.Inventory.Ore == 1 })
	c.send(`{"type":"complete","id":"frame"}`)
	c.until(func(r response) bool { return r.Quests[0].Status == "complete" })
	c.send(`{"type":"gather","id":"t4"}`)
	c.until(func(r response) bool {
		p := r.Players[0].Gather
		return p != nil && p.Elapsed >= 2 && p.Elapsed < p.Steps && r.Inventory.Willow == 0
	})
	os.Exit(interruptedExit)
}

// The supervisor owns the index lock and the live file's private directory.
// It can salvage that same file after a worker exits. Losing the supervisor
// itself still invalidates the previous checkpoint.
func TestAccountCheckpointWorkerExit(t *testing.T) {
	index := filepath.Join(t.TempDir(), "trusted.db")
	backups := t.TempDir()
	before, after := filepath.Join(backups, "before.db"), filepath.Join(backups, "after.db")
	initial, err := beginPilotRun(t, index, "")
	if err != nil {
		t.Fatal(err)
	}
	old := rand.Text()
	connect, stop := secureVillage(t, initial.live)
	registration := connect()
	if registration.authenticate("register", "Fern", old).You != "Fern" {
		t.Fatal("registration")
	}
	registration.conn.CloseNow()
	stop()
	connect, stop = secureVillage(t, initial.live)
	code := connect().recoveryCode(issueFor("Fern", old), true)
	stop()
	if err := initial.finish(before); err != nil {
		t.Fatal(err)
	}

	supervisor, err := beginPilotRun(t, index, before)
	if err != nil {
		t.Fatal(err)
	}
	next := rand.Text()
	runInterruptedWorker(t, supervisor, recoveryTrial{Code: code, Replacement: next})
	// Validate the bbolt pages, account records and village before publishing
	// a new checkpoint. Never turn the previous backup into the live file.
	if err := supervisor.finish(after); err != nil {
		t.Fatal(err)
	}
	if _, err := beginPilotRun(t, index, before); err == nil {
		t.Fatal("restored the pre-reset world")
	}
	recovered, err := beginPilotRun(t, index, after)
	if err != nil {
		t.Fatal(err)
	}
	connect, stop = secureVillage(t, recovered.live)
	connect().recoveryCode(recoverFor("Fern", code, rand.Text()), false)
	if connect().authenticate("login", "Fern", old).Code != "auth" {
		t.Fatal("old password restored")
	}
	c := connect()
	got := c.authenticate("login", "Fern", next)
	xp := game.XP{Woodcutting: 20, Mining: 20, Crafting: 10}
	if got.You != "Fern" || got.XP != xp || got.Inventory != (game.Inventory{Wood: 1, Ore: 1}) ||
		got.Quests[0].Status != "complete" || got.Players[0].Gather != nil || !got.Nodes[6].Ready {
		t.Fatal("committed progress lost or interrupted harvest credited")
	}
	c.send(`{"type":"complete","id":"frame"}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
	c.send(`{"type":"gather","id":"t4"}`)
	got = c.until(func(r response) bool { return r.Inventory.Willow == 1 })
	xp.Woodcutting += 25
	if got.XP != xp || got.Nodes[6].Ready {
		t.Fatal("wrong XP or depleted node after restarting the harvest")
	}
	c.conn.CloseNow()
	stop()
	if err := recovered.finish(filepath.Join(backups, "resumed.db")); err != nil {
		t.Fatal(err)
	}
}

func runInterruptedWorker(t *testing.T, supervisor *pilotRun, trial recoveryTrial) {
	t.Helper()
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	input, err := json.Marshal(trial)
	if err != nil {
		t.Fatal("test input")
	}
	ctx, cancel := context.WithTimeout(t.Context(), 40*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, executable, "-test.run=^TestAccountCheckpointWorker$")
	cmd.Dir = filepath.Dir(supervisor.live)
	cmd.Env = append(cmd.Environ(), "BELLWATER_INTERRUPT_TEST=worker")
	cmd.Stdin = bytes.NewReader(input)
	var exit *exec.ExitError
	if err := cmd.Run(); !errors.As(err, &exit) || exit.ExitCode() != interruptedExit {
		t.Fatalf("worker did not reach interruption, exit %v", err)
	}
}

// Use the ordinary record writers inside one real write transaction.
// Exit only after reading back the staged change. Returning from Update
// would let bbolt commit, which is the boundary under test.
func exitBeforeCommit(t *testing.T, trial recoveryTrial) {
	db, _, err := openStore("live.db", true)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	err = db.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(accountWorld)
		var prior game.Save
		if _, err := readVillage(tx, b, true, &prior); err != nil {
			return err
		}
		switch trial.BeforeCommit {
		case "reset":
			v := verifier{verifierVersion}
			rand.Read(v[1 : 1+saltLen])
			secret := []byte(trial.Replacement)
			digest := v.derive(secret)
			copy(v[1+saltLen:], digest)
			clear(secret)
			clear(digest)
			old := codeHash("fern", trial.Code)
			fresh := codeHash("fern", rand.Text())
			if err := saveRecovery(tx, "fern", &v, old, fresh); err != nil {
				return err
			}
			if !bytes.Equal(tx.Bucket(identities).Get([]byte("fern")), v[:]) || checkRecovery(tx, "fern", old) || !checkRecovery(tx, "fern", fresh) {
				return errors.New("reset not staged")
			}
		case "reward":
			w, err := game.New(prior, func(s game.Save) error { return put(b, s) })
			if err != nil {
				return err
			}
			k, err := w.JoinAccount("Fern", nil)
			if err != nil {
				return err
			}
			if err := w.Order(k, game.Command{Type: "complete", ID: "frame"}, time.Now()); err != nil {
				return err
			}
			var staged game.Save
			if _, err := readVillage(tx, b, true, &staged); err != nil {
				return err
			}
			c := staged.Slots[k]
			if c.Quests["frame"].Status != "complete" || c.XP != (game.XP{Woodcutting: 20, Mining: 20, Crafting: 10}) {
				return errors.New("award not staged")
			}
		default:
			return errors.New("unknown interruption point")
		}
		os.Exit(interruptedExit)
		return nil
	})
	t.Fatal("failed to interrupt", err)
}

func TestAccountCheckpointBeforeCommit(t *testing.T) {
	for _, op := range []string{"reset", "reward"} {
		t.Run(op, func(t *testing.T) {
			dir := t.TempDir()
			index := filepath.Join(t.TempDir(), "trusted.db")
			supervisor, err := beginPilotRun(t, index, "")
			if err != nil {
				t.Fatal(err)
			}
			old, next := rand.Text(), rand.Text()
			connect, stop := secureVillage(t, supervisor.live)
			c := connect()
			if c.authenticate("register", "Fern", old).You != "Fern" {
				t.Fatal("registration")
			}
			c.send(`{"type":"accept","id":"frame"}`)
			c.until(func(s response) bool { return s.Quests[0].Status == "active" })
			c.send(`{"type":"gather","id":"t1"}`)
			c.until(func(s response) bool { return s.Inventory.Wood == 1 })
			c.send(`{"type":"gather","id":"r1"}`)
			earned := c.until(func(s response) bool { return s.Inventory.Ore == 1 })
			c.conn.CloseNow()
			stop()
			connect, stop = secureVillage(t, supervisor.live)
			code := connect().recoveryCode(issueFor("Fern", old), true)
			stop()
			runInterruptedWorker(t, supervisor, recoveryTrial{Code: code, Replacement: next, BeforeCommit: op})
			backup := filepath.Join(dir, "recovered.db")
			if err := supervisor.finish(backup); err != nil {
				t.Fatal(err)
			}
			resumed, err := beginPilotRun(t, index, backup)
			if err != nil {
				t.Fatal(err)
			}
			connect, stop = secureVillage(t, resumed.live)
			if connect().authenticate("login", "Fern", next).Code != "auth" {
				t.Fatal("uncommitted reset survived")
			}
			c = connect()
			back := c.authenticate("login", "Fern", old)
			if back.You != "Fern" || back.XP != earned.XP || back.Inventory != earned.Inventory || back.Quests[0].Status != "active" {
				t.Fatal("lost earned goods or granted uncommitted XP")
			}
			c.conn.CloseNow()
			stop()
			connect, stop = secureVillage(t, resumed.live)
			connect().recoveryCode(recoverFor("Fern", code, next), true)
			connect().recoveryCode(recoverFor("Fern", code, rand.Text()), false)
			c = connect()
			if c.authenticate("login", "Fern", next).You != "Fern" {
				t.Fatal("retry failed")
			}
			c.send(`{"type":"complete","id":"frame"}`)
			c.until(func(s response) bool { return s.Quests[0].Status == "complete" })
			c.send(`{"type":"complete","id":"frame"}`)
			c.until(func(s response) bool { return s.Code == "invalid" })
			final := c.until(func(s response) bool { return s.Type == "state" })
			if final.Inventory != earned.Inventory || final.XP != (game.XP{Woodcutting: 20, Mining: 20, Crafting: 10}) {
				t.Fatal("award not exactly once")
			}
			c.conn.CloseNow()
			stop()
			if err := resumed.finish(filepath.Join(dir, "completed.db")); err != nil {
				t.Fatal(err)
			}
		})
	}
}
