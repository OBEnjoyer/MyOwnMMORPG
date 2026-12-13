// River and pond water: refracts the bed through two scrolling normal maps,
// absorbs light with depth, reflects the sky with Fresnel and foams lightly
// where it meets the banks. Flow runs along +Z (north to south).
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 flow = vec2(0.0, 0.32);
uniform vec3 tint : source_color = vec3(0.62, 0.78, 0.7);
uniform vec3 deep : source_color = vec3(0.04, 0.11, 0.1);
uniform float absorb = 1.5;
uniform float refraction = 0.035;
uniform vec3 foam_color : source_color = vec3(0.86, 0.88, 0.84);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.z * 2.1 - TIME * 1.4) * 0.006 + sin(wpos.x * 3.3 + TIME * 1.1) * 0.004;
}

float view_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 na = texture(wave_a, p * 0.32 - flow * TIME * 0.55).xy * 2.0 - 1.0;
	vec2 nb = texture(wave_b, p * 0.85 + vec2(0.11, -0.9) * TIME * 0.18 - flow * TIME * 0.9).xy * 2.0 - 1.0;
	vec2 n = na * 0.6 + nb * 0.4;

	float surface = VERTEX.z;
	float thickness = max(surface - view_depth(SCREEN_UV, INV_PROJECTION_MATRIX), 0.0);
	vec2 ref_uv = SCREEN_UV + n * refraction * clamp(thickness * 3.0, 0.0, 1.0);
	float ref_depth = view_depth(ref_uv, INV_PROJECTION_MATRIX);
	if (ref_depth > surface) {
		ref_uv = SCREEN_UV;   // refracted sample landed in front of the water
	} else {
		thickness = max(surface - ref_depth, 0.0);
	}
	vec3 behind = textureLod(screen_tex, ref_uv, 0.0).rgb;
	float t = 1.0 - exp(-thickness * absorb);
	vec3 col = mix(behind * tint, deep, t);

	float shore = 1.0 - smoothstep(0.0, 0.07, thickness);
	float froth = smoothstep(0.2, 0.9, nb.x * 0.5 + 0.5 + shore * 0.4);
	col = mix(col, foam_color * 0.6, shore * froth * 0.55);

	ALBEDO = vec3(0.0);
	EMISSION = col;
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 0.55;
	ROUGHNESS = 0.04 + shore * 0.3;
	SPECULAR = 0.5;
	METALLIC = 0.0;
	ALPHA = 1.0;
}
