extends PanelContainer
## A compact field guide becomes the duel strip: illustrated move icons with
## keys, recovery sweeps and tell warnings. Play from the field: click the
## creature you face for Quick, Shift+click for Power, Ctrl+click for Spark,
## Space to Ward during its tell; 1-4 still work. Confirmed server contacts
## (state.impacts) become impact signals once per connection, tick and index.
signal order(kind: String, id: String)
## One per confirmed contact, in server order. kind: quick, power, spark,
## ward or hurt. amount is the HP actually lost (0 for ward). local_target
## is true only for a hurt or ward on the local player.
signal impact_cue(kind: String, amount: int, local_target: bool)
## The full confirmed contact for presentation (HitSplats), plus "mine".
signal impact(info: Dictionary)

const AbilityIcon := preload("res://scripts/combat/ability_icon.gd")
const MovePlan := preload("res://scripts/combat/move_plan.gd")
const TellOverlay := preload("res://scripts/combat/tell_overlay.gd")
## How long a ward or miss note stays in the timing line.
const FEEDBACK_SECONDS := 1.6
const MOVES := ["quick", "power", "ward", "spark"]
const HINTS := ["Fast contact • Attack", "Heavy blow • Strength", "Block the next pulse • Defence", "Cast an arc • Magic"]
const POINTER := {"quick": "click the creature", "power": "Shift+click it", "ward": "Space during its tell", "spark": "Ctrl+click it"}
const GUIDE_WIDTH := 408.0
const FIGHT_WIDTH := 520.0   # cues wrap inside this rather than widening the strip
var rows := VBoxContainer.new()
var buttons := {}
var hunts := {}
var _guide := false
var _title := Label.new()
var _health := ProgressBar.new()
var _vitality := ProgressBar.new()
var _pulse := ProgressBar.new()
var _actions := HBoxContainer.new()
var _controls := Label.new()
var _timing := Label.new()
var _sent_tick := -1
var _tick := -1
var _fight := {}
var _last_move := ""
var _since := 0.0
var _shown := {}          # "tick|index" already presented on this connection
var _shown_tick := -1
var tell := TellOverlay.new()
var feedback := ""        # what the last confirmed contact taught, briefly
var _feedback_left := 0.0
var _prev_rows := {}       # creatures as the previous tick showed them
var _rows := {}
var _rows_tick := -1


func _ready() -> void:
	name = "FieldGuide"
	grow_horizontal = GROW_DIRECTION_BOTH
	custom_minimum_size.x = GUIDE_WIDTH
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("132724f4")
	bg.set_corner_radius_all(9)
	bg.set_border_width_all(1)
	bg.border_color = Color("b9995c")
	bg.set_content_margin_all(12)
	add_theme_stylebox_override("panel", bg)
	add_child(rows)
	_title.add_theme_color_override("font_color", Color("ffe4ad"))
	_title.add_theme_font_size_override("font_size", 18)
	rows.add_child(_title)
	for bar: ProgressBar in [_health, _vitality, _pulse]:
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		var track := StyleBoxFlat.new()
		track.bg_color = Color("081511")
		track.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", track)
		var fill: StyleBoxFlat = track.duplicate()
		fill.bg_color = {_health: Color("e58061"), _vitality: Color("8fd18a"), _pulse: Color("f7c867")}[bar]
		bar.add_theme_stylebox_override("fill", fill)
		rows.add_child(bar)
	_timing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_timing)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("separation", 10)
	rows.add_child(_actions)
	for i: int in MOVES.size():
		var id: String = MOVES[i]
		var b := AbilityIcon.new(id, str(i + 1), POINTER[id])
		b.pressed.connect(choose.bind(id))
		buttons[id] = b
		_actions.add_child(b)
	_controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls.add_theme_font_size_override("font_size", 12)
	_controls.add_theme_color_override("font_color", Color("a9bdb3"))
	_controls.text = "Click creature: Quick   Shift: Power   Ctrl: Spark   Space: Ward"
	rows.add_child(_controls)
	add_child(tell)   # top level: the panel container does not lay it out
	hide()


func _button(caption: String) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size.y = 32
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	return b
## DEV-024: why a sealed creature cannot be faced yet, or "" when it can.
static func locked_hint(m: Dictionary, state: WorldState) -> String:
	if not m.get("locked", false):
		return ""
	var quest: Dictionary = state.quest(m.get("requires", ""))
	var title: String = quest.get("title", "")
	# A story under way can gate the fight on one of its own steps (the
	# Racehob's den): name that step, since the story cannot end first.
	if quest.get("status", "") == "active":
		for o: Dictionary in quest.get("objectives", []):
			if int(o.get("current", 0)) < int(o.get("required", 1)):
				return "%s to face the %s." % [str(o.get("label", "Keep going")), m.name]
	return "Finish %s to face the %s." % [title if title != "" else "an earlier quest", m.name]


## The whole rhythm a creature keeps, for the field guide, or "" for a
## steady pulse. Read from the rhythm the server names on its row.
static func guide_rhythm(m: Dictionary) -> String:
	var r := str(m.get("rhythm", ""))
	if r in ["swell", "rush"]:
		return "Rhythm: a slow swell, then a quick rush"
	if r in ["toll", "echo", "aftertone"]:
		return "Rhythm: toll, echo, aftertone"
	if r.begins_with("knock"):
		return "Rhythm: knocks, the pulse on the missing knock"
	return ""


## A short cue for a creature that changes its pulse rhythm, or "".
static func rhythm_cue(m: Dictionary) -> String:
	match m.get("rhythm", ""):
		"swell":
			return "Swell: slow pulse every %d steps" % m.pulse_steps
		"rush":
			return "Rush: quick pulse every %d steps" % m.pulse_steps
		"toll":
			return "Toll: deep pulse every %d steps" % m.pulse_steps
		"echo":
			return "Echo: answering pulse every %d steps" % m.pulse_steps
		"aftertone":
			return "Aftertone: quick pulse every %d steps" % m.pulse_steps
		"knock1", "knock2", "knock3":
			# DEV-040 Racehob: the pulse lands on the missing knock.
			var n := TellOverlay.knock_count(str(m.rhythm))
			return "%s: pulse on the missing knock, every %d steps" % [["One knock", "Two knocks", "Three knocks"][n - 1], m.pulse_steps]
	return ""


## DEV-031: the Cairnweaver's ward chain, or "". Each pulse warded in a row
## adds a link; a pulse taken breaks it. At three the next Quick strikes
## harder (the server applies it; this only explains).
static func chain_cue(m: Dictionary) -> String:
	if not m.has("ward_chain") and m.get("id") != "weaver":
		return ""
	var links := int(m.get("ward_chain", 0))
	return "Chain full" if links >= 3 else "Chain %d/3" % links


## DEV-033: while a chime mantle is worn, a Ward raised in the last two
## steps before a pulse mends 2 health when the pulse lands (the server
## decides). Shown only while that window is open.
static func mantle_cue(m: Dictionary, cape: String) -> String:
	var late: bool = m.pulse_in > 0 and m.pulse_in <= 2 and m.pulse_in <= m.guard_steps
	return "Late ward mends 2" if cape == "chime_mantle" and late and not m.guarding else ""


## DEV-034: Rainchord staff notes while it is held: two plain Sparks each
## add a note, and the third spends both for +6 (the server decides).
static func rain_cue(m: Dictionary, hand: String) -> String:
	if hand != "rain_staff":
		return ""
	var notes := int(m.get("rain_notes", 0))
	return "Next Spark +6" if notes >= 2 else "Rain notes %d/2" % notes


## Joins duel cues with bullets, starting a new line before a cue that would
## run past width, so every cue stays whole and the strip keeps its width.
static func pack_cues(cues: Array[String], font: Font, font_size: int, width: float) -> String:
	const SEP := "    \u2022    "
	var lines: Array[String] = []
	for cue: String in cues:
		if not lines.is_empty() and font.get_string_size(lines[-1] + SEP + cue, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			lines[-1] += SEP + cue
		else:
			lines.append(cue)
	return "\n".join(lines)


## Bonuses the server says your gear is holding (DEV-025), or "".
static func gear_cue(m: Dictionary) -> String:
	var parts: Array[String] = []
	if m.get("charged", false):
		parts.append("Spark charged")
	if m.get("guard_ready", false):
		parts.append("Guard ready")
	return "   ".join(parts)


func toggle(state: WorldState) -> void:
	_guide = not visible
	refresh(state)


## The creature the local player is facing in a duel right now, or "".
func engaged() -> String:
	return str(_fight.get("id", ""))


func choose(id: String) -> void:
	if not visible or not _actions.visible or _tick == _sent_tick or buttons[id].disabled:
		return
	_sent_tick = _tick
	buttons[id].flash()
	order.emit("technique", id)


## A click on the creature you face: Quick, Shift for Power, Ctrl for Spark.
## Returns false when no duel is under way, so the click is handled as usual.
func strike(heavy: bool, arcane: bool) -> bool:
	if engaged() == "":
		return false
	choose("spark" if arcane else "power" if heavy else "quick")
	return true


## Space during a duel raises the Ward (accepted only during the tell).
## Returns false outside a duel so Space keeps its other uses.
func ward() -> bool:
	if engaged() == "":
		return false
	choose("ward")
	return true


func _engage(id: String) -> void:
	_guide = false
	hide()
	order.emit("engage", id)


## A new connection (or a restarted server) starts empty: forget presented
## contacts and the one-move-per-tick gate, since tick numbers may repeat.
func reset_impacts() -> void:
	_shown.clear()
	_shown_tick = -1
	_sent_tick = -1
	_prev_rows = {}
	_rows = {}
	_rows_tick = -1


## Presents this tick's confirmed contacts, each (tick, index) once per
## connection, in server order. Nothing is derived from health changes.
func consume_impacts(state: WorldState) -> void:
	if not state.has_state:
		reset_impacts()
		return
	if state.tick < _shown_tick:
		reset_impacts()   # a restarted server counts ticks from zero again
	_shown_tick = state.tick
	for hit: Dictionary in state.impacts:
		var key := "%d|%d" % [int(hit.tick), int(hit.index)]
		if _shown.has(key) or int(hit.tick) != state.tick:
			continue
		_shown[key] = true
		var mine: bool = hit.player == state.you
		var on_player: bool = hit.kind in ["hurt", "ward"]
		var info := hit.duplicate()
		info.mine = mine
		info.target = "player" if on_player else "creature"
		# Splashes wait for the striker's contact frame when the server still
		# shows that move on them (a finishing blow may not).
		var moving: bool = state.players.get(hit.player, {}).get("technique", "") == hit.kind
		info.contact = float(CombatMotion.CONTACT.get(hit.kind, 0.0)) if moving and not on_player else 0.0
		info.mark = bonus_mark(hit, _prev_rows.get(hit.monster_id, {}), state.players.get(hit.player, {}).get("gear", {}))
		if mine:
			_learn(hit)
		impact.emit(info)
		impact_cue.emit(hit.kind, 0 if hit.kind == "ward" else int(hit.amount), mine and on_player)
	if _shown.size() > 256:
		for key: String in _shown.keys().slice(0, 128):
			_shown.erase(key)


func _process(delta: float) -> void:
	if _feedback_left > 0.0:
		_feedback_left -= delta
		if _feedback_left <= 0.0:
			feedback = ""
	if _fight.is_empty() or not visible:
		return
	_since += delta
	tell.since = _since
	var share := MovePlan.sweep(_fight, _last_move, _since)
	for b: Control in buttons.values():
		b.cooldown = share


func refresh(state: WorldState) -> void:
	if state.tick != _tick:
		_since = 0.0
	_tick = state.tick
	if state.tick != _rows_tick:
		_prev_rows = _rows
		_rows = state.monsters.duplicate(true)
		_rows_tick = state.tick
	consume_impacts(state)
	var m: Dictionary = state.monsters.get(state.local_player().get("monster_id", ""), {})
	var fighting: bool = m.get("phase") == "duel" and m.get("opponent") == state.you
	_fight = m if fighting else {}
	tell.show_fight(_fight, 0.0)
	_last_move = str(state.local_player().get("technique", ""))
	if fighting or state.monsters.is_empty():
		_guide = false
	visible = fighting or _guide
	custom_minimum_size.x = FIGHT_WIDTH if fighting else GUIDE_WIDTH
	if not visible:
		return
	for c: Control in [_health, _vitality, _pulse, _actions, _controls]:
		c.visible = fighting
	for b: Button in hunts.values():
		b.hide()
	if fighting:
		_title.text = "%s   %d / %d        You   %d / %d" % [m.name, m.hp, m.max_hp, m.player_hp, m.player_max_hp]
		_health.max_value = m.max_hp
		_health.value = m.hp
		_vitality.max_value = m.player_max_hp
		_vitality.value = m.player_hp
		_pulse.max_value = m.pulse_steps
		_pulse.value = m.pulse_steps - m.pulse_in
		var warning: bool = m.pulse_in > 0 and m.pulse_in <= m.guard_steps
		var pulse := "Pulse in %d" % m.pulse_in
		if m.guarding:
			pulse = "Ward raised"
		elif warning:
			pulse = "Incoming pulse!   [Space] Ward"
		var cues: Array[String] = []
		if feedback != "":
			cues.append(feedback)
		if m.has("rhythm"):
			cues.append(rhythm_cue(m))
		cues.append(pulse)
		if m.recovery > 0:
			cues.append("Recovery %d" % m.recovery)
		var worn: Dictionary = state.local_player().get("gear", {})
		for extra: String in [chain_cue(m), rain_cue(m, str(worn.get("hand", ""))), mantle_cue(m, str(worn.get("cape", ""))), gear_cue(m)]:
			if extra != "":
				cues.append(extra)
		_timing.text = pack_cues(cues, _timing.get_theme_font("font"), _timing.get_theme_font_size("font_size"), FIGHT_WIDTH - 24.0)
		_timing.modulate = Color("ffae69") if warning and not m.guarding else Color("ddece3")
		var open := MovePlan.ward_open(m)
		for key: String in buttons:
			var icon: Button = buttons[key]
			icon.disabled = m.recovery > 0 or (key == "ward" and not open)
			icon.risky = key != "ward" and m.recovery <= 0 and not MovePlan.can_ward_after(key, m)
			icon.tell = key == "ward" and open and m.recovery <= 0
			icon.cooldown = MovePlan.sweep(m, _last_move, 0.0)
		buttons.quick.set_bonus("+6" if int(m.get("ward_chain", 0)) >= 3 else "")
		buttons.spark.set_bonus("+6" if int(m.get("rain_notes", 0)) >= 2 else "")
	else:
		_title.text = "Field guide                                  [M] Close"
		_timing.text = "Choose a creature to approach it.  Esc retreats."
		_timing.modulate = Color("ddece3")
		for id: String in state.monsters:
			var row: Dictionary = state.monsters[id]
			if not hunts.has(id):
				var b := _button("")
				b.pressed.connect(_engage.bind(id))
				hunts[id] = b
				rows.add_child(b)
			var btn: Button = hunts[id]
			btn.show()
			var sealed := locked_hint(row, state)
			btn.disabled = row.phase != "ready" or sealed != ""
			var status := "%d health" % row.max_hp
			if row.phase == "duel":
				status = "Facing " + row.opponent
			elif row.phase == "rest":
				status = "Resting %ds" % ceili(row.rest_ms / 1000.0)
			if sealed != "":
				status = "Sealed"
			btn.text = "%s   •   %s" % [row.name, status]
			btn.tooltip_text = "%s   \u2022   %s  1 in %d" % [Hud.ITEM_NAMES.get(row.common, row.common.capitalize()), Hud.ITEM_NAMES.get(row.rare, row.rare.capitalize()), row.rare_one_in]
			var beat := guide_rhythm(row)
			if beat != "":
				btn.tooltip_text = beat + "\n" + btn.tooltip_text
			if sealed != "":
				btn.tooltip_text = sealed + "\n" + btn.tooltip_text
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 14)


## A short note on what the local player's last contact means, shown in the
## timing line: a clean or late Ward, a missed one, or a finish.
func _learn(hit: Dictionary) -> void:
	var before := _fight   # the duel row shown when the pulse came
	match hit.kind:
		"ward":
			feedback = "Late ward, %d mended" % int(hit.healed) if int(hit.healed) > 0 else "Clean ward"
		"hurt":
			if hit.final:
				feedback = "Knocked down"
			elif int(before.get("recovery", 0)) > 0:
				feedback = "Still recovering when it struck"
			else:
				feedback = "Missed the Ward: Space during the tell"
		_:
			if hit.final:
				feedback = "Felled"
			else:
				return
	_feedback_left = FEEDBACK_SECONDS


## Which held bonus a confirmed strike spent or built, read from the server's
## row before the strike and the striker's worn gear: "counter" (a full
## Cairnweaver chain on Quick), "chord" (Rainchord's third Spark), "note1" /
## "note2" (Rainchord's first two), "charged" (a Dusk charge on Spark), or "".
static func bonus_mark(hit: Dictionary, before: Dictionary, gear: Dictionary) -> String:
	match hit.get("kind"):
		"quick":
			return "counter" if int(before.get("ward_chain", 0)) >= 3 else ""
		"spark":
			# The chord is the larger bonus; a Dusk charge outranks a single note.
			var notes := int(before.get("rain_notes", 0))
			var rain: bool = gear.get("hand", "") == "rain_staff"
			if rain and notes >= 2:
				return "chord"
			if before.get("charged", false):
				return "charged"
			return "note%d" % (notes + 1) if rain else ""
	return ""
