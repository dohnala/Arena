// Painted lava and short-lived sword marks. The original pass shades the stone.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform float ember_energy = 1.5;
uniform float pulse_energy = 3.5;
uniform float period = 2.4;
uniform float phase = 0.0;
uniform float hit_flash = 0.0;

varying float heat;
// MoltenCuts packs centre/age, sweep/half-length and normal/half-width.
uniform int cut_count = 0;
uniform vec4 cuts[12];
uniform mat4 to_spine;
varying vec3 spine_point;

void vertex() {
	spine_point = (to_spine * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A heartbeat with a softer echo and a long cooling tail.
	float t = fract(TIME / period + phase);
	float beat = smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.13, 0.46, t));
	float echo = smoothstep(0.30, 0.44, t) * (1.0 - smoothstep(0.44, 0.94, t));
	heat = ember_energy + pulse_energy * (beat + 0.55 * echo);
}

vec3 slash(int i) {
	vec3 p = spine_point - cuts[i].xyz;
	float age = cuts[i].w;
	vec4 axis = cuts[i + 1];
	vec4 facing = cuts[i + 2];
	float x = dot(p, axis.xyz) / axis.w;
	float depth = dot(p, facing.xyz);
	float y = dot(p, cross(facing.xyz, axis.xyz));
	// A tapered, slightly broken edge with a quick sweep and a cooling rim.
	y += 0.045 * x * x + 0.009 * sin(21.0 * x) + 0.004 * sin(53.0 * x);
	float taper = max(0.0, 1.0 - x * x);
	float width = facing.w * taper * (1.0 - 0.65 * age);
	float aa = max(fwidth(y), 0.001);
	float core = 1.0 - smoothstep(width - aa, width + aa, abs(y));
	float rim = 1.0 - smoothstep(0.0, width * 3.5 + aa, abs(y));
	float side = smoothstep(0.02, 0.22, depth) * (1.0 - smoothstep(0.9, 1.25, depth));
	float front = mix(-1.0, 1.2, smoothstep(0.0, 0.11, age));
	float stroke = (1.0 - smoothstep(front - 0.2, front, x)) * smoothstep(0.0, 0.25, taper);
	float fade = 1.0 - smoothstep(0.16, 1.0, age);
	vec3 hot = vec3(9.0, 4.1, 0.45) * core * fade + vec3(4.5, 0.48, 0.015) * rim;
	return hot * side * stroke * fade;
}

void fragment() {
	vec3 ink = texture(paint, UV).rgb;
	float lava = smoothstep(0.055, 0.32, ink.r - max(ink.g, ink.b));
	vec3 fire = vec3(ink.r, ink.g * 0.85 + ink.r * 0.045, ink.b * 0.2);
	// Let the red tint read against dark stone. Restore the current heartbeat
	// as the flash fades, without dimming the separate sword marks.
	float glow = 1.0 - smoothstep(0.0, 0.75, hit_flash);
	ALBEDO = fire * lava * heat * glow;
	ALBEDO += hit_flash * vec3(0.0135, 0.001, 0.0005);
	for (int i = 0; i < cut_count; i++) {
		ALBEDO += slash(3 * i);
	}
	ALPHA = 1.0;
}
