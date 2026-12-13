// Bellwater ground: blends the library's grass, earth, cobble and rock sets
// with a painted splat map. Albedo luminance acts as a height so stones and
// soil interlock instead of cross-fading. Two grass scales plus a macro
// tint break up visible tiling.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat : filter_linear, repeat_disable;     // r earth, g cobble, b rock, a wet bank
uniform vec4 splat_rect;                                      // xy origin, zw size in metres
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float grass_scale = 0.42;
uniform float earth_scale = 0.45;
uniform float cobble_scale = 0.55;
uniform float rock_scale = 0.3;
uniform vec3 grass_tint : source_color = vec3(0.80, 0.86, 0.66);
uniform vec3 dry_tint : source_color = vec3(1.18, 1.05, 0.72);
// The library rock reads pale under strong sun; weather it toward grey-brown,
// with moss on its flatter faces.
uniform vec3 rock_tint : source_color = vec3(0.74, 0.71, 0.64);
uniform float rock_moss = 0.35;
uniform float blend_sharpness = 6.0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

// Godot rebuilds Z from XY (normal maps may be imported as two channels),
// so only XY is blended.
vec3 unpack_n(vec3 t) {
	return vec3(t.xy * 2.0 - 1.0, 0.0);
}

void fragment() {
	vec2 xz = wpos.xz;
	vec4 w = texture(splat, (xz - splat_rect.xy) / splat_rect.zw);
	float m1 = texture(macro, xz * 0.031).r;
	float m2 = texture(macro, xz * 0.0071 + vec2(0.37, 0.11)).r;

	// Grass: two scales mixed by a large noise to hide repetition.
	vec2 g_uv = xz * grass_scale;
	vec2 g_uv2 = xz * grass_scale * 0.37 + vec2(0.21, 0.63);
	float gm = smoothstep(0.35, 0.65, m1);
	vec3 g_alb = mix(texture(grass_albedo, g_uv).rgb, texture(grass_albedo, g_uv2).rgb, gm * 0.6);
	vec3 g_n = mix(unpack_n(texture(grass_normal, g_uv).rgb), unpack_n(texture(grass_normal, g_uv2).rgb), gm * 0.6);
	float g_r = mix(texture(grass_rough, g_uv).r, texture(grass_rough, g_uv2).r, gm * 0.6);
	g_alb *= grass_tint * mix(vec3(1.0), dry_tint, smoothstep(0.45, 0.85, m2));

	vec2 e_uv = xz * earth_scale;
	vec3 e_alb = texture(earth_albedo, e_uv).rgb * vec3(0.92, 0.9, 0.92);
	vec3 e_n = unpack_n(texture(earth_normal, e_uv).rgb);
	float e_r = texture(earth_rough, e_uv).r;

	vec2 c_uv = xz * cobble_scale;
	vec3 c_alb = texture(cobble_albedo, c_uv).rgb;
	vec3 c_n = unpack_n(texture(cobble_normal, c_uv).rgb);
	float c_r = texture(cobble_rough, c_uv).r;

	// Rock is biplanar so steep banks do not smear.
	vec3 an = abs(wnormal);
	vec2 r_uv_top = xz * rock_scale;
	vec2 r_uv_side = (an.x > an.z ? wpos.zy : wpos.xy) * rock_scale;
	float side = smoothstep(0.55, 0.85, 1.0 - an.y);
	vec3 r_alb = mix(texture(rock_albedo, r_uv_top).rgb, texture(rock_albedo, r_uv_side).rgb, side);
	vec3 r_n = mix(unpack_n(texture(rock_normal, r_uv_top).rgb), unpack_n(texture(rock_normal, r_uv_side).rgb), side);
	float r_r = mix(texture(rock_rough, r_uv_top).r, texture(rock_rough, r_uv_side).r, side);
	r_alb *= rock_tint;
	r_alb = mix(r_alb, g_alb * 0.62, (1.0 - side) * rock_moss * smoothstep(0.35, 0.75, m2));

	// Slopes reveal rock regardless of paint.
	float slope_rock = smoothstep(0.78, 0.6, wnormal.y);
	float wr = max(w.b, slope_rock);
	float wg = max(1.0 - w.r - w.g - wr, 0.0);

	// Height-aware weights: luminance stands in for a displacement map.
	vec4 h = vec4(dot(g_alb, vec3(0.33)) * 0.6, dot(e_alb, vec3(0.33)), dot(c_alb, vec3(0.33)) * 1.4, dot(r_alb, vec3(0.33)));
	vec4 weights = vec4(wg, w.r, w.g, wr) * (h + 0.35);
	float top = max(max(weights.x, weights.y), max(weights.z, weights.w));
	weights = max(weights - top * (1.0 - 1.0 / blend_sharpness), vec4(0.0));
	weights /= max(weights.x + weights.y + weights.z + weights.w, 1e-4);

	vec3 alb = g_alb * weights.x + e_alb * weights.y + c_alb * weights.z + r_alb * weights.w;
	vec3 n = g_n * weights.x + e_n * weights.y + c_n * weights.z + r_n * weights.w;
	float rough = g_r * weights.x + e_r * weights.y + c_r * weights.z + r_r * weights.w;

	// Wet banks: darker, glossier, and flatter.
	float wet = w.a;
	alb *= mix(1.0, 0.55, wet);
	rough = mix(rough, 0.28, wet * 0.8);
	n.xy *= 1.0 - wet * 0.5;

	// Gentle large-scale value variation.
	alb *= mix(0.86, 1.08, m2);

	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	NORMAL_MAP = vec3(n.xy * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	SPECULAR = 0.35;
}
