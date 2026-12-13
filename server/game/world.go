package game

import (
	"errors"
	"fmt"
	"maps"
	"regexp"
	"slices"
	"strings"
	"time"
)

const (
	Step        = 250 * time.Millisecond
	Regrowth    = 8 * time.Second
	HarvestXP   = 10
	MaxSlots    = 256
	SaveVersion = 29
)

var validName = regexp.MustCompile(`^[A-Za-z][A-Za-z0-9_]{0,15}$`)

// ValidName is shared by the development and account handshakes.
func ValidName(name string) bool { return validName.MatchString(name) }

type Inventory struct {
	Wood         int `json:"wood"`
	Ore          int `json:"ore"`
	Badge        int `json:"badge"`
	Chime        int `json:"chime"`
	Fish         int `json:"fish"`
	Herbs        int `json:"herbs"`
	Inlay        int `json:"inlay"`
	Stew         int `json:"stew"`
	Flax         int `json:"flax"`
	Cloth        int `json:"cloth"`
	Board        int `json:"board"`
	Rivets       int `json:"rivets"`
	Plate        int `json:"plate"`
	Skiff        int `json:"skiff"`
	Chart        int `json:"chart"`
	Bellwork     int `json:"bellwork"`
	Willow       int `json:"willow"`
	Tin          int `json:"tin"`
	Perch        int `json:"perch"`
	Sage         int `json:"sage"`
	Dust         int `json:"dust"`
	MoonGlass    int `json:"moon_glass"`
	Peat         int `json:"peat"`
	Heartwood    int `json:"heartwood"`
	Marks        int `json:"marks"`
	ReedStaff    int `json:"reed_staff"`
	Tidebrand    int `json:"tidebrand"`
	ReedCoat     int `json:"reed_coat"`
	TollAmulet   int `json:"toll_amulet"`
	FenBoots     int `json:"fen_boots"`
	KilnGloves   int `json:"kiln_gloves"`
	WakeCape     int `json:"wake_cape"`
	Rowan        int `json:"rowan"`
	Sunstone     int `json:"sunstone"`
	Heather      int `json:"heather"`
	Dace         int `json:"dace"`
	VeilScale    int `json:"veil_scale"`
	NightPearl   int `json:"night_pearl"`
	DuskCirclet  int `json:"dusk_circlet"`
	BrackenGuard int `json:"bracken_guard"`
	Yew          int `json:"yew"`
	Shale        int `json:"shale"`
	Eel          int `json:"eel"`
	Myrtle       int `json:"myrtle"`
	Chitin       int `json:"chitin"`
	StarOpal     int `json:"star_opal"`
	ChimeMantle  int `json:"chime_mantle"`
	RainStaff    int `json:"rain_staff"`
	MoonPendant  int `json:"moon_pendant"`
	BriarBoots   int `json:"briar_boots"`
	PearlGloves  int `json:"pearl_gloves"`
	StarCape     int `json:"star_cape"`
}
type XP struct {
	Woodcutting  int `json:"woodcutting"`
	Mining       int `json:"mining"`
	Crafting     int `json:"crafting"`
	Harmony      int `json:"harmony"`
	Fishing      int `json:"fishing"`
	Foraging     int `json:"foraging"`
	Cooking      int `json:"cooking"`
	Gardening    int `json:"gardening"`
	Weaving      int `json:"weaving"`
	Carpentry    int `json:"carpentry"`
	Smithing     int `json:"smithing"`
	Engraving    int `json:"engraving"`
	Boatbuilding int `json:"boatbuilding"`
	Navigation   int `json:"navigation"`
	Restoration  int `json:"restoration"`
	Attack       int `json:"attack"`
	Strength     int `json:"strength"`
	Defence      int `json:"defence"`
	Magic        int `json:"magic"`
}
type Character struct {
	Wardrobe Wardrobe `json:"wardrobe"`
	Name     string   `json:"name"`
	Tile
	Bank      Bank      `json:"bank"`
	Inventory Inventory `json:"inventory"`
	XP        XP        `json:"xp"`
	Equipped  string    `json:"equipped"`
	Hand      string    `json:"hand"`
	Apparel
	Quests     Journal    `json:"quests"`
	Happenings Happenings `json:"happenings"`
}

// Save is the complete persisted village. Timers use Unix milliseconds so
// that disconnected players and server restarts observe the same regrowth.
type Save struct {
	Version        int                  `json:"version"`
	Slots          map[string]Character `json:"slots"`
	Friends        map[string][]string  `json:"friends"`
	ReadyAt        map[string]int64     `json:"ready_at"`
	ReedReadyAt    int64                `json:"reed_ready_at"`
	Contributors   map[string]string    `json:"contributors"`
	MonsterReadyAt map[string]int64     `json:"monster_ready_at"`
}

func NewSave() Save {
	return Save{
		Version: SaveVersion, Slots: make(map[string]Character),
		Friends: make(map[string][]string),
		ReadyAt: make(map[string]int64), Contributors: make(map[string]string),
		MonsterReadyAt: make(map[string]int64),
	}
}

func (s Save) Validate() error {
	if s.Version != SaveVersion || s.Slots == nil || s.ReadyAt == nil || len(s.Slots) > MaxSlots || s.ReedReadyAt < 0 {
		return errors.New("invalid village or unsupported save version")
	}
	for k, c := range s.Slots {
		if err := c.Quests.validate(); err != nil {
			return err
		}
		if !validName.MatchString(c.Name) || strings.ToLower(c.Name) != k || !c.Quests.walkable(c.Tile) ||
			!c.validItems() || !c.validBank() || !c.validDye() || !c.Happenings.valid() {
			return errors.New("invalid character in save")
		}
	}
	for id, t := range s.ReadyAt {
		if _, ok := resource(id); !ok || t < 0 {
			return errors.New("invalid resource in save")
		}
	}
	if s.MonsterReadyAt == nil {
		return errors.New("missing monster timers")
	}
	for id, ms := range s.MonsterReadyAt {
		if _, ok := beast(id); !ok || ms < 0 {
			return errors.New("invalid monster timer")
		}
	}
	if err := s.validateFriends(); err != nil {
		return err
	}
	return s.validateParts()
}

type plan struct {
	path       []Tile
	target     string
	production string
	trade      string
	counter    string
	item       string
	delivery   string
	challenge  bool
	duel       duel
	battle     battle
	elapsed    int
	duration   int
}

func (p plan) action() string {
	if len(p.path) > 0 {
		return "walk"
	}
	if p.target != "" {
		return "gather"
	}
	if p.counter != "" {
		return "trade"
	}
	if p.trade != "" || p.production == "inlay" || p.delivery != "" {
		return "craft"
	}
	if p.production != "" {
		return p.production
	}
	if p.challenge || p.battle.id != "" {
		return "duel"
	}
	return "idle"
}

type World struct {
	impacts     []Impact
	sales       map[string]MerchantReceipt
	harvests    map[string]string
	joinedAt    map[string]uint64
	exchanges   map[string]*exchange
	inviteAfter map[string]uint64
	receipts    map[string]exchangeReceipt
	removed     map[string]friendRemoval
	save        Save
	active      map[string]plan
	running     map[string]bool
	sky         Sky
	tick        uint64
	commit      func(Save) error
	roll        func(int) int
}

func New(s Save, commit func(Save) error) (*World, error) {
	if err := s.Validate(); err != nil {
		return nil, err
	}
	return &World{
		save: s, commit: commit,
		joinedAt: make(map[string]uint64),
		active:   make(map[string]plan), running: make(map[string]bool),
		exchanges:   make(map[string]*exchange),
		inviteAfter: make(map[string]uint64),
		receipts:    make(map[string]exchangeReceipt),
		removed:     make(map[string]friendRemoval),
	}, nil
}

func (w *World) spawn() Tile {
	occupied := map[Tile]bool{}
	for k := range w.active {
		occupied[w.save.Slots[k].Tile] = true
	}
	center := Tile{10, 8}
	path, ok := Journal(nil).route(center, func(p Tile) bool { return !occupied[p] })
	if ok && len(path) > 0 {
		return path[len(path)-1]
	}
	return center
}

var ErrStorage = errors.New("village save failed")

// Join returns a normalized key. The original capitalization is retained.
func (w *World) Join(name string) (string, error) {
	return w.join(name, false, w.commit)
}

// JoinAccount can only resume a verified character or create a fresh one.
// A registration callback writes the identity and initial save together.
func (w *World) JoinAccount(name string, register func(Save) error) (string, error) {
	return w.join(name, true, register)
}

func (w *World) join(name string, account bool, create func(Save) error) (string, error) {
	if !ValidName(name) {
		return "", errors.New("Use 1-16 letters, numbers or underscores, starting with a letter.")
	}
	k := strings.ToLower(name)
	if _, ok := w.active[k]; ok {
		return "", errors.New("That character is already in the village.")
	}
	_, exists := w.save.Slots[k]
	registering := create != nil
	if account && ((registering && exists) || (!registering && !exists)) {
		return "", errors.New("Account and character do not match.")
	}
	if !exists {
		if len(w.save.Slots) >= MaxSlots {
			return "", errors.New("All local character slots are taken.")
		}
		w.save.Slots[k] = Character{Name: name, Tile: w.spawn()}
		if err := create(w.save); err != nil {
			delete(w.save.Slots, k)
			return "", fmt.Errorf("%w: %w", ErrStorage, err)
		}
	}
	w.active[k] = plan{}
	w.joinedAt[k] = w.tick
	return k, nil
}

func (w *World) Leave(key string) {
	w.cancelExchange(key)
	delete(w.receipts, key)
	delete(w.removed, key)
	delete(w.harvests, key)
	delete(w.active, key)
	delete(w.joinedAt, key)
	delete(w.running, key)
}

type Command struct {
	Token    string
	Type     string
	Revision int
	Count    int
	Tile
	ID      string
	Enabled bool
	Channel string
	Text    string
}

func (w *World) Order(key string, cmd Command, now time.Time) error {
	if _, ok := w.active[key]; !ok {
		return errors.New("Join first.")
	}
	switch cmd.Type {
	case "exchange_invite", "exchange_join", "exchange_offer", "exchange_confirm", "exchange_cancel":
		return w.exchangeOrder(key, cmd)
	case "run", "friend_add", "friend_remove":
	default:
		w.cancelExchange(key)
	}
	c := w.save.Slots[key]
	var goal func(Tile) bool
	var next plan
	switch cmd.Type {
	case "buy_dye", "wear_dye":
		return w.dyeOrder(key, cmd)
	case "deposit", "withdraw", "deposit_all":
		return w.transfer(key, cmd)
	case "buy", "sell":
		merchant, offer, ok := c.counter(cmd.Type, cmd.ID)
		if !ok {
			return errors.New("That trade is unavailable.")
		}
		if err := offer.available(c); err != nil {
			return err
		}
		if prior := w.active[key]; prior.counter == cmd.Type && prior.item == cmd.ID {
			return nil
		}
		next.counter, next.item = cmd.Type, cmd.ID
		goal = merchant.Tile.adjacent
	case "event_accept", "event_dismiss":
		return w.resolveEvent(key, cmd)
	case "friend_add", "friend_remove":
		return w.friend(key, cmd.ID, cmd.Type == "friend_add", now)
	case "run":
		w.running[key] = cmd.Enabled
		return nil
	case "step":
		if !cmd.Tile.Cardinal() {
			return errors.New("Choose one direction.")
		}
		dest := c.Tile.add(cmd.Tile)
		if !c.Quests.walkable(dest) {
			return errors.New("Choose an open tile.")
		}
		next.path = []Tile{dest}
		if second := dest.add(cmd.Tile); w.running[key] && c.Quests.walkable(second) {
			next.path = append(next.path, second)
		}
		w.active[key] = next
		return nil
	case "accept", "complete":
		return w.journalOrder(key, cmd)
	case "stop":
		w.active[key] = plan{}
		return nil
	case "guard":
		return w.guard(key)
	case "technique":
		return w.technique(key, cmd.ID)
	case "engage":
		m, ok := beast(cmd.ID)
		if !ok {
			return errors.New("Unknown creature.")
		}
		if err := m.access(c.Quests); err != nil {
			return err
		}
		if w.active[key].battle.id == m.ID {
			return nil
		}
		if w.save.MonsterReadyAt[m.ID] > now.UnixMilli() {
			return errors.New("This creature is resting.")
		}
		if w.fighter(m.ID) != "" {
			return errors.New("This creature is busy.")
		}
		if !m.space(c.Inventory) {
			return errors.New("Make space for the reward.")
		}
		next.battle.id = m.ID
		goal = m.Tile.adjacent
	case "challenge":
		if cmd.ID != sprite.ID {
			return errors.New("Unknown encounter.")
		}
		if w.active[key].challenge {
			return nil
		}
		if w.save.ReedReadyAt > now.UnixMilli() {
			return errors.New("The sprite is resting.")
		}
		if w.opponent() != "" {
			return errors.New("The sprite is busy.")
		}
		if c.Inventory.Chime >= MaxStack {
			return errors.New("No room for a chime.")
		}
		next.challenge = true
		goal = sprite.Tile.adjacent
	case "move":
		if err := c.Quests.restricted(cmd.Tile); err != nil {
			return err
		}
		if !cmd.Tile.open() {
			return errors.New("Choose an open tile.")
		}
		goal = func(p Tile) bool { return p == cmd.Tile }
	case "gather", "fish", "forage":
		r, ok := resource(cmd.ID)
		if !ok || (cmd.Type == "gather" && r.Kind != "rock" && r.Kind != "tree") || (cmd.Type != "gather" && cmd.Type != r.Kind) {
			return errors.New("Unknown resource.")
		}
		if err := c.Quests.restricted(r.Tile); err != nil {
			return err
		}
		if w.save.ReadyAt[r.ID] > now.UnixMilli() {
			return errors.New("This resource is regrowing.")
		}
		if err := r.work(c.XP).eligible(c); err != nil {
			return err
		}
		if w.active[key].target == r.ID {
			return nil
		}
		goal = r.Tile.adjacent
		next.target = r.ID
	case "contribute":
		if err := w.save.checkPart(c, cmd.ID); err != nil {
			return err
		}
		if w.active[key].delivery == cmd.ID {
			return nil
		}
		next.delivery = cmd.ID
		goal = func(p Tile) bool { return p == landing }
	case "craft", "equip", "unequip":
		if cmd.Type != "craft" && c.slot(cmd.ID) != nil {
			// Validate on a copy. Advance rechecks before committing ownership.
			if err := c.wear(cmd.Type, cmd.ID); err != nil {
				return err
			}
			next.production = cmd.Type
			next.item = cmd.ID
			w.active[key] = next
			return nil
		}
		if r, ok := recipe(cmd.ID); ok && cmd.Type == "craft" {
			if err := r.canMake(c); err != nil {
				return err
			}
			if w.active[key].trade == r.ID {
				return nil
			}
			next.trade = r.ID
			goal = func(p Tile) bool { return p == r.Tile }
			break
		}
		action := cmd.Type
		if cmd.Type == "craft" && cmd.ID == "inlay" {
			action = "inlay"
		} else if cmd.ID != workshop.Recipe {
			return errors.New("Unknown item.")
		}
		if err := c.canProduce(action); err != nil {
			return err
		}
		if w.active[key].production == action {
			return nil
		}
		next.production = action
		if cmd.Type != "craft" {
			w.active[key] = next
			return nil
		}
		goal = func(p Tile) bool { return p == workshop.Tile }
	default:
		return errors.New("Unknown action.")
	}
	path, ok := c.Quests.route(c.Tile, goal)
	if !ok {
		return errors.New("No open route.")
	}
	next.path = path
	if next.target != "" && len(path) == 0 {
		r, _ := resource(next.target)
		next.duration = r.work(c.XP).Steps
	}
	w.active[key] = next
	return nil
}

type Notice struct{ Key, Message string }

// Advance stages a single simultaneous step, then persists all changed
// characters and nodes in one transaction before any snapshot is emitted.
func (w *World) Advance(now time.Time) ([]Notice, error) {
	w.tick++
	// Already queued frames own their original slice. Never reuse it.
	w.impacts = nil
	w.sales = nil
	w.harvests = nil
	var hits []Impact
	var sales map[string]MerchantReceipt
	var harvests map[string]string
	for key, removal := range w.removed {
		if !removal.recent(now) {
			delete(w.removed, key)
		}
	}
	for k, e := range w.exchanges {
		if e.expires <= w.tick {
			w.cancelExchange(k)
		}
	}
	w.sky = skyAt(now, w.tick)
	var notices []Notice
	var moving []string
	for k, p := range w.active {
		if p.action() != "idle" {
			moving = append(moving, k)
		}
	}
	if len(moving) == 0 {
		return nil, nil
	}
	slices.Sort(moving)
	// Rotate precedence to avoid always favoring the first name in a tie.
	start := int(w.tick % uint64(len(moving)))
	next := w.save
	next.Slots = maps.Clone(w.save.Slots)
	next.ReadyAt = maps.Clone(w.save.ReadyAt)
	next.Contributors = maps.Clone(w.save.Contributors)
	next.MonsterReadyAt = maps.Clone(w.save.MonsterReadyAt)
	changed := false
	for i := range moving {
		k := moving[(start+i)%len(moving)]
		p := w.active[k]
		c := next.Slots[k]
		if owner := w.opponent(); p.challenge && ((owner != "" && owner != k) || next.ReedReadyAt > now.UnixMilli()) {
			w.active[k] = plan{}
			notices = append(notices, Notice{k, "The sprite is busy."})
			continue
		}
		if p.target != "" && next.ReadyAt[p.target] > now.UnixMilli() {
			w.active[k] = plan{}
			notices = append(notices, Notice{k, "Another gatherer got there first."})
			continue
		}
		if len(p.path) > 0 {
			// A two-cell stride may never turn across a solid corner.
			stride := 1
			if w.running[k] && len(p.path) > 1 && (p.path[1].X == c.X || p.path[1].Y == c.Y) {
				stride = 2
			}
			// Check both cells even for a two-cell run. A stale route
			// must never carry a player through a closed passage.
			if !c.Quests.walkable(p.path[0]) || (stride == 2 && !c.Quests.walkable(p.path[1])) {
				w.active[k] = plan{}
				notices = append(notices, Notice{k, "The route is blocked."})
				continue
			}
			// A runner can cross a landmark without ending a tick on it.
			// Only credit steps after checking the whole stride.
			for _, cell := range p.path[:stride] {
				c.visit(cell, now)
			}
			c.Tile = p.path[stride-1]
			p.path = p.path[stride:]
			if len(p.path) == 0 && p.target != "" {
				r, _ := resource(p.target)
				p.duration = r.work(c.XP).Steps
			}
			changed = true
		} else if p.battle.id != "" {
			durable, msg := w.playBattle(k, &p, &c, &next, now, &hits)
			if msg != "" {
				notices = append(notices, Notice{k, msg})
			}
			changed = changed || durable
		} else if p.challenge {
			if fight(&p, &c, &next, now) {
				changed = true
			}
		} else if p.delivery != "" {
			p.elapsed++
			if p.elapsed >= fittingSteps {
				if err := next.deliver(k, p.delivery, &c); err != nil {
					notices = append(notices, Notice{k, err.Error()})
				} else {
					changed = true
				}
				p = plan{}
			}
		} else if p.counter != "" {
			if receipt, err := c.exchange(p.counter, p.item); err != nil {
				notices = append(notices, Notice{k, err.Error()})
			} else {
				if sales == nil {
					sales = make(map[string]MerchantReceipt)
				}
				receipt.Tick = w.tick
				sales[k] = receipt
				changed = true
			}
			p = plan{}
		} else if p.trade != "" {
			r, _ := recipe(p.trade)
			p.elapsed++
			if p.elapsed >= r.duration(c.XP) {
				if err := r.finish(&c); err != nil {
					notices = append(notices, Notice{k, err.Error()})
				} else {
					changed = true
				}
				p = plan{}
			}
		} else if p.production != "" {
			p.elapsed++
			if (p.production != "craft" && p.production != "inlay") || p.elapsed >= c.craftSteps() {
				var err error
				if p.item != "" {
					err = c.wear(p.production, p.item)
				} else {
					err = c.produce(p.production)
				}
				if err != nil {
					notices = append(notices, Notice{k, err.Error()})
				} else {
					changed = true
				}
				p = plan{}
			}
		} else if r, ok := resource(p.target); ok && c.Tile.adjacent(r.Tile) {
			info := r.work(c.XP)
			// A player may have claimed an event gift during this action.
			if *c.Inventory.stack(info.Item) >= MaxStack {
				w.active[k] = plan{}
				notices = append(notices, Notice{k, "No room in that stack."})
				continue
			}
			p.duration = p.workSteps(info)
			p.elapsed++
			if p.elapsed >= p.duration {
				*c.Inventory.stack(info.Item)++
				*c.XP.counter(info.Skill) += info.XP
				w.rollEvent(&c.Happenings)
				if info.Level == 1 {
					c.record(r.Kind)
				} else {
					c.record(info.Item)
					if info.Item == "perch" && c.Quests["millrace"].Counts["thread"] > 0 {
						c.record("den")
					}
				}
				// Everyone harvesting in this step uses the same prior bell state.
				next.ReadyAt[r.ID] = now.Add(w.save.regrowth()).UnixMilli()
				// Depletion alone cannot tell spectators which worker
				// finished. Publish the winner only after the save succeeds.
				if harvests == nil {
					harvests = make(map[string]string)
				}
				harvests[k] = r.ID
				p = plan{}
				changed = true
			}
		} else {
			p = plan{}
		}
		next.Slots[k] = c
		w.active[k] = p
	}
	if changed {
		if err := w.commit(next); err != nil {
			for k := range w.active {
				w.active[k] = plan{}
			}
			return nil, fmt.Errorf("%w: %w", ErrStorage, err)
		}
		w.save = next
	}
	w.impacts = hits
	w.sales = sales
	w.harvests = harvests
	return notices, nil
}

type Player struct {
	Dye     string `json:"dye"`
	Name    string `json:"name"`
	Running bool   `json:"running"`
	Tile
	Action    string          `json:"action"`
	Equipped  string          `json:"equipped"`
	Gear      Gear            `json:"gear"`
	Gather    *GatherProgress `json:"gather,omitempty"`
	HarvestID string          `json:"harvest_id,omitempty"`
	CraftID   string          `json:"craft_id,omitempty"`
	MonsterID string          `json:"monster_id,omitempty"`
	Technique string          `json:"technique,omitempty"`
}
type Node struct {
	Resource
	GatherInfo
	Ready bool `json:"ready"`
}
type State struct {
	Impacts          []Impact         `json:"impacts,omitempty"`
	MotionSupported  bool             `json:"motion_supported"`
	ExchangesEnabled bool             `json:"exchanges_enabled"`
	Clothier         Clothier         `json:"clothier"`
	Exchange         *ExchangeView    `json:"exchange,omitempty"`
	ExchangeReceipt  string           `json:"exchange_receipt,omitempty"`
	MerchantReceipt  *MerchantReceipt `json:"merchant_receipt,omitempty"`
	Type             string           `json:"type"`
	Version          int              `json:"v"`
	Tick             uint64           `json:"tick"`
	You              string           `json:"you"`
	Players          []Player         `json:"players"`
	Nodes            []Node           `json:"nodes"`
	Inventory        Inventory        `json:"inventory"`
	XP               XP               `json:"xp"`
	Workshop         Workshop         `json:"workshop"`
	Encounter        Encounter        `json:"encounter"`
	Quests           []Quest          `json:"quests"`
	Skills           []Skill          `json:"skills"`
	Activities       []Node           `json:"activities"`
	Recipes          []Recipe         `json:"recipes"`
	Project          Project          `json:"project"`
	Monsters         []MonsterState   `json:"monsters"`
	World            Sky              `json:"world"`
	Blocked          []Tile           `json:"blocked"`
	Friends          []string         `json:"friends"`
	Event            *Event           `json:"event,omitempty"`
	Merchant         Merchant         `json:"merchant"`
	OtherMerchants   []Merchant       `json:"other_merchants,omitempty"`
	Map              MapView          `json:"map"`
	Bank             BankView         `json:"bank"`
	GearRecipes      []Recipe         `json:"gear_recipes"`
}

func (w *World) Snapshot(key string, now time.Time) State {
	return w.snapshot(key, now, w.visiblePlayers())
}

// Broadcast builds the public player list once for a single simulation
// step. The transport may queue these frames for later encoding, but must
// treat them as read-only. No list is reused across calls or logins.
func (w *World) Broadcast(now time.Time, queue func(string, State)) {
	if len(w.active) == 0 {
		return
	}
	players := w.visiblePlayers()
	for key := range w.active {
		queue(key, w.snapshot(key, now, players))
	}
}

func (w *World) visiblePlayers() []Player {
	keys := make([]string, 0, len(w.active))
	for k := range w.active {
		keys = append(keys, k)
	}
	slices.Sort(keys)
	players := make([]Player, len(keys))
	for i, k := range keys {
		c := w.save.Slots[k]
		players[i] = w.active[k].player(c)
		players[i].HarvestID = w.harvests[k]
		players[i].Running = w.running[k]
		players[i].Dye = c.dyeID()
	}
	return players
}

func (w *World) snapshot(key string, now time.Time, players []Player) State {
	me := w.save.Slots[key]
	s := State{Type: "state", Version: 1, Tick: w.tick, You: me.Name, Inventory: me.Inventory, XP: me.XP, Workshop: workshop}
	s.Encounter = w.encounter(now)
	s.Monsters = w.opponents(now, me.Quests)
	if w.joinedAt[key] < w.tick {
		s.Impacts = w.impacts
		if receipt, ok := w.sales[key]; ok {
			s.MerchantReceipt = &receipt
		}
	}
	s.World = w.sky
	if s.World.ID == "" {
		s.World = skyAt(now, w.tick)
	}
	s.Map = me.mapView()
	s.Bank = BankView{bankCounter, me.Bank}
	s.Clothier = me.clothier()
	s.Exchange = w.exchangeView(key)
	s.ExchangesEnabled = true
	s.MotionSupported = true
	s.ExchangeReceipt = w.receipts[key].token
	s.Blocked = me.Quests.blocked()
	s.Friends = w.save.friendsOf(key)
	s.Event = me.Happenings.offer()
	s.Merchant = nella.snapshot()
	s.OtherMerchants = []Merchant{me.townCounter()}
	s.Quests = me.Quests.snapshot()
	s.Skills = me.XP.skills()
	s.Recipes = me.recipeList()
	s.GearRecipes = me.gearList()
	s.Project = w.save.project()
	s.Players = players
	s.Activities = make([]Node, 0, len(activities))
	s.Nodes = make([]Node, 0, len(resources))
	for _, r := range activities {
		s.Activities = append(s.Activities, Node{r, r.work(me.XP), w.save.ReadyAt[r.ID] <= now.UnixMilli()})
	}
	for _, r := range resources {
		s.Nodes = append(s.Nodes, Node{r, r.work(me.XP), w.save.ReadyAt[r.ID] <= now.UnixMilli()})
	}
	return s
}
