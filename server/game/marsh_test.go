package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestMarshOccupancyUpgrade(t *testing.T) {
	for _, site := range []struct {
		id, item string
		tile     Tile
	}{
		{"t6", "yew", Tile{5, 20}}, {"r6", "shale", Tile{26, 20}},
		{"pool4", "eel", Tile{15, 26}}, {"herbs4", "myrtle", Tile{6, 26}},
	} {
		t.Run(site.id, func(t *testing.T) {
			r, ok := resource(site.id)
			if !ok || r.Tile != site.tile || r.Tile.open() {
				t.Fatal("placement", r)
			}
			s := NewSave()
			s.Version = 20
			c := Character{Name: "Fern", Tile: r.Tile, Quests: lowmereJournal(false, true)}
			s.Slots["fern"] = c
			if err := s.MigrateOccupancy(); err != nil {
				t.Fatal(err)
			}
			s.Version = SaveVersion
			p := s.Slots["fern"].Tile
			if site.id == "pool4" {
				if p != c.Tile || s.Validate() == nil {
					t.Fatal("illegal river save moved onto land")
				}
			} else if p != c.Tile.add(Tile{1, 0}) || s.Validate() != nil {
				t.Fatal("expected next open tile to the east", p)
			}
			c.Tile = Tile{10, 8}
			for _, n := range []int{-1, 1, MaxStack + 1} {
				for _, bank := range []bool{false, true} {
					d := c
					dst := &d.Inventory
					if bank {
						d.Bank.Revision = 1
						dst = &d.Bank.Items
					}
					*dst.stack(site.item) = n
					s.Slots["fern"] = d
					s.Version = 20
					if s.MigrateOccupancy() == nil {
						t.Fatal("early goods", bank, n)
					}
					s.Version = SaveVersion
					if (s.Validate() == nil) != (n == 1) {
						t.Fatal("stack bounds", bank, n)
					}
				}
			}
			s.Slots["fern"] = c
			s.Version = 20
			s.ReadyAt[site.id] = 12
			if s.MigrateOccupancy() == nil {
				t.Fatal("unexpected early cooldown")
			}
		})
	}
}

func TestMarshTradeDoesNotBuyAccess(t *testing.T) {
	for _, lot := range []struct {
		id    string
		price int
	}{
		{"yew", 8}, {"shale", 8}, {"eel", 8}, {"myrtle", 8},
		{"chitin", 18}, {"star_opal", 360},
	} {
		id := lot.id
		w, a, b := exchangePair(t)
		c := w.save.Slots[a]
		c.Quests = hollowJournal(false)
		*c.Inventory.stack(id) = 2
		w.save.Slots[a] = c
		sendDeal(t, w, a, "invite", b, 0)
		sendDeal(t, w, b, "join", "", 0)
		sendDeal(t, w, a, "offer", id, 2)
		sendDeal(t, w, b, "offer", "marks", 5)
		sendDeal(t, w, a, "confirm", "", 0)
		sendDeal(t, w, b, "confirm", "", 0)
		receiver := w.save.Slots[b]
		seller := w.save.Slots[a]
		if *seller.Inventory.stack(id) != 0 || *receiver.Inventory.stack(id) != 2 || receiver.Inventory.Marks != 6 ||
			receiver.Quests.lowmere() || receiver.Quests.hollow() || receiver.XP != (XP{}) {
			t.Fatal("trade changed access or XP", id)
		}
		if err := w.Order(b, Command{Type: "engage", ID: "weaver"}, epoch); !errors.Is(err, errLowmereLocked) {
			t.Fatal("unearned encounter", id, err)
		}
		receiver.Tile = Tile{8, 5}
		if _, err := receiver.exchange("sell", id); err != nil || receiver.Inventory.Marks != 6+lot.price || *receiver.Inventory.stack(id) != 1 {
			t.Fatal("market", id)
		}
	}
}

func TestColdLightOneClaimAndRollback(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Fern"), enter(t, w, "Pip")
	reject(t, w, a, "accept", "coldlight")
	reject(t, w, b, "complete", "coldlight")
	c := w.save.Slots[a]
	c.Quests = lowmereJournal(false, true)
	c.XP = XP{Woodcutting: 180, Mining: 180, Fishing: 180, Foraging: 180}
	// Already owning the four goods does not count as work for a story.
	c.Inventory = Inventory{Yew: 1, Shale: 1, Myrtle: 1, Eel: 1}
	w.save.Slots[a] = c
	issue(t, w, a, "accept", "coldlight")
	reject(t, w, a, "accept", "coldlight")
	c = w.save.Slots[a]
	if len(c.Quests["coldlight"].Counts) != 0 {
		t.Fatal("retroactive credit")
	}
	for _, cmd := range []Command{
		{Type: "gather", ID: "t6"}, {Type: "gather", ID: "t6"},
		{Type: "forage", ID: "herbs4"}, {Type: "fish", ID: "pool4"}, {Type: "gather", ID: "r6"},
	} {
		reject(t, w, a, "complete", "coldlight")
		issue(t, w, a, cmd.Type, cmd.ID)
		steps(t, w, 96)
	}
	before := w.save.Slots[a]
	if before.Quests["coldlight"].Counts["yew"] != 1 || before.Inventory.Yew != 3 || before.XP.Woodcutting != 320 {
		t.Fatal("repeat harvest must award practice but only one objective")
	}
	commit := w.commit
	w.commit = func(Save) error { return errors.New("failed commit") }
	reject(t, w, a, "complete", "coldlight")
	if !reflect.DeepEqual(before, w.save.Slots[a]) || w.save.Slots[a].Quests["coldlight"].Status != "active" {
		t.Fatal("failed claim changed state")
	}
	w.commit = commit
	issue(t, w, a, "complete", "coldlight")
	for range 3 {
		reject(t, w, a, "accept", "coldlight")
		reject(t, w, a, "complete", "coldlight")
	}
	after := w.save.Slots[a]
	want := XP{Woodcutting: 390, Mining: 320, Fishing: 320, Foraging: 320}
	if after.XP != want || after.Inventory != before.Inventory || after.Quests["coldlight"].Status != "complete" || w.Snapshot(b, epoch).Quests[7].Status != "locked" || w.save.Slots[b].XP != (XP{}) {
		t.Fatal("wrong award", after.XP)
	}
	issue(t, w, a, "fish", "pool4")
	steps(t, w, 96)
	want.Fishing += 70
	if w.save.Slots[a].XP != want || w.save.Slots[a].Inventory.Eel != 3 {
		t.Fatal("lost repeat practice")
	}
	s := w.save
	s.Version = 20
	s.ReadyAt = map[string]int64{}
	c = s.Slots[a]
	c.Inventory = Inventory{}
	c.Tile = Tile{10, 8}
	s.Slots = map[string]Character{"fern": c}
	if s.MigrateOccupancy() == nil {
		t.Fatal("accepted story before format 21")
	}
}
