shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/see_through.gdshaderinc"

// Library bark (assets/materials/bark) with the leaves' see-through: the
// same object-space triplanar mapping as the StandardMaterial3D, so trunks
// and branches look unchanged until they stand between the camera and the
// player, where they dither away like the canopy (parameters from Occlusion).
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 0.95;
uniform vec3 uv_scale = vec3(0.95);
uniform float sharpness = 6.0;

varying vec3 tri_pos;
varying vec3 tri_weights;
varying vec3 world_pos;

void vertex() {
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * abs(NORMAL.x) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.y) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * abs(NORMAL.x) + vec3(0.0, 0.0, -1.0) * abs(NORMAL.y) + vec3(0.0, 1.0, 0.0) * abs(NORMAL.z));
	tri_weights = pow(abs(NORMAL), vec3(sharpness));
	tri_weights /= dot(tri_weights, vec3(1.0));
	tri_pos = VERTEX * uv_scale * vec3(1.0, -1.0, 1.0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec4 triplanar(sampler2D tex, vec3 weights, vec3 pos) {
	return texture(tex, pos.xy) * weights.z + texture(tex, pos.xz) * weights.y + texture(tex, pos.zy * vec2(-1.0, 1.0)) * weights.x;
}

void fragment() {
	if (seen_through(world_pos, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = albedo.rgb * triplanar(albedo_tex, tri_weights, tri_pos).rgb;
	ROUGHNESS = triplanar(roughness_tex, tri_weights, tri_pos).r;
	SPECULAR = 0.5;
	NORMAL_MAP = triplanar(normal_tex, tri_weights, tri_pos).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
}
