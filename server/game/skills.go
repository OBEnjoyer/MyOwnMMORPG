package game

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
	{ID: "woodcutting", Name: "Woodcutting", Perk: "Level 2: cut willow and work one tick faster"},
	{ID: "mining", Name: "Mining", Perk: "Level 2: mine tin and work one tick faster"},
	{ID: "crafting", Name: "Crafting", Perk: "Level 2: finish workshop orders one tick faster"},
	{ID: "harmony", Name: "Harmony", Perk: "Level 2: guard one tick earlier"},
	{ID: "fishing", Name: "Fishing", Perk: "Level 2: catch perch and work one tick faster"},
	{ID: "foraging", Name: "Foraging", Perk: "Level 2: pick sage and work one tick faster"},
	{ID: "cooking", Name: "Cooking", Perk: "Level 2: finish one tick faster"},
	{ID: "gardening", Name: "Gardening", Perk: "Level 2: finish one tick faster"},
	{ID: "weaving", Name: "Weaving", Perk: "Level 2: finish one tick faster"},
	{ID: "carpentry", Name: "Carpentry", Perk: "Level 2: finish one tick faster"},
	{ID: "smithing", Name: "Smithing", Perk: "Level 2: finish one tick faster"},
	{ID: "engraving", Name: "Engraving", Perk: "Level 2: finish one tick faster"},
	{ID: "boatbuilding", Name: "Boatbuilding", Perk: "Level 2: finish one tick faster"},
	{ID: "navigation", Name: "Navigation", Perk: "Level 2: finish one tick faster"},
	{ID: "restoration", Name: "Restoration", Perk: "Level 2: finish one tick faster"},
	{ID: "attack", Name: "Attack", Perk: "Level 2: stronger quick strikes"},
	{ID: "strength", Name: "Strength", Perk: "Level 2: stronger power strikes"},
	{ID: "defence", Name: "Defence", Perk: "Level 2: reduce pulse damage"},
	{ID: "magic", Name: "Magic", Perk: "Level 2: stronger sparks"},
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
	case "attack":
		return &x.Attack
	case "strength":
		return &x.Strength
	case "defence":
		return &x.Defence
	case "magic":
		return &x.Magic
	}
	return nil
}

const LevelCap = 60

func threshold(level int) int { return 20 * (level - 1) * (level - 1) }

func skillLevel(total int) int {
	level := 1
	for level < LevelCap && total >= threshold(level+1) {
		level++
	}
	return level
}

func (x XP) skills() []Skill {
	out := make([]Skill, len(tracks))
	for i, s := range tracks {
		s.XP = *x.counter(s.ID)
		s.Level = skillLevel(s.XP)
		s.Floor = threshold(s.Level)
		if s.Level < LevelCap {
			s.Next = threshold(s.Level + 1)
		}
		out[i] = s
	}
	return out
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
