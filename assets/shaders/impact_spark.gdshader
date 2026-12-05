shader_type spatial;
// One spark of ImpactSparks: a soft glowing streak on a quad stretched along
// its flight (the particle's colour sets its hue and fade). Additive and
// unshaded, so it feeds the level's glow. Works with the Mobile renderer.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Brightness; above 1 the sparks bloom with the level's glow.
uniform float intensity : hint_range(0.0, 8.0) = 4.0;
// Sharpness of the streak's falloff (higher: a thinner, harder core).
uniform float sharpness : hint_range(0.5, 6.0) = 2.0;

void fragment() {
	// 0 in the middle of the quad, 1 at its edge (an ellipse along the streak).
	float d = length((UV - 0.5) * 2.0);
	float glow = pow(clamp(1.0 - d, 0.0, 1.0), sharpness);
	// The hot middle burns whiter than the edge.
	vec3 color = mix(COLOR.rgb, vec3(1.0, 0.75, 0.35), pow(glow, 6.0));
	ALBEDO = color * glow * intensity * COLOR.a;
}
