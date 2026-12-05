shader_type spatial;
// Smoke pass of SwordEmbers: as an ember's fire dies
// (sword_ember_fire.gdshader, early in its life), it leaves a puff of dark
// smoke in its place that grows a little and fades away.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 smoke_color : source_color = vec4(0.05, 0.035, 0.03, 1.0);
// How dark the smoke gets at most (0..1).
uniform float opacity : hint_range(0.0, 1.0) = 0.35;
// Part of the ember's life when its smoke appears, is thickest, and is gone
// (1: at the ember's end).
uniform float appear : hint_range(0.0, 1.0) = 0.12;
uniform float thickest : hint_range(0.0, 1.0) = 0.25;
uniform float gone : hint_range(0.0, 1.0) = 1.0;
// How much bigger than the ember the smoke grows by its end.
uniform float growth : hint_range(1.0, 4.0) = 2.8;

varying vec4 ember;

void vertex() {
	ember = INSTANCE_CUSTOM;
	// x: size, y: part of its life.
	VERTEX *= mix(1.0, growth, smoothstep(appear, 1.0, ember.y));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float age = ember.y;
	vec2 p = (UV - 0.5) * 2.0;
	float puff = clamp(1.0 - length(p) - noise(p * 2.0 + fract(ember.w) * 53.0) * 0.45, 0.0, 1.0);
	puff = sqrt(puff);
	float amount = smoothstep(appear, thickest, age) * (1.0 - smoothstep(thickest, gone, age));
	ALBEDO = smoke_color.rgb;
	ALPHA = puff * amount * opacity;
}
