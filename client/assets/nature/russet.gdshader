shader_type spatial;

uniform sampler2D granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool tin = false;
uniform bool sun = false;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	vec3 base = texture(granite, UV).rgb;
	float chips = texture(grain, UV * 2.4).r;
	vec3 n = texture(relief, UV).rgb;
	float drift = texture(grain, point.xz * 0.62 + point.y * 0.41).r;
	// Two crossing seams follow the strata, interrupted by surface fractures.
	float height = point.y + 0.42 * point.x + 0.16 * point.z;
	float layer = height + 0.024 * sin(21.0 * point.z) + 0.37 * drift;
	float gap = abs(fract(layer * 3.2) - 0.5);
	float cross_gap = abs(fract((point.x - point.y * 0.16 + point.z * 0.48 + drift * 0.38) * 2.1) - 0.5);
	float seam = min(gap, cross_gap * 2.5) + 0.17 * (n.g - 0.5);
	float copper = 1.0 - smoothstep(0.041, 0.093, seam);
	float oxide = 1.0 - smoothstep(0.085, 0.195, seam);
	vec3 vein = mix(vec3(0.38, 0.098, 0.026), vec3(1.0, 0.48, 0.14), smoothstep(0.43, 0.96, chips));
	vec3 stone = mix(base * vec3(0.51, 0.58, 0.69), vec3(0.22, 0.083, 0.036) * (0.3 + chips), oxide);
	if (tin) {
		vein = mix(vec3(0.17, 0.28, 0.39), vec3(0.94, 0.98, 1.0), chips);
		stone = mix(base * vec3(0.25, 0.3, 0.39), vec3(0.075, 0.14, 0.17), oxide);
	}
	float glint = 0.0;
	if (sun) {
		// Warm sandstone with golden seams; scattered schiller flecks catch the light.
		vein = mix(vec3(0.62, 0.3, 0.06), vec3(1.0, 0.8, 0.38), chips);
		stone = mix(base * vec3(0.86, 0.72, 0.56), vec3(0.4, 0.22, 0.09), oxide);
		glint = step(0.94, fract(sin(dot(floor(point * 70.0), vec3(12.99, 78.23, 37.71))) * 43758.55)) * copper;
	}
	ALBEDO = mix(stone, vein, copper) * mix(0.6, 1.0, smoothstep(0.0, 0.34, point.y));
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.13;
	METALLIC = 0.54 * copper;
	ROUGHNESS = mix(0.73 + 0.19 * chips, 0.40, copper);
	EMISSION = vec3(1.0, 0.62, 0.22) * (0.12 * copper + 1.4 * glint) * float(sun);
}
