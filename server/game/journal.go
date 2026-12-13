package game

import (
	"errors"
	"maps"
	"slices"
	"time"
)

// Stable IDs are permanent save keys. A completed record is never retired,
// even after its story is taken out of the active catalog.
type Progress struct {
	Status string         `json:"status"`
	Counts map[string]int `json:"counts"`
}
type Journal map[string]Progress

type Objective struct {
	event    string
	Label    string `json:"label"`
	Current  int    `json:"current"`
	Required int    `json:"required"`
}
type Quest struct {
	ID          string         `json:"id"`
	Title       string         `json:"title"`
	Description string         `json:"description"`
	Requires    string         `json:"requires"`
	Status      string         `json:"status"`
	Objectives  []Objective    `json:"objectives"`
	Rewards     map[string]int `json:"rewards"`
}

var stories = []Quest{
	{ID: "frame", Title: "A Frame for the Bell", Description: "Joiner Linn needs sturdy timber and a fleck of russet ore to test a new bell frame.",
		Objectives: []Objective{{"tree", "Cut an alder log", 0, 1}, {"rock", "Mine russet ore", 0, 1}},
		Rewards:    map[string]int{"woodcutting": 10, "mining": 10, "crafting": 10}},
	{ID: "survey", Title: "Where the Water Turns", Requires: "frame", Description: "The ferry keeper wants to know if the old shallows still shelter silverfin and river mint.",
		Objectives: []Objective{{"fish", "Catch a silverfin", 0, 1}, {"forage", "Collect river mint", 0, 1}},
		Rewards:    map[string]int{"fishing": 15, "foraging": 15}},
	{ID: "echo", Title: "An Answer in the Reeds", Requires: "survey", Description: "Find the sprite that remembers the ferry call. Hold your note until the last pulse fades.",
		Objectives: []Objective{{"duel", "Win a reed sprite duel", 0, 1}},
		Rewards:    map[string]int{"harmony": 30, "crafting": 10}},
	{ID: "lantern", Title: "A Lantern for the Ridge", Requires: "echo",
		Description: "The keeper of Starwell needs a rowan handle, sailcloth shade and a spark of mothlight. Help her reopen the ridge passage.",
		Objectives:  []Objective{{"rowan", "Cut rowan on Bracken Rise", 0, 1}, {"cloth", "Weave a length of sailcloth", 0, 1}, {"glimmer", "Defeat the Glimmer moth", 0, 1}},
		Rewards:     map[string]int{"woodcutting": 35, "weaving": 25, "mining": 30}},
	{ID: "thread", Title: "A Thread of Night", Requires: "lantern",
		Description: "A shape stirs over the mosaic. The keeper needs a dace, a sprig of heather and the gleam of a Veilfin scale to mend the night sky in stone.",
		Objectives:  []Objective{{"dace", "Catch a dace in the hill pond", 0, 1}, {"heather", "Gather hill heather", 0, 1}, {"veil", "Defeat the Veilfin in Starwell", 0, 1}},
		Rewards:     map[string]int{"fishing": 45, "foraging": 45, "magic": 30}},
	{ID: "colours", Title: "A Colour for the Crossing", Requires: "survey",
		Description: "Iven needs a sample for the ferrymakers' new coats. Bring the scent of river sage to the loom and unlock Kingfisher blue.",
		Objectives:  []Objective{{"sage", "Gather river sage", 0, 1}, {"flax", "Tend the flax beds twice", 0, 2}, {"cloth", "Weave sailcloth", 0, 1}},
		Rewards:     map[string]int{"gardening": 20, "weaving": 25, "foraging": 15}},
	{ID: "soundings", Title: "Beneath the Ferry Wake", Requires: "survey",
		Description: "The lead line came up warm. Chart the shoals past Mireback to open the south gate to Lowmere.",
		Objectives:  []Objective{{"stew", "Simmer silverfin stew", 0, 1}, {"skiff", "Fit out a survey skiff", 0, 1}, {"chart", "Chart the eastern shoals", 0, 1}, {"mire", "Defeat Mireback", 0, 1}},
		Rewards:     map[string]int{"cooking": 20, "boatbuilding": 35, "navigation": 40}},
	{ID: "coldlight", Title: "The Cold Light Below", Requires: "soundings",
		Description: "Lantern eels vanish under the shale. Trace their light with a pole of yew and a sprig of myrtle. Each task takes level 4.",
		Objectives:  []Objective{{"yew", "Cut bog yew in the western marsh", 0, 1}, {"myrtle", "Pick bog myrtle south of the road", 0, 1}, {"eel", "Catch a lantern eel below the bridge", 0, 1}, {"shale", "Mine blue shale on the eastern bank", 0, 1}},
		Rewards:     map[string]int{"woodcutting": 70, "mining": 70, "fishing": 70, "foraging": 70}},
	{ID: "overtone", Title: "The Ferryman's Chord", Requires: "coldlight",
		Description: "The ferryman heard a second note beneath the hill. Ward three pulses in a row, then use Quick and win. Tune a bell fitting to match.",
		Objectives:  []Objective{{"counter", "Win with a Cairnweaver counter", 0, 1}, {"bellwork", "Restore a bell fitting", 0, 1}},
		Rewards:     map[string]int{"attack": 40, "defence": 40, "restoration": 55}},
	{ID: "measure", Title: "The Long Measure", Requires: "frame",
		Description: "Linn is marking the road to Larkcross. Make a survey board and fasteners. Pace the route from the village bridge to the bell tower.",
		Objectives:  []Objective{{"board", "Plane an alder board", 0, 1}, {"rivets", "Forge copper rivets", 0, 1}, {"bridge", "Step onto the village bridge", 0, 1}, {"tower", "Visit the tower steps at (41,11)", 0, 1}},
		Rewards:     map[string]int{"carpentry": 25, "smithing": 25, "navigation": 20}},
	{ID: "millrace", Title: "A Knock in the Millrace", Requires: "colours",
		Description: "Iven's blue cloth keeps unravelling. Follow the loose thread upriver. Look for its owner after dark or catch a perch by the mill.",
		Objectives:  []Objective{{"thread", "Follow the blue thread to (14,1)", 0, 1}, {"den", "Visit at night or catch a river perch", 0, 1}, {"racehob", "Drive off the Racehob", 0, 1}},
		Rewards:     map[string]int{"fishing": 25, "defence": 35, "attack": 20}},
}

func (c *Character) visit(cell Tile, now time.Time) {
	switch cell {
	case Tile{14, 1}:
		c.record("thread")
		if minute := skyAt(now, 0).Minute; minute >= 1260 || minute < 300 {
			c.record("den")
		}
	case Tile{15, 8}:
		c.record("bridge")
	case Tile{41, 11}:
		c.record("tower")
	}
}

func story(id string) (Quest, bool) {
	for _, q := range stories {
		if q.ID == id {
			return q, true
		}
	}
	return Quest{}, false
}

func (j Journal) status(q Quest) string {
	if p, ok := j[q.ID]; ok {
		return p.Status
	}
	if q.Requires != "" && j[q.Requires].Status != "complete" {
		return "locked"
	}
	return "available"
}

func (j Journal) snapshot() []Quest {
	out := slices.Clone(stories)
	for i, q := range out {
		out[i].Status = j.status(q)
		out[i].Objectives = slices.Clone(q.Objectives)
		out[i].Rewards = maps.Clone(q.Rewards)
		for n, o := range q.Objectives {
			out[i].Objectives[n].Current = j[q.ID].Counts[o.event]
		}
	}
	return out
}

func (j Journal) validate() error {
	for id, p := range j {
		q, ok := story(id)
		if !ok || (p.Status != "active" && p.Status != "complete") || p.Counts == nil ||
			(q.Requires != "" && j[q.Requires].Status != "complete") {
			return errors.New("bad quest status")
		}
		known := 0
		for _, o := range q.Objectives {
			v, found := p.Counts[o.event]
			if found {
				known++
			}
			if v < 0 || v > o.Required || (p.Status == "complete" && v != o.Required) {
				return errors.New("bad objective progress")
			}
		}
		if id == "millrace" && (p.Counts["racehob"] > p.Counts["den"] || p.Counts["den"] > p.Counts["thread"]) {
			return errors.New("millrace objectives out of order")
		}
		if known != len(p.Counts) {
			return errors.New("unknown objective")
		}
	}
	return nil
}

// Progress only comes from successful, server-resolved actions. Clone on
// write so the previous save remains intact even on a failed transaction.
func (c *Character) record(event string) {
	for _, q := range stories {
		p := c.Quests[q.ID]
		if p.Status != "active" {
			continue
		}
		for _, o := range q.Objectives {
			if o.event != event || p.Counts[event] >= o.Required {
				continue
			}
			p.Counts = maps.Clone(p.Counts)
			p.Counts[event]++
			c.Quests = maps.Clone(c.Quests)
			c.Quests[q.ID] = p
		}
	}
}

// The hub serializes this transition with steps and logins. There is no
// separate claim command. The terminal status and XP share a transaction.
func (w *World) journalOrder(k string, cmd Command) error {
	q, ok := story(cmd.ID)
	if !ok {
		return errors.New("Unknown quest.")
	}
	c := w.save.Slots[k]
	status := c.Quests.status(q)
	if status == "complete" {
		return errors.New("This story is already complete.")
	}
	if status == "locked" {
		return errors.New("Finish the earlier story first.")
	}
	c.Quests = maps.Clone(c.Quests)
	if c.Quests == nil {
		c.Quests = Journal{}
	}
	switch cmd.Type {
	case "accept":
		if status != "available" {
			return errors.New("This story is already active.")
		}
		c.Quests[q.ID] = Progress{"active", map[string]int{}}
	case "complete":
		if status != "active" {
			return errors.New("Accept the story first.")
		}
		p := c.Quests[q.ID]
		for _, o := range q.Objectives {
			if p.Counts[o.event] < o.Required {
				return errors.New("Finish the objectives first.")
			}
		}
		for skill, xp := range q.Rewards {
			value := c.XP.counter(skill)
			if value == nil || xp <= 0 {
				return errors.New("Invalid story reward.")
			}
			*value += xp
		}
		p.Status = "complete"
		c.Quests[q.ID] = p
	default:
		return errors.New("Invalid quest action.")
	}
	return w.saveCharacter(k, c)
}
