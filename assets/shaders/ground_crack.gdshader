shader_type spatial;
// Glowing cracks burst into the floor by a heavy strike (see GroundCracks),
// on a flat quad lying just above the floor. The bright cracks glow, feeding
// the level's glow; the texture's rock plates between them only tint and
// darken the floor a little (fading out towards the rim), so the tiles show
// through and the mark blends into the floor. The heat cools from the rim
// inwards (the cracks turn red, then charred dark) before it all fades, the
// rim first and the middle last.
// Premultiplied blend: one pass both darkens (alpha) and adds light (colour).
// Works with the Mobile renderer (no screen or depth reads).
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D crack_texture : source_color, filter_linear_mipmap, repeat_disable;
// Where the floor is under the quad (white: floor; see GroundCracks): the
// rest isn't drawn, so the cracks don't hang out over an edge.
uniform sampler2D floor_mask : hint_default_white, filter_linear, repeat_disable;
// Brightness of the hot cracks; above 1 they bloom with the level's glow.
uniform float glow_intensity : hint_range(0.0, 8.0) = 1.6;
// How bright the rock plates between the cracks are (0: black); they turn
// black towards the middle (fully within black_inner, 0..1 of the radius,
// none from black_outer).
uniform float rock_brightness : hint_range(0.0, 1.0) = 0.35;
uniform float black_inner : hint_range(0.0, 1.0) = 0.1;
uniform float black_outer : hint_range(0.0, 1.0) = 0.6;
// How much the plates cover the floor at the middle (0: not at all, 1:
// fully); they fade out from scorch_inner to scorch_outer (0..1 of the
// radius), so the mark has no hard edge.
uniform float scorch_opacity : hint_range(0.0, 1.0) = 0.75;
uniform float scorch_inner : hint_range(0.0, 1.0) = 0.15;
uniform float scorch_outer : hint_range(0.0, 1.0) = 0.75;
// How dark the cracks stay once cold (0: gone, 1: black lines).
uniform float char_opacity : hint_range(0.0, 1.0) = 0.6;
// How much sooner the rim fades out than the middle (0: all at once).
uniform float fade_inwards : hint_range(0.0, 4.0) = 1.5;
// Which colours count as a crack: from this brightness up (the rock is
// darker), fully at crack_full.
uniform float crack_from : hint_range(0.0, 1.0) = 0.6;
uniform float crack_full : hint_range(0.0, 1.0) = 0.9;

// Set per crack by GroundCracks: how far the cracks and the scorch under
// them have spread out from the centre (0..1 of the radius), how hot the
// cracks still are (1: just struck, 0: cold) and how much of the mark is
// left (1..0).
instance uniform float spread = 1.0;
instance uniform float scorch_spread = 1.0;
instance uniform float heat = 1.0;
instance uniform float fade = 1.0;

// 1 inside a circle growing to `reach` (0..1), with a soft rim.
float grown(float reach, float dist) {
	float edge = reach * 1.15;
	return smoothstep(edge, edge - 0.15, dist);
}

void fragment() {
	vec4 tex = texture(crack_texture, UV);
	// 0 at the centre, 1 at the rim (circle inside the square).
	float dist = length(UV - 0.5) * 2.0;
	float crack = smoothstep(crack_from, crack_full, max(tex.r, tex.g)) * tex.a;
	float cracks = grown(spread, dist) * crack;
	float plates = grown(scorch_spread, dist) * tex.a * (1.0 - crack)
			* smoothstep(scorch_outer, scorch_inner, dist);
	// Hotter near the centre: the rim cools first.
	float hot = clamp(heat * 1.6 - dist * 0.6, 0.0, 1.0);
	vec3 fire = tex.rgb;
	// Cooling turns the cracks from yellow to red (green and blue drop).
	fire.gb = pow(fire.gb, vec2(1.0 + (1.0 - hot) * 3.0));
	vec3 glow = fire * glow_intensity * hot * cracks;
	float plate_alpha = plates * scorch_opacity;
	float char_alpha = cracks * char_opacity;
	// Under the glow: the plates dimmed and blackened towards the middle,
	// the cracks charred dark (else the texture's white-hot middle would stay
	// a pale grey once cold).
	vec3 rock = tex.rgb * rock_brightness * smoothstep(black_inner, black_outer, dist);
	// Fades from the rim in: the rim is gone while the middle still shows.
	float left = clamp(fade * (1.0 + fade_inwards) - dist * fade_inwards, 0.0, 1.0);
	// Only over the floor (the mask's soft steps, sharpened).
	left *= smoothstep(0.35, 0.65, texture(floor_mask, UV).r);
	ALBEDO = (rock * plate_alpha + vec3(0.03, 0.01, 0.0) * char_alpha + glow) * left;
	ALPHA = (plate_alpha + char_alpha) * left;
}
