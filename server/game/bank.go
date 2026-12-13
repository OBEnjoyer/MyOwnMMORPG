package game

import "errors"

// The strongbox sits against the east wall of the western cottage.
// The tile itself is clear. Visiting uses the ordinary movement rules.
var bankCounter = Tile{6, 5}

const MaxBankRevision = 1<<31 - 1

var ErrBankStale = errors.New("Your strongbox changed. Check the latest amounts and try again.")

type Bank struct {
	Revision int       `json:"revision"`
	Items    Inventory `json:"items"`
}

type BankView struct {
	Tile
	Bank
}

// Keep money and badges out of the ordinary production recipe catalog.
func (b *Inventory) bankStack(id string) *int {
	switch id {
	case "marks":
		return &b.Marks
	case "badge":
		return &b.Badge
	}
	return b.stack(id)
}

var bankItems = []string{
	"wood", "ore", "badge", "chime", "fish", "herbs", "inlay", "stew", "flax", "cloth", "board", "rivets",
	"plate", "skiff", "chart", "bellwork", "willow", "tin", "perch", "sage", "dust", "moon_glass", "peat", "heartwood",
	"marks", "reed_staff", "tidebrand", "reed_coat", "toll_amulet", "fen_boots", "kiln_gloves", "wake_cape",
	"rowan", "sunstone", "heather", "dace", "veil_scale", "night_pearl", "dusk_circlet", "bracken_guard",
	"yew", "shale", "eel", "myrtle",
	"chitin", "star_opal", "chime_mantle", "rain_staff",
	"moon_pendant", "briar_boots", "pearl_gloves", "star_cape",
}

func (c Character) validBank() bool {
	if c.Bank.Revision < 0 || c.Bank.Revision > MaxBankRevision {
		return false
	}
	if c.Bank.Items == (Inventory{}) {
		return true
	}
	if c.Bank.Revision == 0 {
		return false
	}
	// Unique equipment has exactly one possible location at a time.
	for _, id := range bankItems {
		n := *c.Bank.Items.bankStack(id)
		if n < 0 || n > MaxStack {
			return false
		}
		if n == 0 {
			continue
		}
		if id == "badge" {
			if n > 1 || c.Inventory.Badge != 0 || c.Equipped != "" {
				return false
			}
		} else if slot := c.slot(id); slot != nil && (n > 1 || *slot == id || *c.Inventory.stack(id) != 0) {
			return false
		}
	}
	return true
}

// Work on the character copy. A failure in the last stack or the durable
// write cannot expose an earlier transfer. No movement or practice is queued.
func (w *World) transfer(k string, cmd Command) error {
	c := w.save.Slots[k]
	if c.Tile != bankCounter {
		return errors.New("Visit your strongbox at the west cottage.")
	}
	if w.active[k].action() != "idle" {
		return errors.New("Finish or cancel your current activity first.")
	}
	if cmd.Revision != c.Bank.Revision || cmd.Revision >= MaxBankRevision {
		return ErrBankStale
	}
	from, to := &c.Inventory, &c.Bank.Items
	if cmd.Type == "withdraw" {
		from, to = to, from
	}
	move := func(id string, n int) error {
		src, dst := from.bankStack(id), to.bankStack(id)
		if src == nil || dst == nil || n < 1 || n > MaxStack || *src < n {
			return errors.New("Choose an available item and quantity.")
		}
		if *dst > MaxStack-n {
			return errors.New("There is no room in that stack.")
		}
		*src -= n
		*dst += n
		return nil
	}
	switch cmd.Type {
	case "deposit", "withdraw":
		if err := move(cmd.ID, cmd.Count); err != nil {
			return err
		}
	case "deposit_all":
		if *from == (Inventory{}) || cmd.Count != 0 || cmd.ID != "" {
			return errors.New("Choose a nonempty satchel.")
		}
		for _, id := range bankItems {
			if n := *from.bankStack(id); n > 0 {
				if err := move(id, n); err != nil {
					return err
				}
			}
		}
	default:
		return errors.New("Unknown bank action.")
	}
	c.Bank.Revision++
	if !c.validItems() || !c.validBank() {
		return errors.New("Unable to transfer those items.")
	}
	return w.saveCharacter(k, c)
}
