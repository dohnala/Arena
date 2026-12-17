shader_type spatial;
// A broad, low-glow rim straddles the damage radius. The inside stays translucent.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Fraction of real airborne time elapsed, including the faster descent.
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.2;
	float aa = max(fwidth(r), 0.002);
	float inside = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	float edge = abs(r - 1.0);
	float rim = 1.0 - smoothstep(0.012, 0.022 + 2.0 * aa, edge);
	float halo = exp(-edge * 60.0);
	float wave = abs(r - progress);
	float ring = (1.0 - smoothstep(0.001, 0.004 + aa, wave)) * smoothstep(0.0, 0.08, progress);
	float fill = 1.0 - smoothstep(progress - aa, progress + aa, r);
	vec3 tint = vec3(0.24, 0.009, 0.006);
	vec3 colour = mix(tint, vec3(0.75, 0.014, 0.002), halo);
	colour = mix(colour, vec3(0.88, 0.18, 0.016), ring * inside);
	ALBEDO = mix(colour, vec3(1.05, 0.075, 0.008), rim);
	ALPHA = clamp(inside * (0.14 + 0.09 * fill) + 0.25 * halo + rim + 0.42 * ring * inside, 0.0, 1.0);
}
