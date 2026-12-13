// Bellwater sky across the whole day: a gradient tinted by the day phase,
// warm scattering at sunrise and sunset, a soft sun and moon, drifting
// cumulus whose cover follows the weather, and at night a star field with
// a faint galactic band. Every parameter is driven by Atmosphere from the
// server's world time and weather; sun and moon directions are uniforms so
// the result never depends on light ordering.
shader_type sky;
render_mode use_quarter_res_pass;

uniform vec3 zenith : source_color = vec3(0.20, 0.38, 0.68);
uniform vec3 horizon : source_color = vec3(0.80, 0.80, 0.78);
uniform vec3 ground : source_color = vec3(0.30, 0.31, 0.27);
uniform vec3 dusk : source_color = vec3(1.0, 0.55, 0.32);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.77);
uniform vec3 sun_dir = vec3(0.42, 0.56, 0.71);
uniform vec3 moon_dir = vec3(-0.42, 0.5, -0.75);
uniform float dusk_amount = 0.0;
uniform float night = 0.0;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float cover = 0.48;
uniform float cloud_dark = 0.0;
uniform float drift = 0.004;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float cloud_density(vec2 p) {
	float n = texture(clouds, p).r * 0.62 + texture(clouds, p * 2.7 + vec2(0.31, 0.17)).r * 0.28 + texture(clouds, p * 7.1).r * 0.1;
	return smoothstep(1.0 - cover, 1.0 - cover + 0.32, n);
}

vec3 stars(vec3 d) {
	vec3 cell = floor(d * 260.0);
	float h = hash(cell);
	float star = step(0.9965, h) * (0.4 + 0.6 * hash(cell + 7.0));
	float twinkle = 0.75 + 0.25 * sin(TIME * (1.5 + h * 3.0) + h * 40.0);
	// galactic band: a tilted great circle with mottled dust lanes
	vec3 axis = normalize(vec3(0.35, 0.42, 0.84));
	float band = exp(-pow(dot(d, axis) * 4.2, 2.0));
	float dust = texture(clouds, d.xz * 0.9 + d.y * 0.3).r;
	vec3 milky = vec3(0.55, 0.6, 0.8) * band * (0.25 + 0.75 * smoothstep(0.35, 0.8, dust)) * 0.22;
	float dense = step(0.985, h) * band * 0.6;
	return vec3(0.9, 0.93, 1.0) * (star + dense) * twinkle + milky;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 s = normalize(sun_dir);
	float sd = max(dot(d, s), 0.0);
	float day = 1.0 - night;
	vec3 col = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.42));
	// sunrise and sunset glow hugging the horizon on the sun's side
	vec2 flat_d = normalize(d.xz + vec2(1e-4));
	vec2 flat_s = normalize(s.xz + vec2(1e-4));
	float toward = pow(max(dot(flat_d, flat_s), 0.0), 3.0);
	col = mix(col, dusk, clamp(dusk_amount * (0.3 + 0.7 * toward) * exp(-max(h, 0.0) * 5.0), 0.0, 1.0));
	col += vec3(1.0, 0.72, 0.42) * pow(sd, 6.0) * 0.32 * (1.0 - clamp(h, 0.0, 1.0)) * day;
	col += sun_color * pow(sd, 48.0) * 0.6 * day;
	if (h > 0.0) {
		if (night > 0.01 && !AT_CUBEMAP_PASS) {
			col += stars(d) * night * (1.0 - cover * 0.9) * smoothstep(0.0, 0.15, h);
		}
		vec2 p = d.xz / (h + 0.12) * 0.11 + vec2(TIME * drift, TIME * drift * 0.4);
		float c = cloud_density(p);
		float lit = cloud_density(p + s.xz * 0.025);
		vec3 day_cloud = mix(vec3(1.0, 0.97, 0.92) * 1.15, vec3(0.52, 0.55, 0.62), clamp(lit * 0.9, 0.0, 1.0));
		day_cloud = mix(day_cloud, vec3(0.42, 0.44, 0.48), cloud_dark);
		day_cloud += dusk * pow(sd, 4.0) * dusk_amount * 0.8;
		vec3 cloud = mix(day_cloud, vec3(0.05, 0.06, 0.09), night * 0.9);
		col = mix(col, cloud, c * smoothstep(0.0, 0.12, h) * 0.92);
	} else {
		col = mix(horizon * 0.9, ground, smoothstep(0.0, -0.25, h));
	}
	if (!AT_CUBEMAP_PASS) {
		col += sun_color * smoothstep(0.9994, 0.9998, sd) * 24.0 * (1.0 - cover * 0.8) * step(-0.02, s.y);
		float md = max(dot(d, normalize(moon_dir)), 0.0);
		col += vec3(0.85, 0.88, 0.95) * (smoothstep(0.9991, 0.9995, md) * 1.6 + pow(md, 200.0) * 0.15) * night * (1.0 - cover * 0.7);
	}
	COLOR = col;
}
