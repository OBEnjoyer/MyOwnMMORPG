class_name MillraceTrail
extends Node3D
## DEV-040 / STORY-02, the world side of A Knock in the Millrace. Reeds stand
## along the way from Iven Pell's window up to the sluice. While the story is
## open, fine Kingfisher-blue threads are snagged across them, leading
## upriver, and on a night before the den is found two lamplit eyes show under
## the sluice between the gate board and the water. Once the story is complete
## for this character, a basket of flax offcuts stands on the bank at (14, 1).
## Everything follows the local character's own journal, so other characters
## see their own stage. Nothing here is solid or blocks a tile.

## Reed clumps on tile corners and the bank edge, never on a tile centre.
const CLUMPS: Array[Vector2] = [Vector2(11.56, 2.62), Vector2(12.5, 2.5), Vector2(13.5, 1.5), Vector2(14.3, 0.62)]
## Where the last thread points: into the water under the sluice.
const SLUICE_MOUTH := Vector2(15.0, 1.1)
const BASKET := Vector2(14.2, 0.55)
const EYES := Vector3(15.0, -0.085, 1.24)
## Server minutes of the night den clue: from 21:00 to 05:00.
const NIGHT := Vector2i(1260, 300)
const BLUE := Color("2b78a6")   # ClothierView's Kingfisher

var stage := ""
var minute := 720.0
var reeds: Node3D
var threads: Node3D
var basket: Node3D
var eyes: Node3D
var _time := 0.0


## The local character's stage from their "millrace" journal entry: "" when
## the server has no such story, "open" until the den is found, "found" until
## the reward is claimed, and "done" after (the server's "complete").
static func stage_of(q: Dictionary) -> String:
	if q.is_empty():
		return ""
	if q.get("status") == "complete":
		return "done"
	var objectives: Array = q.get("objectives", [])
	if objectives.size() >= 2:
		var den: Dictionary = objectives[1]
		if int(den.get("required", 0)) > 0 and int(den.get("current", 0)) >= int(den.required):
			return "found"
	return "open"


## True between 21:00 and 05:00 server time, when the den shows at night.
static func is_night(at_minute: float) -> bool:
	return at_minute >= NIGHT.x or at_minute < NIGHT.y


func build(height_at: Callable) -> void:
	name = "Millrace"
	var r := RandomNumberGenerator.new()
	r.seed = 1402
	var stems := Pbr.Batch.new()
	var snags := Pbr.Batch.new()
	var green := Pbr.plain(Color("6f7f45"), 0.7)
	var straw := Pbr.plain(Color("a39a62"), 0.8)
	var blue := Pbr.plain(BLUE, 0.5, 0.0, 0.45)   # bright against the stems
	for i in CLUMPS.size():
		var c: Vector2 = CLUMPS[i]
		var ahead: Vector2 = CLUMPS[i + 1] if i + 1 < CLUMPS.size() else SLUICE_MOUTH
		var toward := (ahead - c).normalized()
		var across := Vector2(-toward.y, toward.x)
		for k in 9:
			var a := r.randf() * TAU
			var p := c + Vector2(cos(a), sin(a)) * r.randf_range(0.02, 0.17)
			var tall := r.randf_range(0.7, 1.25)
			var ground := float(height_at.call(p.x, p.y))
			stems.cylinder(0.009, 0.003, tall, Vector3(p.x, ground + tall * 0.5 - 0.04, p.y), straw if k % 4 == 0 else green, Vector3(r.randf_range(-2, 2), r.randf() * 360.0, r.randf_range(-2, 2)), 4)
		# One thread caught straight across the clump, and its loose end trailing
		# on toward the next clump (the last one toward the sluice).
		var h := r.randf_range(0.45, 0.7)
		var base := Vector3(c.x, float(height_at.call(c.x, c.y)), c.y)
		var a0 := base + Vector3(-across.x * 0.16, h, -across.y * 0.16)
		var a1 := base + Vector3(across.x * 0.16, h + 0.08, across.y * 0.16)
		snags.beam(a0, a1, 0.011, blue)
		var tail := a1 + Vector3(toward.x * 0.28, -h * 0.5, toward.y * 0.28)
		snags.beam(a1, tail, 0.009, blue)
	reeds = Node3D.new()
	reeds.name = "Reeds"
	add_child(reeds)
	stems.commit(reeds, "Reeds", false)
	threads = Node3D.new()
	threads.name = "Threads"
	add_child(threads)
	snags.commit(threads, "Threads", false)
	basket = Node3D.new()
	basket.name = "Basket"
	add_child(basket)
	_build_basket(float(height_at.call(BASKET.x, BASKET.y)), r)
	eyes = Node3D.new()
	eyes.name = "Eyes"
	eyes.position = EYES
	add_child(eyes)
	var shine := Pbr.plain(Color("ffcf6e"), 0.2, 0.0, 3.5)
	for side: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.017
		ball.height = 0.034
		ball.radial_segments = 10
		ball.rings = 6
		eye.mesh = ball
		eye.material_override = shine
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.position = Vector3(side * 0.04, 0, 0)
		eyes.add_child(eye)
	apply("")


## A low wicker basket of flax offcuts with a few blue ends among them.
func _build_basket(ground: float, r: RandomNumberGenerator) -> void:
	var b := Pbr.Batch.new()
	var wicker := Pbr.material("bark", Color("b58b52"))
	var flax := Pbr.material("linen", Color("d8cdb4"))
	var blue := Pbr.material("linen", BLUE)
	var at := Vector3(BASKET.x, ground, BASKET.y)
	b.cylinder(0.13, 0.16, 0.16, at + Vector3(0, 0.08, 0), wicker, Vector3.ZERO, 14)
	b.cylinder(0.165, 0.165, 0.02, at + Vector3(0, 0.16, 0), wicker, Vector3.ZERO, 14)
	for k in 11:
		var a := r.randf() * TAU
		var p := at + Vector3(cos(a) * 0.08, 0.17, sin(a) * 0.08)
		var tip := p + Vector3(cos(a) * r.randf_range(0.04, 0.12), r.randf_range(0.02, 0.09), sin(a) * r.randf_range(0.04, 0.12))
		b.beam(p, tip, 0.012, blue if k % 4 == 0 else flax, 0.004)
	b.commit(basket, "Basket")


## Shows the stage for the local character's journal.
func apply(new_stage: String) -> void:
	stage = new_stage
	threads.visible = stage == "open" or stage == "found"
	basket.visible = stage == "done"
	_update_eyes()


func set_minute(at_minute: float) -> void:
	minute = fposmod(at_minute, 1440.0)
	_update_eyes()


## The eyes show by night until the den is found: a few seconds at a time,
## with a blink, then gone under the paddles.
func _update_eyes() -> void:
	var watching := fposmod(_time, 7.0) < 4.0 and fposmod(_time, 2.3) > 0.12
	eyes.visible = stage == "open" and is_night(minute) and watching


func _process(delta: float) -> void:
	_time += delta
	if stage == "open":
		_update_eyes()
