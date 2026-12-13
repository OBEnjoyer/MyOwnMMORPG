package main

import (
	"path/filepath"
	"testing"
)

func TestEncounterAuthorityAndReload(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	url, end := village(t, path)
	c := dial(t, url)
	c.hello("Fern")
	c.send(`{"type":"challenge","id":"reed","damage":100}`)
	c.until(func(r response) bool { return r.Code == "invalid" })
	c.send(`{"type":"challenge","id":"reed"}`)
	c.until(func(r response) bool { return r.Encounter.Phase == "duel" && r.Encounter.PulseIn == 4 })
	c.send(`{"type":"guard"}`)
	c.until(func(r response) bool { return r.Encounter.Guarding })
	win := c.until(func(r response) bool { return r.Encounter.Phase == "rest" })
	if win.Inventory.Chime != 1 || win.XP.Harmony != 25 {
		t.Fatal(win)
	}
	c.conn.CloseNow()
	end()
	url, _ = village(t, path)
	resumed := dial(t, url)
	s := resumed.hello("Fern")
	if s.Inventory != win.Inventory || s.XP != win.XP || s.Encounter.Phase != "rest" {
		t.Fatal(s)
	}
	resumed.send(`{"type":"challenge","id":"reed"}`)
	resumed.until(func(r response) bool { return r.Code == "invalid" })
}
