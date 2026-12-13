package game

import "errors"

const MaxStack = 9999

func (c Character) validItems() bool {
	b := c.Inventory
	if b.Marks < 0 || b.Marks > MaxStack || !c.validGear() {
		return false
	}
	for _, r := range recipes {
		if n := *b.stack(r.ID); n < 0 || n > MaxStack || *c.XP.counter(r.Skill) < 0 {
			return false
		}
	}
	for _, v := range []int{b.Fish, b.Herbs, b.Inlay, b.Willow, b.Tin, b.Sage, b.Perch, b.Dust, b.MoonGlass, b.Peat, b.Heartwood, b.Rowan, b.Sunstone, b.Heather, b.Dace, b.VeilScale, b.NightPearl, b.Yew, b.Shale, b.Eel, b.Myrtle} {
		if v < 0 || v > MaxStack {
			return false
		}
	}
	if c.XP.Fishing < 0 || c.XP.Foraging < 0 || c.XP.Attack < 0 || c.XP.Strength < 0 || c.XP.Defence < 0 || c.XP.Magic < 0 {
		return false
	}
	return b.Wood >= 0 && b.Wood <= MaxStack && b.Ore >= 0 && b.Ore <= MaxStack &&
		b.Badge >= 0 && b.Badge <= 1 && (c.Equipped == "" || c.Equipped == "badge" && b.Badge == 0) &&
		b.Chime >= 0 && b.Chime <= MaxStack && c.XP.Harmony >= 0 &&
		c.XP.Woodcutting >= 0 && c.XP.Mining >= 0 && c.XP.Crafting >= 0
}

func (c Character) canProduce(action string) error {
	switch action {
	case "craft", "inlay":
		if action == "inlay" && c.Inventory.Inlay >= MaxStack {
			return errors.New("No room for another inlay.")
		}
		if action == "craft" && (c.Inventory.Badge > 0 || c.Equipped != "" || c.Bank.Items.Badge != 0) {
			return errors.New("You already own a bellmaker's badge.")
		}
		if c.Inventory.Wood < workshop.Wood || c.Inventory.Ore < workshop.Ore {
			return errors.New("Gather wood and ore for your badge.")
		}
	case "equip":
		if c.Inventory.Badge != 1 {
			return errors.New("Craft a badge first.")
		}
	case "unequip":
		if c.Equipped != "badge" {
			return errors.New("No badge equipped.")
		}
	default:
		return errors.New("Unknown workshop action.")
	}
	return nil
}

// Recheck eligibility at completion. Inputs stay in the bag until the output
// and XP can be committed in the same save. A badge only occupies one place.
func (c *Character) produce(action string) error {
	if err := c.canProduce(action); err != nil {
		return err
	}
	switch action {
	case "craft", "inlay":
		if c.Tile != workshop.Tile {
			return errors.New("Visit the workshop first.")
		}
		c.Inventory.Wood -= workshop.Wood
		c.Inventory.Ore -= workshop.Ore
		if action == "inlay" {
			c.Inventory.Inlay++
		} else {
			c.Inventory.Badge = 1
		}
		c.XP.Crafting += workshop.XP
	case "equip":
		c.Inventory.Badge = 0
		c.Equipped = "badge"
	case "unequip":
		c.Equipped = ""
		c.Inventory.Badge = 1
	}
	return nil
}
