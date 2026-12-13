// Distant land around Bellwater: grass and rock blended by slope and a
// painted rock weight, snow on high ground, an earth road band, all with
// world-space texture coordinates. COLOR.r = rock, COLOR.g = snow,
// COLOR.b = road. Fog and aerial perspective do the rest at distance.
shader_type spatial;
render_mode cull_back;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D earth_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float grass_scale = 0.25;
uniform float rock_scale = 0.08;
uniform vec3 grass_tint : source_color = vec3(0.78, 0.86, 0.66);

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(tex, p.zy * s).rgb * w.x + texture(tex, p.xz * s).rgb * w.y + texture(tex, p.xy * s).rgb * w.z;
}

void fragment() {
	vec3 n = normalize(world_nrm);
	float slope = 1.0 - n.y;
	vec3 grass = texture(grass_albedo, world_pos.xz * grass_scale).rgb * grass_tint;
	// break up tiling at distance with a second, larger sample
	grass = mix(grass, texture(grass_albedo, world_pos.xz * grass_scale * 0.13).rgb * grass_tint, 0.45);
	vec3 rock = triplanar(rock_albedo, world_pos, n, rock_scale);
	float rock_w = clamp(max(COLOR.r, smoothstep(0.28, 0.5, slope)), 0.0, 1.0);
	vec3 col = mix(grass, rock, rock_w);
	vec3 road = texture(earth_albedo, world_pos.xz * 0.35).rgb;
	col = mix(col, road, COLOR.b);
	float snow = COLOR.g * smoothstep(0.55, 0.25, slope);
	col = mix(col, vec3(0.9, 0.93, 0.97), snow);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.6, snow);
}
