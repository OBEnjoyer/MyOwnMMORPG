package main

import (
	"bytes"
	"crypto/sha256"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

func readCopy(t *testing.T, path string) []byte {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return data
}

func TestCopyStoppedVillage(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "original.db")
	backup := filepath.Join(dir, "backup.db")
	restored := filepath.Join(dir, "restored.db")
	db, w, err := openVillage(source)
	if err != nil {
		t.Fatal(err)
	}
	earnColourSamples(t, w)
	fern, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	for _, c := range []game.Command{
		{Type: "complete", ID: "colours"},
		{Type: "move", Tile: game.Tile{X: 12, Y: 4}},
		{Type: "buy_dye", ID: "madder"},
		{Type: "wear_dye", ID: "kingfisher"},
	} {
		if err := w.Order(fern, c, now); err != nil {
			t.Fatal(err)
		}
		now = now.Add(game.Step)
		if _, err := w.Advance(now); err != nil {
			t.Fatal(err)
		}
	}
	before := w.Snapshot(fern, now)
	// Even a read-only copy must refuse a world that is in use.
	busy := copyVillage(source, backup, nil)
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	if busy == nil {
		t.Fatal("accepted a running village")
	}
	raw := readCopy(t, source)
	trusted := sha256.Sum256(raw)
	if err := copyVillage(source, backup, &trusted); err == nil {
		t.Fatal("account copy accepted local source")
	}
	if err := copyVillage(source, backup, nil); err != nil {
		t.Fatal(err)
	}
	if err := copyVillage(backup, restored, nil); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(readCopy(t, restored), raw) {
		t.Fatal("restored bytes differ")
	}
	for _, p := range []string{source, backup, restored} {
		if err := copyVillage(source, p, nil); err == nil {
			t.Fatal("replaced existing file")
		}
	}
	url, stop := village(t, restored)
	player := dial(t, url)
	back := player.hello("Fern")
	if back.XP != before.XP || back.Inventory != before.Inventory || back.Players[0].Dye != "kingfisher" || !back.Clothier.Options[2].Owned || back.Quests[5].Status != "complete" {
		t.Fatal("incomplete restored character")
	}
	player.send(`{"type":"complete","id":"colours"}`)
	player.until(func(r response) bool { return r.Code == "invalid" })
	player.send(`{"type":"wear_dye","id":"madder"}`)
	player.until(func(r response) bool { return r.Players[0].Dye == "madder" })
	player.conn.CloseNow()
	stop()
	if !bytes.Equal(readCopy(t, source), raw) || !bytes.Equal(readCopy(t, backup), raw) || bytes.Equal(readCopy(t, restored), raw) {
		t.Fatal("restored village was not independent")
	}
}

func TestCopyBeforeMigration(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "old.db")
	target := filepath.Join(dir, "new.db")
	db, _, err := openVillage(source)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":17,"slots":{"pip":{"name":"Pip","x":10,"y":8,"bank":{"revision":3,"items":{"wood":7}}}},"ready_at":{},"friends":{},"contributors":{},"monster_ready_at":{}}`))
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	before := readCopy(t, source)
	if err := copyVillage(source, target, nil); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(before, readCopy(t, target)) {
		t.Fatal("migrated before the copy")
	}
	db, w, err := openVillage(target)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	p, err := w.Join("Pip")
	if err != nil || w.Snapshot(p, time.Now()).Bank.Items.Wood != 7 || !bytes.Equal(before, readCopy(t, source)) {
		t.Fatal("migration did not preserve bank or untouched original")
	}
}

func TestCopyRefusesBadSource(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "bad.db")
	target := filepath.Join(dir, "out.db")
	if err := copyVillage(source, target, nil); err == nil {
		t.Fatal("missing source accepted")
	}
	if _, err := os.Stat(source); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("created missing save")
	}
	db, _, err := openVillage(source)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":99}`))
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	original := readCopy(t, source)
	if err := copyVillage(source, target, nil); err == nil || !bytes.Equal(original, readCopy(t, source)) {
		t.Fatal("unsupported format accepted or altered")
	}
	if err := publishCopy(strings.NewReader("short"), 100, target, nil); err == nil {
		t.Fatal("short copy published")
	}
	if _, err := os.Stat(target); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("failed copy left a destination")
	}
	if err := publishCopy(strings.NewReader("new"), 3, source, nil); err == nil || !bytes.Equal(original, readCopy(t, source)) {
		t.Fatal("existing file replaced during publication")
	}
	files, err := os.ReadDir(dir)
	if err != nil || len(files) != 1 {
		t.Fatal("unexpected temporary file", err)
	}
}
