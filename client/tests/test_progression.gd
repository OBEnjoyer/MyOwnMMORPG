extends RefCounted
## DEV-010: quests, skills and activities parsing, diffing and journal rules.

var t


func _state(extra: Dictionary) -> String:
	var s := {
		"type": "state", "v": 1, "tick": 2, "you": "Fern",
		"players": [{"name": "Fern", "x": 10, "y": 8, "action": "gather"}],
		"nodes": [], "inventory": {"wood": 1, "ore": 1, "fish": 0, "herbs": 2}, "xp": {"woodcutting": 10},
	}
	s.merge(extra, true)
	return JSON.stringify(s)


const QUESTS := [
	{"id": "frame", "title": "A Frame for the Bell", "description": "Bring timber and ore.", "status": "active",
		"objectives": [{"label": "Alder logs", "current": 1, "required": 1}, {"label": "Russet ore", "current": 1, "required": 1}],
		"rewards": {"crafting": 20}, "requires": ""},
	{"id": "survey", "title": "River Survey", "description": "", "status": "locked",
		"objectives": [{"label": "Silverfin", "current": 0, "required": 1}], "rewards": {"fishing": 15}, "requires": "frame"},
	{"id": "done", "title": "Old Task", "description": "", "status": "complete", "objectives": [], "rewards": {}, "requires": ""},
]
const SKILLS := [
	{"id": "woodcutting", "name": "Woodcutting", "xp": 30, "level": 2, "floor": 20, "next": 80, "perk": "Steadier swing"},
	{"id": "fishing", "name": "Fishing", "xp": 0, "level": 1, "floor": 0, "next": 20, "perk": ""},
]
const ACTIVITIES := [
	{"id": "pool", "name": "Silverfin pool", "x": 15, "y": 10, "skill": "fishing", "ready": true},
	{"id": "herbs", "name": "Meadow herbs", "x": 6, "y": 10, "skill": "foraging", "ready": false},
]


func test_parse_additive_sections() -> void:
	var r := Protocol.parse(_state({"quests": QUESTS, "skills": SKILLS, "activities": ACTIVITIES}))
	t.check(r.ok, "parses")
	var s: Dictionary = r.state
	t.eq(s.quests.size(), 3, "quests")
	t.eq(s.quests[0].objectives[1], {"label": "Russet ore", "current": 1, "required": 1}, "objective")
	t.eq(s.quests[1].requires, "frame", "requires")
	t.eq(s.skills[0].next, 80, "skill next")
	t.eq(s.activities[1].ready, false, "activity ready")
	t.eq(s.inventory.herbs, 2, "herbs inventory")
	t.eq(s.players[0].action, "gather", "action")
	var legacy := Protocol.parse(_state({}))
	t.check(not legacy.state.has("quests") and not legacy.state.has("skills"), "absent sections stay absent")


func test_rejects_bad_progression_entries() -> void:
	var r := Protocol.parse(_state({
		"quests": [{"id": "x", "title": "X", "status": "finished"}, {"id": "y", "status": "available", "objectives": [{"label": "a", "current": -1, "required": 2}]}],
		"skills": [{"id": "mining", "name": "Mining", "xp": 5, "level": 1, "floor": 0}],
		"activities": [{"id": "far", "name": "Far", "x": 40, "y": 18, "skill": "fishing", "ready": true}],
	}))
	t.eq(r.state.quests.size(), 1, "unknown status dropped")
	t.eq(r.state.quests[0].objectives.size(), 0, "negative objective dropped")
	t.eq(r.state.skills.size(), 0, "skill missing next dropped")
	t.eq(r.state.activities.size(), 0, "out-of-bounds activity dropped")


func test_world_state_quest_and_level_events() -> void:
	var ws := WorldState.new()
	ws.apply(Protocol.parse(_state({"tick": 1, "quests": QUESTS, "skills": SKILLS, "activities": ACTIVITIES})).state)
	var q2: Array = QUESTS.duplicate(true)
	q2[0].status = "complete"
	q2[1].status = "available"
	var s2: Array = SKILLS.duplicate(true)
	s2[1].level = 2
	var a2: Array = ACTIVITIES.duplicate(true)
	a2[0].ready = false
	var ev := ws.apply(Protocol.parse(_state({"tick": 2, "quests": q2, "skills": s2, "activities": a2})).state)
	var types := ev.map(func(e: Dictionary) -> String: return e.type)
	t.check(types.count("quest_status") == 2, "two quest status changes")
	t.check(types.has("level_up"), "level up")
	t.check(types.has("activity_spent"), "activity spent")
	t.eq(ws.quest("frame").status, "complete", "quest stored")
	# A later state without the sections keeps the last known values.
	ws.apply(Protocol.parse(_state({"tick": 3})).state)
	t.eq(ws.quests.size(), 3, "quests kept when omitted")
	t.eq(ws.activities.size(), 2, "activities kept when omitted")


func test_journal_offers_only_server_allowed_actions() -> void:
	var j := QuestJournal.new()
	var quests: Array = Protocol.parse(_state({"quests": QUESTS})).state.quests
	t.eq(j.offered_action(quests[0]), "complete", "active with objectives met -> complete")
	t.eq(j.offered_action(quests[1]), "", "locked -> nothing")
	t.eq(j.offered_action(quests[2]), "", "complete -> nothing, never claimable again")
	var unmet: Dictionary = quests[0].duplicate(true)
	unmet.objectives[0].current = 0
	t.eq(j.offered_action(unmet), "wait", "active unmet -> wait")
	var avail: Dictionary = quests[1].duplicate(true)
	avail.status = "available"
	t.eq(j.offered_action(avail), "accept", "available -> accept")
	j.free()


func test_intent_encoding() -> void:
	t.eq(Protocol.encode_id_intent("accept", "frame"), '{"type":"accept","id":"frame"}', "accept")
	t.eq(Protocol.encode_id_intent("fish", "pool"), '{"type":"fish","id":"pool"}', "fish")
