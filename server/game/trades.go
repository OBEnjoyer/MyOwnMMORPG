package game

import (
	"bytes"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"maps"
)

//go:embed content/trades.json
var tradeData []byte

// A recipe ID is also its single output item. A tool remains in the bag.
// Only the authoritative catalog chooses costs, timing and skill rewards.
type Recipe struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Skill string `json:"skill"`
	Tile
	Inputs map[string]int `json:"inputs"`
	Tool   string         `json:"tool"`
	Steps  int            `json:"steps"`
	XP     int            `json:"xp"`
	Slot   string         `json:"slot,omitempty"`
	Level  int            `json:"level,omitempty"`
	Effect string         `json:"effect,omitempty"`
}

var recipes []Recipe

func init() {
	var err error
	recipes, err = loadRecipes(tradeData)
	if err != nil {
		panic(err)
	}
}

func loadRecipes(data []byte) ([]Recipe, error) {
	var list []Recipe
	decoder := json.NewDecoder(bytes.NewReader(data))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&list); err != nil {
		return nil, err
	}
	if _, err := decoder.Token(); err != io.EOF {
		return nil, errors.New("invalid trailing recipe data")
	}
	if len(list) == 0 {
		return nil, errors.New("empty trade catalog")
	}
	var bag Inventory
	var xp XP
	var character Character
	// Recipes are listed in dependency order. Every input must be obtainable
	// from basic practice or an earlier recipe. This also rules out cycles.
	available := map[string]bool{"wood": true, "ore": true, "fish": true, "herbs": true, "inlay": true}
	for _, r := range list {
		// Gear has separate ownership and level rules. A stack recipe
		// cannot manufacture a unique item or override a gear pattern.
		if character.slot(r.ID) != nil || r.Slot != "" || r.Level != 0 || r.Effect != "" {
			return nil, fmt.Errorf("gear in stack recipe %q", r.ID)
		}
		if r.Name == "" || available[r.ID] || bag.stack(r.ID) == nil || xp.counter(r.Skill) == nil ||
			len(r.Inputs) == 0 || r.Steps < 2 || r.Steps > 60 || r.XP < 1 || r.XP > 1000 {
			return nil, fmt.Errorf("invalid trade %q", r.ID)
		}
		if r.Tool != "" && (!available[r.Tool] || r.Inputs[r.Tool] != 0) {
			return nil, fmt.Errorf("invalid tool for %s", r.ID)
		}
		for item, cost := range r.Inputs {
			if !available[item] || cost <= 0 || cost > MaxStack {
				return nil, fmt.Errorf("bad cost %s for %s", item, r.ID)
			}
		}
		if _, ok := route(Tile{10, 8}, func(p Tile) bool { return p == r.Tile }); !ok {
			return nil, fmt.Errorf("unreachable trade %s", r.ID)
		}
		available[r.ID] = true
	}
	return list, nil
}

func recipe(id string) (Recipe, bool) {
	for _, r := range recipes {
		if r.ID == id {
			return r, true
		}
	}
	return pattern(id)
}

func (b *Inventory) stack(id string) *int {
	switch id {
	case "wood":
		return &b.Wood
	case "willow":
		return &b.Willow
	case "tin":
		return &b.Tin
	case "perch":
		return &b.Perch
	case "sage":
		return &b.Sage
	case "dust":
		return &b.Dust
	case "moon_glass":
		return &b.MoonGlass
	case "peat":
		return &b.Peat
	case "heartwood":
		return &b.Heartwood
	case "ore":
		return &b.Ore
	case "chime":
		return &b.Chime
	case "fish":
		return &b.Fish
	case "herbs":
		return &b.Herbs
	case "inlay":
		return &b.Inlay
	case "stew":
		return &b.Stew
	case "flax":
		return &b.Flax
	case "cloth":
		return &b.Cloth
	case "board":
		return &b.Board
	case "rivets":
		return &b.Rivets
	case "plate":
		return &b.Plate
	case "skiff":
		return &b.Skiff
	case "chart":
		return &b.Chart
	case "bellwork":
		return &b.Bellwork
	case "reed_staff":
		return &b.ReedStaff
	case "rain_staff":
		return &b.RainStaff
	case "moon_pendant":
		return &b.MoonPendant
	case "briar_boots":
		return &b.BriarBoots
	case "pearl_gloves":
		return &b.PearlGloves
	case "star_cape":
		return &b.StarCape
	case "tidebrand":
		return &b.Tidebrand
	case "reed_coat":
		return &b.ReedCoat
	case "toll_amulet":
		return &b.TollAmulet
	case "fen_boots":
		return &b.FenBoots
	case "kiln_gloves":
		return &b.KilnGloves
	case "wake_cape":
		return &b.WakeCape
	case "chime_mantle":
		return &b.ChimeMantle
	case "rowan":
		return &b.Rowan
	case "sunstone":
		return &b.Sunstone
	case "heather":
		return &b.Heather
	case "dace":
		return &b.Dace
	case "veil_scale":
		return &b.VeilScale
	case "night_pearl":
		return &b.NightPearl
	case "dusk_circlet":
		return &b.DuskCirclet
	case "bracken_guard":
		return &b.BrackenGuard
	case "yew":
		return &b.Yew
	case "shale":
		return &b.Shale
	case "eel":
		return &b.Eel
	case "myrtle":
		return &b.Myrtle
	case "chitin":
		return &b.Chitin
	case "star_opal":
		return &b.StarOpal
	}
	return nil
}

func (r Recipe) eligible(b Inventory) error {
	if *b.stack(r.ID) >= MaxStack {
		return errors.New("No room for the finished item.")
	}
	if r.Tool != "" && *b.stack(r.Tool) < 1 {
		return fmt.Errorf("Bring a %s.", r.Tool)
	}
	for item, n := range r.Inputs {
		if *b.stack(item) < n {
			return fmt.Errorf("You need %d %s.", n, item)
		}
	}
	return nil
}

func (r Recipe) duration(x XP) int {
	if *x.counter(r.Skill) >= threshold(2) {
		return r.Steps - 1
	}
	return r.Steps
}

func (r Recipe) finish(c *Character) error {
	if c.Tile != r.Tile {
		return errors.New("Visit the work site first.")
	}
	if err := r.canMake(*c); err != nil {
		return err
	}
	for item, n := range r.Inputs {
		*c.Inventory.stack(item) -= n
	}
	*c.Inventory.stack(r.ID)++
	*c.XP.counter(r.Skill) += r.XP
	c.record(r.ID)
	return nil
}

func (c Character) recipeList() []Recipe {
	out := make([]Recipe, len(recipes))
	for i, r := range recipes {
		r.Inputs = maps.Clone(r.Inputs)
		r.Steps = r.duration(c.XP)
		out[i] = r
	}
	return out
}
