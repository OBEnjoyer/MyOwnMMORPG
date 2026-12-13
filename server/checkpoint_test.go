package main

import (
	"crypto/rand"
	"crypto/sha256"
	"errors"
	"io"
	"os"
	"path/filepath"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

// This drill models a separately trusted store for one world. Use a
// different temporary directory for the index, the live database and
// the backups. No listener, client request or CLI can create an index.
type pilotRun struct {
	index *bolt.DB
	live  string
}

var checkpointBucket = []byte("account-checkpoint-v1")

// Only an empty source can create the index, and only for a new world.
// Every resume must present bytes matching the last clean shutdown.
// Hold the exclusive index lock until the run finishes or is abandoned.
func beginPilotRun(t *testing.T, index, source string) (*pilotRun, error) {
	t.Helper()
	live := filepath.Join(t.TempDir(), "live.db")
	create := source == ""
	db, err := bolt.Open(index, 0600, &bolt.Options{
		Timeout: 150 * time.Millisecond,
		OpenFile: func(path string, _ int, mode os.FileMode) (*os.File, error) {
			flags := os.O_RDWR
			if create {
				flags |= os.O_CREATE | os.O_EXCL
			}
			return os.OpenFile(path, flags, mode)
		},
	})
	if err != nil {
		return nil, err
	}
	err = db.Update(func(tx *bolt.Tx) error {
		if create {
			_, err := tx.CreateBucket(checkpointBucket)
			return err
		}
		b := tx.Bucket(checkpointBucket)
		if b == nil {
			return errors.New("wrong checkpoint index")
		}
		key := []byte(worldID)
		raw := b.Get(key)
		if len(raw) != sha256.Size {
			return errors.New("no clean shutdown checkpoint")
		}
		digest := [sha256.Size]byte(raw)
		if err := copyVillage(source, live, &digest); err != nil {
			return err
		}
		// Invalidate the prior checkpoint before granting write access.
		// If this run is interrupted, an older password or spent recovery
		// code must not become valid by reopening the previous backup.
		return b.Delete(key)
	})
	if err != nil {
		db.Close()
		return nil, err
	}
	t.Cleanup(func() { db.Close() })
	return &pilotRun{index: db, live: live}, nil
}

// Call only after stopping the pilot. The authority for the next
// checkpoint is this run's private live database, never a backup.
func (r *pilotRun) finish(backup string) error {
	f, err := os.Open(r.live)
	if err != nil {
		return err
	}
	hash := sha256.New()
	_, err = io.Copy(hash, f)
	f.Close()
	if err != nil {
		return err
	}
	digest := [sha256.Size]byte(hash.Sum(nil))
	if err := r.index.Update(func(tx *bolt.Tx) error {
		b := tx.Bucket(checkpointBucket)
		if b == nil || b.Get([]byte(worldID)) != nil {
			return errors.New("not an active run")
		}
		if err := copyVillage(r.live, backup, &digest); err != nil {
			return err
		}
		return b.Put([]byte(worldID), digest[:])
	}); err != nil {
		return err
	}
	return r.index.Close()
}

func TestAccountCheckpointRecovery(t *testing.T) {
	index := filepath.Join(t.TempDir(), "trusted.db")
	backups := t.TempDir()
	old := filepath.Join(backups, "first.db")
	latest := filepath.Join(backups, "second.db")
	first, err := beginPilotRun(t, index, "")
	if err != nil {
		t.Fatal(err)
	}
	previous, current := rand.Text(), rand.Text()
	open, stop := secureVillage(t, first.live)
	player := open()
	if player.authenticate("register", "Fern", previous).You != "Fern" {
		t.Fatal("register")
	}
	player.send(`{"type":"gather","id":"t1"}`)
	earned := player.until(func(s response) bool { return s.Inventory.Wood == 1 })
	player.conn.CloseNow()
	stop()
	open, stop = secureVillage(t, first.live)
	code := open().recoveryCode(issueFor("Fern", previous), true)
	stop()
	if err := first.finish(old); err != nil {
		t.Fatal(err)
	}

	// Reopen both databases without passing a digest between runs.
	second, err := beginPilotRun(t, index, old)
	if err != nil {
		t.Fatal(err)
	}
	open, stop = secureVillage(t, second.live)
	fresh := open().recoveryCode(recoverFor("Fern", code, current), true)
	if fresh == code {
		t.Fatal("code must rotate")
	}
	stop()
	if err := second.finish(latest); err != nil {
		t.Fatal(err)
	}
	if _, err := beginPilotRun(t, index, old); err == nil {
		t.Fatal("accepted stale backup after reset")
	}
	third, err := beginPilotRun(t, index, latest)
	if err != nil {
		t.Fatal(err)
	}
	open, stop = secureVillage(t, third.live)
	open().recoveryCode(recoverFor("Fern", code, rand.Text()), false)
	if open().authenticate("login", "Fern", previous).Code != "auth" {
		t.Fatal("previous password accepted")
	}
	player = open()
	state := player.authenticate("login", "Fern", current)
	if state.You != "Fern" || state.Inventory != earned.Inventory || state.XP != earned.XP {
		t.Fatal("progress changed after recovery")
	}
	player.conn.CloseNow()
	stop()
	if err := third.finish(filepath.Join(backups, "third.db")); err != nil {
		t.Fatal(err)
	}
}

func TestAccountCheckpointInterrupted(t *testing.T) {
	index := filepath.Join(t.TempDir(), "trusted.db")
	backup := filepath.Join(t.TempDir(), "first.db")
	if _, err := beginPilotRun(t, index, backup); err == nil {
		t.Fatal("restore created a missing index")
	}
	if _, err := os.Stat(index); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("restore wrote the index")
	}
	first, err := beginPilotRun(t, index, "")
	if err != nil {
		t.Fatal(err)
	}
	db, _, err := openStore(first.live, true)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	if err := first.finish(backup); err != nil {
		t.Fatal(err)
	}
	if _, err := beginPilotRun(t, index, ""); err == nil {
		t.Fatal("reinitialized existing index")
	}
	unused := filepath.Join(t.TempDir(), "unused.db")
	if err := first.finish(unused); err == nil {
		t.Fatal("finished a second time")
	}
	if _, err := os.Stat(unused); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("closed run published a copy")
	}
	next, err := beginPilotRun(t, index, backup)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := beginPilotRun(t, index, backup); err == nil {
		t.Fatal("concurrent restore")
	}
	if err := next.finish(backup); err == nil {
		t.Fatal("overwrote existing backup")
	}
	// Simulate a process ending before any clean checkpoint was recorded.
	if err := next.index.Close(); err != nil {
		t.Fatal(err)
	}
	if _, err := beginPilotRun(t, index, backup); err == nil {
		t.Fatal("restored the previous checkpoint after an interrupted run")
	}
}

func TestAccountCheckpointInvalidIndex(t *testing.T) {
	// A valid account file cannot supply the authority to trust itself.
	live := filepath.Join(t.TempDir(), "candidate.db")
	world, _, err := openStore(live, true)
	if err != nil {
		t.Fatal(err)
	}
	if err := world.Close(); err != nil {
		t.Fatal(err)
	}
	for _, entry := range []struct {
		name, key string
		size      int
	}{
		{"wrong world", "other", sha256.Size},
		{"short", worldID, sha256.Size - 1},
		{"long", worldID, sha256.Size + 1},
		{"wrong checksum", worldID, sha256.Size},
	} {
		t.Run(entry.name, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "index.db")
			run, err := beginPilotRun(t, path, "")
			if err != nil {
				t.Fatal(err)
			}
			if err := run.index.Update(func(tx *bolt.Tx) error {
				return tx.Bucket(checkpointBucket).Put([]byte(entry.key), make([]byte, entry.size))
			}); err != nil {
				t.Fatal(err)
			}
			if err := run.index.Close(); err != nil {
				t.Fatal(err)
			}
			if _, err := beginPilotRun(t, path, live); err == nil {
				t.Fatal("restored with an invalid index")
			}
		})
	}
}
