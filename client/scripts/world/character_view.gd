class_name CharacterView
extends Node3D
## Render server state on an articulated villager. Only the server moves the tile
## or awards an activity. Poses, props, gaze and stride are client-side details.

const VILLAGER := preload("res://assets/characters/villager.glb")
const CLOTH := preload("res://assets/materials/linen.tres")
const HIDE := preload("res://assets/materials/leather.tres")
const SNAP_DISTANCE := 3.0
const STEP_SECONDS := 0.25
const COATS := ["388b90", "be6641", "86769f", "c7994d", "4b779d", "799558", "b1505d"]
## DEV-026 colours from the clothier; "home" keeps the villager's own coat.
const DYES := {"kingfisher": "2b78a6", "madder": "9e3b2f", "saffron": "d29c2c"}
const HAIR := ["422a1c", "72482b", "c19454", "813c20", "281e1a", "8e8277"]
const SKIN := ["e4af88", "c28a62", "965b3c", "643c29", "edb599"]
static var _materials := {}

var player_name := ""
var is_local := false
var tile := Vector2i.ZERO
var action := "idle"
var gather_target := Vector3.ZERO
var gather_kind := "tree"

var guarding := false
## MOTION-07: true while this villager's creature shows its pulse warning (the
## Ward window), set from the snapshot like guarding. Only moves the body.
var threat := false
var _alert := 0.0
var running := false
var shield := false   # a guard on the left forearm (GearView), for its carry pose
var carry := ""   # hand item shown by GearView (tidebrand, reed_staff, rain_staff) for carry poses
var dye := "home"
var _body: MeshInstance3D
var _model: Node3D
## MOTION-14: a harvest that may have finished, waiting for the server's word.
const HARVEST_CONFIRM := 0.1   # seconds: main confirms in the same snapshot
var _harvest_node := ""
var _harvest_wait := 9.0
## Eased leg inputs, in order: foot_r, foot_l, lift_r, lift_l, toe_r, toe_l,
## sink, shift_x, shift_z, crouch, bob.
const LEG_SINK := 6
const LEG_SHIFT_X := 7
const LEG_SHIFT_Z := 8
const LEG_CROUCH := 9
const LEG_BOB := 10
var _leg_in := PackedFloat32Array()   # eased leg and pelvis inputs, solved exactly each frame
var _seed := 0
var _technique := ""
var _technique_time := 9.0   # seconds since the latest confirmed move (CombatMotion)
var _prev_technique := ""    # a move cut short by the latest one, crossfaded out
var _prev_time := 9.0
var _guard_time := -1.0      # seconds the Ward has been up; negative while down
var _release_time := 9.0     # seconds since the Ward came down
var _stance := {}            # pelvis and feet from CombatMotion, empty outside a fight
var _lag_lean := 0.0         # the mantle trails the chest a little
var _lag_twist := 0.0
var _frame := 0.0
## MOTION-02: a successful harvest settles for a moment with the tool in hand.
var _finish_time := 9.0
var _finish_kind := ""
var _last_work := {}         # the last chop, mine or fishing pose, for the settle
const LINE_SEGMENTS := 10
## MOTION-03: reactions to confirmed contacts, a held finishing strike and
## exertion that deepens the breath after effort and fades with rest.
var _react_kind := ""
var _react_time := 9.0
var _react_power := 0.0
var _mend_time := 9.0
var _final_hold := false
var _won := false            # MOTION-08: this villager landed the finishing blow
var _victory_time := 9.0     # seconds of settle since that strike played out
var _engage_time := 9.0      # MOTION-09: seconds since the fight began
var _work_exit := 9.0        # MOTION-10: seconds since leaving a fight, gathering or bench work
const WORK_ACTIONS := ["craft", "inlay", "trade"]
var _exchange_time := 9.0    # MOTION-11: seconds into a counter exchange
var exertion := 0.0          # 0 rested .. 1 winded
var _breath_phase := 0.0
## MOTION-04: locomotion that leans into turns, shifts weight on starting and
## stopping, and carries gear differently at a run.
var _turn_rate := 0.0
var _last_yaw := 0.0
var _surge := 0.0
var _last_speed := 0.0
var _run_blend := 0.0
var _line_tension := 0.0
var _line_sag := 0.0
var _recovery := 0
var _recipe := ""
var _work_id := ""
var _duration := 0.0
var _impact := false
var _impact_index := -1
var _line := MeshInstance3D.new()
var _float := MeshInstance3D.new()
var _rig: Skeleton3D
var _joints := {}
var _props := {}
var _clock := 0.0
var _stride := 0.0
var _speed := 0.0
var _activity_time := 0.0
var _weight := 0.0
## Idle gestures: after a calm spell an idle villager plays one short
## gesture, blended over the breathing pose. Timing and choice are seeded
## by name, so a crowd never moves in step.
const GESTURES := {"look": 3.2, "weight": 3.6, "stretch": 2.8, "rub": 2.4, "scratch": 2.2}   # name -> seconds
const CARRY_GESTURES := ["look", "weight"]   # with a staff, blade or guard in hand
## DEV-034 Rainchord staff on the shoulder: arm, elbow and wrist angles that
## keep the hand at the chest with the shaft rising back past the shoulder.
const RAIN_CARRY := Vector3(-0.2, -1.7, -0.6)
var idle_gesture := ""
var _gesture_time := 0.0
var _gesture_wait := 0.0
var _gesture_rng := RandomNumberGenerator.new()
const GESTURE_CUT := 0.45   # seconds a cut gesture takes to ease out
var _cut_id := ""
var _cut_time := 0.0
var _cut_weight := 0.0
var _cut_fade := 0.0


func setup(p_name: String, p_local: bool, p_tile: Vector2i) -> void:
	player_name = p_name
	is_local = p_local
	tile = p_tile
	name = "Player_%s" % p_name
	position = Grid.tile_to_world(tile)
	var seed_value := absi(hash(p_name.to_lower()))
	_clock = float(seed_value % 200) * 0.09
	var model := VILLAGER.instantiate()
	add_child(model)
	_model = model
	_rig = model.find_children("*", "Skeleton3D", true, false)[0]
	for index in _rig.get_bone_count():
		_joints[_rig.get_bone_name(index)] = index
	var body: MeshInstance3D = _rig.find_children("*", "MeshInstance3D", true, false)[0]
	_body = body
	_seed = seed_value
	_gesture_rng.seed = seed_value
	_gesture_wait = 3.0 + float(seed_value % 50) * 0.16
	_dress(body, seed_value)
	var grip := BoneAttachment3D.new()
	_rig.add_child(grip)
	grip.bone_name = "WristR"
	for kind: String in ["tree", "rock", "fish"]:
		_props[kind] = _prop(grip, kind)
	_make_float()
	_add_markers()


func set_server_state(p_tile: Vector2i, p_action: String) -> void:
	tile = p_tile
	if action != p_action:
		# Ending the work near its end (not walking off early) is a finished harvest.
		var done := action == "gather" and p_action == "idle" and _duration > 0.0 and _progress() >= 0.88
		# MOTION-13: with a staff or blade, GearView puts it back in the hand at
		# once, so the tool is stowed with it rather than held in the same grip.
		# MOTION-14: a stop one tick early also reports idle, so the settle
		# waits for confirm_harvest (the node went unready, as a real harvest
		# does); without it this is a cancel and the tool goes at once.
		_finish_time = 9.0
		var settles := done and GatherMotion.FEET.has(gather_kind) and not _last_work.is_empty() and carry == ""
		_harvest_node = _work_id if settles else ""
		_harvest_wait = 0.0
		_finish_kind = gather_kind
		_activity_time = 0.0
		_impact_index = -1
		_impact = false
		guarding = false
		threat = false
		if p_action != "idle":
			_won = false   # only a fight ending where the villager stands settles
		_engage_time = 0.0 if p_action == "duel" else 9.0
		if action == "gather" or action == "duel" or action in WORK_ACTIONS:
			_work_exit = 0.0
		if p_action == "trade":
			play_exchange()
	action = p_action


func set_work(gather: Dictionary, recipe: String) -> void:
	var target: String = gather.get("id", "")
	if target != _work_id or recipe != _recipe:
		_activity_time = 0.0
		_impact = false
		_impact_index = -1
		_work_id = target
		_recipe = recipe
	_duration = float(gather.get("steps", 0)) * 0.25
	# Retain continuous motion between ticks. Resync on a late join or dropped frames.
	var elapsed := float(gather.get("elapsed", 0)) * 0.25
	if _duration > 0.0 and absf(_activity_time - elapsed) > 0.32:
		_activity_time = elapsed
		_impact_index = _stroke_index(elapsed)


func _stroke_base() -> float:
	return 1.33 if gather_kind == "tree" else 1.54


## Seconds between contacts: the server's window split into whole strokes.
func _stroke_period() -> float:
	var base := _stroke_base()
	if _duration <= 0.0:
		return base
	return _duration / maxf(1.0, roundf(_duration / base))


## Seconds one swing takes. A long gap between contacts adds a breath after
## the swing rather than slowing it; only a very short window quickens it.
func stroke_pace() -> float:
	return minf(_stroke_base(), _stroke_period())


## How many contacts have happened by time t (-1 before the first).
func _stroke_index(t: float) -> int:
	return floori((t - GatherMotion.CONTACT * stroke_pace()) / _stroke_period())


## The swing's phase 0..1 at time t; it holds at rest during the breath.
func _stroke_phase(t: float) -> float:
	return minf(fposmod(t, _stroke_period()) / stroke_pace(), 1.0)


func consume_impact() -> bool:
	var hit := _impact
	_impact = false
	return hit


func _make_float() -> void:
	# The line is a chain of thin segments so it can sag slack or pull taut.
	var thread := CylinderMesh.new()
	thread.top_radius = 0.002
	thread.bottom_radius = 0.002
	thread.height = 1.0
	thread.radial_segments = 5
	add_child(_line)
	for i in LINE_SEGMENTS:
		var piece := MeshInstance3D.new()
		piece.mesh = thread
		piece.material_override = _material("Line", Color("dbcba7"))
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_line.add_child(piece)
	var float_mesh := SphereMesh.new()
	float_mesh.radius = 0.039
	float_mesh.height = 0.108
	_float.mesh = float_mesh
	_float.material_override = _material("Float", Color("df6332"))
	add_child(_float)
	_line.hide()
	_float.hide()


func _fishing_line(fishing: bool) -> void:
	_line.visible = fishing
	_float.visible = fishing
	if not fishing:
		return
	var tip := rod_tip()
	var squeeze := clampf(_duration / GatherMotion.CAST_SPAN, 0.35, 1.0) if _duration > 0.0 else 1.0
	var progress := _progress()
	var landing := to_local(gather_target) + Vector3(0.0, -0.075 + 0.024 * sin(_clock * 5.3), 0.11)
	# Under tension the float is pulled down and twitches before the rod responds.
	var bite := smoothstep(GatherMotion.BITE, GatherMotion.BITE + 0.03, progress) * (1.0 - smoothstep(GatherMotion.REEL, GatherMotion.REEL + 0.04, progress))
	landing.y -= bite * (0.05 + 0.012 * sin(_clock * 23.0))
	var flight := smoothstep(0.36 * squeeze, 0.62 * squeeze, _activity_time)
	var reel := smoothstep(GatherMotion.REEL, 1.0, progress)
	var hang := tip + Vector3.DOWN * 0.3
	var at := hang.lerp(landing, flight * (1.0 - reel))
	at.y += 0.45 * 4.0 * flight * (1.0 - flight) * (1.0 - reel)   # the arc of the cast
	_float.position = at
	_line_tension = GatherMotion.line_tension(_activity_time, progress, _duration)
	var span := tip.distance_to(at)
	_line_sag = (1.0 - _line_tension) * 0.16 * clampf(span / 2.0, 0.3, 1.0)
	var side := Vector3(at.z - tip.z, 0.0, tip.x - at.x).normalized() if span > 0.01 else Vector3.RIGHT
	var last := tip
	for i in LINE_SEGMENTS:
		var u := float(i + 1) / LINE_SEGMENTS
		var p := tip.lerp(at, u) + Vector3.DOWN * _line_sag * 4.0 * u * (1.0 - u)
		p += side * (1.0 - _line_tension) * 0.02 * sin(_clock * 1.7 + u * 3.0) * u * (1.0 - u) * 4.0
		var piece: MeshInstance3D = _line.get_child(i)
		var delta := p - last
		var length := maxf(delta.length(), 0.0005)
		piece.transform = Transform3D(Basis(Quaternion(Vector3.UP, delta / length)).scaled_local(Vector3(1, length, 1)), last + delta * 0.5)
		last = p


## The fishing rod's tip in this villager's space, straight from the rig.
func rod_tip() -> Vector3:
	var rod: Node3D = _props.fish
	var hand := _rig.global_transform * _rig.get_bone_global_pose(_joints["WristR"])
	return to_local(hand * rod.transform * Vector3(0, 1.26, 0))


## 0 for a slack fishing line, 1 under load; and how far it sags (metres).
func line_tension() -> float:
	return _line_tension


func line_sag() -> float:
	return _line_sag

func _progress() -> float:
	return clampf(_activity_time / _duration, 0.0, 1.0) if _duration > 0.0 else 0.5


func is_moving() -> bool:
	return _speed > 0.05


## Re-dyes the coat and cape for the colour this villager wears (players[].dye).
## Unknown ids keep the villager's own colours.
## Worn cloth gear stays over the dye on the parts it covers (GearView.rebase).
func set_dye(id: String) -> void:
	var next := id if DYES.has(id) else "home"
	if next == dye:
		return
	dye = next
	if _body != null:
		_dress(_body, _seed)
		var gear := get_node_or_null("Gear")
		if gear != null:
			gear.call("rebase")   # worn cloth stays over the new colour


func _dress(body: MeshInstance3D, h: int) -> void:
	var coat := Color(DYES.get(dye, COATS[h % COATS.size()]))
	var hair := Color(HAIR[(h >> 5) % HAIR.size()])
	var skin := Color(SKIN[(h >> 11) % SKIN.size()])
	var colors := {
		"Coat": coat, "Breeches": Color("544b45"), "Hide": Color("b77e59"),
		"Strap": Color("f8ce91"), "Sole": Color("412d23"), "Edge": Color("dba967"),
		"Brass": Color("e6b36c"), "Enamel": Color("245662"), "Skin": skin,
		"Lip": skin.lerp(Color("963933"), 0.45), "Eye": Color("e4d5bf"),
		"Lash": Color("211717"), "Hair": hair, "HairLight": hair.lightened(0.12),
		"Cape": coat.darkened(0.36), "Collar": Color("d3ab78")
	}
	for i in body.mesh.get_surface_count():
		var part := body.mesh.surface_get_material(i).resource_name
		var fabric: StandardMaterial3D
		if part in ["Coat", "Breeches", "Cape", "Collar"]:
			fabric = CLOTH
		elif part in ["Hide", "Sole", "Strap"]:
			fabric = HIDE
		body.set_surface_override_material(i, _material(part, colors[part], fabric))


static func _material(part: String, tint: Color, fabric: StandardMaterial3D = null) -> StandardMaterial3D:
	var key := part + tint.to_html()
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		if fabric:
			# Use the skinned UVs so folds and seams stay anchored as limbs move.
			mat = fabric.duplicate()
			mat.uv1_triplanar = false
			mat.uv1_scale = Vector3.ONE
		mat.resource_name = part
		mat.albedo_color = tint
		mat.roughness = 1.0 if fabric else 0.79
		mat.metallic_specular = 0.18 if fabric else 0.42
		if part in ["Brass", "Steel", "Enamel", "Eye"]:
			mat.metallic = 0.68 if part in ["Brass", "Steel"] else 0.0
			mat.roughness = 0.29
		_materials[key] = mat
	return _materials[key]


func _add_markers() -> void:
	var label := Label3D.new()
	label.text = player_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Tags draw on top; Occlusion hides another villager's tag whole when a
	# solid building stands in front, so a name is never cut at a wall edge.
	label.no_depth_test = true
	if not is_local:
		label.add_to_group(Occlusion.TAGS)
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 22
	label.outline_size = 7
	label.modulate = Color("fff0c3") if is_local else Color("edf5ff")
	label.outline_modulate = Color("201f20")
	label.position.y = 2.10
	label.render_priority = 2
	add_child(label)
	if is_local:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.35
		torus.outer_radius = 0.375
		torus.rings = 48
		torus.ring_segments = 5
		ring.mesh = torus
		ring.scale.y = 0.18
		ring.position.y = 0.025
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = Palette.overlay(Color(1.0, 0.85, 0.44, 0.8))
		add_child(ring)


func _prop(grip: Node3D, kind: String) -> Node3D:
	var prop := Node3D.new()
	grip.add_child(prop)
	prop.position = Vector3(0.017, -0.087, 0.012)
	prop.rotation.x = PI * 0.5
	prop.visible = false
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 12
	shaft.top_radius = 0.004 if kind == "fish" else 0.022
	shaft.bottom_radius = 0.019
	shaft.height = 1.38 if kind == "fish" else 0.58
	var handle := MeshInstance3D.new()
	handle.mesh = shaft
	handle.position.y = shaft.height * 0.5 - 0.12
	handle.material_override = _material("Handle", Color("a37047"))
	prop.add_child(handle)
	var tip := MeshInstance3D.new()
	if kind == "fish":
		var spool := CylinderMesh.new()
		spool.height = 0.045
		spool.bottom_radius = 0.04
		spool.top_radius = 0.04
		tip.mesh = spool
		tip.rotation.z = PI * 0.5
		tip.position = Vector3(0, 0.13, 0.037)
		tip.material_override = _material("Brass", Color("e6b36c"))
	else:
		var head := PrismMesh.new()
		head.size = Vector3(0.046, 0.16, 0.155) if kind == "tree" else Vector3(0.043, 0.075, 0.38)
		tip.mesh = head
		tip.position = Vector3(0, 0.415, 0.055 if kind == "tree" else 0.0)
		tip.material_override = _material("Steel", Color("a3a8a9"))
	prop.add_child(tip)
	return prop


## The server's latest technique and its recovery ticks, for the player and
## observers alike. A rise in recovery means a newly confirmed move.
func set_technique(id: String, recovery: int) -> void:
	# A contact may already have started this move a moment ago: no restart.
	if recovery > _recovery and not id.is_empty() and not (_technique == id and _technique_time < 0.25):
		_begin(id)
	_recovery = recovery


func _begin(id: String) -> void:
	_prev_technique = _technique if is_striking() else ""
	_prev_time = _technique_time
	_technique = id
	_technique_time = 0.0
	_final_hold = false
	exertion = minf(1.0, exertion + 0.1)


## A confirmed server contact (DEV-039 impact, as the encounter panel's
## impact signal gives it). Only contacts for this villager move them.
## A strike starts its motion if the snapshot did not (a finishing blow ends
## the fight in the same tick) and a final one holds its follow-through.
func react_to_impact(info: Dictionary) -> void:
	if str(info.get("player", "")) != player_name:
		return
	var kind := str(info.get("kind", ""))
	var final := bool(info.get("final", false))
	match kind:
		"quick", "power", "spark":
			if not (_technique == kind and is_striking() and _technique_time < CombatMotion.CONTACT[kind] + 0.2):
				_begin(kind)
			_final_hold = final
			if final:
				_won = true
				_victory_time = 0.0
		"hurt":
			_react_kind = "down" if final else "hurt"
			_react_time = 0.0
			_react_power = 1.0 if final else CombatMotion.reaction_power(info)
			exertion = minf(1.0, exertion + 0.2)
		"ward":
			_react_kind = "block"
			_react_time = 0.0
			_react_power = CombatMotion.reaction_power(info)
			_mend_time = 0.0 if int(info.get("healed", 0)) > 0 else 9.0


## Seconds since the latest move began, and whether its motion is still playing.
func technique_time() -> float:
	return _technique_time


func is_striking() -> bool:
	return _technique_time < CombatMotion.LENGTH.get(_technique, 0.0)


func _squaring_up() -> bool:
	return action == "duel" and _engage_time < CombatMotion.ENGAGE and not is_striking() and _guard_time < 0.0 and not guarding


func _track_guard(delta: float) -> void:
	if guarding:
		_guard_time = maxf(_guard_time, 0.0) + delta
		_release_time = 9.0
	else:
		if _guard_time >= 0.0:
			_release_time = 0.0   # the Ward just came down
		_guard_time = -1.0
		_release_time += delta


func _process(delta: float) -> void:
	_frame = delta
	# A finishing strike lingers at the end of its follow-through.
	var contact: float = CombatMotion.CONTACT.get(_technique, 0.0)
	var held := _final_hold and _technique_time > contact and _technique_time < contact + CombatMotion.FINAL_HOLD
	_technique_time += delta * (CombatMotion.FINAL_RATE if held else 1.0)
	_react_time += delta
	_alert = move_toward(_alert, 1.0 if threat and action == "duel" and not guarding else 0.0, delta / CombatMotion.ALERT_IN)
	_mend_time += delta
	_prev_time += delta
	_track_guard(delta)
	_finish_time += delta
	_engage_time += delta
	_work_exit += delta
	_exchange_time += delta
	var target := Grid.tile_to_world(tile)
	var offset := target - position
	var flat := Vector2(offset.x, offset.z)
	if flat.length() > SNAP_DISTANCE:
		position = target
		flat = Vector2.ZERO
	var travel := flat.limit_length(delta * (2.3 if running else 1.15) / STEP_SECONDS)
	position += Vector3(travel.x, 0, travel.y)
	# MOTION-14: the body always stands on the surface under it, even when a
	# run skips the bridge tile. The root follows that surface while moving and
	# settles on the server tile's height at rest; the body offset makes up
	# the difference, so the feet never see it.
	var surface := ground_height(position)
	if travel.length() > 0.001:
		position.y = surface
	else:
		position.y = lerpf(position.y, target.y, 1.0 - exp(-delta * 10.0))
	var lift := surface - position.y
	if absf(_model.position.y - lift) > 0.0001:   # only when it changes: each write re-dirties the skeleton
		_model.position.y = lift
	_harvest_wait += delta
	if _harvest_wait > HARVEST_CONFIRM:
		_harvest_node = ""
	_speed = move_toward(_speed, 1.0 if travel.length() > 0.001 else 0.0, delta * 7.0)
	var gathering := action == "gather" and _speed < 0.3
	# A move still finishes after the fight ends on it (standing still);
	# walking away cuts it and blends straight into the stride.
	var fighting := action == "duel" or (action == "idle" and _speed < 0.05 and is_striking())
	var finishing := action == "idle" and _speed < 0.05 and not fighting and _finish_time < GatherMotion.FINISH
	# MOTION-08: once the finishing strike has played out, a won fight
	# settles; walking off cuts it.
	if _won and action == "idle" and not fighting:
		if _speed > 0.05:
			_won = false
		else:
			_victory_time += delta
			_won = _victory_time < CombatMotion.VICTORY
	var settling := _won and action == "idle" and not fighting
	if gathering or fighting or finishing or settling:
		var facing := gather_target - position
		flat = Vector2(facing.x, facing.z)
	if flat.length() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.y), 1.0 - exp(-delta * 14.0))
	if delta > 0.0:
		var follow := 1.0 - exp(-delta * 10.0)
		_turn_rate = lerpf(_turn_rate, wrapf(rotation.y - _last_yaw, -PI, PI) / delta, follow)
		_surge = lerpf(_surge, (_speed - _last_speed) / delta, follow)
	_last_yaw = rotation.y
	_last_speed = _speed
	_run_blend = move_toward(_run_blend, 1.0 if running and _speed > 0.05 else 0.0, delta * 4.0)
	for kind: String in _props:
		_props[kind].visible = (gathering and kind == gather_kind) or (finishing and kind == _finish_kind)
	_clock += delta
	_activity_time += delta
	_stride = fmod(_stride + travel.length() * TAU / (3.38 if running else 2.45), TAU)
	# Fighting blends faster so a strike keeps its snap.
	var rate := 30.0 if fighting else 19.0
	if _squaring_up():
		rate = 14.0   # arriving mid-stride, the step absorbs the difference
	if gathering or (action in WORK_ACTIONS and _speed < 0.3):
		rate = lerpf(5.0, 19.0, smoothstep(0.0, 0.45, _activity_time))   # ease into the work
	elif _work_exit < 0.45 and (not fighting or _squaring_up()):
		# MOTION-10: rise out of it; walking off answers the player faster.
		rate = minf(rate, lerpf(12.0 if _speed > 0.05 else 6.0, 19.0, smoothstep(0.0, 0.45, _work_exit)))
	_weight = 1.0 - exp(-delta * rate)
	# Effort winds the villager; rest brings the breath back down.
	if running and travel.length() > 0.001:
		exertion = minf(1.0, exertion + delta * 0.05)
	exertion = maxf(0.0, exertion - delta * (0.015 if fighting or gathering else 0.08))
	_breath_phase += delta * (2.35 + 1.5 * exertion)
	if _speed > 0.6:
		_exchange_time = maxf(_exchange_time, GatherMotion.EXCHANGE)   # walked off: the exchange is over
	var exchanging := _exchange_time < GatherMotion.EXCHANGE
	_update_gesture(delta, not gathering and not fighting and not finishing and not settling and not exchanging and action == "idle" and _speed < 0.05)
	_pose(gathering, fighting, finishing, settling)
	_fishing_line(gathering and gather_kind == "fish")


## Starts a gesture now (tests and scripted moments); "" stops one.
## MOTION-14: the node a harvest may just have finished on, while it can
## still be confirmed ("" otherwise). main reads it in the same snapshot.
func harvest_node() -> String:
	return _harvest_node


## done: the node is no longer ready, as only a completed harvest leaves it.
## A stop or disconnect leaves it ready and the tool simply goes away.
func confirm_harvest(done: bool) -> void:
	if _harvest_node != "" and done:
		_finish_time = 0.0
	_harvest_node = ""


## MOTION-14: walking surface height under a world point: the ground, the
## arched oak decks of both bridges and their abutment caps (as built by
## Buildings.bridge: span 2.9 m, 0.12 m arch, 1.4 m deck, caps 3 cm proud).
static func ground_height(p: Vector3) -> float:
	if absf(p.x - Grid.BRIDGE.x) >= 2.2 and absf(p.x - Grid.SOUTH_BRIDGE.x) >= 2.2:
		return 0.0   # far from both bridges: plain ground
	var h := 0.0
	for b: Vector2i in [Grid.BRIDGE, Grid.SOUTH_BRIDGE]:
		var dx := absf(p.x - b.x)
		var dz := absf(p.z - b.y)
		if dz <= 0.78:
			if dx >= 1.05 and dx <= 2.05:
				h = maxf(h, 0.03)
			elif dx > 2.05 and dx < 2.2:
				h = maxf(h, 0.03 * (2.2 - dx) / 0.15)   # ease off the cap edge
		if dz <= 0.7 and dx <= 1.45:
			h = maxf(h, Grid.BRIDGE_HEIGHT - 0.12 * pow(dx / 1.45, 2.0))
	return h


## MOTION-11: hand goods or coin across a merchant's counter. Plays when a
## trade action is seen; main can also call it when its sale is confirmed,
## since the server settles a trade within one tick.
func play_exchange() -> void:
	if _exchange_time > 0.5:
		_exchange_time = 0.0


func play_gesture(id: String) -> void:
	idle_gesture = id if GESTURES.has(id) else ""
	_gesture_time = 0.0
	_cut_fade = 0.0


## How far the current gesture is blended in, 0..1.
func gesture_weight() -> float:
	if idle_gesture == "":
		return 0.0
	var span: float = GESTURES[idle_gesture]
	return smoothstep(0.0, 0.55, _gesture_time) * (1.0 - smoothstep(span - 0.65, span, _gesture_time))


## MOTION-10: a cut gesture ends at once (idle_gesture clears) but its pose
## eases out over GESTURE_CUT, so raised arms come down instead of popping.
func _cut_gesture() -> void:
	if idle_gesture != "":
		_cut_id = idle_gesture
		_cut_time = _gesture_time
		_cut_weight = gesture_weight()
		_cut_fade = 1.0
	idle_gesture = ""


func _update_gesture(delta: float, calm: bool) -> void:
	_cut_fade = maxf(0.0, _cut_fade - delta / GESTURE_CUT)
	_cut_time += delta
	if not calm:
		_cut_gesture()   # walking, working or fighting: the pose takes over
		_gesture_wait = maxf(_gesture_wait, 2.5)
		return
	if idle_gesture != "" and (carry != "" or shield) and not CARRY_GESTURES.has(idle_gesture):
		_cut_gesture()   # a staff, blade or guard taken up mid-stretch ends it
		_gesture_wait = maxf(_gesture_wait, 2.5)
		return
	if idle_gesture != "":
		_gesture_time += delta
		if _gesture_time >= GESTURES[idle_gesture]:
			idle_gesture = ""
			_gesture_wait = _gesture_rng.randf_range(7.0, 16.0)
		return
	_gesture_wait -= delta
	if _gesture_wait <= 0.0:
		var pool: Array = CARRY_GESTURES if carry != "" or shield else GESTURES.keys()
		play_gesture(pool[_gesture_rng.randi() % pool.size()])


func _rotate(joint: String, pitch: float, yaw := 0.0, roll := 0.0, blend := -1.0) -> void:
	var index: int = _joints[joint]
	var goal := Quaternion.from_euler(Vector3(pitch, yaw, roll))
	_rig.set_bone_pose_rotation(index, _rig.get_bone_pose_rotation(index).slerp(goal, _weight if blend < 0.0 else blend))


func _pose(gathering: bool, fighting := false, finishing := false, settling := false) -> void:
	var breath := sin(_breath_phase)
	var heave := 1.0 + 2.2 * exertion   # a winded chest moves more
	var stride := sin(_stride) * _speed
	var sway := sin(_clock * 1.35)
	var lean := 0.018 + 0.014 * heave * breath + (0.28 if running else 0.14) * _speed
	var twist := 0.17 * stride + 0.025 * sway
	var gaze := sin(1.1 * _clock) * 0.16 * (1.0 - _speed)
	var nod := 0.035 * breath + 0.03 * exertion * breath
	# Running arms swing wider and fold nearer a right angle.
	var swing := 0.51 + 0.2 * _run_blend
	var right := -swing * stride + 0.06
	var left := swing * stride + 0.06
	var bend_r := -0.18 - (0.74 + 0.5 * _run_blend) * _speed
	var bend_l := bend_r
	var reach := 0.0
	var crouch := 0.0
	var beat := sin(_activity_time * 5.1)
	var wrist := 0.07
	var wrist_l := 0.06
	var roll_r := 0.0
	var roll_l := 0.0
	var hip_yaw := 0.0
	var m := {}   # a full-body pose from GatherMotion or CombatMotion
	_stance = {}
	if gathering:
		gaze = 0.0
		match gather_kind:
			"fish":
				# Cast, settle and wait, feel the line take tension, set the hook, reel.
				m = GatherMotion.fish(_activity_time, _progress(), _duration, _clock)
				_last_work = m
			"herb", "forage":
				# MOTION-05: down on one knee; reach, grasp, pull with a twist, stow.
				m = GatherMotion.forage(_activity_time)
			_:
				# Anticipate, lift, hips lead into contact, recoil, pull free, recover.
				var impact := _stroke_index(_activity_time)
				if impact != _impact_index:
					_impact_index = impact
					_impact = impact >= 0
					exertion = minf(1.0, exertion + (0.04 if _impact else 0.0))
				m = GatherMotion.stroke(gather_kind, _stroke_phase(_activity_time))
				_last_work = m
	elif fighting:
		# MOTION-01: stance, the four techniques, Ward brace and absorb.
		m = CombatMotion.pose(_technique, _technique_time, _guard_time, _release_time, carry, shield, _clock)
		if _prev_technique != "" and _technique_time < CombatMotion.BLEND:
			var was := CombatMotion.pose(_prev_technique, _prev_time, _guard_time, _release_time, carry, shield, _clock)
			m = CombatMotion.mix(was, m, smoothstep(0.0, CombatMotion.BLEND, _technique_time))
		if _squaring_up():
			# MOTION-09: step into the stance; a move or Ward cuts straight in.
			m = CombatMotion.engage(m, carry, shield, _engage_time)
		if _alert > 0.0:   # reading the creature's warning, less so mid-strike
			m = CombatMotion.alert(m, _alert * (0.4 if is_striking() else 1.0), _clock)
		# A staff is aimed: the wrist takes whatever keeps the shaft at the
		# authored angle, so it reads the same whatever the arm is doing.
		if CombatMotion.variant(carry) == "staff":
			m.wrist = clampf(m.aim - (m.lean + m.right + m.bend_r), -1.4, 1.4)
	elif finishing:
		# MOTION-02: the harvest is done; the tool rests and the body straightens.
		m = GatherMotion.finish(_finish_kind, _finish_time, _last_work)
	elif settling:
		# MOTION-08: the fight is won; breathe out, lower the guard, straighten.
		m = CombatMotion.settle(carry, shield, _victory_time)
		if CombatMotion.variant(carry) == "staff":
			m.wrist = clampf(m.aim - (m.lean + m.right + m.bend_r), -1.4, 1.4)
	elif action in ["craft", "inlay"]:   # trade is an exchange (MOTION-11), not bench work
		var sweep := cos(_activity_time * 5.1)
		lean = 0.31
		right = -0.69
		left = -0.63
		bend_r = -0.92 + beat * 0.38
		bend_l = -0.82
		nod = 0.29
		reach = 0.21
		var family := GatherMotion.craft_family(_recipe)   # MOTION-12: gear works like its material
		match family:
			"stew":  # Stir in a circle with a steadying left hand.
				twist = sweep * 0.18
				bend_r = -0.72 + beat * 0.22
				reach += 0.19 * sweep
				wrist = 0.34
			"flax":  # Kneel and tend the soil.
				crouch = 1.5 + 0.11 * beat
				lean = 0.91
				right = -1.4
				left = -1.25
				bend_r = -0.43 + 0.27 * beat
			"cloth":  # Pass a shuttle between alternating hands.
				right += beat * 0.22
				left -= beat * 0.22
				bend_l = -0.85 - 0.38 * beat
				twist = sweep * 0.23
			"board":  # Push forward with both hands, then draw back.
				lean += beat * 0.22
				bend_r = -0.64 + 0.44 * beat
				bend_l = bend_r
				left = right
			"rivets":
				var blow := smoothstep(-0.32, 0.85, beat)
				right = -1.17 + blow * 0.41
				bend_r = -1.16 + blow * 0.84
				lean += 0.21 * blow
			"plate", "inlay":
				lean = 0.54
				nod = 0.39
				twist = 0.04 * sweep
				bend_r = -1.08 + 0.10 * beat
				wrist = 0.12 + 0.13 * sin(_activity_time * 10.2)
			"skiff":
				crouch = 0.83
				twist = 0.37 * beat
				right = -0.96
				bend_l += 0.26 * sweep
			"chart":
				lean = 0.02
				gaze = 0.55 * sin(_activity_time * 2.0)
				nod = -0.11
				right = -1.22
				bend_r = -1.59
				reach = 0.43
			"bellwork", "contribute":
				right = -1.22 - 0.19 * sweep
				left = -1.21
				wrist = 0.12 + 0.28 * beat
				bend_l = -0.62
				lean = 0.17
				nod = 0.05
			"stitch":  # Boots and gloves: the left hand holds the piece low,
				# the right pushes the awl in beside it, then draws the thread
				# up and out to the side until it pulls tight.
				var pull := smoothstep(-0.2, 0.9, beat)
				left = -0.72
				bend_l = -1.3
				roll_l = -0.12
				wrist_l = 0.25
				right = lerpf(-0.78, -1.3, pull)
				bend_r = lerpf(-1.4, -0.9, pull)
				roll_r = -0.28 * pull
				wrist = 0.22 - 0.42 * pull
				lean = 0.36
				nod = 0.36 - 0.08 * pull
				twist = -0.03 * pull
				reach = 0.17
		# MOTION-05: the feet are planted and the weight moves with the work.
		_stance = GatherMotion.craft_stance(family, beat, sweep)
		if family == "flax":
			crouch = 0.0   # the kneel stance lowers the body instead
	elif carry == "reed_staff":
		# A walking staff: forearm forward, the shaft kept upright and planted
		# with the opposite foot, so it does not swing like a pendulum.
		right = -0.24 - 0.2 * stride
		bend_r = -1.16 + 0.1 * stride - 0.06 * breath
		wrist = clampf(-PI * 0.5 - (lean + right + bend_r), -0.7, 0.7)
		twist *= 0.7
		if _run_blend > 0.0:
			# At a run the staff is no longer planted: it trails low at the
			# side, shaft forward and nearly level, and barely swings.
			right = lerpf(right, -0.12 - 0.12 * stride, _run_blend)
			bend_r = lerpf(bend_r, -0.62, _run_blend)
			wrist = lerpf(wrist, clampf(-0.35 - (lean + right + bend_r), -1.2, 1.2), _run_blend)
	elif carry == "rain_staff":
		# DEV-034: shouldered, the hand low at the chest and the shaft rising
		# back over the right shoulder; it barely swings while walking.
		right = RAIN_CARRY.x - 0.06 * stride * (1.0 - 0.5 * _run_blend)   # steadied at a run
		bend_r = RAIN_CARRY.y - 0.03 * breath
		wrist = RAIN_CARRY.z
		twist *= 0.8
	elif carry == "tidebrand":
		# A blade held loosely, point down and forward, clear of the leg;
		# the sword arm swings less than the free one.
		right = -0.08 - (0.26 - 0.08 * _run_blend) * stride
		bend_r = -0.42 - (0.3 + 0.25 * _run_blend) * _speed   # drawn in tighter at a run
		wrist = -0.04 + 0.04 * breath + 0.1 * _run_blend
	if not m.is_empty():
		# One full-body pose: joints here, pelvis and planted feet via _stance.
		right = m.get("right", right)
		left = m.get("left", left)
		bend_r = m.get("bend_r", bend_r)
		bend_l = m.get("bend_l", bend_l)
		roll_r = m.get("roll_r", 0.0)
		roll_l = m.get("roll_l", 0.0)
		wrist = m.get("wrist", wrist)
		wrist_l = m.get("wrist_l", wrist_l)
		twist = m.get("twist", twist)
		lean = m.get("lean", lean)
		nod = m.get("nod", nod)
		reach = m.get("reach", reach)
		crouch = m.get("crouch", crouch)
		hip_yaw = m.get("hip_yaw", 0.0)
		# Eyes stay on the work or the foe while the hips and chest turn.
		gaze = m.get("gaze", -0.9 * hip_yaw - 0.3 * twist)
		_stance = m
	var hip := 0.0
	var g := gesture_weight()
	var gid := idle_gesture
	var gt := _gesture_time
	if gid == "" and _cut_fade > 0.0:
		gid = _cut_id   # MOTION-10: a cut gesture easing out
		gt = _cut_time
		g = _cut_weight * smoothstep(0.0, 1.0, _cut_fade)
	# MOTION-06: standing at rest, the weight sits on the right leg; the left
	# knee eases forward with the heel just lifted, the hip on that side drops
	# and the chest tilts back against it. The "weight" gesture swaps sides.
	var hip_roll := 0.0
	var chest_roll := 0.0
	if m.is_empty() and action in ["idle", "trade"] and not gathering:
		var poise := clampf(1.0 - _speed * 2.0, 0.0, 1.0) * (1.0 - (g if gid == "weight" else 0.0))
		if poise > 0.0:
			_stance = {"shift_x": -0.03 * poise, "foot_l": 0.07 * poise, "lift_l": 0.04 * poise, "toe_l": 0.2 * poise}
			hip_roll = -0.05 * poise
			chest_roll = 0.035 * poise
	if g > 0.0:
		match gid:
			"look":   # turn the head one way, then the other, the chest following a little
				var side := sin(gt * 1.9)
				gaze = lerpf(gaze, 0.66 * side, g)
				twist += 0.12 * side * g
				nod = lerpf(nod, -0.05, g)
			"weight":   # settle onto one hip and roll the shoulders
				hip = 0.045 * g
				twist += 0.07 * g
				lean = lerpf(lean, 0.0, g)
				nod = lerpf(nod, 0.04 + 0.03 * sin(gt * 2.6), g)
			"stretch":   # both arms up, a lean back, eyes to the sky
				var reach_up := smoothstep(0.2, 1.2, gt)
				right = lerpf(right, -2.7 * reach_up, g)
				left = lerpf(left, -2.7 * reach_up, g)
				bend_r = lerpf(bend_r, -0.3, g)
				bend_l = lerpf(bend_l, -0.3, g)
				lean = lerpf(lean, -0.13 * reach_up, g)
				nod = lerpf(nod, -0.3 * reach_up, g)
				wrist = lerpf(wrist, -0.3, g)
			"rub":   # warm the hands together in front of the chest
				var rub := sin(gt * 10.5)
				right = lerpf(right, -0.64 + 0.05 * rub, g)
				left = lerpf(left, -0.64 - 0.05 * rub, g)
				bend_r = lerpf(bend_r, -1.52, g)
				bend_l = lerpf(bend_l, -1.52, g)
				reach = lerpf(reach, 0.44, g)
				nod = lerpf(nod, 0.2, g)
			"scratch":   # one hand to the back of the head, a puzzled tilt
				right = lerpf(right, -2.3, g)
				bend_r = lerpf(bend_r, -2.2, g)
				reach = lerpf(reach, 0.22, g)
				wrist = lerpf(wrist, 0.3 + 0.16 * sin(gt * 13.0), g)
				nod = lerpf(nod, 0.12, g)
				gaze = lerpf(gaze, -0.18, g)
	if shield and not gathering and not fighting and not finishing and not settling and action != "duel" and not action in ["craft", "inlay", "trade"]:
		# A buckler rides the left forearm, carried a little forward and
		# across the body; that arm swings far less than a free one.
		left = -0.2 + 0.12 * stride * (1.0 - 0.35 * _run_blend)
		bend_l = -1.02 + 0.04 * breath - 0.2 * _run_blend   # tucked in at a run
	# MOTION-11: an exchange at a counter; the free hand does it, and moving off ends it.
	var xw := GatherMotion.exchange_weight(_exchange_time) * clampf(1.0 - 1.5 * _speed, 0.0, 1.0)
	if xw > 0.0 and not gathering and not fighting and not finishing and not settling:
		var x := GatherMotion.exchange(_exchange_time)
		var side := 1.0 if carry == "" else -1.0
		if side > 0.0:
			right = lerpf(right, x.arm, xw)
			bend_r = lerpf(bend_r, x.bend, xw)
			wrist = lerpf(wrist, x.wrist, xw)
			roll_r = lerpf(roll_r, x.roll, xw)
		else:
			left = lerpf(left, x.arm, xw)
			bend_l = lerpf(bend_l, x.bend, xw)
			wrist_l = lerpf(wrist_l, x.wrist, xw)
			roll_l = lerpf(roll_l, -x.roll, xw)
		lean = lerpf(lean, x.lean, xw)
		nod = lerpf(nod, x.nod, xw)
		twist = lerpf(twist, side * x.twist, xw)
		gaze = lerpf(gaze, 0.0, xw)
		_stance = _stance.duplicate()
		_stance["shift_z"] = _stance.get("shift_z", 0.0) + x.shift_z * xw
	# Walking and running: lean into a turn and let the weight lead a start
	# and rock back on a stop.
	var bank := 0.0
	if m.is_empty() and not action in ["craft", "inlay", "trade"]:
		bank = clampf(-_turn_rate * 0.05, -0.14, 0.14) * _speed
		lean += clampf(_surge * 0.02, -0.07, 0.11)

	# Confirmed contacts layer over whatever the body is doing.
	var rx := CombatMotion.reaction(_react_kind, _react_time, _react_power)
	var mend := CombatMotion.reaction("mend", _mend_time, 1.0)
	for ch: String in mend:
		rx[ch] = rx.get(ch, 0.0) + mend[ch]
	lean += rx.get("lean", 0.0)
	nod += rx.get("nod", 0.0)
	twist += rx.get("twist", 0.0)
	right += rx.get("right", 0.0)
	left += rx.get("left", 0.0)
	bend_r += rx.get("bend_r", 0.0)
	bend_l += rx.get("bend_l", 0.0)
	roll_r += rx.get("roll_r", 0.0)
	roll_l += rx.get("roll_l", 0.0)

	var pelvis: int = _joints["Pelvis"]
	var rest := _rig.get_bone_rest(pelvis).origin
	var bob := (-0.061 + 0.027 * cos(2.0 * _stride)) * _speed   # eased below, as the old blend softened it
	# MOTION-14: ease what the legs are asked for and solve them exactly each
	# frame. Blending the solved angles instead let a deep kneel or crouch drop
	# the pelvis faster than the knees folded, pushing the soles underground.
	var goals := PackedFloat32Array([
		_stance.get("foot_r", 0.0), _stance.get("foot_l", 0.0), _stance.get("lift_r", 0.0), _stance.get("lift_l", 0.0),
		_stance.get("toe_r", 0.0), _stance.get("toe_l", 0.0), _stance.get("sink", 0.0), _stance.get("shift_x", 0.0),
		_stance.get("shift_z", 0.0), crouch, bob])
	if _leg_in.size() != goals.size():
		_leg_in = goals.duplicate()
	for i in goals.size():
		_leg_in[i] = lerpf(_leg_in[i], goals[i], _weight)
	var bend: float = _leg_in[LEG_CROUCH]
	bob = _leg_in[LEG_BOB]
	var sink: float = _leg_in[LEG_SINK] + rx.get("sink", 0.0)
	var drive: float = _leg_in[LEG_SHIFT_Z] + rx.get("shift_z", 0.0)
	var shift := Vector3(0.026 * stride + hip + _leg_in[LEG_SHIFT_X], bob - sink + 0.004 * breath - 0.84 * (1.0 - cos(bend * 0.5)), -0.08 * bend + drive)
	_rig.set_bone_pose_position(pelvis, rest + shift)
	_rotate("Pelvis", 0.0, -stride * 0.085 + hip_yaw, stride * 0.035 + 0.4 * bank + hip_roll)
	_rotate("Chest", lean, twist, 0.022 * sway + 0.6 * bank + chest_roll)
	_rotate("Head", nod - 0.62 * lean, gaze - 0.65 * twist, -0.025 * sway)
	# The mantle trails the chest, so a fast turn or lunge leaves it settling.
	var trail := 1.0 - exp(-_frame * 9.0)
	_lag_lean = lerpf(_lag_lean, lean, trail)
	_lag_twist = lerpf(_lag_twist, twist + hip_yaw, trail)
	_rotate("Mantle", 0.05 - 0.74 * _lag_lean + 0.22 * _speed + 0.047 * sin(_clock * 3.3), -(_lag_twist - hip_yaw) * 0.6)
	var abduct := -0.08 if carry == "tidebrand" and not gathering and not fighting and not finishing and action != "duel" else 0.0
	_rotate("ArmR", right, 0.18 * reach, -0.058 + abduct + 0.02 * heave * breath + roll_r)
	_rotate("ArmL", left, -reach, 0.135 - 0.02 * heave * breath + roll_l)
	_rotate("ElbowR", bend_r, reach, 0.0)
	_rotate("ElbowL", bend_l, -reach, 0.0)
	_rotate("WristR", wrist, 0.0, 0.04 * beat)
	_rotate("WristL", wrist_l, 0.0, -0.04 * beat)
	# Planted feet keep their ground spot while the pelvis drives over them.
	# In a fight the crouch is solved with the feet, so bent legs stay grounded.
	var leg_crouch := bend
	var leg_bob := bob - sink
	if not _stance.is_empty():
		leg_bob -= 0.84 * (1.0 - cos(bend * 0.5))
		leg_crouch = 0.0
	_leg("R", _stride, leg_crouch, leg_bob, _leg_in[0] - drive, _leg_in[2], _leg_in[4])   # foot, lift, toe
	_leg("L", _stride + PI, leg_crouch, leg_bob, _leg_in[1] - drive, _leg_in[3], _leg_in[5])


func _leg(side: String, phase: float, crouch: float, bob: float, plant := 0.0, raise := 0.0, toe := 0.0) -> void:
	# Solve the thigh and shin angles from ankle travel and pelvis height.
	# Rest pose already has a small knee bend. Lift only the returning foot.
	# plant and raise place a fighting foot ahead of (or behind) the hip.
	const LEG := 0.834
	var lift := maxf(0.0, cos(phase))
	var reach := 0.36 * sin(phase) * _speed + plant
	var drop := LEG + bob - (0.007 + 0.20 * lift) * _speed - raise
	var length_ratio := clampf(Vector2(reach, drop).length() / LEG, 0.0, 1.0)
	var knee := maxf(0.0, 2.0 * acos(length_ratio) - 0.11) + crouch
	var thigh := -atan2(reach, drop) - 0.5 * knee
	_rotate("Hip" + side, thigh, 0.0, 0.0, 1.0)   # solved exactly from eased inputs
	_rotate("Knee" + side, knee, 0.0, 0.0, 1.0)
	_rotate("Ankle" + side, -thigh - knee + (0.32 * lift - 0.12 * sin(phase)) * _speed + toe, 0.0, 0.0, 1.0)   # toe > 0 lifts the heel
