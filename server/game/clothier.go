package game

import "errors"

// The clothier serves the lane from the east cottage. A purchase unlocks a
// colour for this character permanently. Wearing it never consumes currency.
var dyeCounter = Tile{12, 4}

type Wardrobe struct {
	Selected string `json:"selected"`
	Madder   bool   `json:"madder"`
	Saffron  bool   `json:"saffron"`
}

type DyeOption struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Price    int    `json:"price"`
	Requires string `json:"requires,omitempty"`
	Owned    bool   `json:"owned"`
}

type Clothier struct {
	Tile
	Name    string      `json:"name"`
	Options []DyeOption `json:"options"`
}

func (c Character) dyeID() string {
	if c.Wardrobe.Selected == "" {
		return "home"
	}
	return c.Wardrobe.Selected
}

func (c Character) clothier() Clothier {
	return Clothier{dyeCounter, "Iven Pell", []DyeOption{
		{"home", "Village colours", 0, "", true},
		{"kingfisher", "Kingfisher blue", 0, "colours", c.Quests["colours"].Status == "complete"},
		{"madder", "Madder red", 5, "", c.Wardrobe.Madder},
		{"saffron", "Saffron gold", 9, "", c.Wardrobe.Saffron},
	}}
}

func (c Character) validDye() bool {
	if c.Wardrobe.Selected == "" {
		return true
	}
	for _, d := range c.clothier().Options {
		if d.ID == c.Wardrobe.Selected {
			return d.Owned && d.ID != "home"
		}
	}
	return false
}

func (w *World) dyeOrder(k string, cmd Command) error {
	c := w.save.Slots[k]
	if c.Tile != dyeCounter || w.active[k].action() != "idle" {
		return errors.New("Stand at Iven's window on the east cottage.")
	}
	for _, d := range c.clothier().Options {
		if cmd.ID != d.ID {
			continue
		}
		switch cmd.Type {
		case "buy_dye":
			if d.Owned {
				return errors.New("You already own this colour.")
			}
			if d.Requires != "" {
				return errors.New("Finish A Colour for the Crossing to unlock Kingfisher blue.")
			}
			if d.Price <= 0 || c.Inventory.Marks < d.Price {
				return errors.New("Bring enough ferry marks in your satchel.")
			}
			switch d.ID {
			case "madder":
				c.Wardrobe.Madder = true
			case "saffron":
				c.Wardrobe.Saffron = true
			default:
				return errors.New("That colour is unavailable.")
			}
			c.Inventory.Marks -= d.Price
		case "wear_dye":
			if !d.Owned {
				return errors.New("Unlock this colour first.")
			}
			if c.dyeID() == d.ID {
				return errors.New("You are already wearing this colour.")
			}
			c.Wardrobe.Selected = d.ID
			if d.ID == "home" {
				c.Wardrobe.Selected = ""
			}
		default:
			return errors.New("Unknown clothier action.")
		}
		return w.saveCharacter(k, c)
	}
	return errors.New("Unknown cloth colour.")
}
