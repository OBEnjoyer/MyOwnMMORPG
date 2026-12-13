package main

import (
	"path/filepath"
	"slices"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
)

func TestTravelPackets(t *testing.T) {
	for _, in := range []string{
		`{"type":"step","dx":0,"dy":0}`, `{"type":"step","dx":1,"dy":-1}`,
		`{"type":"step","dx":0.5,"dy":0}`, `{"type":"step","dx":0,"dy":2}`,
		`{"type":"step","dx":"1","dy":0}`, `{"type":"step","dx":0,"dy":1,"pace":2}`,
		`{"type":"run","enabled":1}`, `{"type":"run","enabled":null}`,
		`{"type":"run","enabled":true,"enabled":false}`, `{"type":"run","enabled":true,"name":"Pip"}`,
	} {
		if _, err := decode([]byte(in)); err == nil {
			t.Fatal("invalid travel input accepted", in)
		}
	}
}

func TestTravelSharedSkyAndPace(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	url, shutdown := village(t, path)
	a, b := dial(t, url), dial(t, url)
	a.hello("Fern")
	b.hello("Pip")
	a.send(`{"type":"run","enabled":true}`)
	a.until(func(r response) bool { return len(r.Players) == 2 && r.Players[0].Running })
	a.send(`{"type":"step","dx":1.0,"dy":0}`)
	first := a.until(func(r response) bool { return r.Players[0].X == 12 })
	seen := b.until(func(r response) bool { return r.Tick >= first.Tick })
	if seen.Tick != first.Tick || seen.World != first.World || first.World.ID != "bellwater_1" ||
		first.World.WeatherUntilTick <= first.Tick || !seen.Players[0].Running || seen.Players[1].Running ||
		seen.Players[0].X != 12 || !slices.Equal(seen.Blocked, first.Blocked) || len(seen.Blocked) != len(game.Scenery())+3 ||
		!slices.Contains(seen.Blocked, seen.Map.HollowGate.Tile) ||
		!slices.Contains(seen.Blocked, seen.Map.Gate.Tile) || !slices.Contains(seen.Blocked, seen.Map.SouthGate.Tile) {
		t.Fatal("peers disagree", first.World, seen.World)
	}
	a.send(`{"type":"move","x":17,"y":8}`)
	finish := a.until(func(r response) bool { return r.Players[0].X == 17 })
	a.conn.CloseNow()
	b.conn.CloseNow()
	shutdown()
	url, _ = village(t, path)
	resumed := dial(t, url).hello("Fern")
	if resumed.Players[0].Tile != finish.Players[0].Tile || resumed.Players[0].Running || resumed.World.Name != first.World.Name {
		t.Fatal("reconnect pace, location or world mismatch")
	}
}
