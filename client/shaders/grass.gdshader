// Geometric grass blades placed by MultiMesh. The root colour samples the
// terrain's grass texture so blades sit on matching ground; tips bend in
// travelling gusts and catch light through BACKLIGHT.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D ground_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float ground_scale = 0.42;
uniform vec3 base_tint : source_color = vec3(0.5, 0.56, 0.38);
uniform vec3 tip_tint : source_color = vec3(1.05, 1.08, 0.72);
uniform vec2 wind_dir = vec2(0.8, 0.45);
uniform float wind_strength = 0.12;

varying vec3 root_color;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	root_color = textureLod(ground_albedo, root.xz * ground_scale, 5.0).rgb;
	float h = UV.y * UV.y;
	float wave = sin(dot(wp.xz, wind_dir) * 0.9 - TIME * 1.9) * 0.6 + sin(wp.x * 2.3 + wp.z * 1.7 + TIME * 3.1) * 0.25;
	float gust = smoothstep(-0.2, 1.0, sin(dot(wp.xz, wind_dir) * 0.17 - TIME * 0.6));
	vec2 bend = wind_dir * (wave * 0.5 + 0.5 + gust * 0.8) * wind_strength * h;
	// apply in world space, then convert back to model space
	vec3 offset = (inverse(MODEL_MATRIX) * vec4(bend.x, -length(bend) * 0.35, bend.y, 0.0)).xyz;
	VERTEX += offset;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.55));
}

void fragment() {
	float h = UV.y;
	vec3 col = root_color * mix(base_tint, tip_tint, h) * COLOR.rgb;
	ALBEDO = col;
	AO = mix(0.35, 1.0, smoothstep(0.0, 0.6, h));
	AO_LIGHT_AFFECT = 0.6;
	BACKLIGHT = col * 0.55;
	ROUGHNESS = 0.62;
	SPECULAR = 0.28;
}
