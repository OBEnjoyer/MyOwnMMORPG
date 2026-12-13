// Late-afternoon sky: Rayleigh-like gradient, a soft sun with halo and two
// layers of drifting cumulus from a tiling noise texture. Lights the scene
// through the environment's sky ambient and reflections.
shader_type sky;
render_mode use_quarter_res_pass;

uniform vec3 zenith : source_color = vec3(0.20, 0.38, 0.68);
uniform vec3 horizon : source_color = vec3(0.80, 0.80, 0.78);
uniform vec3 ground : source_color = vec3(0.30, 0.31, 0.27);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float cover = 0.48;
uniform float drift = 0.004;

float cloud_density(vec2 p) {
	float n = texture(clouds, p).r * 0.62 + texture(clouds, p * 2.7 + vec2(0.31, 0.17)).r * 0.28 + texture(clouds, p * 7.1).r * 0.1;
	return smoothstep(1.0 - cover, 1.0 - cover + 0.32, n);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun_dir), 0.0);
	vec3 col = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.42));
	// warm forward scattering near the sun and the horizon
	col += vec3(1.0, 0.72, 0.42) * pow(sd, 6.0) * 0.32 * (1.0 - clamp(h, 0.0, 1.0));
	col += LIGHT0_COLOR * pow(sd, 48.0) * 0.6;
	if (h > 0.0) {
		vec2 p = d.xz / (h + 0.12) * 0.11 + vec2(TIME * drift, TIME * drift * 0.4);
		float c = cloud_density(p);
		float lit = cloud_density(p + sun_dir.xz * 0.025);
		vec3 cloud = mix(vec3(1.0, 0.97, 0.92) * 1.15, vec3(0.52, 0.55, 0.62), clamp(lit * 0.9, 0.0, 1.0));
		cloud += vec3(1.0, 0.8, 0.55) * pow(sd, 10.0) * 0.5;
		col = mix(col, cloud, c * smoothstep(0.0, 0.12, h) * 0.92);
	} else {
		col = mix(horizon * 0.9, ground, smoothstep(0.0, -0.25, h));
	}
	// sun disc, kept out of the radiance cubemap to avoid hard highlights
	if (!AT_CUBEMAP_PASS) {
		col += LIGHT0_COLOR * LIGHT0_ENERGY * smoothstep(0.9994, 0.9998, sd) * 12.0;
	}
	COLOR = col;
}
