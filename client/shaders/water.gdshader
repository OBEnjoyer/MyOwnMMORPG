// Stylised river/pond water: depth-tinted colour, shoreline foam and drifting
// flow streaks. Flow runs along +Z (north to south).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.48, 0.84, 0.78);
uniform vec3 deep_color : source_color = vec3(0.16, 0.46, 0.55);
uniform vec3 foam_color : source_color = vec3(0.96, 0.98, 0.93);
uniform float depth_range = 0.4;
uniform float flow_speed = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 3.1 + TIME * 1.6) * 0.012 + sin(wpos.z * 2.3 - TIME * 1.3 * flow_speed) * 0.014;
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float diff = clamp((-view.z - (-VERTEX.z)) / depth_range, 0.0, 1.0);

	vec3 col = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, diff));
	float flow = sin(wpos.z * 3.1 - TIME * 2.0 * flow_speed + sin(wpos.x * 9.0 + wpos.z * 1.3) * 0.9);
	float breakup = sin(wpos.x * 13.0 + wpos.z * 2.7 + TIME * 0.7) * 0.5 + 0.5;
	float streak = smoothstep(0.975, 1.0, flow) * breakup * 0.3;
	float edge = 1.0 - smoothstep(0.0, 0.2, diff);
	float ripple = smoothstep(0.6, 1.0, sin(edge * 18.0 - TIME * 3.0)) * edge;
	col = mix(col, foam_color, clamp(edge * 0.7 + ripple * 0.3 + streak, 0.0, 1.0));

	ALBEDO = pow(col, vec3(2.2));
	ALPHA = mix(0.78, 0.94, diff);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
