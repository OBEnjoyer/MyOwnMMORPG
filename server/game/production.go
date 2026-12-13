package game

import "errors"

const MaxStack = 9999

func (c Character) validItems() bool {
	if !c.validGear() || c.Inventory.Badge > 1 ||
		c.Equipped != "" && (c.Equipped != "badge" || c.Inventory.Badge != 0) {
		return false
	}
	// The bank and satchel have the same item catalog. New materials
	// and drops inherit the same stack bounds in both locations.
	for _, id := range bankItems {
		if n := *c.Inventory.bankStack(id); n < 0 || n > MaxStack {
			return false
		}
	}
	for _, skill := range tracks {
		if *c.XP.counter(skill.ID) < 0 {
			return false
		}
	}
	return true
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
