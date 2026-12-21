shader_type canvas_item;
// Enemy health bar (see enemy_health_bar.gd): outline, dark track, white
// damage trail and red fill, drawn with antialiased edges. Each rectangle is
// shaded by how much of the screen pixel it covers, so when the bar sits at a
// fractional position (it follows a smoothly moving 3D point) it moves by
// that fraction instead of hopping a whole pixel back and forth.

uniform vec2 bar_size = vec2(85.0, 9.0);
uniform float border_width = 2.0;
uniform float poise_fraction = -1.0;
uniform float fill_value : hint_range(0.0, 1.0) = 1.0;
uniform float trail_value : hint_range(0.0, 1.0) = 1.0;
uniform vec4 outline_color : source_color = vec4(0.04, 0.02, 0.02, 1.0);
uniform vec4 track_color : source_color = vec4(0.16, 0.1, 0.1, 1.0);
uniform vec4 fill_color : source_color = vec4(0.66, 0.06, 0.05, 1.0);
uniform vec4 trail_color : source_color = vec4(1.0, 0.96, 0.9, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// Fraction of the pixel around `p` (pixel size `w`) inside the box from `a` to `b`.
float coverage(vec2 p, vec2 w, vec2 a, vec2 b) {
	vec2 lo = max(p - w * 0.5, a);
	vec2 hi = min(p + w * 0.5, b);
	vec2 c = clamp((hi - lo) / w, 0.0, 1.0);
	return c.x * c.y;
}

void fragment() {
	vec2 w = max(fwidth(local), vec2(1e-4));
	vec2 inner_a = vec2(border_width);
	vec2 inner_b = bar_size - vec2(border_width);
	float inner_width = inner_b.x - inner_a.x;
	float outer = coverage(local, w, vec2(0.0), bar_size);
	float inner = coverage(local, w, inner_a, inner_b);
	float trail = coverage(local, w, inner_a, vec2(inner_a.x + inner_width * trail_value, inner_b.y));
	float fill = coverage(local, w, inner_a, vec2(inner_a.x + inner_width * fill_value, inner_b.y));
	vec3 color = outline_color.rgb;
	color = mix(color, track_color.rgb, inner);
	color = mix(color, trail_color.rgb, trail);
	color = mix(color, fill_color.rgb, fill);
	// F4 uses the health bar's exact horizontal edges and fill insets.
	if (poise_fraction >= 0.0 && local.y > bar_size.y + 1.0) {
		vec2 p = local - vec2(0.0, bar_size.y + 2.0);
		outer = coverage(p, w, vec2(0.0), vec2(bar_size.x, 5.0));
		float meter = coverage(p, w, vec2(inner_a.x, 1.0), vec2(inner_a.x + inner_width * poise_fraction, 4.0));
		color = mix(outline_color.rgb, vec3(1.0), meter);
	}
	// COLOR holds the node's modulate (the white hit flash).
	COLOR = vec4(color, outer) * COLOR;
}
