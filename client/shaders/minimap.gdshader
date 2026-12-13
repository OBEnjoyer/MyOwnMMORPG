// Circular window onto the painted terrain map with a soft rim vignette.
shader_type canvas_item;

uniform vec2 center_uv = vec2(0.5);
uniform vec2 radius_uv = vec2(0.2);
uniform vec4 outside : source_color = vec4(0.16, 0.2, 0.12, 1.0);

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	vec2 uv = center_uv + d * radius_uv;
	vec4 col = (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? outside : texture(TEXTURE, uv);
	col.rgb *= mix(1.0, 0.72, smoothstep(0.7, 1.0, r));
	col.a = 1.0 - smoothstep(0.985, 1.0, r);
	COLOR = col;
}
