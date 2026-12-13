package main

import (
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Start with an actual v12 layout, before any apparel keys existed.
// The story was already paid and the character wears a staff and badge.
func TestGearUpgradeSocketsReconnectAndRestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "village.db")
	db, _, err := openVillage(path)
	if err != nil {
		t.Fatal(err)
	}
	err = db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(bucket).Put(key, []byte(`{"version":12,"slots":{"fern":{"name":"Fern","x":10,"y":8,
			"equipped":"badge","hand":"reed_staff","inventory":{"cloth":2,"flax":2,"marks":9},
			"xp":{"weaving":20,"woodcutting":20,"mining":20,"crafting":10},
			"quests":{"frame":{"status":"complete","counts":{"tree":1,"rock":1}}}
		}},"friends":{},"ready_at":{},"contributors":{},"monster_ready_at":{}}`))
	})
	db.Close()
	if err != nil {
		t.Fatal(err)
	}
	url, stop := village(t, path)
	a, b := dial(t, url), dial(t, url)
	start := a.hello("Fern")
	b.hello("Pip")
	if len(start.GearRecipes) != 13 || start.GearRecipes[0].ID != "reed_coat" || start.GearRecipes[0].Steps != 7 ||
		start.Players[0].Gear.Hand != "reed_staff" || start.Players[0].Gear.Body != "" || start.Players[0].Gear.Trinket != "badge" || start.Quests[0].Status != "complete" {
		t.Fatal("unexpected v12 migration")
	}
	b.send(`{"type":"craft","id":"reed_coat"}`)
	b.until(func(r response) bool { return r.Code == "invalid" })
	for _, msg := range []string{
		`{"type":"craft","id":"reed_coat","level":3}`,
		`{"type":"equip","id":"reed_coat"}`,
		`{"type":"complete","id":"frame"}`,
	} {
		a.send(msg)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"craft","id":"reed_coat"}`)
	inProgress := a.until(func(r response) bool { return r.Players[0].CraftID == "reed_coat" })
	if inProgress.Inventory != start.Inventory || inProgress.XP != start.XP {
		t.Fatal("early payout")
	}
	// Reissuing an outstanding order must not restart the job or make a second item.
	a.send(`{"type":"craft","id":"reed_coat"}`)
	finished := a.until(func(r response) bool { return r.Inventory.ReedCoat == 1 })
	if finished.XP.Weaving != 45 || finished.Inventory.Flax != 1 || finished.Inventory.Cloth != 1 || finished.Inventory.Marks != 9 {
		t.Fatal("wrong settlement")
	}
	a.send(`{"type":"equip","id":"reed_coat"}`)
	worn := a.until(func(r response) bool { return r.Players[0].Gear.Body == "reed_coat" })
	seen := b.until(func(r response) bool { return r.Tick >= worn.Tick })
	if seen.Players[0].Gear != worn.Players[0].Gear || seen.Inventory != (game.Inventory{}) || seen.XP != (game.XP{}) ||
		seen.Players[1].Gear != (game.Gear{}) || worn.Inventory.ReedCoat != 0 {
		t.Fatal("ownership leak")
	}
	a.conn.CloseNow()
	b.until(func(r response) bool { return len(r.Players) == 1 })
	a = dial(t, url)
	rejoined := a.hello("Fern")
	if rejoined.Players[0].Gear != worn.Players[0].Gear || rejoined.XP != worn.XP || rejoined.Inventory != worn.Inventory {
		t.Fatal("reconnect")
	}
	a.conn.CloseNow()
	b.conn.CloseNow()
	stop()

	url, _ = village(t, path)
	a = dial(t, url)
	reloaded := a.hello("Fern")
	if reloaded.Players[0].Gear != worn.Players[0].Gear || reloaded.XP != worn.XP || reloaded.Inventory != worn.Inventory ||
		reloaded.Quests[0].Status != "complete" {
		t.Fatal("lost progress on restart")
	}
	for _, msg := range []string{`{"type":"craft","id":"reed_coat"}`, `{"type":"complete","id":"frame"}`} {
		a.send(msg)
		a.until(func(r response) bool { return r.Code == "invalid" })
	}
	a.send(`{"type":"unequip","id":"reed_coat"}`)
	removed := a.until(func(r response) bool { return r.Inventory.ReedCoat == 1 })
	if removed.Inventory != finished.Inventory || removed.XP != finished.XP || removed.Players[0].Gear != start.Players[0].Gear {
		t.Fatal("removal changed staff, mark balance or XP")
	}
}

// Play the actual rules from a fresh slot, advancing the simulation clock
// between actions. The rendered outfit test joins this same saved village.
func earnOutfit(t *testing.T, w *game.World) {
	t.Helper()
	k, err := w.Join("Fern")
	if err != nil {
		t.Fatal(err)
	}
	defer w.Leave(k)
	now := time.Now().Add(-time.Hour)
	order := func(kind, id string) {
		t.Helper()
		if err := w.Order(k, game.Command{Type: kind, ID: id}, now); err != nil {
			t.Fatalf("%s %s: %v", kind, id, err)
		}
	}
	step := func(n int) {
		t.Helper()
		for range n {
			now = now.Add(game.Step)
			if notices, err := w.Advance(now); err != nil || len(notices) > 0 {
				t.Fatalf("advance: %v, %v", notices, err)
			}
		}
	}
	do := func(kind, id string) {
		t.Helper()
		order(kind, id)
		step(64)
		if offer := w.Snapshot(k, now).Event; offer != nil {
			order("event_dismiss", offer.ID)
		}
	}
	do("accept", "frame")
	do("gather", "t1")
	do("gather", "r1")
	do("complete", "frame")
	do("craft", "badge")
	do("equip", "badge")
	do("gather", "t4")
	do("gather", "r4")
	for range 3 {
		do("gather", "r1")
		do("craft", "rivets")
	}
	do("craft", "tidebrand")
	do("equip", "tidebrand")
	for range 6 {
		do("forage", "herbs")
		do("craft", "flax")
	}
	do("forage", "herbs2")
	for range 5 {
		do("craft", "cloth")
	}
	do("gather", "t1")
	do("gather", "r1")
	do("craft", "inlay")
	do("craft", "plate")
	for _, id := range []string{"glimmer", "mire", "glimmer"} {
		order("engage", id)
		for range 120 {
			step(1)
			s := w.Snapshot(k, now)
			if s.Players[0].Action == "idle" {
				break
			}
			for _, m := range s.Monsters {
				if m.ID == id && m.Opponent == s.You && m.Recovery == 0 {
					move := "power"
					if id == "mire" && !m.Guarding && m.PulseIn <= m.GuardSteps {
						move = "ward"
					}
					order("technique", move)
				}
			}
		}
		step(64)
	}
	for _, id := range []string{"reed_coat", "toll_amulet", "fen_boots", "kiln_gloves", "wake_cape"} {
		do("craft", id)
		do("equip", id)
	}
	s := w.Snapshot(k, now)
	want := game.Gear{Hand: "tidebrand", Trinket: "badge", Apparel: game.Apparel{Body: "reed_coat", Cape: "wake_cape", Amulet: "toll_amulet", Boots: "fen_boots", Gloves: "kiln_gloves"}}
	// Rare drops are independent of this route and never required.
	s.Inventory.MoonGlass, s.Inventory.Heartwood = 0, 0
	if s.Players[0].Gear != want || s.Inventory != (game.Inventory{}) || s.XP.Strength != 45 || s.XP.Defence != 25 {
		t.Fatal("incomplete set or leftover materials", s.Players[0], s.Inventory, s.XP)
	}
	if w.Order(k, game.Command{Type: "complete", ID: "frame"}, now) == nil {
		t.Fatal("second quest payout")
	}
}

func TestGearFromFreshSlot(t *testing.T) {
	w, err := game.New(game.NewSave(), func(s game.Save) error { return s.Validate() })
	if err != nil {
		t.Fatal(err)
	}
	earnOutfit(t, w)
}

func TestGearFullVillagePacketBudget(t *testing.T) {
	// Every player adds public gear fields. Check a full village still
	// fits the 32 KiB socket test limit and the 64 KiB client allowance.
	path := filepath.Join(t.TempDir(), "village.db")
	url, _ := village(t, path)
	var last response
	for i := range maxClients {
		a := dial(t, url)
		last = a.hello("VillagerLongTag" + string(rune('A'+i)))
	}
	packet, err := json.Marshal(last.State)
	if err != nil || len(packet) >= 32768 || len(last.Players) != maxClients {
		t.Fatal(len(packet), err, len(last.Players))
	}
	t.Logf("%d players, %d bytes for a starter snapshot", maxClients, len(packet))
}
