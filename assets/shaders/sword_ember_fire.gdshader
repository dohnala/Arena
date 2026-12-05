shader_type spatial;
// Fire pass of SwordEmbers: each ember a flame wisp (flame_texture, its tip
// up; SwordEmbers lines it up with the swing, the tip trailing back) that
// burns in the wisp's own colours, then cools to orange and red, shrinking,
// and dies out early in its life, so only the trail's head burns, like a
// swung torch, and its smoke (sword_ember_smoke.gdshader) takes over right behind it. Each
// ember starts at a random heat (mostly the hottest), so the colours mix
// instead of running in a clean gradient. Additive and unshaded like the
// swing trail, so the hot embers feed the level's glow.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D flame_texture : source_color, filter_linear_mipmap, repeat_disable;
// Brightness; above 1 the embers bloom with the level's glow.
uniform float intensity : hint_range(0.0, 8.0) = 2.6;
// Colours as an ember cools: hot (after the wisp's own colours), cooling
// (orange), dying (red).
uniform vec4 hot : source_color = vec4(1.0, 0.72, 0.12, 1.0);
uniform vec4 cooling : source_color = vec4(1.0, 0.36, 0.04, 1.0);
uniform vec4 dying : source_color = vec4(0.7, 0.06, 0.02, 1.0);
// Where along the cooling (0: born, 1: burnt out) it's hot, orange and red.
uniform float hot_at : hint_range(0.0, 1.0) = 0.12;
uniform float cooling_at : hint_range(0.0, 1.0) = 0.4;
uniform float dying_at : hint_range(0.0, 1.0) = 0.7;
// Part of its life by which an ember born at full heat burns out.
uniform float burn_out : hint_range(0.05, 1.0) = 0.4;
// How far along the cooling an ember may already start (0..1), and how
// strongly the start favours full heat (higher: more embers start yellow).
uniform float max_head_start : hint_range(0.0, 1.0) = 0.9;
uniform float hot_bias : hint_range(1.0, 8.0) = 1.6;
// Size of a flame when it has burnt out, as a part of its size at birth
// (it shrinks as it cools); the big, dim ones shrink less, holding the
// trail's body.
uniform float end_size : hint_range(0.0, 1.0) = 0.05;
uniform float big_end_size : hint_range(0.0, 1.0) = 0.6;
// Brightness of the big, dim embers that fill the trail in (a part of the
// small ones').
uniform float big_brightness : hint_range(0.0, 1.0) = 0.35;

varying vec4 ember;
varying float cooled;

void vertex() {
	// x: size, y: part of its life, z: its life (s), w: a random number
	// (plus 1 for a big ember).
	ember = INSTANCE_CUSTOM;
	// How far it has cooled (0: born, 1: burnt out): its age, plus a random
	// head start, mostly none.
	float head_start = pow(fract(fract(ember.w) * 7.31 + 0.17), hot_bias) * max_head_start;
	cooled = ember.y / burn_out + head_start;
	// Shrinks as it cools (the smoke pass keeps its own size).
	VERTEX *= mix(1.0, ember.w >= 1.0 ? big_end_size : end_size, clamp(cooled, 0.0, 1.0));
}

void fragment() {
	bool big = ember.w >= 1.0;
	float random = fract(ember.w);
	// The quad's top points along its flight: flipped, the flame's tip
	// trails back. Mirrored at random, for variety.
	vec2 uv = vec2(random < 0.5 ? UV.x : 1.0 - UV.x, 1.0 - UV.y);
	vec4 flame = texture(flame_texture, uv);
	float dim = big ? big_brightness : 1.0;
	vec3 color = mix(hot.rgb, cooling.rgb, smoothstep(hot_at, cooling_at, cooled));
	color = mix(color, dying.rgb, smoothstep(cooling_at, dying_at, cooled));
	// The wisp's own colours while hottest, then the cooling colours.
	color = mix(flame.rgb, color * flame.a, smoothstep(0.0, hot_at, cooled)) * dim;
	float alive = 1.0 - smoothstep(dying_at, 1.0, cooled);
	ALBEDO = color * alive * intensity;
}
