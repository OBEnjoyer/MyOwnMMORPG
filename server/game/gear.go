package game

import (
	"errors"
	"fmt"
	"maps"
)

// Apparel is embedded in both the durable character and its public gear view.
// The existing hand and badge fields keep their original save keys.
type Apparel struct {
	Body   string `json:"body"`
	Amulet string `json:"amulet"`
	Boots  string `json:"boots"`
	Gloves string `json:"gloves"`
	Cape   string `json:"cape"`
	Head   string `json:"head"`
	Shield string `json:"shield"`
}

var patterns = []Recipe{
	{ID: "reed_coat", Name: "Reed coat", Slot: "body", Inputs: map[string]int{"cloth": 1, "flax": 1}, Skill: "weaving", Level: 2, Steps: 8, XP: 25, Effect: "Take 1 less damage per unguarded pulse."},
	{ID: "tidebrand", Name: "Tidebrand", Slot: "hand", Inputs: map[string]int{"rivets": 2, "willow": 1, "tin": 1}, Skill: "smithing", Level: 2, Steps: 10, XP: 30, Effect: "+2 Power damage."},
	{ID: "toll_amulet", Name: "Toll amulet", Slot: "amulet", Inputs: map[string]int{"plate": 1, "dust": 1}, Skill: "engraving", Level: 2, Steps: 8, XP: 25, Effect: "+1 Spark damage."},
	{ID: "fen_boots", Name: "Fen boots", Slot: "boots", Inputs: map[string]int{"cloth": 1, "peat": 1}, Skill: "crafting", Level: 2, Steps: 8, XP: 25, Effect: "+2 starting health against monsters."},
	{ID: "kiln_gloves", Name: "Kiln gloves", Slot: "gloves", Inputs: map[string]int{"cloth": 1, "rivets": 1}, Skill: "crafting", Level: 2, Steps: 8, XP: 25, Effect: "+1 Quick damage."},
	{ID: "wake_cape", Name: "Wake cape", Slot: "cape", Inputs: map[string]int{"cloth": 2, "sage": 1, "dust": 1}, Skill: "weaving", Level: 3, Steps: 12, XP: 35, Effect: "Ward up to 1 tick earlier."},
	{ID: "dusk_circlet", Name: "Dusk circlet", Slot: "head", Inputs: map[string]int{"plate": 1, "veil_scale": 1, "sunstone": 1}, Skill: "engraving", Level: 3, Steps: 12, XP: 45, Effect: "Ward adds 2 damage to your next Spark."},
	{ID: "bracken_guard", Name: "Bracken guard", Slot: "shield", Inputs: map[string]int{"rowan": 2, "heather": 1, "rivets": 1}, Skill: "carpentry", Level: 3, Steps: 12, XP: 45, Effect: "Reduce the first unguarded pulse by 2 damage."},
	{ID: "chime_mantle", Name: "Chime mantle", Slot: "cape", Inputs: map[string]int{"chitin": 1, "bellwork": 1, "cloth": 2}, Skill: "weaving", Level: 4, Steps: 14, XP: 60, Effect: "Ward in the final 2 ticks to recover 2 health."},
	{ID: "moon_pendant", Name: "Moon pendant", Slot: "amulet", Inputs: map[string]int{"moon_glass": 1, "plate": 1}, Skill: "engraving", Level: 2, Steps: 9, XP: 35, Effect: "+2 Spark damage."},
	{ID: "briar_boots", Name: "Briar boots", Slot: "boots", Inputs: map[string]int{"heartwood": 1, "cloth": 1}, Skill: "carpentry", Level: 2, Steps: 10, XP: 40, Effect: "+4 starting health against monsters."},
	{ID: "pearl_gloves", Name: "Pearl gloves", Slot: "gloves", Inputs: map[string]int{"night_pearl": 1, "cloth": 1, "rivets": 1}, Skill: "crafting", Level: 3, Steps: 12, XP: 50, Effect: "+1 Quick and +2 Power damage."},
	{ID: "star_cape", Name: "Starfall cape", Slot: "cape", Inputs: map[string]int{"star_opal": 1, "chitin": 1, "cloth": 2}, Skill: "weaving", Level: 4, Steps: 14, XP: 65, Effect: "Take 1 less damage per unguarded pulse."},
}

func pattern(id string) (Recipe, bool) {
	for _, r := range patterns {
		if r.ID == id {
			r.Tile = workshop.Tile
			return r, true
		}
	}
	return Recipe{}, false
}

func (c Character) gearList() []Recipe {
	out := make([]Recipe, len(patterns))
	for i, r := range patterns {
		r.Tile = workshop.Tile
		r.Inputs = maps.Clone(r.Inputs)
		r.Steps = r.duration(c.XP)
		out[i] = r
	}
	return out
}

func (c *Character) slot(id string) *string {
	switch id {
	case "reed_staff", "rain_staff", "tidebrand":
		return &c.Hand
	case "reed_coat":
		return &c.Body
	case "toll_amulet", "moon_pendant":
		return &c.Amulet
	case "fen_boots", "briar_boots":
		return &c.Boots
	case "kiln_gloves", "pearl_gloves":
		return &c.Gloves
	case "wake_cape", "chime_mantle", "star_cape":
		return &c.Cape
	case "dusk_circlet":
		return &c.Head
	case "bracken_guard":
		return &c.Shield
	}
	return nil
}

func (c Character) validGear() bool {
	for _, slot := range []*string{&c.Hand, &c.Body, &c.Amulet, &c.Boots, &c.Gloves, &c.Cape, &c.Head, &c.Shield} {
		if *slot != "" && c.slot(*slot) != slot {
			return false
		}
	}
	for _, id := range bankItems {
		slot := c.slot(id)
		if slot == nil {
			continue
		}
		n := *c.Inventory.stack(id)
		if n < 0 || n > 1 || n == 1 && *slot == id {
			return false
		}
	}
	return true
}

func (c *Character) wear(action, id string) error {
	slot := c.slot(id)
	count := c.Inventory.stack(id)
	if slot == nil || count == nil {
		return errors.New("Unknown equipment.")
	}
	switch action {
	case "equip":
		if *slot != "" {
			return errors.New("Remove the worn item first.")
		}
		if *count != 1 {
			return errors.New("That item is missing from your satchel.")
		}
		*slot, *count = id, 0
	case "unequip":
		if *slot != id || *count != 0 {
			return errors.New("That item is not worn.")
		}
		*slot, *count = "", 1
	default:
		return errors.New("Unknown equipment action.")
	}
	return nil
}

func (r Recipe) canMake(c Character) error {
	if r.Slot != "" {
		if skillLevel(*c.XP.counter(r.Skill)) < r.Level {
			return fmt.Errorf("Requires level %d %s.", r.Level, r.Skill)
		}
		if *c.slot(r.ID) == r.ID || *c.Inventory.stack(r.ID) != 0 || *c.Bank.Items.stack(r.ID) != 0 {
			return errors.New("You already own that item.")
		}
	}
	return r.eligible(c.Inventory)
}
