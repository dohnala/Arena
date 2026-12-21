shader_type spatial;
// Silver Edge keeps the bright rim on the swing only. Scattered graphite
// wisps let the actual steel show through between attacks.
// Smoke rises from grip to tip on the blade and charge. The roots stay
// close to the steel while the tips curl farther to the sides.
// A translucent base keeps the thinner curls connected.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color;
uniform bool aura = false;
uniform bool silver = false;
uniform bool thrust = false;
uniform float strength = 1.0;
// Blade lengths per second, towards decreasing V on the blade quad.
uniform float flow_speed : hint_range(0.0, 4.0) = 0.48;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 73.7))) * 4375.13);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
			mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}

// Roll small, ragged puffs around the edges of slower, larger clouds.
float billows(vec2 p, float t) {
	vec2 drift = vec2(grain(p * 0.63 + vec2(t, -t) * 0.52),
			grain(p.yx * 0.74 + vec2(-0.4, 0.73) * t + 9.0)) - 0.5;
	vec2 q = p + drift * 1.65;
	float cloud = grain(q + vec2(0.23, 0.72) * t);
	vec2 eddy = mat2(vec2(1.7, 1.3), vec2(-1.3, 1.7)) * q;
	float roll = grain(eddy + vec2(-0.62, 0.43) * t);
	float dust = grain(eddy * 2.2 + drift + vec2(0.44, -0.75) * t);
	return smoothstep(0.2, 0.81, 0.48 * cloud + 0.32 * roll + 0.20 * dust);
}

void vertex() {
	if (aura) {
		// Bring the veil in front of the steel while retaining scene depth testing.
		MODELVIEW_MATRIX[3].z += 0.085;
		// Keep the long axis on the real blade as the wrist turns.
		vec3 axis = normalize(MODELVIEW_MATRIX[1].xyz);
		vec3 side = cross(axis, vec3(0,0,1));
		if (length(side) > 0.001) {
			MODELVIEW_MATRIX[0].xyz = normalize(side);
		}
	}
}

// Two independently rolling fields bend the flame roots sideways and
// stretch their tips around the black spine.
vec4 blade_flame(vec2 uv, float t) {
	// Advect the whole pattern but keep its silhouette fixed to the sword.
	vec2 flow = uv + vec2(0.0, t * flow_speed);
	float sway = mix(0.3, 1.0, 1.0 - uv.y);
	flow.x += sway * (0.06 * sin(flow.y * 13.0 - t * 2.2) + 0.03 * sin(flow.y * 23.0 + t * 3.1));
	vec2 p = flow * vec2(3.2, 6.5);
	t *= 1.1;
	vec2 curl = vec2(grain(p + vec2(0.63, 1.17) * t),
			grain(p.yx * 1.31 + vec2(-0.74, 0.52) * t + 17.0)) - 0.5;
	vec2 q = p + curl * vec2(1.3, 0.8);
	float fire = grain(q * 1.55 + vec2(-0.38, 1.4) * t);
	fire += 0.42 * grain(q * 3.4 + vec2(0.8, -0.5) * t);
	float flicker = grain(q * vec2(6.0, 4.0) + vec2(-0.9, 2.1) * t) - 0.5;
	fire += 0.45 * flicker;
	float d = abs(uv.x - 0.5 + 0.065 * curl.x);
	float ends = smoothstep(0.02, 0.145, uv.y) * (1.0 - smoothstep(0.86, 0.98, uv.y));
	float width = mix(0.085, 0.20, smoothstep(0.09, 0.4, uv.y));
	float core = 1.0 - smoothstep(width, width + 0.055, abs(uv.x - 0.5));
	float puff = billows(flow * vec2(4.0, 15.0), t);
	float fringe = width + 0.045 + 0.24 * puff + 0.12 * curl.y;
	float smoke = 1.0 - smoothstep(width * 0.67, min(0.46, fringe + 0.06), d);
	float heat = smoothstep(0.38, 1.04, fire - 1.7 * abs(d - width))
			* smoothstep(0.025, width, d);
	float cinder = smoothstep(0.18, 0.86, grain(q * 5.2 + curl + t * 0.42));
	float red = 0.007 + 0.19 * puff * puff + (0.09 + 0.31 * cinder) * heat * heat;
	return vec4(tint.rgb * red, ends * max((0.89 + 0.08 * puff) * core,
			smoke * (0.24 + 0.66 * puff)));
}

vec4 swing(vec2 uv_in, float age) {
	float u = uv_in.x;
	float v = uv_in.y;
	vec2 p = vec2(u * 6.0 + age, v * 16.0);
	float turbulence = grain(p) + 0.45 * grain(p * 3.1) + 0.22 * grain(p * 8.0) - 0.83;
	float y = v + turbulence * (0.024 + 0.055 * u);
	float strand = grain(vec2(u * 2.2, y * 24.0)) + 0.35 * grain(vec2(u * 5.0, y * 72.0));
	float edge = 0.13 + 0.98 * pow(u, 1.12) - age * 0.8;
	float mask = smoothstep(0.0, 0.065, v) * smoothstep(0.0, 0.06, u)
			* (1.0 - smoothstep(edge - 0.15, edge + 0.08, y - 0.28 * (strand - 0.63)))
			* (1.0 - smoothstep(0.85, 1.0, v)) * pow(1.0 - age, 2.0);
	float ink = strand * 0.83 + 0.1 + 0.68 * turbulence;
	// Slow billows break up the red seams without adding sparks.
	float smoke = grain(p * 0.72 + vec2(TIME * 1.6, age * 3.0)) + turbulence * 0.52;
	float light = smoothstep(0.72, 1.17, ink + 0.45 * (smoke - 0.5));
	// A smooth layer runs all the way from the cutting edge to the hilt.
	// The longer outside edge survives as the inner edge trails off.
	float body = smoothstep(0.0, 0.045, v) * (1.0 - smoothstep(0.89, 1.0, v))
			* smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.18, 0.78, age))
			* (1.0 - smoothstep(0.02 + 0.92 * u, 0.18 + u, v));
	float puff = billows(vec2(u * 15.0 + age * 2.0, v * 9.0 + turbulence), TIME);
	float fluff = smoothstep(0.0, 0.08, v) * (1.0 - smoothstep(0.76, 1.0, v))
			* smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.05, 0.75, age))
			* (1.0 - smoothstep(0.04 + u, 0.42 + u, v)) * puff;
	float core = max(max(body, mask), fluff) * (0.58 + 0.42 * smoothstep(0.0, 0.72, u));
	float vein = smoothstep(0.42, 0.93, strand + turbulence * 0.26);
	float pulse = grain(vec2(u * 13.0 + age, y * 18.0) + turbulence * 0.68);
	float hot = smoothstep(0.34, 0.91, pulse + 0.18 * turbulence);
	vec3 glow = tint.rgb * (0.006 + 0.19 * puff * puff + 0.04 * vein
			+ (0.045 + 0.46 * hot) * light * light);
	float haze = smoothstep(0.2, 0.86, smoke);
	return vec4(glow, core * (0.46 + 0.36 * puff + 0.12 * haze) * tint.a);
}

void fragment() {
	vec4 effect;
	if (aura) {
		effect = blade_flame(UV, TIME);
	} else if (thrust) {
		// The charge card runs along +U. Taper the wake into the sword point.
		vec2 local = vec2(0.5 + (UV.y - 0.5) * (1.0 + UV.x * UV.x), 1.0 - UV.x);
		effect = blade_flame(local, TIME);
		effect.a *= strength * smoothstep(0.0, 0.48, UV.x) * tint.a;
	} else {
		effect = swing(UV, 1.0 - COLOR.r);
	}
	if (silver) {
		float hi = smoothstep(0.05, 0.31, effect.r);
		if (aura || thrust) {
			effect.rgb = vec3(0.016 + 0.25 * hi);
			effect.a *= mix(0.045, thrust ? 0.52 : 0.24, hi);
		} else {
			float rim = 1.0 - smoothstep(0.0, 0.052, abs(UV.y - 0.065));
			effect.rgb = vec3(0.1 + 0.14 * hi + rim * 0.42);
			effect.a *= 0.18 + 0.26 * hi + 0.38 * rim;
		}
	}
	ALBEDO = effect.rgb;
	ALPHA = effect.a;
}
