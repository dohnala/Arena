shader_type spatial;
// Fire trail behind a swinging sword (see SwordFx). Additive and unshaded, so
// black in the texture is invisible and bright parts feed the level's glow.
// The texture's alpha channel isn't used here: sword_trail_border.gdshader
// (the next pass) draws it as a dark border around the flame.
// Works with the Mobile renderer (no screen or depth reads).
//
// UV.x: along the trail, 1 at its front (the blade), 0 a lifetime behind it.
// UV.y: across the blade, 0 at the tip, 1 towards the hilt.
// COLOR.a: fades the whole trail point out as it ages (COLOR.r: how fresh it
// is, for the border pass).
//
// The texture is one flame laid along the trail: wispy tail on the left, the
// bright core in the middle, a thin point on the right at the blade.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D trail_texture : source_color, filter_linear_mipmap, repeat_disable;
// Brightness; above 1 the core blooms with the level's glow.
uniform float intensity : hint_range(0.0, 6.0) = 2.0;
// Where in the texture (0..1 along it) the blade end and the tail end of the
// trail sample (same in sword_trail_border.gdshader).
uniform float head = 0.99;
uniform float tail = 0.01;
// Flicker: how much the flame shifts along the trail while it burns.
uniform float flicker : hint_range(0.0, 0.1) = 0.02;
// Cools the flame: the texture's green and blue are raised to this power, so
// only its hottest middle stays yellow and white and the rest turns orange
// and red (1: the texture's own colours).
uniform float cooling : hint_range(1.0, 6.0) = 1.0;
// The sides (towards the long edges) darken and cool like the old end does:
// how much darker the edges get (0: not at all, 1: black) and how much more
// they're cooled towards red.
uniform float side_darken : hint_range(0.0, 1.0) = 0.3;
uniform float side_cooling : hint_range(0.0, 4.0) = 0.0;

void fragment() {
	float u = mix(tail, head, UV.x);
	// A little wobble so the flame isn't frozen while the trail burns (none at
	// the blade, where the trail is attached).
	u += sin(UV.y * 17.0 + TIME * 23.0) * flicker * (1.0 - UV.x);
	vec3 fire = texture(trail_texture, vec2(u, UV.y)).rgb;
	// 0 in the middle of the width, 1 at either edge.
	float side = abs(UV.y * 2.0 - 1.0);
	fire.gb = pow(fire.gb, vec2(cooling + side_cooling * side));
	fire *= 1.0 - side_darken * side * side;
	ALBEDO = fire * intensity * COLOR.a;
}
