extends SceneTree
## Standalone import check for the shared surface library.

const SURFACES := [
	"grass", "earth", "cobble", "rock", "timber", "bark",
	"masonry", "plaster", "slate", "linen", "leather"
]


func _initialize() -> void:
	var valid := true
	for key in SURFACES:
		var material := load("res://assets/materials/%s.tres" % key) as StandardMaterial3D
		if not material or not material.normal_enabled or not material.uv1_triplanar:
			push_error("Invalid material preset: " + key)
			valid = false
			continue
		var maps := {
			"albedo": material.albedo_texture,
			"normal": material.normal_texture,
			"roughness": material.roughness_texture
		}
		var size := Vector2(1024, 1024)
		if key == "cobble":
			size.x = 512
		elif key == "masonry":
			size.y = 512
		for kind in maps:
			var tex: Texture2D = maps[kind]
			var expected := "res://assets/materials/%s/%s.jpg" % [key, kind]
			if not tex or tex.resource_path != expected or tex.get_size() != size:
				push_error("Missing or incorrect 1K texture: " + expected)
				valid = false
	if valid:
		print("Loaded %d materials and %d texture maps." % [SURFACES.size(), SURFACES.size() * 3])
	quit(0 if valid else 1)
