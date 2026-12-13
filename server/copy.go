package main

import (
	"bytes"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// copyVillage serves both backup and restore. It never starts a server,
// migrates the source, overwrites another file or joins two villages.
// The CLI can copy only a local world. Account copies are tested in the
// isolated account pilot, which has no route through the local command.
func copyVillage(source, target string, accounts bool) error {
	if source == "" || target == "" {
		return errors.New("choose a source and a new destination")
	}
	if _, err := os.Lstat(target); err == nil {
		return errors.New("destination already exists")
	} else if !errors.Is(err, os.ErrNotExist) {
		return fmt.Errorf("cannot check destination: %w", err)
	}
	info, err := os.Lstat(source)
	if err != nil || !info.Mode().IsRegular() || info.Size() == 0 {
		return errors.New("expected an existing nonempty village file")
	}

	// Read from the same descriptor bbolt locks. Opening with os.Open
	// also precludes creating a new source if the original disappears.
	var file *os.File
	db, err := bolt.Open(source, 0600, &bolt.Options{
		ReadOnly: true, Timeout: time.Second,
		OpenFile: func(path string, _ int, _ os.FileMode) (*os.File, error) {
			f, err := os.Open(path)
			file = f
			return f, err
		},
	})
	if err != nil {
		if errors.Is(err, bolt.ErrTimeout) {
			return errors.New("village in use, stop the server first")
		}
		return errors.New("cannot open village for reading")
	}
	defer db.Close()
	return db.View(func(tx *bolt.Tx) error {
		b, err := villageBucket(tx, accounts)
		if err != nil || b == nil {
			return errors.New("missing or incompatible village")
		}
		// Drain all results so no checker remains attached to this transaction.
		damaged := false
		for range tx.Check() {
			damaged = true
		}
		if damaged {
			return errors.New("village file failed consistency checks")
		}
		if _, err := readVillage(tx, b, accounts, new(game.Save)); err != nil {
			return errors.New("incompatible or invalid village data")
		}
		stat, err := file.Stat()
		if err != nil || !os.SameFile(info, stat) || info.Size() != stat.Size() {
			return errors.New("source changed while opening")
		}
		return publishCopy(io.NewSectionReader(file, 0, stat.Size()), stat.Size(), target)
	})
}

// Create the temporary file beside the destination. The final hard link
// exposes only the complete, verified copy and fails if another file won
// the name. The live database is never the target of a link.
func publishCopy(source io.Reader, size int64, target string) error {
	tmp, err := os.CreateTemp(filepath.Dir(target), ".bellwater-*.tmp")
	if err != nil {
		return fmt.Errorf("create temporary copy: %w", err)
	}
	defer os.Remove(tmp.Name())
	defer tmp.Close()
	expected := sha256.New()
	n, err := io.Copy(io.MultiWriter(tmp, expected), source)
	if err != nil || n != size {
		return errors.New("incomplete village copy")
	}
	if err := tmp.Sync(); err != nil {
		return fmt.Errorf("flush copy: %w", err)
	}
	actual := sha256.New()
	if n, err := io.Copy(actual, io.NewSectionReader(tmp, 0, size)); err != nil || n != size || !bytes.Equal(expected.Sum(nil), actual.Sum(nil)) {
		return errors.New("copy verification failed")
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("close copy: %w", err)
	}
	if err := os.Link(tmp.Name(), target); err != nil {
		return fmt.Errorf("choose an unused name on a filesystem supporting hard links: %w", err)
	}
	return nil
}
