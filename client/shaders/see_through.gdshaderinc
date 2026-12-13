// See-through for leaves (parameters set by Occlusion). Leaves near the line
// from the camera to the player, and leaves right in front of the lens,
// dither away so a canopy never hides the character. Passes rendered from
// anywhere but the player's camera (a light's shadow map) keep every leaf,
// so the clearing never shows up as a hole in a shadow.
uniform vec3 eye = vec3(0.0);
uniform vec3 focus = vec3(0.0);
uniform float clear_radius = 0.0;

const float LENS_CLEAR = 0.9;   // metres in front of the lens kept clear
const float EYE_SLACK = 2.5;    // eye is refreshed ten times a second

bool seen_through(vec3 world_pos, vec3 camera, vec2 fragcoord) {
	if (clear_radius <= 0.0 || distance(camera, eye) > EYE_SLACK) {
		return false;
	}
	vec3 seg = focus - camera;
	float along = clamp(dot(world_pos - camera, seg) / max(dot(seg, seg), 0.0001), 0.0, 1.0);
	float gap = length(world_pos - (camera + seg * along));
	float fade = (1.0 - smoothstep(clear_radius * 0.55, clear_radius, gap)) * (1.0 - smoothstep(0.86, 0.96, along));
	fade = max(fade, 1.0 - smoothstep(LENS_CLEAR * 0.5, LENS_CLEAR, distance(world_pos, camera)));
	float grain = fract(52.9829189 * fract(dot(fragcoord, vec2(0.06711056, 0.00583715))));
	return grain < fade * 0.9;
}
