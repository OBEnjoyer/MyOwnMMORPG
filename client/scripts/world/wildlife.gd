class_name Wildlife
extends Node3D
## Occasional ambient life around Bellwater, purely cosmetic and local to
## each client: a small flock that crosses the sky now and then (by day, not
## in rain), fish breaching the river and pond with a ripple and splash, and
## a little sail punt drifting on the southern river beyond the village.

const WATER_Y := -0.13
const FLOCK := 7
const CENTRE := Vector3(10, 0, 8)
## Southern river stretch the punt drifts along, clear of the bridge and grid.
const BOAT_Z := Vector2(30.5, 41.0)   # south of Lowmere and its bridge (DEV-029)

var height_at: Callable
var rng := RandomNumberGenerator.new()
var night := 0.0
var weather := "clear"

var birds: Array[Node3D] = []
var _wings: Array[Node3D] = []
var _flock_from := Vector3.ZERO
var _flock_to := Vector3.ZERO
var _flock_t := -1.0      # progress 0..1 while crossing, -1 when away
var _flock_len := 30.0
var _next_flock := 8.0
var flocks_seen := 0

var fish: Node3D
var ripple: MeshInstance3D
var splash: CPUParticles3D
var _fish_from := Vector3.ZERO
var _fish_dir := Vector3.FORWARD
var _fish_t := -1.0
var _next_fish := 4.0
var breaches: Array[Vector3] = []

var boat: Node3D
var _boat_dir := 1.0
var _time := 0.0


func _init() -> void:
	name = "Wildlife"


func build(height_fn: Callable, seed_value: int = 0) -> void:
	height_at = height_fn
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	_build_birds()
	_build_fish()
	_build_boat()


func set_conditions(night_amount: float, weather_name: String) -> void:
	night = night_amount
	weather = weather_name


# --- Birds -------------------------------------------------------------------

func _build_birds() -> void:
	var feather := Pbr.plain(Color(0.16, 0.15, 0.14), 0.8)
	var body := SphereMesh.new()
	body.radius = 0.07
	body.height = 0.14
	body.radial_segments = 8
	body.rings = 4
	var wing := BoxMesh.new()
	wing.size = Vector3(0.3, 0.008, 0.11)
	for i in FLOCK:
		var bird := Node3D.new()
		bird.name = "Bird%d" % i
		bird.visible = false
		add_child(bird)
		var b := MeshInstance3D.new()
		b.mesh = body
		b.material_override = feather
		b.scale = Vector3(0.8, 0.7, 2.2)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bird.add_child(b)
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * 0.04, 0.01, 0.0)
			bird.add_child(pivot)
			var w := MeshInstance3D.new()
			w.mesh = wing
			w.material_override = feather
			w.position = Vector3(side * 0.15, 0, 0)
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(w)
			pivot.set_meta("side", side)
			_wings.append(pivot)
		birds.append(bird)


func _birds_allowed() -> bool:
	return night < 0.4 and weather != "rain"


func _start_flock() -> void:
	var a := rng.randf() * TAU
	var r := 48.0
	var h := rng.randf_range(15.0, 22.0)
	_flock_from = CENTRE + Vector3(cos(a) * r, h, sin(a) * r)
	var b := a + PI + rng.randf_range(-0.6, 0.6)
	_flock_to = CENTRE + Vector3(cos(b) * r, h + rng.randf_range(-3.0, 3.0), sin(b) * r)
	_flock_len = rng.randf_range(24.0, 34.0)
	_flock_t = 0.0
	flocks_seen += 1


func _update_birds(delta: float) -> void:
	if _flock_t < 0.0:
		_next_flock -= delta
		if _next_flock <= 0.0:
			if _birds_allowed():
				_start_flock()
			_next_flock = rng.randf_range(45.0, 120.0)
		return
	_flock_t += delta / _flock_len
	if _flock_t >= 1.0:
		_flock_t = -1.0
		for bird in birds:
			bird.visible = false
		return
	var heading := (_flock_to - _flock_from).normalized()
	var side := heading.cross(Vector3.UP).normalized()
	var lead := _flock_from.lerp(_flock_to, _flock_t)
	for i in birds.size():
		# loose V: alternate sides, each rank a little further back
		var rank := float((i + 1) / 2)
		var s := 0.0 if i == 0 else (1.0 if i % 2 == 1 else -1.0)
		var wobble := Vector3(sin(_time * 0.9 + i), sin(_time * 1.3 + i * 2.0) * 0.4, cos(_time * 0.7 + i)) * 0.35
		var p := lead - heading * rank * 1.1 + side * s * rank * 0.9 + wobble
		var bird := birds[i]
		bird.position = p
		bird.basis = Basis.looking_at(heading, Vector3.UP)
		bird.visible = true   # only once placed on the path
	for k in _wings.size():
		var i := k / 2
		var side_sign: float = _wings[k].get_meta("side")
		# flap in bursts, glide in between
		var flapping := sin(_time * 0.6 + i * 0.8) > -0.2
		var angle := sin(_time * 11.0 + i) * 0.7 if flapping else 0.08
		_wings[k].rotation = Vector3(0, 0, angle * side_sign)


# --- Fish --------------------------------------------------------------------

func _build_fish() -> void:
	fish = Node3D.new()
	fish.name = "Fish"
	fish.visible = false
	add_child(fish)
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05
	s.height = 0.1
	s.radial_segments = 10
	s.rings = 5
	m.mesh = s
	m.scale = Vector3(0.7, 1.0, 3.0)
	var scales := StandardMaterial3D.new()
	scales.albedo_color = Color(0.55, 0.6, 0.55)
	scales.metallic = 0.6
	scales.roughness = 0.25
	m.material_override = scales
	fish.add_child(m)
	var tail := MeshInstance3D.new()
	var tm := PrismMesh.new()
	tm.size = Vector3(0.09, 0.08, 0.01)
	tail.mesh = tm
	tail.material_override = scales
	tail.position = Vector3(0, 0, -0.16)
	tail.rotation_degrees = Vector3(90, 0, 0)
	fish.add_child(tail)

	ripple = MeshInstance3D.new()
	ripple.name = "Ripple"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.5
	ring.rings = 24
	ring.ring_segments = 4
	ripple.mesh = ring
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.9, 0.95, 1.0, 0.5)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ripple.material_override = rm
	ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ripple.visible = false
	add_child(ripple)

	splash = CPUParticles3D.new()
	splash.name = "Splash"
	splash.emitting = false
	splash.one_shot = true
	splash.amount = 24
	splash.lifetime = 0.7
	splash.explosiveness = 0.95
	splash.direction = Vector3.UP
	splash.spread = 35.0
	splash.initial_velocity_min = 1.0
	splash.initial_velocity_max = 2.2
	splash.gravity = Vector3(0, -9.8, 0)
	splash.scale_amount_min = 0.5
	splash.scale_amount_max = 1.0
	var drop := SphereMesh.new()
	drop.radius = 0.012
	drop.height = 0.024
	drop.radial_segments = 4
	drop.rings = 2
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.92, 1.0, 0.7)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dm
	splash.mesh = drop
	add_child(splash)


## A random breach spot: the river away from the bridge, or the pond.
func _fish_spot() -> Vector3:
	for attempt in 8:
		var p: Vector3
		if rng.randf() < 0.7:
			var z := rng.randf_range(-12.0, 42.0)
			if absf(z - Grid.BRIDGE.y) < 2.0 or absf(z - Grid.SOUTH_BRIDGE.y) < 2.0:
				continue
			p = Vector3(Grid.RIVER_X + rng.randf_range(-0.25, 0.25), WATER_Y, z)
		else:
			var a := rng.randf() * TAU
			p = Vector3(WorldBuilder.POND.x, WATER_Y, WorldBuilder.POND.y) + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 1.3)
		if not height_at.is_valid() or float(height_at.call(p.x, p.z)) < WATER_Y - 0.15:
			return p
	return Vector3(Grid.RIVER_X, WATER_Y, 22.0)


func _update_fish(delta: float) -> void:
	if _fish_t < 0.0:
		_next_fish -= delta
		if _next_fish <= 0.0:
			_fish_from = _fish_spot()
			var river := absf(_fish_from.x - Grid.RIVER_X) < 0.5
			var a := (0.0 if rng.randf() < 0.5 else PI) if river else rng.randf() * TAU
			_fish_dir = Vector3(sin(a), 0, cos(a))
			_fish_t = 0.0
			fish.visible = true
			breaches.append(_fish_from)
			_splash_at(_fish_from)
			_next_fish = rng.randf_range(7.0, 18.0) * (1.6 if night > 0.5 else 1.0)
	else:
		_fish_t += delta / 0.85
		if _fish_t >= 1.0:
			_fish_t = -1.0
			fish.visible = false
			_splash_at(_fish_from + _fish_dir * 0.55)
		else:
			var t := _fish_t
			var p := _fish_from + _fish_dir * 0.55 * t + Vector3(0, 4.0 * t * (1.0 - t) * 0.42, 0)
			fish.position = p
			var climb := (1.0 - 2.0 * t) * 1.2
			fish.basis = Basis.looking_at((_fish_dir + Vector3(0, climb, 0)).normalized(), Vector3.UP)
	if ripple.visible:
		var age: float = ripple.get_meta("age", 0.0) + delta
		ripple.set_meta("age", age)
		var s := 0.2 + age * 0.9
		ripple.scale = Vector3(s, 0.05, s)
		ripple.transparency = clampf(age / 1.6, 0.0, 1.0)
		if age > 1.6:
			ripple.visible = false


func _splash_at(p: Vector3) -> void:
	ripple.position = Vector3(p.x, WATER_Y + 0.01, p.z)
	ripple.set_meta("age", 0.0)
	ripple.scale = Vector3(0.2, 0.05, 0.2)
	ripple.transparency = 0.0
	ripple.visible = true
	splash.position = Vector3(p.x, WATER_Y, p.z)
	splash.restart()


# --- Boat --------------------------------------------------------------------

func _build_boat() -> void:
	boat = Node3D.new()
	boat.name = "Punt"
	add_child(boat)
	var b := Pbr.Batch.new()
	var plank := Pbr.material("timber", Color(0.6, 0.48, 0.36))
	var dark := Pbr.material("timber", Color(0.38, 0.3, 0.24))
	b.box(Vector3(0.62, 0.06, 1.9), Vector3(0, 0.02, 0), plank)
	for s in [-1.0, 1.0]:
		b.box(Vector3(0.05, 0.2, 1.9), Vector3(s * 0.31, 0.12, 0), dark)
		b.box(Vector3(0.62, 0.18, 0.05), Vector3(0, 0.11, s * 0.95), dark, Vector3(s * 18.0, 0, 0))
	b.box(Vector3(0.6, 0.04, 0.22), Vector3(0, 0.16, -0.35), plank)
	b.cylinder(0.025, 0.02, 1.5, Vector3(0, 0.8, 0.25), dark)
	b.beam(Vector3(0, 0.25, 0.25), Vector3(0, 0.25, -0.55), 0.03, dark)
	b.box(Vector3(0.01, 1.1, 0.7), Vector3(0, 0.88, -0.12), Pbr.material("linen", Color("e9dcc0")), Vector3(0, 0, 0))
	b.commit(boat, "Hull")
	boat.position = Vector3(Grid.RIVER_X, WATER_Y, lerpf(BOAT_Z.x, BOAT_Z.y, 0.4))


func _update_boat(delta: float) -> void:
	var z := boat.position.z + _boat_dir * 0.32 * delta
	if z > BOAT_Z.y:
		_boat_dir = -1.0
	elif z < BOAT_Z.x:
		_boat_dir = 1.0
	z = clampf(z, BOAT_Z.x, BOAT_Z.y)
	var bob := sin(_time * 1.4) * 0.015
	boat.position = Vector3(Grid.RIVER_X + sin(_time * 0.21) * 0.08, WATER_Y + bob, z)
	var yaw := 0.0 if _boat_dir > 0.0 else PI
	boat.rotation.y = lerp_angle(boat.rotation.y, yaw, clampf(delta * 0.6, 0.0, 1.0))
	boat.rotation.z = sin(_time * 1.1) * 0.03


func _process(delta: float) -> void:
	_time += delta
	_update_birds(delta)
	_update_fish(delta)
	_update_boat(delta)
