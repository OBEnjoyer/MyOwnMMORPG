package main

import (
	"encoding/json"
	"fmt"
	"path/filepath"
	"testing"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

// Only test databases use fixed supplies. Actual drop odds and the path
// from a server roll to an item are checked separately in game.
func rareSupplies(t *testing.T, path string, account, split bool) {
	t.Helper()
	db, _, err := openStore(path, account)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	s := game.NewSave()
	s.Version = 27
	f := game.Character{Name: "Fern", Tile: game.Tile{X: 10, Y: 6},
		Inventory: game.Inventory{MoonGlass: 1, Heartwood: 1, NightPearl: 1, StarOpal: 1, Chitin: 1, Cloth: 4, Plate: 1, Rivets: 1},
		XP:        game.XP{Engraving: 20, Carpentry: 20, Crafting: 80, Weaving: 180}}
	p := game.Character{Name: "Pip", Tile: game.Tile{X: 11, Y: 6}}
	if split {
		f.Inventory.MoonGlass, p.Inventory.MoonGlass, f.Inventory.Wood = 0, 1, 1
	}
	s.Slots["fern"], s.Slots["pip"] = f, p
	raw, err := json.Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Update(func(tx *bolt.Tx) error { return tx.Bucket(db.village).Put(key, raw) }); err != nil {
		t.Fatal(err)
	}
}

func TestRareGearFromV27(t *testing.T) {
	for _, account := range []bool{false, true} {
		t.Run(fmt.Sprintf("account=%t", account), func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "village.db")
			launch := economyVillage(t, path, account)
			rareSupplies(t, path, account, true)
			join, stop := launch()
			f, initial := join("Fern")
			p, seen := join("Pip")
			pair := f.withObserver(p, &seen)
			if initial.Inventory.MoonGlass != 0 || seen.Inventory.MoonGlass != 1 {
				t.Fatal("migration")
			}
			f.send(`{"type":"exchange_invite","name":"Pip"}`)
			invitation := p.until(func(s response) bool { return s.Exchange != nil && s.Exchange.Phase == "incoming" })
			token := invitation.Exchange.Token
			p.send(fmt.Sprintf(`{"type":"exchange_join","token":%q}`, token))
			pair(func(s response) bool { return s.Exchange != nil && s.Exchange.Phase == "editing" })
			p.send(fmt.Sprintf(`{"type":"exchange_offer","token":%q,"revision":0,"id":"moon_glass","count":1}`, token))
			pair(func(s response) bool { return s.Exchange != nil && s.Exchange.Revision == 1 })
			f.send(fmt.Sprintf(`{"type":"exchange_offer","token":%q,"revision":1,"id":"wood","count":1}`, token))
			pair(func(s response) bool { return s.Exchange != nil && s.Exchange.Revision == 2 })
			confirm := fmt.Sprintf(`{"type":"exchange_confirm","token":%q,"revision":2}`, token)
			f.send(confirm)
			pending := pair(func(s response) bool { return s.Exchange != nil && s.Exchange.Mine.Confirmed })
			if pending.Inventory != initial.Inventory || seen.Inventory.MoonGlass != 1 {
				t.Fatal("premature transfer")
			}
			p.send(confirm)
			pair(func(s response) bool { return s.Inventory.MoonGlass == 1 && s.Exchange == nil })
			var result response
			for _, id := range []string{"moon_pendant", "briar_boots", "pearl_gloves", "star_cape"} {
				f.send(fmt.Sprintf(`{"type":"craft","id":%q}`, id))
				pair(func(s response) bool { return s.Type == "state" && s.Players[0].CraftID == id })
				if seen.Players[0].CraftID != id {
					t.Fatal("missing peer action", id)
				}
				result = pair(func(s response) bool { return s.Players[0].Action == "idle" })
			}
			wantXP := game.XP{Engraving: 55, Carpentry: 60, Crafting: 130, Weaving: 245}
			items := game.Inventory{MoonPendant: 1, BriarBoots: 1, PearlGloves: 1, StarCape: 1}
			if result.Inventory != items || result.XP != wantXP {
				t.Fatal("craft", result.Inventory, result.XP)
			}
			f.send(`{"type":"exchange_invite","name":"Pip"}`)
			invitation = p.until(func(s response) bool { return s.Exchange != nil && s.Exchange.Phase == "incoming" })
			token = invitation.Exchange.Token
			p.send(fmt.Sprintf(`{"type":"exchange_join","token":%q}`, token))
			pair(func(s response) bool { return s.Exchange != nil && s.Exchange.Phase == "editing" })
			f.send(fmt.Sprintf(`{"type":"exchange_offer","token":%q,"revision":0,"id":"star_cape","count":1}`, token))
			f.until(func(s response) bool { return s.Code == "invalid" })
			f.send(fmt.Sprintf(`{"type":"exchange_cancel","token":%q}`, token))
			pair(func(s response) bool { return s.Exchange == nil })
			f.send(`{"type":"move","x":6,"y":5}`)
			pair(func(s response) bool { return s.Players[0].Tile == s.Bank.Tile && s.Players[0].Action == "idle" })
			f.send(`{"type":"deposit_all","revision":0}`)
			stored := pair(func(s response) bool { return s.Bank.Revision == 1 })
			if stored.Bank.Items != items || stored.Inventory != (game.Inventory{}) || seen.Bank.Revision != 0 {
				t.Fatal("deposit")
			}
			f.conn.CloseNow()
			p.conn.CloseNow()
			stop()
			join, stop = launch()
			f, back := join("Fern")
			p, seen = join("Pip")
			pair = f.withObserver(p, &seen)
			if back.Bank != stored.Bank || back.XP != wantXP {
				t.Fatal("bank restart")
			}
			for i, id := range []string{"moon_pendant", "briar_boots", "pearl_gloves", "star_cape"} {
				f.send(fmt.Sprintf(`{"type":"withdraw","revision":%d,"count":1,"id":%q}`, 1+i, id))
				pair(func(s response) bool { return int(s.Bank.Revision) == 2+i })
				f.send(fmt.Sprintf(`{"type":"equip","id":%q}`, id))
				result = pair(func(s response) bool { return s.Inventory == (game.Inventory{}) })
			}
			gear := game.Gear{Apparel: game.Apparel{Amulet: "moon_pendant", Boots: "briar_boots", Gloves: "pearl_gloves", Cape: "star_cape"}}
			if result.Players[0].Gear != gear || seen.Players[0].Gear != gear || seen.XP != (game.XP{}) || seen.Inventory != (game.Inventory{Wood: 1}) {
				t.Fatal("public gear or private supplies")
			}
			f.conn.CloseNow()
			p.conn.CloseNow()
			stop()
			join, stop = launch()
			f, back = join("Fern")
			if back.Bank.Items != (game.Inventory{}) || back.Inventory != (game.Inventory{}) || back.XP != wantXP || back.Players[0].Gear != gear {
				t.Fatal("equipped restart")
			}
			f.conn.CloseNow()
			stop()
		})
	}
}
