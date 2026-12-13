class_name GearView
extends Node3D
## Worn gear on a villager, from the server's players[].gear (DEV-015).
## Cloth pieces retint the villager's own skinned surfaces so they fold with
## the body: the reed coat recolours the coat and collar, the wake cape and
## chime mantle the mantle, the fen boots the leather. The chime mantle also
## hangs a bellglass hem skinned to the same bones. Rigid pieces ride on bones: the toll
## amulet on the chest, kiln gloves on both wrists, and a hand item carried
## at the side, put away while a gathering tool is in use. DEV-038 pieces from
## rare drops: the moon pendant, pearl gloves, briar boots and starfall cape.
## Purely visual; the server owns what is worn.

## Surface retints per item: part -> [colour, fabric].
const RETINTS := {
	"reed_coat": {"Coat": ["7c8a4a", "cloth"], "Collar": ["cdbb7e", "cloth"], "Edge": ["b9a65c", "cloth"]},
	"wake_cape": {"Cape": ["2a5873", "cloth"]},
	"chime_mantle": {"Cape": ["2c2b66", "cloth"]},   # deep indigo; its hem is built in _mantle_hem
	"fen_boots": {"Hide": ["5a5236", "hide"], "Sole": ["2c2a1f", "hide"]},
	"briar_boots": {"Hide": ["4a2c22", "hide"], "Sole": ["1d1511", "hide"]},   # DEV-038: bog-oak dark; bark bands in _briar_band
	"star_cape": {"Cape": ["1b2246", "cloth"]},   # night blue; star opal specks in _star_cape
}
const HAND_ITEMS := ["tidebrand", "reed_staff", "rain_staff"]

var worn := {}            # server slot -> item id, as last applied
var _view: Node3D
var _rig: Skeleton3D
var _body: MeshInstance3D
var _base := {}           # surface index -> material before any retint
var _pieces := {}         # item id -> Node3D on a bone


## Attaches to a CharacterView (call after its setup).
func attach(view: Node3D) -> void:
	_view = view
	name = "Gear"
	view.add_child(self)
	var rigs := view.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return
	_rig = rigs[0]
	var meshes := _rig.find_children("*", "MeshInstance3D", true, false)
	if not meshes.is_empty():
		_body = meshes[0]
		for i in _body.mesh.get_surface_count():
			_base[i] = _body.get_surface_override_material(i)


## Re-reads the villager's own materials after CharacterView re-dresses the
## body (a new dye), then lays the worn gear back over them. Worn cloth wins
## on the parts it covers; uncovered parts and later removals show the dye.
func rebase() -> void:
	if _body == null:
		return
	for i in _body.mesh.get_surface_count():
		_base[i] = _body.get_surface_override_material(i)
	_retint()


## Applies a gear map {slot: item}; empty strings are unworn slots.
func apply(gear: Dictionary) -> void:
	var next := {}
	for slot: Variant in gear:
		if str(gear[slot]) != "":
			next[str(slot)] = str(gear[slot])
	if next == worn:
		return
	worn = next
	_retint()
	var items := worn.values()
	for id: String in _pieces.keys():
		if not items.has(id):
			_pieces[id].queue_free()
			_pieces.erase(id)
	for id: String in items:
		if not _pieces.has(id) and _rig != null:
			var piece := _build(id)
			if piece != null:
				_pieces[id] = piece


## Item ids currently shown as rigid pieces (tests, diagnostics).
func pieces() -> Array:
	return _pieces.keys()


## Colour of a body part after retinting, or null when the part is absent.
func part_color(part: String) -> Variant:
	if _body == null:
		return null
	for i in _body.mesh.get_surface_count():
		if _body.mesh.surface_get_material(i).resource_name == part:
			var mat := _body.get_surface_override_material(i) as StandardMaterial3D
			return mat.albedo_color if mat != null else null
	return null


func _process(_delta: float) -> void:
	if _view == null:
		return
	var busy: bool = _view.get("action") == "gather" and not _view.call("is_moving")
	var held := ""
	for id: String in HAND_ITEMS:
		if _pieces.has(id):
			_pieces[id].visible = not busy
			held = id
	if _view.get("carry") != held:
		_view.set("carry", held)   # CharacterView poses the arm for what is held
	var rain: Node3D = _pieces.get("rain_staff")
	if rain != null and rain.visible:   # the chimes hang plumb and sway a little
		var clock := Time.get_ticks_msec() * 0.001
		for k in 3:
			var chime: Node3D = rain.get_node("Holder/Crown/Chime%d" % k)
			var swing := 0.12 * sin(clock * (2.1 + 0.37 * k))
			chime.global_basis = Basis(Vector3.RIGHT, -PI * 0.5 + swing).rotated(Vector3.UP, rain.global_rotation.y)
	var guard: Node3D = _pieces.get("bracken_guard")
	if guard != null:
		guard.visible = not busy   # slung away while both hands work
	if _view.get("shield") != (guard != null and not busy):
		_view.set("shield", guard != null and not busy)


func _retint() -> void:
	if _body == null:
		return
	var tints := {}
	for id: String in worn.values():
		tints.merge(RETINTS.get(id, {}), true)
	for i in _body.mesh.get_surface_count():
		var part := _body.mesh.surface_get_material(i).resource_name
		if tints.has(part):
			var spec: Array = tints[part]
			var fabric: StandardMaterial3D = CharacterView.CLOTH if spec[1] == "cloth" else CharacterView.HIDE
			_body.set_surface_override_material(i, CharacterView._material(part, Color(spec[0]), fabric))
		else:
			_body.set_surface_override_material(i, _base.get(i))


func _bone(bone: String) -> BoneAttachment3D:
	var mount := BoneAttachment3D.new()
	mount.bone_name = bone
	_rig.add_child(mount)
	return mount


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.rotation = rot
	parent.add_child(m)
	return m


func _build(id: String) -> Node3D:
	match id:
		"tidebrand":
			return _blade()
		"reed_staff":
			return _staff()
		"rain_staff":
			return _rain_staff()
		"toll_amulet":
			return _amulet()
		"dusk_circlet":
			return _circlet()
		"bracken_guard":
			return _guard()
		"chime_mantle":
			return _mantle_hem()
		"moon_pendant":
			return _moon_pendant()
		"star_cape":
			return _star_cape()
		"pearl_gloves":
			return _pair("PearlGloves", ["WristR", "WristL"], "Pearl", _pearl_glove)
		"briar_boots":
			return _pair("BriarBoots", ["KneeR", "KneeL"], "Briar", _briar_band)
		"kiln_gloves":
			var pair := Node3D.new()
			pair.name = "KilnGloves"
			add_child(pair)
			for side: String in ["WristR", "WristL"]:
				var mount := _bone(side)
				mount.name = "Glove" + side.right(1)
				_glove(mount)
				pair.set_meta(side, mount)
			pair.tree_exiting.connect(func() -> void:
				for side: String in ["WristR", "WristL"]:
					var mount: Node = pair.get_meta(side)
					if is_instance_valid(mount):
						mount.queue_free()
			)
			return pair
	return null


## A curved single-edged blade with a brass guard, carried point down.
func _blade() -> Node3D:
	var mount := _bone("WristR")
	mount.name = "Tidebrand"
	var steel := CharacterView._material("Steel", Color("b9c6cc"))
	var brass := CharacterView._material("Brass", Color("e6b36c"))
	var grip := CharacterView._material("Hide", Color("3d5f6e"), CharacterView.HIDE)
	var holder := Node3D.new()
	holder.position = Vector3(0.017, -0.087, 0.012)
	mount.add_child(holder)
	var handle := CylinderMesh.new()
	handle.top_radius = 0.016
	handle.bottom_radius = 0.018
	handle.height = 0.13
	handle.radial_segments = 10
	_mesh(holder, handle, grip, Vector3(0, 0.02, 0))
	var guard := BoxMesh.new()
	guard.size = Vector3(0.11, 0.018, 0.03)
	_mesh(holder, guard, brass, Vector3(0, -0.055, 0))
	var blade := PrismMesh.new()   # a long wedge: spine on one side, edge on the other
	blade.size = Vector3(0.05, 0.6, 0.012)   # width, length, thickness; apex = point
	blade.left_to_right = 0.0
	_mesh(holder, blade, steel, Vector3(0, -0.36, 0.006), Vector3(0, 0, PI))
	return mount


## The reedglass staff, gripped across the fist (bone Z) so a forward forearm
## holds it upright like a walking staff, its foot near the ground.
func _staff() -> Node3D:
	var mount := _bone("WristR")
	mount.name = "ReedStaff"
	var holder := Node3D.new()
	holder.position = Vector3(0.017, -0.087, 0.012)
	mount.add_child(holder)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.014
	shaft.bottom_radius = 0.018
	shaft.height = 1.7
	shaft.radial_segments = 10
	_mesh(holder, shaft, CharacterView._material("Handle", Color("7a5236")), Vector3(0, 0, -0.15), Vector3(PI * 0.5, 0, 0))
	var orb := SphereMesh.new()
	orb.radius = 0.045
	orb.height = 0.09
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.72, 0.86, 1.0, 0.75)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.emission_enabled = true
	glass.emission = Color(0.55, 0.75, 1.0)
	glass.emission_energy_multiplier = 0.6
	glass.roughness = 0.1
	_mesh(holder, orb, glass, Vector3(0, 0, 0.74))   # the head of the staff
	return mount


## DEV-034: the Rainchord staff, a slender dark-stained shaft carried on the
## shoulder, gripped low so most of it rises behind. Its crown is an open
## crook hung with three bellglass chime rods on fine wire. Built along the
## fist axis (bone Z) like the reed staff: the foot at -RAIN_GRIP, the crown
## at RAIN_LENGTH - RAIN_GRIP.
const RAIN_LENGTH := 1.55
const RAIN_GRIP := 0.38


func _rain_staff() -> Node3D:
	var mount := _bone("WristR")
	mount.name = "RainStaff"
	var holder := Node3D.new()
	holder.name = "Holder"
	holder.position = Vector3(0.017, -0.087, 0.012)
	mount.add_child(holder)
	var wood := CharacterView._material("Stain", Color("3a2c3c"))
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.012
	shaft.bottom_radius = 0.017
	shaft.height = RAIN_LENGTH
	shaft.radial_segments = 10
	_mesh(holder, shaft, wood, Vector3(0, 0, RAIN_LENGTH * 0.5 - RAIN_GRIP), Vector3(PI * 0.5, 0, 0))
	var wrap := CylinderMesh.new()   # a silver-wire grip
	wrap.top_radius = 0.02
	wrap.bottom_radius = 0.02
	wrap.height = 0.16
	wrap.radial_segments = 10
	_mesh(holder, wrap, _silver(), Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
	var crown := Node3D.new()
	crown.name = "Crown"
	crown.position = Vector3(0, 0, RAIN_LENGTH - RAIN_GRIP)
	holder.add_child(crown)
	var crook := TorusMesh.new()   # the open hook the chimes hang from
	crook.inner_radius = 0.07
	crook.outer_radius = 0.085
	crook.rings = 20
	crook.ring_segments = 6
	_mesh(crown, crook, wood, Vector3(0.075, 0, 0), Vector3(0, 0, PI * 0.5))
	for k in 3:
		var rod := CylinderMesh.new()
		rod.top_radius = 0.008
		rod.bottom_radius = 0.008
		rod.height = 0.1 + 0.035 * k
		rod.radial_segments = 6
		var hang := Node3D.new()   # a pivot at the crook so the chime swings
		hang.name = "Chime%d" % k
		hang.position = Vector3(0.04 + 0.05 * k, 0, 0.08)
		crown.add_child(hang)
		_mesh(hang, rod, _bellglass(), Vector3(0, 0, -0.03 - rod.height * 0.5), Vector3(PI * 0.5, 0, 0))
	return mount

## A hexagonal brass token on a cord, resting on the chest.
func _amulet() -> Node3D:
	var mount := _bone("Chest")
	mount.name = "TollAmulet"
	var token := CylinderMesh.new()
	token.top_radius = 0.032
	token.bottom_radius = 0.032
	token.height = 0.009
	token.radial_segments = 6
	_mesh(mount, token, CharacterView._material("Brass", Color("d9a441")), Vector3(0, 0.2, 0.15), Vector3(PI * 0.5, 0, 0))
	var inset := SphereMesh.new()
	inset.radius = 0.012
	inset.height = 0.012
	_mesh(mount, inset, CharacterView._material("Enamel", Color("5fb8a8")), Vector3(0, 0.2, 0.156))
	var cord := TorusMesh.new()
	cord.inner_radius = 0.105
	cord.outer_radius = 0.112
	cord.rings = 24
	cord.ring_segments = 4
	_mesh(mount, cord, CharacterView._material("Hide", Color("6e4a31"), CharacterView.HIDE), Vector3(0, 0.27, 0.03), Vector3(-0.35, 0, 0))
	return mount


## A slim engraved band across the brow with a sunstone at the front and
## veil-scale inlays, sitting over the hair and tipped a little forward.
func _circlet() -> Node3D:
	var mount := _bone("Head")
	mount.name = "DuskCirclet"
	var holder := Node3D.new()
	holder.position = Vector3(0, 0.19, -0.025)
	holder.rotation.x = 0.2
	holder.scale = Vector3(1.0, 1.0, 1.3)
	mount.add_child(holder)
	var band := TorusMesh.new()
	band.inner_radius = 0.111
	band.outer_radius = 0.119
	band.rings = 40
	band.ring_segments = 6
	var silver := CharacterView._material("Brass", Color("c9b07a"))
	_mesh(holder, band, silver, Vector3.ZERO)
	var inlay := CharacterView._material("Enamel", Color("2e3a6e"))
	for k in 4:
		var a := PI * 0.5 + (k - 1.5) * 0.42   # around the front of the band
		var dot := SphereMesh.new()
		dot.radius = 0.007
		dot.height = 0.014
		_mesh(holder, dot, inlay, Vector3(cos(a) * 0.119, 0, sin(a) * 0.119))
	var stone := SphereMesh.new()
	stone.radius = 0.016
	stone.height = 0.026
	stone.radial_segments = 8
	stone.rings = 4
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color("f0a53a")
	amber.roughness = 0.15
	amber.emission_enabled = true
	amber.emission = Color("ff9a2e")
	amber.emission_energy_multiplier = 0.5
	_mesh(holder, stone, amber, Vector3(0, 0.004, 0.121))
	return mount


## A round buckler of rowan planks with an iron boss, its rim bound in
## heather cord, strapped to the outside of the left forearm.
func _guard() -> Node3D:
	var mount := _bone("ElbowL")
	mount.name = "BrackenGuard"
	var holder := Node3D.new()
	holder.position = Vector3(0.055, -0.13, 0.0)
	mount.add_child(holder)
	var wood := CharacterView._material("Handle", Color("b08a5c"))
	var dark := CharacterView._material("Strap", Color("5e4a2e"), CharacterView.HIDE)
	var face := CylinderMesh.new()
	face.top_radius = 0.2
	face.bottom_radius = 0.2
	face.height = 0.022
	face.radial_segments = 28
	_mesh(holder, face, wood, Vector3(0.012, 0, 0), Vector3(0, 0, PI * 0.5))
	for k in 3:   # plank seams
		var seam := BoxMesh.new()
		seam.size = Vector3(0.004, 0.006, 0.39 - absf(k - 1) * 0.08)
		_mesh(holder, seam, dark, Vector3(0.024, (k - 1) * 0.1 + 0.05, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.19
	rim.outer_radius = 0.208
	rim.rings = 36
	rim.ring_segments = 6
	_mesh(holder, rim, CharacterView._material("Cloth", Color("7c5c8e"), CharacterView.CLOTH), Vector3(0.012, 0, 0), Vector3(0, 0, PI * 0.5))
	var boss := SphereMesh.new()
	boss.radius = 0.055
	boss.height = 0.055
	_mesh(holder, boss, CharacterView._material("Iron", Color("8d969c")), Vector3(0.024, 0, 0))
	for k in 2:   # straps around the forearm
		var strap := BoxMesh.new()
		strap.size = Vector3(0.05, 0.022, 0.1)
		_mesh(holder, strap, dark, Vector3(-0.02, -0.05 + k * 0.1, 0))
	return mount


## A heavy work glove over the hand with a scorched cuff.
func _glove(mount: Node3D) -> void:
	var hand := CapsuleMesh.new()
	hand.radius = 0.042
	hand.height = 0.15
	_mesh(mount, hand, CharacterView._material("Hide", Color("a8743f"), CharacterView.HIDE), Vector3(0.01, -0.07, 0.01))
	var cuff := CylinderMesh.new()
	cuff.top_radius = 0.048
	cuff.bottom_radius = 0.05
	cuff.height = 0.05
	cuff.radial_segments = 12
	_mesh(mount, cuff, CharacterView._material("Strap", Color("6e4a31"), CharacterView.HIDE), Vector3(0, 0.0, 0))


## DEV-033: the chime mantle's hem, skinned to the villager's own cape so it
## sways with it. Along every open bottom edge of the cape surface hangs a
## small bellglass scallop, and just above runs pale silver stitching.
func _mantle_hem() -> Node3D:
	if _body == null:
		return null
	var cape := -1
	for i in _body.mesh.get_surface_count():
		if _body.mesh.surface_get_material(i).resource_name == "Cape":
			cape = i
	if cape < 0:
		return null
	var a := _body.mesh.surface_get_arrays(cape)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / verts.size()
	var hem := hem_edges(verts, a[Mesh.ARRAY_INDEX])
	var glass := ArrayMeshBuilder.new(per)
	var stitch := ArrayMeshBuilder.new(per)
	for e: Vector2i in hem:
		var p := verts[e.x]
		var q := verts[e.y]
		var out := (normals[e.x] + normals[e.y]).normalized()
		var skin := [bones.slice(e.x * per, e.x * per + per), weights.slice(e.x * per, e.x * per + per)]
		var skin_q := [bones.slice(e.y * per, e.y * per + per), weights.slice(e.y * per, e.y * per + per)]
		var lift := out * 0.006
		# a cup of glass hanging below the edge: a fan from its midpoint
		var mid := (p + q) * 0.5 + lift
		var steps := 6
		for k in steps:
			var t0 := float(k) / steps
			var t1 := float(k + 1) / steps
			var r0 := p.lerp(q, t0) + lift + Vector3.DOWN * sin(t0 * PI) * SCALLOP_DEPTH
			var r1 := p.lerp(q, t1) + lift + Vector3.DOWN * sin(t1 * PI) * SCALLOP_DEPTH
			var s0: Array = skin if t0 < 0.5 else skin_q
			var s1: Array = skin if t1 < 0.5 else skin_q
			glass.tri([mid, r0, r1], [out, out, out], [skin, s0, s1])
		# silver stitching: a thin band a little above the edge
		var up := Vector3.UP * STITCH_HEIGHT
		var band := Vector3.UP * STITCH_WIDTH
		var pa := p + up + lift * 1.3
		var qa := q + up + lift * 1.3
		stitch.tri([pa, qa, qa + band], [out, out, out], [skin, skin_q, skin_q])
		stitch.tri([pa, qa + band, pa + band], [out, out, out], [skin, skin_q, skin])
	var holder := Node3D.new()
	holder.name = "ChimeHem"
	_rig.add_child(holder)
	for part: Array in [[glass, _bellglass(), "Scallops"], [stitch, _silver(), "Stitching"]]:
		var mi := MeshInstance3D.new()
		mi.name = part[2]
		mi.mesh = (part[0] as ArrayMeshBuilder).commit()
		mi.material_override = part[1]
		mi.skin = _body.skin
		holder.add_child(mi)
		mi.skeleton = mi.get_path_to(_rig)
	return holder


const SCALLOP_DEPTH := 0.026   # how far each glass scallop hangs below the hem
const STITCH_HEIGHT := 0.018
const STITCH_WIDTH := 0.009   # wide enough to read without shimmering on Low


## The hem of a surface, as vertex index pairs: of the loops of open border
## (edges used by a single triangle), the lowest on average that is longer
## than 0.4 m. The villager's cape is a shoulder mantle, so this is the ring
## around the shoulders rather than the collar. Vertices duplicated at UV
## seams are welded by position first so seams do not count as borders.
static func hem_edges(verts: PackedVector3Array, index: PackedInt32Array) -> Array[Vector2i]:
	var weld := {}
	var canon := PackedInt32Array()
	canon.resize(verts.size())
	for i in verts.size():
		var key := Vector3i((verts[i] * 2000.0).round())
		if not weld.has(key):
			weld[key] = i
		canon[i] = weld[key]
	var uses := {}
	for k in range(0, index.size(), 3):
		for j in 3:
			var x := canon[index[k + j]]
			var y := canon[index[k + (j + 1) % 3]]
			var key := Vector2i(mini(x, y), maxi(x, y))
			uses[key] = uses.get(key, 0) + 1
	var root := {}   # union-find over the open border's welded vertices
	var open: Array[Vector2i] = []
	for key: Vector2i in uses:
		if uses[key] == 1:
			open.append(key)
			root[_find(root, key.x)] = _find(root, key.y)
	var loops := {}   # root -> [edges, length, height sum]
	for e: Vector2i in open:
		var r: int = _find(root, e.x)
		if not loops.has(r):
			loops[r] = [[] as Array[Vector2i], 0.0, 0.0]
		var reach := verts[e.x].distance_to(verts[e.y])
		loops[r][0].append(e)
		loops[r][1] += reach
		loops[r][2] += (verts[e.x].y + verts[e.y].y) * 0.5 * reach
	var best: Array[Vector2i] = []
	var lowest := INF
	for r: int in loops:
		var l: Array = loops[r]
		if l[1] > 0.4 and l[2] / l[1] < lowest:
			lowest = l[2] / l[1]
			best = l[0]
	return best


static func _find(root: Dictionary, i: int) -> int:
	while root.has(i) and root[i] != i:
		i = root[i]
	return i


static var _glass_mat: StandardMaterial3D
static var _silver_mat: StandardMaterial3D


static func _bellglass() -> StandardMaterial3D:
	if _glass_mat != null:
		return _glass_mat
	var m := StandardMaterial3D.new()
	m.resource_name = "Bellglass"
	m.albedo_color = Color("bfe6ff")
	m.emission_enabled = true
	m.emission = Color("8fcfff")
	m.emission_energy_multiplier = 0.9
	m.roughness = 0.1
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass_mat = m
	return m


static func _silver() -> StandardMaterial3D:
	if _silver_mat == null:
		_silver_mat = StandardMaterial3D.new()
		_silver_mat.resource_name = "Silver"
		_silver_mat.albedo_color = Color("d9dee6")
		_silver_mat.metallic = 0.6
		_silver_mat.roughness = 0.48   # a soft thread sheen, not a sparkling wire
	return _silver_mat


## Collects skinned triangles: positions, normals and per-vertex
## [bones, weights] with `per` influences each.
class ArrayMeshBuilder:
	var per: int
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()

	func _init(influences: int) -> void:
		per = influences

	## One triangle, wound so its front face (clockwise, as Godot draws it)
	## looks along the given normals.
	func tri(p: Array, n: Array, skin: Array) -> void:
		var order := [0, 1, 2]
		if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(n[0]) > 0.0:
			order = [0, 2, 1]
		for k: int in order:
			pos.append(p[k])
			nor.append(n[k])
			bones.append_array(skin[k][0])
			weights.append_array(skin[k][1])

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nor
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		var mesh := ArrayMesh.new()
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		if not pos.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		return mesh


# --- DEV-038: equipment made from each creature's rare drop ---------------------

## Night pearl: a deep blue-black pearl with a soft sheen.
static func _night_pearl() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "NightPearl"
	m.albedo_color = Color("2b3150")
	m.metallic = 0.35
	m.roughness = 0.14
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.8
	return m


## Moon glass and star opal: pale, faintly lit stones.
static func _glow_stone(stone: String, albedo: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = stone
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = energy
	m.roughness = 0.12
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A flat crescent, horns up, in the XY plane: the outer arc of radius r and
## an inner arc through the same tips, `thick` deep along Z.
static func crescent_mesh(r: float, thick: float, segments := 18) -> ArrayMesh:
	const TIP := 0.62   # radians either side of straight up where the horns end
	var a0 := PI * 0.5 + TIP
	var a1 := PI * 2.5 - TIP
	var tip := Vector2(cos(a0), sin(a0)) * r
	var c := Vector2(0, r * 0.42)   # inner circle centre: above, so the horns point up
	var ri := c.distance_to(tip)
	var b0 := (tip - c).angle()
	var b1 := (Vector2(-tip.x, tip.y) - c).angle()
	if b1 < b0:
		b1 += TAU   # through the bottom, like the outer arc
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, face))
		for k in segments:
			var pts: Array[Vector3] = []
			for j in [k, k + 1]:
				var t := float(j) / segments
				var o := Vector2.from_angle(lerpf(a0, a1, t)) * r
				var i := c + Vector2.from_angle(lerpf(b0, b1, t)) * ri
				pts.append(Vector3(o.x, o.y, face * thick * 0.5))
				pts.append(Vector3(i.x, i.y, face * thick * 0.5))
			for tri: Array in [[pts[0], pts[2], pts[1]], [pts[1], pts[2], pts[3]]]:
				if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).length_squared() < 1e-14:
					continue   # the horn tips, where both arcs meet
				if face > 0.0:
					tri.reverse()   # clockwise seen from the side it faces
				for p: Vector3 in tri:
					st.add_vertex(p)
	return st.commit()


const PENDANT_AT := Vector3(0, 0.17, 0.202)   # just proud of the coat front (z 0.19 there)


## Moon pendant: a crescent of moon glass in a silver bezel on a fine chain,
## lower on the chest than the toll amulet's cord.
func _moon_pendant() -> Node3D:
	var mount := _bone("Chest")
	mount.name = "MoonPendant"
	var holder := Node3D.new()
	holder.name = "Crescent"
	holder.position = PENDANT_AT
	mount.add_child(holder)
	_mesh(holder, crescent_mesh(0.034, 0.006), _glow_stone("MoonGlass", Color("d6e6ff"), Color("9fc2ff"), 0.7), Vector3.ZERO)
	var bezel := crescent_mesh(0.038, 0.004)
	_mesh(holder, bezel, _silver(), Vector3(0, 0, -0.002))
	var bail := TorusMesh.new()
	bail.inner_radius = 0.006
	bail.outer_radius = 0.009
	bail.rings = 12
	bail.ring_segments = 4
	_mesh(holder, bail, _silver(), Vector3(0, 0.043, 0), Vector3(0, PI * 0.5, 0))
	# a fine chain tipped down at the front to meet the bail, passing under
	# the collar behind the neck
	const CHAIN_R := 0.11
	const TIP := 0.5
	var front := PENDANT_AT + Vector3(0, 0.043, 0)
	var chain := TorusMesh.new()
	chain.inner_radius = CHAIN_R - 0.0015
	chain.outer_radius = CHAIN_R + 0.0015
	chain.rings = 40
	chain.ring_segments = 4
	_mesh(mount, chain, _silver(), front + Vector3(0, CHAIN_R * sin(TIP), -CHAIN_R * cos(TIP)), Vector3(TIP, 0, 0))
	return mount


## Pearl gloves: close-fitting pale cloth over the hand, a silver cuff and a
## night pearl set into each cuff.
func _pearl_glove(mount: Node3D) -> void:
	var hand := CapsuleMesh.new()
	hand.radius = 0.037
	hand.height = 0.14
	_mesh(mount, hand, CharacterView._material("Cloth", Color("cfc8dc"), CharacterView.CLOTH), Vector3(0.01, -0.07, 0.01))
	var cuff := CylinderMesh.new()
	cuff.top_radius = 0.043
	cuff.bottom_radius = 0.044
	cuff.height = 0.022
	cuff.radial_segments = 14
	_mesh(mount, cuff, _silver(), Vector3(0, 0.005, 0))
	var pearl := SphereMesh.new()
	pearl.radius = 0.012
	pearl.height = 0.024
	_mesh(mount, pearl, _night_pearl(), Vector3(0, 0.005, 0.046))


## Briar boots: bands of heartwood bark round each boot top, set with small
## thorns, over leather darkened like bog oak (RETINTS).
## [drop below the knee joint, radius]: one round the boot cuff (8.5 cm at
## 0.29 m up) and one round the shin below it (6.3 cm).
const BRIAR_BANDS := [[0.205, 0.095], [0.268, 0.072]]


func _briar_band(mount: Node3D) -> void:
	var bark := CharacterView._material("Bark", Color("5b3424"), CharacterView.HIDE)
	for spec: Array in BRIAR_BANDS:
		var band := TorusMesh.new()
		band.inner_radius = float(spec[1]) - 0.006
		band.outer_radius = float(spec[1]) + 0.007
		band.rings = 22
		band.ring_segments = 6
		_mesh(mount, band, bark, Vector3(0, -float(spec[0]), -0.012))
	var at := Vector3(0, -float(BRIAR_BANDS[0][0]), -0.012)
	var radius: float = BRIAR_BANDS[0][1]
	var thorn := CylinderMesh.new()
	thorn.top_radius = 0.0
	thorn.bottom_radius = 0.006
	thorn.height = 0.022
	thorn.radial_segments = 5
	var ivory := CharacterView._material("Thorn", Color("d8c9a4"), CharacterView.HIDE)
	for k in 7:
		var a := TAU * k / 7.0 + 0.3
		var out := Vector3(sin(a), 0, cos(a))
		var p := at + Vector3(0, 0.008 if k % 2 == 0 else -0.008, 0) + out * (radius + 0.013)
		var m := _mesh(mount, thorn, ivory, p)
		m.basis = Basis(Quaternion(Vector3.UP, (out + Vector3.UP * 0.35).normalized()))


## Starfall cape: specks of star opal scattered over the villager's own cape
## surface and skinned to it, so they sway with the cloth; RETINTS darkens
## the cape to a night blue.
const STAR_COUNT := 64
const STAR_SIZE := 0.016


func _star_cape() -> Node3D:
	if _body == null:
		return null
	var cape := -1
	for i in _body.mesh.get_surface_count():
		if _body.mesh.surface_get_material(i).resource_name == "Cape":
			cape = i
	if cape < 0:
		return null
	var a := _body.mesh.surface_get_arrays(cape)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var per := bones.size() / verts.size()
	var tris := index.size() / 3
	var stride := maxi(1, tris / STAR_COUNT)
	var stars := ArrayMeshBuilder.new(per)
	for t in range(stride / 2, tris, stride):
		var i0 := index[t * 3]
		var p0 := verts[i0]
		var p1 := verts[index[t * 3 + 1]]
		var p2 := verts[index[t * 3 + 2]]
		var n := normals[i0].normalized()
		var c := (p0 + p1 + p2) / 3.0 + n * 0.005
		var skin := [bones.slice(i0 * per, i0 * per + per), weights.slice(i0 * per, i0 * per + per)]
		var u := (p1 - p0).normalized()
		var v := n.cross(u).normalized()
		var size := STAR_SIZE * (0.7 + 0.6 * float((t * 37) % 11) / 10.0)
		for dir: Vector3 in [u, v, -u, -v]:   # a four-pointed glint
			var side := n.cross(dir) * size * 0.22
			stars.tri([c + side, c + dir * size, c - side], [n, n, n], [skin, skin, skin])
	var holder := Node3D.new()
	holder.name = "StarField"
	_rig.add_child(holder)
	var mi := MeshInstance3D.new()
	mi.name = "Stars"
	mi.mesh = stars.commit()
	mi.material_override = _glow_stone("StarOpal", Color("f4ecff"), Color("cdb8ff"), 1.1)
	mi.skin = _body.skin
	holder.add_child(mi)
	mi.skeleton = mi.get_path_to(_rig)
	return holder


## A pair of pieces on matching bones, removed together.
func _pair(node_name: String, bones: Array, prefix: String, build: Callable) -> Node3D:
	var pair := Node3D.new()
	pair.name = node_name
	add_child(pair)
	for bone: String in bones:
		var mount := _bone(bone)
		mount.name = prefix + bone.right(1)
		build.call(mount)
		pair.set_meta(bone, mount)
	pair.tree_exiting.connect(func() -> void:
		for bone: String in bones:
			var mount: Node = pair.get_meta(bone)
			if is_instance_valid(mount):
				mount.queue_free()
	)
	return pair
