package game

import (
	"reflect"
	"testing"
)

// Enumerate serialized fields rather than the lists used to validate
// them. A new item or skill needs the same bounds as existing progress.
func TestEverySavedBalance(t *testing.T) {
	s := NewSave()
	base := Character{Name: "Fern", Tile: Tile{10, 8}}
	check := func(c Character, id string, n int, want bool) {
		t.Helper()
		s.Slots["fern"] = c
		if err := s.Validate(); (err == nil) != want {
			t.Fatalf("save %s at %d: expected valid=%t, got %v", id, n, want, err)
		}
	}

	items := reflect.TypeFor[Inventory]()
	for i := range items.NumField() {
		id := items.Field(i).Tag.Get("json")
		limit := MaxStack
		if id == "badge" || base.slot(id) != nil {
			limit = 1
		}
		for _, n := range []int{-1, 0, limit, limit + 1} {
			c := base
			reflect.ValueOf(&c.Inventory).Elem().Field(i).SetInt(int64(n))
			check(c, "satchel."+id, n, n >= 0 && n <= limit)
			c.Bank = Bank{Items: c.Inventory, Revision: 1}
			c.Inventory = Inventory{}
			check(c, "bank."+id, n, n >= 0 && n <= limit)
		}
		if limit == 1 {
			c := base
			*c.Inventory.bankStack(id) = 1
			*c.Bank.Items.bankStack(id) = 1
			c.Bank.Revision = 1
			check(c, "both."+id, 2, false)
			c.Bank = Bank{}
			if id == "badge" {
				c.Equipped = id
			} else {
				*c.slot(id) = id
			}
			check(c, "worn and carried "+id, 2, false)
		}
	}

	xp := reflect.TypeFor[XP]()
	if xp.NumField() != len(tracks) {
		t.Fatal("skill count disagrees with saved XP")
	}
	for i := range xp.NumField() {
		id := xp.Field(i).Tag.Get("json")
		c := base
		field := reflect.ValueOf(&c.XP).Elem().Field(i)
		if c.XP.counter(id) != field.Addr().Interface().(*int) {
			t.Fatal("wrong counter", id)
		}
		for _, n := range []int{-1, 0, threshold(LevelCap) + 1} {
			field.SetInt(int64(n))
			check(c, "xp."+id, n, n >= 0)
		}
	}
	t.Logf("checked %d saved items in both locations and %d independent skills", items.NumField(), xp.NumField())
}
