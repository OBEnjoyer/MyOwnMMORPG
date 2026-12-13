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

// The window sits inside the store footprint. Only its north neighbor
// is open, so the normal counter route stops on the street at (47,10).
var tamsin = Merchant{"tamsin", "Tamsin Rill", Tile{47, 11}, []Listing{
	{"board", "Alder board", "sell", 3},
	{"rivets", "Copper rivets", "sell", 3},
	{"cloth", "Sailcloth", "sell", 4},
}}

var towerOrders = []Listing{
	{"plate", "Ferry crest plate", "sell", 5},
	{"chime", "Reed chime", "sell", 9},
	{"bellwork", "Restored bell fitting", "sell", 22},
}

func (c Character) townCounter() Merchant {
	m := tamsin.snapshot()
	if c.Quests["measure"].Status == "complete" {
		m.Offers = append(m.Offers, towerOrders...)
	}
	return m
}

func (m Merchant) listing(side, id string) (Listing, bool) {
	for _, offer := range m.Offers {
		if side == offer.Side && id == offer.ID {
			return offer, true
		}
	}
	return Listing{}, false
}

// The v1 order contains just side and item. Each such pair belongs
// to one counter. Resolve it again at settlement using the same rules.
func (c Character) counter(side, id string) (Merchant, Listing, bool) {
	if offer, ok := nella.listing(side, id); ok {
		return nella, offer, true
	}
	m := c.townCounter()
	offer, ok := m.listing(side, id)
	return m, offer, ok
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

// MerchantReceipt is private to the customer and the settlement tick.
// A new order, a change in marks or an approach to a shop is not a sale.
type MerchantReceipt struct {
	Merchant string `json:"merchant"`
	Side     string `json:"side"`
	Item     string `json:"item"`
	Price    int    `json:"price"`
	Tick     uint64 `json:"tick"`
}

func (c *Character) exchange(side, id string) (MerchantReceipt, error) {
	merchant, item, ok := c.counter(side, id)
	if !ok {
		return MerchantReceipt{}, errors.New("That trade is unavailable.")
	}
	if !c.Tile.adjacent(merchant.Tile) {
		return MerchantReceipt{}, errors.New("Move closer to the trader.")
	}
	if err := item.available(*c); err != nil {
		return MerchantReceipt{}, err
	}
	if side == "sell" {
		*c.Inventory.stack(item.ID)--
		c.Inventory.Marks += item.Price
	} else {
		c.Inventory.Marks -= item.Price
		*c.Inventory.stack(item.ID)++
	}
	return MerchantReceipt{Merchant: merchant.ID, Side: item.Side, Item: item.ID, Price: item.Price}, nil
}
