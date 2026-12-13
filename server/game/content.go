package game

import (
	"bytes"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
)

//go:embed content/bellwater.json
var contentFile []byte

type Workshop struct {
	Tile
	Recipe       string `json:"recipe"`
	Name         string `json:"name"`
	Wood         int    `json:"wood"`
	Ore          int    `json:"ore"`
	Steps        int    `json:"steps"`
	XP           int    `json:"xp"`
	HarvestBonus int    `json:"harvest_bonus_steps"`
}
type catalog struct {
	Revision int        `json:"revision"`
	Nodes    []Resource `json:"nodes"`
	Workshop Workshop   `json:"workshop"`
	Sprite   Sprite     `json:"sprite"`
}

var resources []Resource
var workshop Workshop
var sprite Sprite

func init() {
	// The embedded catalog is part of the binary. Refuse to boot a build with
	// missing costs, overlapping nodes or an unreachable first recipe.
	config, err := loadCatalog(contentFile)
	if err != nil {
		panic(fmt.Errorf("Bellwater content: %w", err))
	}
	resources = config.Nodes
	workshop = config.Workshop
	sprite = config.Sprite
	// Spent nodes and resting creatures still occupy their tiles.
	// Compile the fixed footprint only after validating the catalog.
	for y := range Height + 2 {
		for x := range Width + 2 {
			staticBlocked[y][x] = !(Tile{x - 1, y - 1}).unoccupied()
		}
	}
}

func loadCatalog(raw []byte) (catalog, error) {
	var c catalog
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	if err := d.Decode(&c); err != nil {
		return c, err
	}
	if _, err := d.Token(); err != io.EOF {
		return c, errors.New("extra data after catalog")
	}
	r := c.Workshop
	if c.Revision != 2 || r.Recipe != "badge" || r.Name == "" || !r.Tile.ground() ||
		r.Steps < 1 || r.Steps > 60 || r.XP < 1 || r.XP > 1000 || r.HarvestBonus != 0 ||
		r.Wood < 1 || r.Wood > MaxStack || r.Ore < 1 || r.Ore > MaxStack {
		return c, errors.New("invalid workshop")
	}
	ids := map[string]bool{}
	center := Tile{10, 8}
	blocked := map[Tile]bool{}
	types := map[string]bool{}
	for _, n := range c.Nodes {
		if !validName.MatchString(n.ID) || ids[n.ID] || (n.Kind != "tree" && n.Kind != "rock") || !n.Tile.ground() ||
			n.Tile == center || n.Tile == r.Tile || blocked[n.Tile] {
			return c, fmt.Errorf("bad node %q", n.ID)
		}
		ids[n.ID] = true
		types[n.Kind] = true
		blocked[n.Tile] = true
	}
	if !types["tree"] || !types["rock"] {
		return c, errors.New("missing source for recipe")
	}
	seen := map[Tile]bool{center: true}
	queue := []Tile{center}
	for i := 0; i < len(queue); i++ {
		for _, p := range queue[i].neighbors() {
			if p.ground() && !blocked[p] && !seen[p] {
				seen[p] = true
				queue = append(queue, p)
			}
		}
	}
	if !seen[r.Tile] {
		return c, errors.New("workshop is unreachable")
	}
	if !c.Sprite.valid() || !seen[c.Sprite.Tile] || c.Sprite.Tile == center || c.Sprite.Tile == r.Tile || ids[c.Sprite.ID] {
		return c, errors.New("unreachable or invalid sprite")
	}
	for _, n := range c.Nodes {
		reachable := false
		for _, p := range n.Tile.neighbors() {
			reachable = reachable || seen[p]
		}
		if !reachable {
			return c, fmt.Errorf("unreachable node %q", n.ID)
		}
	}
	return c, nil
}
