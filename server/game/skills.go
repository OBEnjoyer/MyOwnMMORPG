package game

import "time"

type Skill struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	XP    int    `json:"xp"`
	Level int    `json:"level"`
	Floor int    `json:"floor"`
	Next  int    `json:"next"`
	Perk  string `json:"perk"`
}

var tracks = []Skill{
	{ID: "woodcutting", Name: "Woodcutting", Perk: "Level 2: cut logs one tick faster"},
	{ID: "mining", Name: "Mining", Perk: "Level 2: mine ore one tick faster"},
	{ID: "crafting", Name: "Crafting", Perk: "Level 2: finish workshop orders one tick faster"},
	{ID: "harmony", Name: "Harmony", Perk: "Level 2: guard one tick earlier"},
	{ID: "fishing", Name: "Fishing", Perk: "Level 2: catch fish one tick faster"},
	{ID: "foraging", Name: "Foraging", Perk: "Level 2: pick herbs one tick faster"},
	{ID: "cooking", Name: "Cooking", Perk: "Level 2: finish one tick faster"},
	{ID: "gardening", Name: "Gardening", Perk: "Level 2: finish one tick faster"},
	{ID: "weaving", Name: "Weaving", Perk: "Level 2: finish one tick faster"},
	{ID: "carpentry", Name: "Carpentry", Perk: "Level 2: finish one tick faster"},
	{ID: "smithing", Name: "Smithing", Perk: "Level 2: finish one tick faster"},
	{ID: "engraving", Name: "Engraving", Perk: "Level 2: finish one tick faster"},
	{ID: "boatbuilding", Name: "Boatbuilding", Perk: "Level 2: finish one tick faster"},
	{ID: "navigation", Name: "Navigation", Perk: "Level 2: finish one tick faster"},
	{ID: "restoration", Name: "Restoration", Perk: "Level 2: finish one tick faster"},
}

func (x *XP) counter(id string) *int {
	switch id {
	case "woodcutting":
		return &x.Woodcutting
	case "mining":
		return &x.Mining
	case "crafting":
		return &x.Crafting
	case "harmony":
		return &x.Harmony
	case "fishing":
		return &x.Fishing
	case "foraging":
		return &x.Foraging
	case "cooking":
		return &x.Cooking
	case "gardening":
		return &x.Gardening
	case "weaving":
		return &x.Weaving
	case "carpentry":
		return &x.Carpentry
	case "smithing":
		return &x.Smithing
	case "engraving":
		return &x.Engraving
	case "boatbuilding":
		return &x.Boatbuilding
	case "navigation":
		return &x.Navigation
	case "restoration":
		return &x.Restoration
	}
	return nil
}

const LevelCap = 60

func threshold(level int) int { return 20 * (level - 1) * (level - 1) }

func (x XP) skills() []Skill {
	out := make([]Skill, len(tracks))
	for i, s := range tracks {
		s.XP = *x.counter(s.ID)
		s.Level = 1
		for s.Level < LevelCap && s.XP >= threshold(s.Level+1) {
			s.Level++
		}
		s.Floor = threshold(s.Level)
		if s.Level < LevelCap {
			s.Next = threshold(s.Level + 1)
		}
		out[i] = s
	}
	return out
}

type Activity struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Skill string `json:"skill"`
	Tile
	Ready bool `json:"ready"`
}

var activities = []Activity{
	{ID: "pool", Name: "Silverfin pool", Skill: "fishing", Tile: Tile{15, 10}},
	{ID: "herbs", Name: "River mint", Skill: "foraging", Tile: Tile{6, 10}},
}

func (w *World) activityStates(now time.Time) []Activity {
	out := make([]Activity, len(activities))
	for i, a := range activities {
		a.Ready = w.save.ReadyAt[a.ID] <= now.UnixMilli()
		out[i] = a
	}
	return out
}

func (c *Character) harvest(kind string) (amount, xp *int) {
	switch kind {
	case "tree":
		return &c.Inventory.Wood, &c.XP.Woodcutting
	case "rock":
		return &c.Inventory.Ore, &c.XP.Mining
	case "fish":
		return &c.Inventory.Fish, &c.XP.Fishing
	case "forage":
		return &c.Inventory.Herbs, &c.XP.Foraging
	}
	panic("unvalidated activity")
}

func (c Character) craftSteps() int {
	if c.XP.Crafting >= threshold(2) {
		return workshop.Steps - 1
	}
	return workshop.Steps
}

func (c Character) guardWindow() int {
	if c.XP.Harmony >= threshold(2) {
		return sprite.GuardSteps + 1
	}
	return sprite.GuardSteps
}
