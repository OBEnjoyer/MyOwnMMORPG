// Overhead speech plate: a rounded panel with a short tail, billboarded
// toward the camera and drawn over the scene like name tags. The quad is
// the panel plus the tail below it; all sizes are in metres.
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, blend_mix;

uniform vec4 fill : source_color = vec4(0.06, 0.09, 0.08, 0.74);
uniform vec4 rim_color : source_color = vec4(0.88, 0.76, 0.5, 0.55);
uniform vec2 panel = vec2(1.0, 0.3);
uniform float tail = 0.1;
uniform float radius = 0.07;
uniform float rim_width = 0.012;
uniform float fade = 0.0;
// metres to raise the plate along the camera's up axis, so it stays behind
// the words (which billboard about the same origin) at any camera pitch
uniform float lift = 0.0;

void vertex() {
	// face the camera, keeping the node's position (no scale on bubbles)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX.y += lift;
}

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 full = vec2(panel.x, panel.y + tail);
	// UV y runs down; p is measured from the panel centre, y up
	vec2 p = vec2((UV.x - 0.5) * full.x, (0.5 - UV.y) * full.y - tail * 0.5);
	float d = rounded_box(p, panel * 0.5, radius);
	// the tail: a short wedge under the middle of the panel
	float below = -panel.y * 0.5 - p.y;
	float half_w = tail * 0.8 * (1.0 - below / max(tail, 1e-4));
	float wedge = max(abs(p.x) - half_w, max(-below, below - tail));
	d = min(d, wedge);
	float aa = max(fwidth(d), 1e-4);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float rim = smoothstep(-rim_width - aa, -rim_width + aa, d);
	vec4 c = mix(fill, rim_color, rim);
	ALBEDO = c.rgb;
	ALPHA = c.a * inside * (1.0 - fade);
}
