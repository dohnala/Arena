// Shared by charge_flame.gdshader and its border pass
// (charge_flame_border.gdshader), so the border moves with the flame.
//
// UV.x: along the blade, 1 at the tip. UV.y: across it.

uniform sampler2D flame_texture : source_color, filter_linear_mipmap, repeat_disable;
// Set by ChargeFx: 0 out, 1 burning. The flame grows back from the tip as it
// rises and draws back into the tip as it falls.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// How much the tongues wave across the blade and flicker along it (none at
// the tip, the most at the tail).
uniform float wave : hint_range(0.0, 0.2) = 0.05;
uniform float flicker : hint_range(0.0, 0.1) = 0.03;
// How fast (per second) the waves run back along the flame.
uniform float wave_speed : hint_range(0.0, 60.0) = 26.0;
// See-through towards the tail (around the character), solid at the tip:
// the tail shows at tail_opacity, rising to full from solid_from to
// solid_full (0..1 along the flame, 1 at the tip).
uniform float tail_opacity : hint_range(0.0, 1.0) = 0.2;
uniform float solid_from : hint_range(0.0, 1.0) = 0.45;
uniform float solid_full : hint_range(0.0, 1.0) = 0.9;

// Where the texture is sampled for `uv` at `time` (the waving flame).
vec2 flame_uv(vec2 uv, float time) {
	float loose = 1.0 - uv.x;  // 0 at the tip, 1 at the tail
	vec2 at = uv;
	at.y += sin(uv.x * 11.0 + time * wave_speed) * wave * loose;
	at.x += sin(uv.y * 15.0 + time * wave_speed * 0.8) * flicker * loose;
	return at;
}

// How much of the flame shows at `uv` (0..1): only the part from the tip back
// to `strength`, with a soft end.
// It also fades towards the tail (see tail_opacity).
float flame_shown(vec2 uv) {
	float reach = strength * 1.15;
	float solid = mix(tail_opacity, 1.0, smoothstep(solid_from, solid_full, uv.x));
	return smoothstep(1.0 - reach, 1.0 - reach + 0.15, uv.x) * solid;
}
