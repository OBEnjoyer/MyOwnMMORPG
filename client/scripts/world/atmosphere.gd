class_name Atmosphere
extends Node3D
## Sky, sun, moon, fog, rain and night lighting for Bellwater, driven by the
## authoritative server clock: state.world = {minute in [0,1440), day_seconds
## (real seconds per game day), weather: clear|cloudy|rain|mist}. Between
## snapshots the clock advances locally at the server rate and eases back
## onto each snapshot, so every client shows the same hour and weather.
## Without world data (older servers, offline tests) time holds at DEFAULT_MINUTE.

const DAY_MINUTES := 1440.0
const DEFAULT_MINUTE := 630.0
const SUNRISE := 360.0
const SUNSET := 1080.0
const WEATHERS := {
	"clear": {"cover": 0.4, "dark": 0.0, "fog": 0.0035, "vol": 0.005, "rain": 0.0, "sun": 1.0, "drift": 0.004},
	"cloudy": {"cover": 0.74, "dark": 0.35, "fog": 0.0055, "vol": 0.009, "rain": 0.0, "sun": 0.45, "drift": 0.007},
	"rain": {"cover": 0.93, "dark": 0.72, "fog": 0.011, "vol": 0.016, "rain": 1.0, "sun": 0.18, "drift": 0.011},
	"mist": {"cover": 0.58, "dark": 0.2, "fog": 0.028, "vol": 0.04, "rain": 0.0, "sun": 0.5, "drift": 0.003},
}
const LIT_GLASS := Color(1.0, 0.72, 0.38)
## Night fill so the darkest hour (cloudy, before dawn) stays readable.
const NIGHT_FILL := Color(0.34, 0.39, 0.52)
const MIN_AMBIENT := 0.55

var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var rain: GPUParticles3D
var lamp_lights: Array[OmniLight3D] = []
## Displayed game minute and the rate it advances (game minutes per second).
var minute := DEFAULT_MINUTE
var rate := 0.0
var weather := "clear"
var has_server_time := false
## Blended weather values, eased toward WEATHERS[weather].
var blend := {}
## Derived phase values, exposed for tests and other views.
var night := 0.0
var dusk := 0.0
var _preview := false
## Quality controls: rain particle share and whether lamps cast light.
var rain_scale := 1.0
var lamps_enabled := true


func _init() -> void:
	name = "Atmosphere"
	blend = (WEATHERS["clear"] as Dictionary).duplicate()


## Builds the environment, lights and rain. Call once, before set_world.
func build(lamps: Array[Vector3] = []) -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("clouds", _cloud_noise())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.2
	env.ssao_detail = 0.6
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color("c9cfd2")
	env.fog_density = 0.0045
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color("e9e3d8")
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.03
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)

	sun = _directional("Sun", Color("ffe6c4"), 2.4)
	sun.light_angular_distance = 0.6
	moon = _directional("Moon", Color("aebfdd"), 0.0)
	moon.light_angular_distance = 0.4
	moon.shadow_enabled = false
	for p in lamps:
		var l := OmniLight3D.new()
		l.light_color = Color("ffbf73")
		l.omni_range = 6.5
		l.omni_attenuation = 1.4
		l.light_energy = 0.0
		l.light_volumetric_fog_energy = 0.6
		l.shadow_enabled = false
		l.position = p
		l.visible = false
		add_child(l)
		lamp_lights.append(l)
	_build_rain()
	_read_preview()
	_apply(0.0, true)


func _directional(n: String, color: Color, energy: float) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = n
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = true
	l.shadow_blur = 1.0
	l.shadow_bias = 0.03
	l.shadow_normal_bias = 1.2
	l.directional_shadow_max_distance = 60.0
	l.directional_shadow_split_1 = 0.08
	l.directional_shadow_split_2 = 0.22
	l.directional_shadow_split_3 = 0.5
	l.directional_shadow_blend_splits = true
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	l.light_volumetric_fog_energy = 1.2
	add_child(l)
	return l


func _cloud_noise() -> NoiseTexture2D:
	var clouds := NoiseTexture2D.new()
	clouds.width = 512
	clouds.height = 512
	clouds.seamless = true
	clouds.generate_mipmaps = true
	var cn := FastNoiseLite.new()
	cn.seed = 4411
	cn.frequency = 0.012
	cn.fractal_octaves = 5
	clouds.noise = cn
	return clouds


func _build_rain() -> void:
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 3000
	rain.lifetime = 1.1
	rain.preprocess = 1.0
	rain.visibility_aabb = AABB(Vector3(-16, -14, -16), Vector3(32, 30, 32))
	rain.local_coords = false
	rain.emitting = false
	rain.amount_ratio = 0.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(15, 0.5, 15)
	pm.direction = Vector3(0.12, -1, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3(0, -4, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED
	rain.process_material = pm
	var streak := QuadMesh.new()
	streak.size = Vector2(0.012, 0.42)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.82, 0.88, 0.32)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = m
	rain.draw_pass_1 = streak
	rain.position = Vector3(10, 12, 8)
	add_child(rain)


## Applies a server state.world snapshot. Unknown weather keeps the current one.
func set_world(world: Dictionary) -> void:
	if _preview or world.is_empty():
		return
	var day_s: float = float(world.get("day_seconds", 0.0))
	rate = DAY_MINUTES / day_s if day_s > 0.0 else 0.0
	var w := str(world.get("weather", weather))
	if WEATHERS.has(w):
		weather = w
	if world.has("minute"):
		var target := fposmod(float(world["minute"]), DAY_MINUTES)
		var diff := _wrap(target - minute)
		if not has_server_time or absf(diff) > 20.0:
			minute = target
		else:
			minute = fposmod(minute + diff * 0.5, DAY_MINUTES)
		has_server_time = true


## Clock as "HH:MM" for the HUD.
func clock_text() -> String:
	var m := int(minute)
	return "%02d:%02d" % [m / 60, m % 60]


func _wrap(d: float) -> float:
	return fposmod(d + DAY_MINUTES * 0.5, DAY_MINUTES) - DAY_MINUTES * 0.5


func _read_preview() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if not raw.begins_with("--sky="):
			continue
		var parts := raw.substr(6).split(",")
		if parts.size() >= 1 and parts[0].is_valid_float():
			minute = fposmod(parts[0].to_float(), DAY_MINUTES)
			_preview = true
		if parts.size() >= 2 and WEATHERS.has(parts[1]):
			weather = parts[1]
			_preview = true


## Direction toward the sun for a game minute. The sun rises in the east
## (+X) at 06:00, crosses the southern sky (+Z) and sets in the west at 18:00.
static func sun_direction(at_minute: float) -> Vector3:
	var a := (at_minute - SUNRISE) / (SUNSET - SUNRISE) * PI
	return Vector3(cos(a), sin(a) * 0.86, sin(a) * 0.5 + 0.18).normalized()


func _process(delta: float) -> void:
	if not _preview:
		minute = fposmod(minute + rate * delta, DAY_MINUTES)
	_apply(delta, false)
	if rain != null and rain.emitting:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			var c := cam.global_position
			rain.global_position = Vector3(c.x, c.y + 9.0, c.z)


func _apply(delta: float, snap: bool) -> void:
	if env == null:
		return
	var target: Dictionary = WEATHERS[weather]
	var k := 1.0 if snap else clampf(delta * 0.25, 0.0, 1.0)
	for key: String in target:
		blend[key] = lerpf(float(blend[key]), float(target[key]), k)
	var sd := sun_direction(minute)
	var md := (-sd + Vector3(0.0, 0.35, -0.25)).normalized()
	var e := sd.y
	night = 1.0 - smoothstep(-0.2, 0.04, e)
	dusk = (1.0 - smoothstep(0.0, 0.32, absf(e + 0.03))) * (1.0 - float(blend.cover) * 0.6)
	var dayk := smoothstep(-0.05, 0.3, e)
	var overcast := float(blend.dark)

	var zen_day := Color(0.20, 0.38, 0.68).lerp(Color(0.46, 0.5, 0.56), overcast)
	var hor_day := Color(0.80, 0.80, 0.78).lerp(Color(0.66, 0.68, 0.7), overcast)
	var zen := Color(0.012, 0.018, 0.045).lerp(zen_day, dayk)
	var hor := Color(0.035, 0.045, 0.08).lerp(hor_day, dayk)
	zen = zen.lerp(Color(0.2, 0.24, 0.44), dusk * 0.45)
	hor = hor.lerp(Color(0.98, 0.64, 0.42), dusk * 0.55)
	var sun_col := Color(1.0, 0.5, 0.26).lerp(Color(1.0, 0.9, 0.77), smoothstep(0.02, 0.4, e))

	sky_mat.set_shader_parameter("zenith", zen)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("ground", Color(0.30, 0.31, 0.27) * (0.15 + 0.85 * dayk))
	sky_mat.set_shader_parameter("sun_color", sun_col)
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("moon_dir", md)
	sky_mat.set_shader_parameter("dusk_amount", dusk)
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("cover", float(blend.cover))
	sky_mat.set_shader_parameter("cloud_dark", overcast)
	sky_mat.set_shader_parameter("drift", float(blend.drift))

	# sun above the horizon, moon at night; only one casts shadows
	var sun_e := 2.4 * smoothstep(-0.03, 0.18, e) * float(blend.sun)
	sun.visible = sun_e > 0.01
	sun.light_energy = sun_e
	sun.light_color = sun_col
	sun.basis = Basis.looking_at(-_lift(sd), Vector3.UP)
	# moonlight dims under cloud but never below a readable floor
	var moon_e := 0.5 * night * (1.0 - float(blend.cover) * 0.45)
	moon.visible = moon_e > 0.01 and not sun.visible
	moon.light_energy = moon_e
	moon.shadow_enabled = moon.visible
	moon.basis = Basis.looking_at(-_lift(md), Vector3.UP)

	# A cool fill colour carries the night: the dark sky alone would leave the
	# village unreadable, most of all under cloud before dawn.
	env.ambient_light_color = NIGHT_FILL
	env.ambient_light_sky_contribution = lerpf(0.35, 1.0, dayk)
	env.ambient_light_energy = lerpf(MIN_AMBIENT, 0.9, dayk) * lerpf(1.0, 0.9, overcast * dayk)
	env.tonemap_exposure = lerpf(1.55, 1.0, dayk)
	env.fog_light_color = hor.lerp(Color(0.62, 0.65, 0.68) * (0.2 + 0.8 * dayk), overcast * 0.6)
	env.fog_density = float(blend.fog)
	env.volumetric_fog_density = float(blend.vol)
	env.volumetric_fog_albedo = Color("e9e3d8").lerp(Color(0.5, 0.55, 0.65), night)

	var glow := clampf(night * 1.3 + dusk * 0.4, 0.0, 1.0)
	for l in lamp_lights:
		l.light_energy = 1.8 * glow
		l.visible = glow > 0.02 and lamps_enabled
	var glass := Pbr.plain(LIT_GLASS, 0.3, 0.0, 1.4)
	glass.emission_energy_multiplier = lerpf(1.4, 4.5, glow)

	var r := float(blend.rain)
	rain.emitting = r > 0.03
	rain.amount_ratio = r * rain_scale


## Keeps a light direction off the vertical so looking_at stays defined.
static func _lift(d: Vector3) -> Vector3:
	return Vector3(d.x + 0.001, d.y, d.z)
