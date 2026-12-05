shader_type spatial;
// Colour pass of a charge afterimage (see ChargeGhosts): a see-through,
// tinted copy of the character, brighter towards its outline (rim), fading
// out as it ages. Only its front surface shows (charge_ghost_depth.gdshader
// draws the depth first).
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

// Colour of the body and of its outline.
uniform vec4 tint : source_color = vec4(0.42, 0.4, 0.42, 1.0);
uniform vec4 rim_color : source_color = vec4(0.85, 0.83, 0.85, 1.0);
// How see-through the body is (0: invisible) and how much the outline adds.
uniform float body_alpha : hint_range(0.0, 1.0) = 0.15;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.35;
// How sharp the outline is (higher: thinner).
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
// Set by ChargeGhosts: 1 when taken, 0 when gone.
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = mix(tint.rgb, rim_color.rgb, rim);
	ALPHA = clamp(body_alpha + rim * rim_alpha, 0.0, 1.0) * fade;
}
