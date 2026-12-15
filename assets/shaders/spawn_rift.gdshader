shader_type spatial;
// SpawnRift: a burning rune circle on the floor where an enemy is about to
// rise, on a flat quad (UV centre = circle centre) reaching `outer` × the
// circle's radius, room for the rings closing in on it. The circle is
// `rune_texture` (white lines on black: its brightness is the glow) when
// set, else drawn procedurally: two rings with a band of rune marks between
// them and faint spokes inside.
// Per rift (instance uniforms): `reveal` draws the circle on around its
// rim (0 → 1), `glow` its brightness (0: out), `spin` turns it (rad), and
// `charge` (0 → 1 over the telegraph) sends rings in from outside, one
// after another and ever faster, each closing in on the circle and merging
// into its rim; the last merges as the enemy rises.
// Additive and unshaded, works with the Mobile renderer.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.42, 0.08);
uniform float energy = 3.0;
uniform float rune_count = 14.0;
uniform sampler2D rune_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_rune_texture = false;
// How far (× the circle's radius) the quad, and the rings' start, reach.
uniform float outer = 1.6;

instance uniform float reveal : hint_range(0.0, 1.0) = 1.0;
instance uniform float glow : hint_range(0.0, 2.0) = 1.0;
instance uniform float spin = 0.0;
instance uniform float charge : hint_range(0.0, 1.0) = 0.0;

// The closing rings: when each starts and how long it takes (in charge),
// quicker and quicker.
const float RING_START[4] = float[](0.0, 0.3, 0.55, 0.75);
const float RING_TIME[4] = float[](0.45, 0.38, 0.3, 0.25);

float hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

// A line of half-width `w` at distance `d`, soft-edged.
float line(float d, float w) {
	return 1.0 - smoothstep(w * 0.5, w, abs(d));
}

// The circle's own lines (1 = its rim) at `p`, angle `turn` (0..1).
float rune(vec2 p, float r, float turn) {
	if (use_rune_texture) {
		float c = cos(spin);
		float s = sin(spin);
		vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
		vec3 texel = texture(rune_texture, q * 0.5 + 0.5).rgb;
		return max(texel.r, max(texel.g, texel.b));
	}
	float shape = line(r - 0.9, 0.025) + line(r - 0.84, 0.01) + line(r - 0.6, 0.018);
	// Runes in the band between the rings: per segment, a few strokes
	// chosen by a hash.
	float segment = floor(turn * rune_count);
	vec2 q = vec2(fract(turn * rune_count), (r - 0.64) / 0.17);
	float runes = 0.0;
	if (q.y > 0.0 && q.y < 1.0 && q.x > 0.18 && q.x < 0.82) {
		float u = (q.x - 0.18) / 0.64;
		float h1 = hash(segment);
		float h2 = hash(segment + 17.0);
		float h3 = hash(segment + 41.0);
		float stroke = 0.09;
		runes += line(u - 0.5, stroke);
		runes += step(0.4, h1) * line(q.y - mix(0.2, 0.8, h2), stroke) * step(abs(u - 0.5), 0.35);
		runes += step(0.55, h3) * line((u - 0.5) - (q.y - 0.5) * mix(-0.8, 0.8, h1), stroke);
		runes += step(0.7, h2) * line(length(vec2(u - 0.5, q.y - 0.5) * vec2(1.0, 1.4)) - 0.28, stroke * 0.8);
	}
	shape += clamp(runes, 0.0, 1.0) * 0.85;
	// Faint spokes inside.
	shape += line(fract(turn * 7.0) - 0.5, 0.06) * smoothstep(0.6, 0.15, r) * smoothstep(0.05, 0.2, r) * 0.35;
	return clamp(shape, 0.0, 1.0);
}

void fragment() {
	// In circle radii: the circle's rim at 1.
	vec2 p = (UV * 2.0 - 1.0) * outer;
	float r = length(p);
	if (r > outer) {
		discard;
	}
	float a = atan(p.y, p.x) + spin;
	float turn = fract(a / TAU + 1.0);
	// Drawn on around the rim: from angle 0, `reveal` of the way round.
	float drawn = smoothstep(0.0, 0.02, reveal - turn);
	float light = r <= 1.0 ? rune(p, r, turn) * drawn : 0.0;
	// A glow pooled at the centre (faint behind a texture's own centre).
	light += smoothstep(0.6, 0.0, r) * (use_rune_texture ? 0.08 : 0.25) * reveal;
	// The rings closing in.
	for (int i = 0; i < 4; i++) {
		float t = (charge - RING_START[i]) / RING_TIME[i];
		if (t > 0.0 && t < 1.0) {
			float eased = t * t;
			float at = mix(outer * 0.97, 0.92, eased);
			// Fading in from outside, brightest as it reaches the rim.
			float strength = smoothstep(0.0, 0.25, t) * mix(0.45, 1.0, eased);
			light += line(r - at, mix(0.018, 0.03, eased)) * strength;
		}
	}
	// A slow flicker, like flame.
	float flicker = 0.85 + 0.15 * sin(TIME * 13.0 + turn * 40.0) * sin(TIME * 7.3);
	ALBEDO = color * energy * light * glow * flicker;
}
