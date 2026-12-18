shader_type spatial;
// A broad, low-glow rim straddles the damage radius. The inside stays translucent.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Jump rings and overhand arcs expand radially. Swipe lines rotate across the sector in hand order.
uniform float half_arc = 0.0;
uniform float sweep = 1.0;
varying vec2 floor_point;

void vertex() {
	floor_point = VERTEX.xz * 2.2;
}

uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.2;
	float aa = max(fwidth(r), 0.002);
	float boundary = r - 1.0;
	float countdown = r - progress;
	if (half_arc > 0.0) {
		float angle = atan(floor_point.x, -floor_point.y);
		// Cap angular distances at a quarter turn to measure to the ray's tip behind it.
		if (half_arc < PI) {
			float side = r * sin(clamp(abs(angle) - half_arc, -PI * 0.5, PI * 0.5));
			boundary = max(boundary, side);
		}
		if (sweep != 0.0) {
			float line = mix(-half_arc, half_arc, progress);
			countdown = r * sin(clamp(angle * sweep - line, -PI * 0.5, PI * 0.5));
		}
	}
	float inside = 1.0 - smoothstep(-aa, aa, boundary);
	float edge = abs(boundary);
	float rim = 1.0 - smoothstep(0.012, 0.022 + 2.0 * aa, edge);
	float halo = exp(-edge * 60.0);
	float wave = abs(countdown);
	float ring = (1.0 - smoothstep(0.001, 0.004 + aa, wave)) * smoothstep(0.0, 0.08, progress);
	float fill = 1.0 - smoothstep(-aa, aa, countdown);
	vec3 tint = vec3(0.24, 0.009, 0.006);
	vec3 colour = mix(tint, vec3(0.75, 0.014, 0.002), halo);
	colour = mix(colour, vec3(0.88, 0.18, 0.016), ring * inside);
	ALBEDO = mix(colour, vec3(1.05, 0.075, 0.008), rim);
	ALPHA = clamp(inside * (0.14 + 0.09 * fill) + 0.25 * halo + rim + 0.42 * ring * inside, 0.0, 1.0);
}
