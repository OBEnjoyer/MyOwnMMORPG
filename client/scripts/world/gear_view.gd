class_name GearView
extends Node3D
## Worn gear on a villager, from the server's players[].gear (DEV-015).
## Cloth pieces retint the villager's own skinned surfaces so they fold with
## the body: the reed coat recolours the coat and collar, the wake cape the
## mantle, the fen boots the leather. Rigid pieces ride on bones: the toll
## amulet on the chest, kiln gloves on both wrists, and a hand item carried
## at the side, put away while a gathering tool is in use. Purely visual;
## the server owns what is worn.

## Surface retints per item: part -> [colour, fabric].
const RETINTS := {
	"reed_coat": {"Coat": ["7c8a4a", "cloth"], "Collar": ["cdbb7e", "cloth"], "Edge": ["b9a65c", "cloth"]},
	"wake_cape": {"Cape": ["2a5873", "cloth"]},
	"fen_boots": {"Hide": ["5a5236", "hide"], "Sole": ["2c2a1f", "hide"]},
}
const HAND_ITEMS := ["tidebrand", "reed_staff"]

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
		"toll_amulet":
			return _amulet()
		"dusk_circlet":
			return _circlet()
		"bracken_guard":
			return _guard()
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
