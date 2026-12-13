package game

import (
	"errors"
	"reflect"
	"testing"
)

func TestBankEveryStackRoundTrip(t *testing.T) {
	w := memory(t)
	a, b := enter(t, w, "Mara"), enter(t, w, "Pip")
	c := w.save.Slots[a]
	c.Tile = bankCounter
	// The bank catalog must match the actual JSON keys and field pointers.
	fields := reflect.ValueOf(&c.Inventory).Elem()
	seen := map[string]bool{}
	if fields.NumField() != len(bankItems) {
		t.Fatal("new item missing from bank")
	}
	for i := range fields.NumField() {
		id := fields.Type().Field(i).Tag.Get("json")
		if id == "" || c.Inventory.bankStack(id) != fields.Field(i).Addr().Interface().(*int) {
			t.Fatal("wrong field", id)
		}
		n := MaxStack
		if c.slot(id) != nil || id == "badge" {
			n = 1
		}
		*c.Inventory.bankStack(id) = n
	}
	for _, id := range bankItems {
		if seen[id] || c.Inventory.bankStack(id) == nil {
			t.Fatal("bad bank catalog", id)
		}
		seen[id] = true
	}
	w.save.Slots[a] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	writes := 0
	w.commit = func(s Save) error { writes++; return s.Validate() }
	if err := w.Order(a, Command{Type: "deposit_all"}, epoch); err != nil {
		t.Fatal(err)
	}
	v := w.Snapshot(a, epoch)
	if v.Inventory != (Inventory{}) || v.Bank.Items != c.Inventory || v.Bank.Revision != 1 || writes != 1 || v.Bank.Tile != bankCounter {
		t.Fatal("bulk transfer", v.Bank)
	}
	if w.Snapshot(b, epoch).Bank != (BankView{Tile: bankCounter}) {
		t.Fatal("another character saw a balance")
	}
	if w.Order(a, Command{Type: "deposit_all", Revision: 1}, epoch) == nil {
		t.Fatal("empty transfer")
	}
	for i, id := range bankItems {
		if err := w.Order(a, Command{Type: "withdraw", ID: id, Count: *c.Inventory.bankStack(id), Revision: i + 1}, epoch); err != nil {
			t.Fatal(id, err)
		}
	}
	got := w.save.Slots[a]
	if writes != 1+len(bankItems) || got.Bank.Revision != writes || got.Bank.Items != (Inventory{}) || got.Inventory != c.Inventory || got.XP != c.XP {
		t.Fatal("round trip", got)
	}
}

func TestBankTransfersAreAtomicAndLocal(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Fern")
	c := w.save.Slots[k]
	c.Inventory = Inventory{Wood: 4, Marks: 12, NightPearl: 2}
	c.Bank = Bank{Revision: 3, Items: Inventory{NightPearl: MaxStack - 1, Wood: 2}}
	w.save.Slots[k] = c
	writes := 0
	w.commit = func(s Save) error { writes++; return errors.New("disk full") }
	reject := func(cmd Command) {
		t.Helper()
		before := w.save.Slots[k]
		p := w.active[k]
		if w.Order(k, cmd, epoch) == nil || !reflect.DeepEqual(before, w.save.Slots[k]) || !reflect.DeepEqual(p, w.active[k]) {
			t.Fatal("rejected transfer changed state", cmd)
		}
	}
	move := Command{Type: "deposit", ID: "wood", Count: 2, Revision: 3}
	reject(move)
	c.Tile = bankCounter
	w.save.Slots[k] = c
	for _, busy := range []plan{{path: []Tile{{6, 6}}}, {target: "t1"}, {production: "equip"}, {battle: battle{id: "mire"}}, {counter: "sell"}} {
		w.active[k] = busy
		reject(move)
	}
	w.active[k] = plan{}
	for _, bad := range []Command{
		{Type: "deposit_all", Revision: 3}, // last nonempty stack would overflow
		{Type: "deposit_all", ID: "wood", Revision: 3},
		{Type: "deposit", ID: "wood", Count: 5, Revision: 3},
		{Type: "deposit", ID: "wood", Count: -1, Revision: 3},
		{Type: "withdraw", ID: "wood", Count: 0, Revision: 3},
		{Type: "withdraw", ID: "wood", Count: 3, Revision: 3},
		{Type: "withdraw", ID: "missing", Count: 1, Revision: 3},
		{Type: "deposit", ID: "wood", Count: 1, Revision: 4},
	} {
		reject(bad)
	}
	if writes != 0 {
		t.Fatal("invalid command wrote to disk")
	}
	if err := w.Order(k, move, epoch); !errors.Is(err, ErrStorage) || writes != 1 || !reflect.DeepEqual(w.save.Slots[k], c) {
		t.Fatal("storage rollback", err)
	}
	w.commit = func(s Save) error { return s.Validate() }
	if err := w.Order(k, move, epoch); err != nil {
		t.Fatal(err)
	}
	reject(move)
	got := w.save.Slots[k]
	if got.Inventory.Wood != 2 || got.Bank.Items.Wood != 4 || got.Bank.Revision != 4 {
		t.Fatal(got)
	}
	got.Inventory.Wood = MaxStack
	w.save.Slots[k] = got
	reject(Command{Type: "withdraw", ID: "wood", Count: 1, Revision: 4})
}

func TestBankKeepsUniqueEquipmentAndIngredientsSeparate(t *testing.T) {
	w := memory(t)
	k := enter(t, w, "Mara")
	c := w.save.Slots[k]
	c.Tile = bankCounter
	c.Inventory = Inventory{Marks: 12, Wood: 3, Ore: 3}
	c.Bank = Bank{Revision: 1, Items: Inventory{Badge: 1, ReedStaff: 1, Willow: 1, Wood: 1}}
	for _, r := range patterns {
		for id, n := range r.Inputs {
			*c.Inventory.stack(id) = n
		}
		*c.XP.counter(r.Skill) = threshold(3)
		*c.Bank.Items.stack(r.ID) = 1
		if r.eligible(c.Inventory) != nil || r.canMake(c) == nil {
			t.Fatal("can craft second", r.ID)
		}
	}
	w.save.Slots[k] = c
	if err := w.save.Validate(); err != nil {
		t.Fatal(err)
	}
	for _, cmd := range []Command{
		{Type: "buy", ID: "reed_staff"}, {Type: "craft", ID: "badge"},
		{Type: "equip", ID: "badge"}, {Type: "equip", ID: "dusk_circlet"},
	} {
		if w.Order(k, cmd, epoch) == nil {
			t.Fatal("used banked gear", cmd)
		}
	}
	c.Inventory = Inventory{}
	w.save.Slots[k] = c
	for _, cmd := range []Command{{Type: "sell", ID: "willow"}, {Type: "craft", ID: "board"}} {
		if w.Order(k, cmd, epoch) == nil {
			t.Fatal("spent bank items", cmd)
		}
	}
	for _, mutate := range []func(*Character){
		func(p *Character) { p.Bank.Revision = 0 }, func(p *Character) { p.Bank.Revision = -1 },
		func(p *Character) { p.Bank.Items.Dust = -1 }, func(p *Character) { p.Bank.Items.Wood = MaxStack + 1 },
		func(p *Character) { p.Bank.Items.Badge = 2 }, func(p *Character) { p.Bank.Items.WakeCape = 2 },
		func(p *Character) { p.Equipped = "badge" }, func(p *Character) { p.Inventory.Badge = 1 },
		func(p *Character) { p.Hand = "reed_staff" }, func(p *Character) { p.Inventory.ReedStaff = 1 },
		func(p *Character) { p.Shield = "bracken_guard" }, func(p *Character) { p.Inventory.DuskCirclet = 1 },
	} {
		bad := c
		mutate(&bad)
		w.save.Slots[k] = bad
		if w.save.Validate() == nil {
			t.Fatal("invalid bank saved", bad)
		}
	}
	w.save.Slots[k] = c
	w.save.Version = 16
	if w.save.MigrateOccupancy() == nil {
		t.Fatal("accepted impossible balance on migration")
	}
}
