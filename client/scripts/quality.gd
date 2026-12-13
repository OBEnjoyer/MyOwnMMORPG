class_name Quality
extends RefCounted
## Scalable graphics presets. apply() reconfigures the world's environment,
## sun shadows, grass density and reach, forest shadows, rain, lamps and
## the 3D render scale. The chosen level is kept in user://graphics.cfg,
## apart from saves and credentials. --quality=low|medium|high|ultra
## overrides it for one run.

const LEVELS := ["low", "medium", "high", "ultra"]
const DEFAULT := "high"
const SETTINGS_PATH := "user://graphics.cfg"
const TITLES := {"low": "Low", "medium": "Medium", "high": "High", "ultra": "Ultra"}
const PRESETS := {
	"low": {"scale": 0.75, "msaa": 0, "ssao": false, "ssil": false, "volumetric": false, "glow": false,
		"shadow_size": 2048, "shadow_splits": 2, "shadow_distance": 35.0, "grass": 0.35, "grass_range": 0.55,
		"forest_shadows": false, "rain": 0.35, "lamps": false, "occlusion": true},
	"medium": {"scale": 0.9, "msaa": 0, "ssao": true, "ssil": false, "volumetric": true, "glow": true,
		"shadow_size": 4096, "shadow_splits": 4, "shadow_distance": 45.0, "grass": 0.65, "grass_range": 0.8,
		"forest_shadows": true, "rain": 0.6, "lamps": true, "occlusion": true},
	"high": {"scale": 1.0, "msaa": 0, "ssao": true, "ssil": true, "volumetric": true, "glow": true,
		"shadow_size": 4096, "shadow_splits": 4, "shadow_distance": 60.0, "grass": 1.0, "grass_range": 1.0,
		"forest_shadows": true, "rain": 1.0, "lamps": true, "occlusion": true},
	"ultra": {"scale": 1.0, "msaa": 2, "ssao": true, "ssil": true, "volumetric": true, "glow": true,
		"shadow_size": 8192, "shadow_splits": 4, "shadow_distance": 80.0, "grass": 1.0, "grass_range": 1.35,
		"forest_shadows": true, "rain": 1.0, "lamps": true, "occlusion": true},
}


static func valid(level: String) -> bool:
	return level in LEVELS


static func next(level: String) -> String:
	return LEVELS[(LEVELS.find(level) + 1) % LEVELS.size()]


## The level for this run: a valid --quality argument, else the saved one.
static func chosen(args: PackedStringArray = OS.get_cmdline_user_args()) -> String:
	for raw: String in args:
		if raw.begins_with("--quality="):
			var v := raw.substr(10)
			if valid(v):
				return v
	return load_level()


static func load_level(path: String = SETTINGS_PATH) -> String:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return DEFAULT
	var v := str(cf.get_value("graphics", "quality", DEFAULT))
	return v if valid(v) else DEFAULT


static func save_level(level: String, path: String = SETTINGS_PATH) -> bool:
	if not valid(level):
		return false
	var cf := ConfigFile.new()
	cf.load(path)
	cf.set_value("graphics", "quality", level)
	return cf.save(path) == OK


## Applies a preset and returns the settings used.
static func apply(level: String, world: WorldBuilder, vp: Viewport) -> Dictionary:
	if not valid(level):
		level = DEFAULT
	var p: Dictionary = PRESETS[level]
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if float(p.scale) < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(p.scale)
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][[0, 2, 4].find(int(p.msaa))]
	RenderingServer.directional_shadow_atlas_set_size(int(p.shadow_size), true)
	var atmo := world.atmosphere
	if atmo != null and atmo.env != null:
		var env := atmo.env
		env.ssao_enabled = p.ssao
		env.ssil_enabled = p.ssil
		env.volumetric_fog_enabled = p.volumetric
		env.glow_enabled = p.glow
		atmo.rain_scale = float(p.rain)
		atmo.lamps_enabled = p.lamps
		for l: DirectionalLight3D in [atmo.sun, atmo.moon]:
			l.directional_shadow_max_distance = float(p.shadow_distance)
			l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(p.shadow_splits) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var grass := world.get_node_or_null("Grass")
	if grass != null:
		for c in grass.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			if not mmi.has_meta("base_range"):
				mmi.set_meta("base_range", mmi.visibility_range_end)
			mmi.visibility_range_end = float(mmi.get_meta("base_range")) * float(p.grass_range)
			var n := mmi.multimesh.instance_count
			mmi.multimesh.visible_instance_count = -1 if float(p.grass) >= 1.0 else maxi(int(n * float(p.grass)), 1)
	var forest := world.get_node_or_null("Forest")
	if forest != null:
		for c in forest.get_children():
			var g := c as GeometryInstance3D
			if g == null:
				continue
			if not g.has_meta("base_shadow"):
				g.set_meta("base_shadow", g.cast_shadow)
			g.cast_shadow = g.get_meta("base_shadow") if p.forest_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if world.occlusion != null:
		world.occlusion.set_process(p.occlusion)
	var out := p.duplicate()
	out.level = level
	return out
