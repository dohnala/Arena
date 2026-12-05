shader_type spatial;
// Dust kicked up behind a charging player: drawn by a SwordFx trail that
// follows a point at the feet (see player_model.tscn). Unlike the flame, it
// covers the floor (alpha blended), coloured as the texture is painted.
//
// UV.x: along the trail, 1 at its front (the player), 0 a lifetime behind.
// COLOR.a: fades the whole trail point out as it ages.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D trail_texture : source_color, filter_linear_mipmap, repeat_disable;
// Where in the texture (0..1 along it) the front and the tail of the trail
// sample.
uniform float head = 0.99;
uniform float tail = 0.01;
// How solid the dust is and how bright (it isn't lit, so this matches it to
// the level).
uniform float opacity : hint_range(0.0, 1.0) = 0.85;
uniform float brightness : hint_range(0.0, 2.0) = 0.8;

void fragment() {
	vec4 dust = texture(trail_texture, vec2(mix(tail, head, UV.x), UV.y));
	ALBEDO = dust.rgb * brightness;
	ALPHA = dust.a * opacity * COLOR.a;
}
