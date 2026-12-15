shader_type spatial;
// BodyDissolve: a model burning away. Draws one surface like its imported
// material (albedo, normal map, roughness) while `progress` (0 → 1) eats
// it: from the top down, broken up by noise, each burning edge glowing
// ember-orange and charred just behind it. Works on skinned meshes and with
// the Mobile renderer. `appear` runs it backwards (a body burning into
// being): the same glowing front, filling in from the feet up instead.
render_mode cull_back, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap;
uniform bool use_normal = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
// Noise breaking up the front (world-space, so no seams across UVs).
uniform sampler2D noise_texture : filter_linear, repeat_enable;
uniform float noise_scale = 0.9;
// How much the front goes top-down (1) versus by noise alone (0).
uniform float height_bias : hint_range(0.0, 1.0) = 0.45;
// World heights of the body's feet and top, for the top-down front.
uniform float bottom = 0.0;
uniform float top = 2.6;
// 0: whole; 1: gone (backwards with `appear`).
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool appear = false;
// The glowing band at the front: its width (in progress units), colour and
// brightness (above 1 it blooms), and the char behind it.
uniform float edge_width = 0.07;
uniform vec3 edge_color : source_color = vec3(1.0, 0.42, 0.08);
uniform float edge_energy = 5.0;
uniform vec3 char_color : source_color = vec3(0.04, 0.03, 0.03);
// A crust of grey ash right at the front (0: none; for crumbling to ash
// with edge_energy 0).
uniform float ash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ash_color : source_color = vec3(0.3, 0.28, 0.26);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Two noise lookups from different planes: a cheap 3D-ish noise.
	vec3 p = world_position * noise_scale;
	float n = 0.5 * texture(noise_texture, p.xz + p.y * vec2(0.37, 0.61)).r
		+ 0.5 * texture(noise_texture, p.xy * 1.7 + vec2(0.5, 0.2)).r;
	float h = clamp((world_position.y - bottom) / max(top - bottom, 0.01), 0.0, 1.0);
	// Low values go first: the top and noise lows burn away first; when
	// appearing, the feet and noise lows fill in first (it rises).
	float value = mix(n, appear ? h : 1.0 - h, height_bias);
	// Stretched so progress 0 shows all and 1 none, edge included.
	float front = progress * (1.0 + edge_width * 2.0) - edge_width;
	float past = appear ? front - value : value - front;
	if (past < 0.0) {
		discard;
	}
	// 1 at the front, 0 a band's width behind it.
	float edge = 1.0 - smoothstep(0.0, edge_width, past);
	vec4 base = texture(albedo_texture, UV) * albedo_color;
	ALBEDO = mix(base.rgb, char_color, smoothstep(0.0, 0.6, edge));
	ALBEDO = mix(ALBEDO, ash_color, ash_amount * smoothstep(0.55, 0.95, edge));
	EMISSION = edge_color * edge_energy * pow(edge, 3.0) * step(0.001, progress) * step(progress, 0.999);
	ROUGHNESS = roughness;
	if (use_normal) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
	}
}
