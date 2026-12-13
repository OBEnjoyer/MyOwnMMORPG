// Low marsh mist on flat cards. A drifting noise edge keeps each card from
// reading as a disc, and three fades keep it from reading as a card at all:
// where it meets the ground (soft depth), at grazing view angles (a flat card
// seen edge-on would otherwise show as a bright strip) and close to the camera.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

uniform vec3 color : source_color = vec3(0.93, 0.9, 0.82);
uniform float density = 0.17;
uniform float soft_depth = 0.7;   // metres over which the mist thins into the ground
uniform float near_fade = 4.0;    // fully faded in at this distance from the camera
uniform float drift = 0.025;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	vec2 flow = vec2(TIME * drift, TIME * drift * 0.6);
	float n = value_noise(wpos.xz * 0.45 + flow) * 0.65 + value_noise(wpos.xz * 1.3 - flow * 1.7) * 0.35;
	float shape = 1.0 - smoothstep(0.15 + 0.35 * n, 1.0, length(c));

	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float gap = VERTEX.z - scene.z / scene.w;   // view space: the scene lies behind (more negative z)
	float soft = clamp(gap / soft_depth, 0.0, 1.0);

	float facing = smoothstep(0.08, 0.5, abs(dot(normalize(VIEW), NORMAL)));
	float near = smoothstep(1.0, near_fade, length(VERTEX));

	ALBEDO = color;
	ROUGHNESS = 1.0;
	ALPHA = clamp(density * shape * soft * facing * near * (0.75 + 0.5 * n), 0.0, 1.0);
}
