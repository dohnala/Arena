shader_type particles;
// Motion of SwordEmbers: every frame the emitter spawns its embers in the
// strip the blade swept since the previous frame (between the edges
// from_inner / from_outer and to_inner / to_outer, world space), randomly
// across its width; they stay about where they were born, the smoke they
// turn into rising a little. Their colour and look come from the draw
// passes (sword_ember_fire.gdshader, sword_ember_smoke.gdshader), which read
// each ember's age and size from CUSTOM.

// The strip swept this frame. 0 while no trail burns: embers due now don't
// start.
uniform float sweeping = 0.0;
// Part of the embers due this frame that start (0..1): the blade moving
// slowly sweeps a thin strip, which gets fewer of them, so the trail is as
// dense all along.
uniform float keep = 1.0;
uniform vec3 from_inner;
uniform vec3 from_outer;
uniform vec3 to_inner;
uniform vec3 to_outer;
// The inner edge's distance from the swing's centre as a part of the outer
// edge's: the outer part of the strip sweeps more ground, so it gets more
// embers to be as dense.
uniform float inner_ratio = 0.5;
// Flow mode (1), for a thrust: the embers start at one point ahead of the
// blade (along from_outer..to_outer, its path this frame) and are pushed
// aside, both ways along flow_side (across the thrust, in the camera's
// plane) at up to flow_speed (m/s), and on along the thrust (flow_push,
// m/s); drag stops them, so as the player runs through them they part
// around the sword and body like air. Only the push along the thrust is
// their VELOCITY (the sideways drift is kept apart, in USERDATA1), so every
// flame (turned along its velocity) lies along the thrust. flow_size scales
// their size.
uniform float flowing = 0.0;
uniform vec3 flow_side = vec3(1.0, 0.0, 0.0);
uniform float flow_speed = 7.0;
uniform float flow_push = 4.0;
uniform float flow_size = 1.0;
// Size (m, the flame's length) of a small ember, a random one between these.
uniform float size_min = 0.12;
uniform float size_max = 0.24;
// Part of the embers that are big and dim (filling the trail in), and
// their size (m).
uniform float big_part = 0.3;
uniform float big_min = 0.26;
uniform float big_max = 0.42;
// Each ember lives a random part of the lifetime, down to this part, and
// less towards the strip's sides: down to edge_life of it at the very edge,
// so the trail tapers to a long point behind the blade.
uniform float life_min = 0.7;
uniform float edge_life = 0.2;
// Each ember starts drifting the way the blade swept (m/s), so it lines up
// with the swing (the draw passes turn its flame along its flight), give or
// take a slight random drift (m/s); drag slows it (per second). The smoke
// rises (m/s at the end of its life).
uniform float sweep_speed = 0.5;
uniform float drift = 0.08;
uniform float drag = 4.0;
uniform float rise = 0.6;

float hash(uint x) {
	x = (x ^ 61u) ^ (x >> 16u);
	x *= 9u;
	x = x ^ (x >> 4u);
	x *= 0x27d4eb2du;
	x = x ^ (x >> 15u);
	return float(x) / 4294967295.0;
}

void start() {
	uint seed = NUMBER * 7919u + RANDOM_SEED + uint(TIME * 977.0) * 31u;
	if (sweeping < 0.5 || hash(seed + 8u) > keep) {
		ACTIVE = false;
	}
	if (RESTART_POSITION) {
		// Across the blade (area-even: more towards the outer edge) and
		// along the frame's sweep.
		float k = clamp(inner_ratio, 0.0, 0.99);
		float across = (sqrt(mix(k * k, 1.0, hash(seed))) - k) / (1.0 - k);
		float along = hash(seed + 1u);
		vec3 from_point = mix(from_inner, from_outer, across);
		vec3 to_point = mix(to_inner, to_outer, across);
		TRANSFORM = mat4(1.0);
		TRANSFORM[3].xyz = mix(from_point, to_point, along);
		// 1 in the middle of the strip, 0 at its sides.
		CUSTOM.y = flowing > 0.5 ? 1.0 : 1.0 - abs(across * 2.0 - 1.0);
	}
	if (RESTART_VELOCITY) {
		vec3 swept = to_outer - from_outer;
		vec3 way = length(swept) > 1e-4 ? normalize(swept) : vec3(0.0, 0.0, -1.0);
		vec3 jitter = (vec3(hash(seed + 2u), hash(seed + 3u), hash(seed + 4u)) * 2.0 - 1.0) * drift;
		if (flowing > 0.5) {
			// Either side, mostly well aside (few stay on the line).
			float aside = hash(seed + 13u) * 2.0 - 1.0;
			aside = sign(aside) * sqrt(abs(aside));
			VELOCITY = way * flow_push * mix(0.6, 1.0, hash(seed + 14u));
			USERDATA1 = vec4(flow_side * aside * flow_speed + jitter, 0.0);
		} else {
			VELOCITY = way * sweep_speed + jitter;
			USERDATA1 = vec4(0.0);
		}
	}
	// x: size, y: age (0..1 of its life), z: its life (s), w: a random
	// number for the passes (its shape), plus 1 for a big ember.
	bool big = hash(seed + 9u) < big_part;
	float size = big ? mix(big_min, big_max, hash(seed + 5u)) : mix(size_min, size_max, hash(seed + 5u));
	size *= flowing > 0.5 ? flow_size : 1.0;
	float centre = CUSTOM.y;
	CUSTOM = vec4(size, 0.0, LIFETIME * mix(life_min, 1.0, hash(seed + 6u)) * mix(edge_life, 1.0, centre),
			hash(seed + 7u) + (big ? 1.0 : 0.0));
	COLOR = vec4(1.0);
}

void process() {
	CUSTOM.y += DELTA / max(CUSTOM.z, 0.001);
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
	// Burning embers hang in the air; the smoke drifts up as it thins.
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	// The sideways drift (flow mode), slowing the same.
	TRANSFORM[3].xyz += USERDATA1.xyz * DELTA;
	USERDATA1.xyz *= max(1.0 - drag * DELTA, 0.0);
	VELOCITY.y += rise * smoothstep(0.35, 1.0, CUSTOM.y) * DELTA * 2.0;
	float size = CUSTOM.x;
	TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, size, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
}
