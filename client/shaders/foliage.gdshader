// Leaf cards for scenery trees and bushes: alpha-cut atlas, soft spherical
// normals baked into the mesh, light passing through leaves and a two-rate
// wind (slow trunk sway plus fast flutter). Per-instance hue variation
// comes from the instance origin.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cutoff = 0.42;
uniform vec3 tint_a : source_color = vec3(0.78, 0.86, 0.62);
uniform vec3 tint_b : source_color = vec3(1.0, 0.94, 0.68);
uniform float sway = 0.06;
uniform float flutter = 0.025;
#include "res://shaders/see_through.gdshaderinc"

varying float hue;
varying vec3 world_pos;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hue = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float height = max(VERTEX.y, 0.0);
	float s = sin(TIME * 0.9 + origin.x * 0.3 + origin.z * 0.2) * sway * height * 0.1;
	float f = sin(TIME * 6.3 + dot(wp, vec3(3.1, 2.3, 4.7))) * flutter * COLOR.a;
	VERTEX.x += s + f;
	VERTEX.z += s * 0.6 - f * 0.7;
	VERTEX.y += f * 0.5;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < cutoff) {
		discard;
	}
	if (seen_through(world_pos, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	vec3 col = t.rgb * mix(tint_a, tint_b, hue) * COLOR.rgb;
	ALBEDO = col;
	BACKLIGHT = col * vec3(0.75, 0.8, 0.45);
	ROUGHNESS = 0.78;
	SPECULAR = 0.3;
	AO = COLOR.r * 0.5 + 0.5;
	AO_LIGHT_AFFECT = 0.4;
}
