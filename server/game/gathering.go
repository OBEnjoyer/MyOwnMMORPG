package game

import (
	"errors"
	"fmt"
)

// GatherInfo describes one unit of work for the receiving character. Level is
// the minimum required rank. Steps includes only time spent beside the target.
type GatherInfo struct {
	Name  string `json:"name"`
	Skill string `json:"skill"`
	Item  string `json:"item"`
	Level int    `json:"level"`
	XP    int    `json:"xp"`
	Steps int    `json:"steps"`
}

type GatherProgress struct {
	ID      string `json:"id"`
	Skill   string `json:"skill"`
	Elapsed int    `json:"elapsed"`
	Steps   int    `json:"steps"`
}

var activities = []Resource{
	{"pool", "fish", Tile{15, 10}}, {"herbs", "forage", Tile{6, 10}},
	{"pool2", "fish", Tile{15, 4}}, {"herbs2", "forage", Tile{17, 12}},
	{"pool3", "fish", Tile{30, 13}}, {"herbs3", "forage", Tile{23, 12}},
	{"pool4", "fish", Tile{15, 26}}, {"herbs4", "forage", Tile{6, 26}},
}

var commonWork = map[string]GatherInfo{
	"tree":   {"Alder", "woodcutting", "wood", 1, HarvestXP, 12},
	"rock":   {"Russet ore", "mining", "ore", 1, HarvestXP, 14},
	"fish":   {"Silverfin pool", "fishing", "fish", 1, HarvestXP, 16},
	"forage": {"River mint", "foraging", "herbs", 1, HarvestXP, 10},
}

var skilledWork = map[string]GatherInfo{
	"t4":     {"Willow", "woodcutting", "willow", 2, 25, 16},
	"r4":     {"Tin deposit", "mining", "tin", 2, 25, 18},
	"pool2":  {"Perch shoal", "fishing", "perch", 2, 25, 20},
	"herbs2": {"River sage", "foraging", "sage", 2, 25, 14},
	"t5":     {"Rowan", "woodcutting", "rowan", 3, 45, 18},
	"r5":     {"Sunstone seam", "mining", "sunstone", 3, 45, 20},
	"pool3":  {"Dace pool", "fishing", "dace", 3, 45, 20},
	"herbs3": {"Hill heather", "foraging", "heather", 3, 45, 16},
	"t6":     {"Bog yew", "woodcutting", "yew", 4, 70, 20},
	"r6":     {"Blue shale", "mining", "shale", 4, 70, 22},
	"pool4":  {"Lantern eel", "fishing", "eel", 4, 70, 22},
	"herbs4": {"Bog myrtle", "foraging", "myrtle", 4, 70, 18},
}

func (r Resource) work(x XP) GatherInfo {
	info, ok := skilledWork[r.ID]
	if !ok {
		info = commonWork[r.Kind]
	}
	// A quarter second at rank two and every four ranks thereafter, capped
	// at half the base time. Nothing outside the matching track enters here.
	level := skillLevel(*x.counter(info.Skill))
	info.Steps -= min(info.Steps/2, (level+2)/4)
	return info
}

func (info GatherInfo) eligible(c Character) error {
	if *c.XP.counter(info.Skill) < threshold(info.Level) {
		return fmt.Errorf("%s requires level %d %s.", info.Name, info.Level, info.Skill)
	}
	if *c.Inventory.stack(info.Item) >= MaxStack {
		return errors.New("No room in that stack.")
	}
	return nil
}

func (p plan) player(c Character) Player {
	v := Player{Name: c.Name, Tile: c.Tile, Action: p.action(), Equipped: c.Equipped}
	v.Gear = Gear{Hand: c.Hand, Trinket: c.Equipped, Apparel: c.Apparel}
	if v.Action == "duel" && p.battle.id != "" {
		v.MonsterID = p.battle.id
		v.Technique = p.battle.last
	}
	if v.Action == "gather" {
		r, _ := resource(p.target)
		info := r.work(c.XP)
		v.Gather = &GatherProgress{r.ID, info.Skill, p.elapsed, p.workSteps(info)}
	}
	if v.Action == "craft" {
		switch {
		case p.delivery != "":
			v.CraftID = "contribute"
		case p.trade != "":
			v.CraftID = p.trade
		case p.production == "craft":
			v.CraftID = "badge"
		default:
			v.CraftID = p.production
		}
	}
	return v
}

// Lock the time at arrival. A quest completion during work may award
// levels but never moves the finish line of a job already underway.
func (p plan) workSteps(info GatherInfo) int {
	if p.duration != 0 {
		return p.duration
	}
	return info.Steps
}

// Only cells newly occupied since this save was written are eligible.
// Ordinary invalid tiles must still fail validation.
func (s *Save) MigrateOccupancy() error {
	if _, present := s.MonsterReadyAt["racehob"]; s.Version < 29 && present {
		return errors.New("unexpected early Racehob rest time")
	}
	occupied := make(map[Tile]bool)
	if s.Version < 7 {
		for _, id := range []string{"t4", "r4", "herbs", "herbs2"} {
			r, ok := resource(id)
			if !ok {
				return errors.New("missing migration resource")
			}
			occupied[r.Tile] = true
		}
	}
	if s.Version < 9 {
		for _, m := range monsters {
			occupied[m.Tile] = true
		}
	}
	if s.Version < 12 {
		occupied[nella.Tile] = true
	}
	if s.Version < 15 {
		m, ok := beast("veil")
		if !ok {
			return errors.New("missing migration creature")
		}
		occupied[m.Tile] = true
		if _, ok := s.MonsterReadyAt[m.ID]; ok {
			return errors.New("unexpected Veilfin timer")
		}
	}
	if s.Version < 14 {
		for id := range s.ReadyAt {
			if r, ok := resource(id); ok && r.X >= 21 {
				return errors.New("ridge cooldown in a pre-expansion save")
			}
		}
	}
	if s.Version < 21 {
		for _, id := range []string{"t6", "r6", "pool4", "herbs4"} {
			r, ok := resource(id)
			if !ok {
				return errors.New("missing Lowmere resource")
			}
			if _, found := s.ReadyAt[id]; found {
				return errors.New("unexpected Lowmere cooldown")
			}
			// The eel shoal was already unwalkable river in v20.
			if s.Version == 20 && r.Tile.ground() {
				occupied[r.Tile] = true
			}
		}
	}
	if s.Version < 22 {
		if _, found := s.MonsterReadyAt["weaver"]; found {
			return errors.New("unexpected early Cairnweaver timer")
		}
	}
	for k, c := range s.Slots {
		if _, present := c.Quests["millrace"]; s.Version < 29 && present {
			return errors.New("unexpected early millrace quest")
		}
		if s.Version < 28 {
			for _, id := range []string{"moon_pendant", "briar_boots", "pearl_gloves", "star_cape"} {
				if *c.slot(id) == id || *c.Inventory.stack(id) != 0 || *c.Bank.Items.stack(id) != 0 {
					return errors.New("unexpected early rare equipment")
				}
			}
		}
		if _, present := c.Quests["measure"]; s.Version < 27 && present {
			return errors.New("unexpected early tower progress")
		}
		if s.Version < 26 && c.Tile.larkcross() {
			return errors.New("Larkcross position before expansion")
		}
		if s.Version < 25 && (c.Hand == "rain_staff" || c.Inventory.RainStaff != 0 || c.Bank.Items.RainStaff != 0) {
			return errors.New("unexpected early Rainchord staff")
		}
		if s.Version < 24 && (c.Cape == "chime_mantle" || c.Inventory.ChimeMantle != 0 || c.Bank.Items.ChimeMantle != 0) {
			return errors.New("unexpected early mantle")
		}
		if _, present := c.Quests["overtone"]; s.Version < 23 && present {
			return errors.New("unexpected early ferryman progress")
		}
		if s.Version < 22 && (c.X >= ValleyWidth || c.Inventory.Chitin != 0 || c.Inventory.StarOpal != 0 || c.Bank.Items.Chitin != 0 || c.Bank.Items.StarOpal != 0) {
			return errors.New("unexpected early Hollow progress")
		}
		if _, present := c.Quests["coldlight"]; s.Version < 21 && present {
			return errors.New("unexpected early lantern eel survey")
		}
		if s.Version < 21 && (c.Inventory.hasLowmereGoods() || c.Bank.Items.hasLowmereGoods()) {
			return errors.New("unexpected Lowmere goods")
		}
		if s.Version < 20 && c.Y >= lowmereDoor.Y {
			return errors.New("southern location in a pre-expansion save")
		}
		if _, present := c.Quests["soundings"]; s.Version < 19 && present {
			return errors.New("unexpected early shoal survey")
		}
		if _, present := c.Quests["colours"]; s.Version < 18 && (present || c.Wardrobe != (Wardrobe{})) {
			return errors.New("unexpected early wardrobe")
		}
		if s.Version < 17 && c.Bank != (Bank{}) {
			return errors.New("unexpected earlier storage")
		}
		if s.Version < 16 && (c.Shield != "" || c.Head != "" || c.Inventory.DuskCirclet != 0 || c.Inventory.BrackenGuard != 0) {
			return errors.New("new gear in an earlier save")
		}
		if s.Version < 15 {
			_, hasThread := c.Quests["thread"]
			if hasThread || c.Inventory.VeilScale != 0 || c.Inventory.NightPearl != 0 {
				return errors.New("unexpected Veilfin progress")
			}
		}
		if s.Version < 14 {
			_, hasLantern := c.Quests["lantern"]
			b := c.Inventory
			if c.X >= 21 || hasLantern || b.Rowan != 0 || b.Sunstone != 0 || b.Dace != 0 || b.Heather != 0 {
				return errors.New("ridge progress in a pre-expansion save")
			}
		}
		if !occupied[c.Tile] {
			continue
		}
		path, ok := route(c.Tile, Tile.open)
		if !ok || len(path) == 0 {
			return errors.New("cannot relocate occupied tile")
		}
		c.Tile = path[0]
		s.Slots[k] = c
	}
	return nil
}

func (b Inventory) hasLowmereGoods() bool {
	return b.Yew != 0 || b.Shale != 0 || b.Eel != 0 || b.Myrtle != 0
}
