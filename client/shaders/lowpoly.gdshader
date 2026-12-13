// Flat-shaded vertex-colour material shared by all procedural low-poly meshes.
// `sway` > 0 makes foliage drift gently in the wind (scaled by vertex height).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float sway = 0.0;
uniform float sway_base = 0.5;
uniform float roughness_value = 0.88;
uniform float rim_strength = 0.12;
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float h = max(VERTEX.y - sway_base, 0.0);
		VERTEX.x += sin(TIME * 1.3 + wp.x * 0.7 + wp.z * 0.45) * sway * h;
		VERTEX.z += cos(TIME * 1.05 + wp.z * 0.6 + wp.x * 0.3) * sway * 0.6 * h;
	}
}

void fragment() {
	// Vertex colours are authored in sRGB.
	vec3 c = COLOR.rgb * tint;
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = roughness_value;
	SPECULAR = 0.25;
	RIM = rim_strength;
	RIM_TINT = 0.6;
}
