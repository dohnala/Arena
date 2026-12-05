shader_type particles;
// Motion of ImpactSparks: every spark starts at the impact point (within
// spawn_radius), flies out at `elevation` degrees above the floor (give or
// take elevation_jitter), any way around, very fast; drag and gravity slow
// and bend it, and it burns out from orange to red within its short life.
// Its speed stretches it (SwordFx-like streaks; GPUParticles3D lines it up
// with its flight, facing the camera).

// Where the sparks start: within this distance (m) of the impact point.
uniform float spawn_radius = 0.15;
// Launch angle (degrees above the floor: 0 along it, 90 straight up), and
// how far a spark may stray from it either way.
uniform float elevation = 45.0;
uniform float elevation_jitter = 15.0;
// Launch speed (m/s), slowing with drag (per second) and pulled down by
// gravity (m/s²).
uniform float speed_min = 10.0;
uniform float speed_max = 18.0;
uniform float drag = 2.5;
uniform float gravity = 5.0;
// Size: each spark a random part of the quad between these, and its length
// stretched with its speed (stretch_slow at rest, 1 at speed_max).
uniform float scale_min = 0.6;
uniform float scale_max = 1.2;
uniform float stretch_slow = 0.5;
// Each spark lives a random part of the lifetime, down to this part.
uniform float life_min = 0.5;
// Colour: hot at the start, cooling to `cool` as it dies (and fading out).
uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform vec4 cool : source_color = vec4(1.0, 0.18, 0.03, 1.0);

float hash(uint x) {
	x = (x ^ 61u) ^ (x >> 16u);
	x *= 9u;
	x = x ^ (x >> 4u);
	x *= 0x27d4eb2du;
	x = x ^ (x >> 15u);
	return float(x) / 4294967295.0;
}

void start() {
	uint seed = NUMBER * 7919u + RANDOM_SEED;
	float around = hash(seed) * TAU;
	float up = radians(elevation + (hash(seed + 1u) * 2.0 - 1.0) * elevation_jitter);
	vec3 way = vec3(cos(around) * cos(up), sin(up), sin(around) * cos(up));
	if (RESTART_POSITION) {
		float r = sqrt(hash(seed + 2u)) * spawn_radius;
		TRANSFORM = mat4(1.0);
		TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + vec3(cos(around), 0.0, sin(around)) * r;
	}
	if (RESTART_VELOCITY) {
		VELOCITY = way * mix(speed_min, speed_max, hash(seed + 3u));
	}
	// x: size, y: age (0..1 of its life), z: its life (s).
	CUSTOM = vec4(mix(scale_min, scale_max, hash(seed + 4u)), 0.0, LIFETIME * mix(life_min, 1.0, hash(seed + 5u)), 0.0);
	COLOR = hot;
}

void process() {
	CUSTOM.y += DELTA / max(CUSTOM.z, 0.001);
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	VELOCITY.y -= gravity * DELTA;
	float t = clamp(CUSTOM.y, 0.0, 1.0);
	COLOR = mix(hot, cool, t);
	COLOR.a = 1.0 - t * t;
	float stretch = mix(stretch_slow, 1.0, clamp(length(VELOCITY) / speed_max, 0.0, 1.0));
	float size = CUSTOM.x * (1.0 - t * 0.5);
	// Only the basis lengths count: the copy pass turns it along the flight.
	TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, size * stretch, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
}
