package game

import (
	"encoding/json"
	"errors"
	"slices"
	"testing"
)

func TestImpactFiveEncounters(t *testing.T) {
	w := memory(t)
	var keys []string
	for i := range 16 {
		k := enter(t, w, "VillagerLongTag"+string(rune('A'+i)))
		keys = append(keys, k)
		if i >= len(monsters) {
			continue
		}
		m := monsters[i]
		c := w.save.Slots[k]
		c.Quests = hollowJournal(true)
		c.Quests["colours"] = Progress{"complete", map[string]int{"sage": 1, "flax": 2, "cloth": 1}}
		c.Quests["millrace"] = Progress{"active", map[string]int{"thread": 1, "den": 1}}
		for _, p := range m.Tile.neighbors() {
			if c.Quests.walkable(p) {
				c.Tile = p
				break
			}
		}
		w.save.Slots[k] = c
		w.active[k] = plan{battle: battle{id: m.ID, hp: m.MaxHP, playerHP: m.PlayerMaxHP, pulseIn: 1}}
		issue(t, w, k, "technique", "quick")
	}
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	steps(t, w, 1)
	var reference []Impact
	maxBytes := 0
	for _, key := range keys {
		s := w.Snapshot(key, epoch)
		if len(s.Impacts) != 10 || reference != nil && !slices.Equal(reference, s.Impacts) {
			t.Fatal("impact order varied", key, s.Impacts)
		}
		reference = s.Impacts
		raw, err := json.Marshal(s)
		if err != nil || len(raw) >= 32768 {
			t.Fatal("full frame", len(raw), err)
		}
		maxBytes = max(maxBytes, len(raw))
	}
	seen := map[string]bool{}
	for i := 0; i < len(reference); i += 2 {
		a, b := reference[i], reference[i+1]
		if seen[a.MonsterID] || a.MonsterID != b.MonsterID || a.Player != b.Player || a.Kind != "quick" || b.Kind != "hurt" || a.Amount != 2 || b.Amount <= 0 {
			t.Fatal("misattributed hit", a, b)
		}
		seen[a.MonsterID] = true
	}
	t.Log("16 players, five encounters, ten impacts, largest frame bytes", maxBytes)
}

func TestImpactOrderAndExpiry(t *testing.T) {
	w := memory(t)
	k, p := enter(t, w, "Fern"), enter(t, w, "Pip")
	engage(t, w, k, "mire")
	steps(t, w, 7)
	tile := w.save.Slots[k].Tile
	issue(t, w, k, "technique", "power")
	reject(t, w, k, "technique", "quick")
	if len(w.Snapshot(k, epoch).Impacts) != 0 {
		t.Fatal("input triggered early hit")
	}
	steps(t, w, 1)
	want := []Impact{
		{Tick: w.tick, MonsterID: "mire", Player: "Fern", Tile: tile, Kind: "power", Amount: 4},
		{Tick: w.tick, MonsterID: "mire", Player: "Fern", Tile: tile, Kind: "hurt", Amount: 5},
	}
	var frames []State
	w.Broadcast(epoch, func(key string, s State) {
		if !slices.Equal(s.Impacts, want) || !slices.Equal(w.Snapshot(key, epoch).Impacts, want) || s.Monsters[1].HP != 26 || s.Monsters[1].PlayerHP != 7 {
			t.Fatal("simultaneous hits", s.Impacts)
		}
		frames = append(frames, s)
	})
	if len(frames) != 2 {
		t.Fatal("observer missing")
	}
	w.Leave(p)
	p = enter(t, w, "Pip")
	if len(w.Snapshot(p, epoch).Impacts) != 0 {
		t.Fatal("replayed contact at join")
	}
	steps(t, w, 5)
	issue(t, w, k, "technique", "ward")
	steps(t, w, 2)
	if len(w.Snapshot(p, epoch).Impacts) != 0 {
		t.Fatal("early block")
	}
	issue(t, w, k, "technique", "quick")
	steps(t, w, 1)
	final := w.Snapshot(p, epoch)
	if !slices.Equal(final.Impacts, []Impact{
		{Tick: w.tick, MonsterID: "mire", Player: "Fern", Tile: tile, Kind: "quick", Amount: 2},
		{Tick: w.tick, MonsterID: "mire", Player: "Fern", Tile: tile, Kind: "ward", Absorbed: 5},
	}) {
		t.Fatal("guarded pulse", final.Impacts)
	}
	for _, s := range frames {
		if !slices.Equal(s.Impacts, want) {
			t.Fatal("overwrote queued hits")
		}
	}
	issue(t, w, k, "stop", "")
	steps(t, w, 1)
	if w.Snapshot(k, epoch).Impacts != nil {
		t.Fatal("stale hit on idle tick")
	}
}

func TestImpactTerminalTurn(t *testing.T) {
	for _, mode := range []string{"win", "lose", "full", "disk", "failed defeat"} {
		t.Run(mode, func(t *testing.T) {
			w := memory(t)
			k, p := enter(t, w, "Fern"), enter(t, w, "Pip")
			engage(t, w, k, "glimmer")
			c := w.save.Slots[k]
			duel := w.active[k]
			duel.battle.pulseIn = 1
			duel.battle.hp = 1
			duel.battle.playerHP = 1
			if mode == "lose" || mode == "failed defeat" {
				duel.battle.hp = 12
			}
			if mode == "full" {
				c.Inventory.Dust = MaxStack
				w.save.Slots[k] = c
			}
			w.active[k] = duel
			issue(t, w, k, "technique", "spark")
			failed := mode == "disk" || mode == "failed defeat"
			if failed {
				w.commit = func(Save) error { return errors.New("disk") }
			}
			notices, err := w.Advance(epoch)
			if errors.Is(err, ErrStorage) != failed || (mode == "full") != (len(notices) > 0) {
				t.Fatal(notices, err)
			}
			a, b := w.Snapshot(k, epoch), w.Snapshot(p, epoch)
			if !slices.Equal(a.Impacts, b.Impacts) {
				t.Fatal("observer mismatch")
			}
			switch mode {
			case "win":
				want := Impact{Tick: w.tick, Player: "Fern", MonsterID: "glimmer", Tile: c.Tile, Kind: "spark", Amount: 1, Final: true}
				if !slices.Equal(a.Impacts, []Impact{want}) || a.Inventory.Dust != 1 || a.XP.Magic != 10 || a.Monsters[0].Phase != "rest" {
					t.Fatal(a.Impacts)
				}
			case "lose":
				if !slices.Equal(a.Impacts, []Impact{
					{Tick: w.tick, Player: "Fern", MonsterID: "glimmer", Tile: c.Tile, Kind: "spark", Amount: 3},
					{Tick: w.tick, Player: "Fern", MonsterID: "glimmer", Tile: c.Tile, Kind: "hurt", Amount: 1, Final: true},
				}) || w.save.Slots[k].Tile != (Tile{10, 8}) || a.XP != (XP{}) {
					t.Fatal(a.Impacts)
				}
			default:
				if len(a.Impacts) != 0 || a.Inventory != c.Inventory || a.XP != c.XP || w.save.Slots[k].Tile != c.Tile {
					t.Fatal("uncommitted hit", a.Impacts)
				}
			}
			steps(t, w, 1)
			if w.Snapshot(p, epoch).Impacts != nil {
				t.Fatal("terminal hit repeated")
			}
		})
	}
}

func TestImpactProtectionAndMending(t *testing.T) {
	for _, hp := range []int{9, 11, 12} {
		w := memory(t)
		k := enter(t, w, "Fern")
		c := w.save.Slots[k]
		c.Body = "reed_coat"
		c.Shield = "bracken_guard"
		c.Cape = "chime_mantle"
		w.save.Slots[k] = c
		engage(t, w, k, "mire")
		steps(t, w, 8)
		got := w.Snapshot(k, epoch).Impacts
		if len(got) != 1 || got[0].Absorbed != 3 || got[0].Amount != 2 || got[0].Healed != 0 {
			t.Fatal("armour", got)
		}
		duel := w.active[k]
		duel.battle.playerHP = hp
		w.active[k] = duel
		steps(t, w, 6)
		issue(t, w, k, "technique", "ward")
		steps(t, w, 2)
		got = w.Snapshot(k, epoch).Impacts
		if len(got) != 1 || got[0].Kind != "ward" || got[0].Amount != 0 || got[0].Absorbed != 5 || got[0].Healed != min(2, 12-hp) {
			t.Fatal("actual mend", got)
		}
	}
}
