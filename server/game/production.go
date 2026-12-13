package game

import "errors"

const MaxStack = 9999

func (c Character) validItems() bool {
	b := c.Inventory
	return b.Wood >= 0 && b.Wood <= MaxStack && b.Ore >= 0 && b.Ore <= MaxStack &&
		b.Badge >= 0 && b.Badge <= 1 && (c.Equipped == "" || c.Equipped == "badge" && b.Badge == 0) &&
		b.Chime >= 0 && b.Chime <= MaxStack && c.XP.Harmony >= 0 &&
		c.XP.Woodcutting >= 0 && c.XP.Mining >= 0 && c.XP.Crafting >= 0
}

func (c Character) canProduce(action string) error {
	switch action {
	case "craft":
		if c.Inventory.Badge > 0 || c.Equipped != "" {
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
	case "craft":
		if c.Tile != workshop.Tile {
			return errors.New("Visit the workshop first.")
		}
		c.Inventory.Wood -= workshop.Wood
		c.Inventory.Ore -= workshop.Ore
		c.Inventory.Badge = 1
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

func (c Character) harvestSteps() int {
	if c.Equipped == "badge" {
		return HarvestSteps - workshop.HarvestBonus
	}
	return HarvestSteps
}

func (c Character) full(kind string) bool {
	return kind == "tree" && c.Inventory.Wood >= MaxStack || kind == "rock" && c.Inventory.Ore >= MaxStack
}
