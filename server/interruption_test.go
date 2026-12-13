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
)

const interruptedExit = 86

type recoveryTrial struct {
	Code, Replacement string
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
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	next := rand.Text()
	input, err := json.Marshal(recoveryTrial{Code: code, Replacement: next})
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
		t.Fatalf("worker did not reach interrupted gathering, exit %v", err)
	}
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
