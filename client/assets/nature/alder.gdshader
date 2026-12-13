shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://shaders/see_through.gdshaderinc"

// Branches shelter the base of a leaf. Its tip responds to each gust.
varying float sunlit;
varying vec3 world_pos;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = p.x * 2.8 + p.z + TIME * 1.7;
	float gust = sin(phase + 1.3 * sin(phase * 0.47)) + 0.38 * sin(phase * 2.3);
	float flutter = sin(7.0 * TIME + dot(p, vec3(11.1, 4.1, 9.7)));
	VERTEX.xz += vec2(0.035, 0.016) * gust * smoothstep(1.1, 3.7, VERTEX.y);
	VERTEX.y += 0.019 * UV.y * (flutter + gust);
	sunlit = smoothstep(1.3, 3.5, VERTEX.y);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (seen_through(world_pos, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	float midrib = 1.0 - smoothstep(0.006, 0.035, abs(UV.x - 0.5));
	float ribs = smoothstep(0.88, 0.99, cos((UV.y - 0.58 * abs(UV.x - 0.5)) * 38.0));
	vec3 green = COLOR.rgb * mix(0.69, 1.23, sunlit) * (0.68 + UV.y * 0.44);
	ALBEDO = green * (1.0 + 0.36 * midrib + 0.1 * ribs);
	BACKLIGHT = green * vec3(0.68, 0.58, 0.38);
	ROUGHNESS = 0.84;
	SPECULAR = 0.21;
}
