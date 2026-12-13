package game

import (
	"errors"
	"slices"
)

type Gear struct {
	Apparel
	Hand    string `json:"hand"`
	Trinket string `json:"trinket"`
}

type Listing struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Side  string `json:"side"`
	Price int    `json:"price"`
}

type Merchant struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Tile
	Offers []Listing `json:"offers"`
}

// Nella trades beside the north lane. Prices are per item and always
// checked again at the counter. An order never includes a client price.
var nella = Merchant{"nella", "Nella Vey", Tile{8, 4}, []Listing{
	{"dust", "Glimmer dust", "sell", 3},
	{"peat", "Mire peat", "sell", 7},
	{"moon_glass", "Moon glass", "sell", 180},
	{"heartwood", "Heartwood", "sell", 90},
	{"wood", "Alder log", "sell", 1},
	{"ore", "Russet ore", "sell", 1},
	{"fish", "Silverfin", "sell", 1},
	{"herbs", "River mint", "sell", 1},
	{"willow", "Willow", "sell", 2},
	{"tin", "Tin", "sell", 2},
	{"perch", "Perch", "sell", 2},
	{"sage", "Sage", "sell", 2},
	{"stew", "Silverfin stew", "sell", 3},
	{"rowan", "Rowan", "sell", 4},
	{"sunstone", "Sunstone", "sell", 6},
	{"heather", "Hill heather", "sell", 4},
	{"dace", "Dace", "sell", 4},
	{"veil_scale", "Veil scale", "sell", 12},
	{"night_pearl", "Night pearl", "sell", 240},
	{"yew", "Bog yew", "sell", 8},
	{"shale", "Blue shale", "sell", 8},
	{"eel", "Lantern eel", "sell", 8},
	{"myrtle", "Bog myrtle", "sell", 8},
	{"chitin", "Bellglass chitin", "sell", 18},
	{"star_opal", "Star opal", "sell", 360},
	{"reed_staff", "Reedglass staff", "buy", 12},
	{"rain_staff", "Rainchord staff", "buy", 54},
}}

func (m Merchant) snapshot() Merchant {
	m.Offers = slices.Clone(m.Offers)
	return m
}

func listing(side, id string) (Listing, bool) {
	for _, offer := range nella.Offers {
		if side == offer.Side && id == offer.ID {
			return offer, true
		}
	}
	return Listing{}, false
}

func (item Listing) available(c Character) error {
	switch item.Side {
	case "sell":
		n := c.Inventory.stack(item.ID)
		if n == nil || *n < 1 {
			return errors.New("You have none left to sell.")
		}
		if c.Inventory.Marks > MaxStack-item.Price {
			return errors.New("Make room for the marks first.")
		}
	case "buy":
		if c.slot(item.ID) != &c.Hand || *c.Inventory.stack(item.ID) != 0 || c.Hand == item.ID || *c.Bank.Items.stack(item.ID) != 0 {
			return errors.New("You already own that staff.")
		}
		if c.Inventory.Marks < item.Price {
			return errors.New("Earn more ferry marks by selling goods.")
		}
	default:
		return errors.New("Unknown offer.")
	}
	return nil
}

func (c *Character) exchange(side, id string) error {
	if !c.Tile.adjacent(nella.Tile) {
		return errors.New("Move closer to Nella.")
	}
	item, ok := listing(side, id)
	if !ok {
		return errors.New("Nella does not offer that trade.")
	}
	if err := item.available(*c); err != nil {
		return err
	}
	if side == "sell" {
		*c.Inventory.stack(item.ID)--
		c.Inventory.Marks += item.Price
	} else {
		c.Inventory.Marks -= item.Price
		*c.Inventory.stack(item.ID)++
	}
	return nil
}
