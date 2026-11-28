shader_type spatial;
// Unlit rock for the mass under a floating platform.
// - Not affected by any light (unshaded) and ignores fog.
// - Texture projected in world space, so any box size stays seamless.
// - Fades from `top_brightness` at the top edge to pure black at
//   `fade_depth_m` below it, like a cliff falling into darkness.
render_mode unshaded, fog_disabled, cull_back;

uniform sampler2D rock_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Metres covered by one repeat of the texture.
uniform float repeat_m = 8.0;
// World height where the fade starts (the top edge, normally the floor).
uniform float top_height = 0.0;
// How far below the top it takes to reach full black (metres).
uniform float fade_depth_m = 10.0;
// Brightness multiplier at the top edge (1 = texture as painted).
uniform float top_brightness : hint_range(0.0, 3.0) = 1.0;
// Shape of the fade: >1 darkens faster near the top, <1 keeps it lighter longer.
uniform float fade_curve : hint_range(0.2, 4.0) = 1.5;

group_uniforms EdgeBand;
// Optional cut-stone texture for the top rows, so the floor edge ends in a
// tidy course of stones that lines up with the tiles, then blends into rock.
uniform sampler2D edge_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_edge = true;
// Metres covered by one repeat of the edge texture.
uniform float edge_repeat_m = 8.0;
// Depth of the solid cut-stone band below the top (metres).
uniform float edge_band_m = 1.0;
// Distance over which the band blends into the rock (metres).
uniform float edge_blend_m = 1.0;
group_uniforms;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	vec2 uv;
	if (n.y >= n.x && n.y >= n.z) {
		uv = world_pos.xz;
	} else if (n.x > n.z) {
		uv = vec2(world_pos.z, -world_pos.y);
	} else {
		uv = vec2(world_pos.x, -world_pos.y);
	}
	vec3 rock = texture(rock_texture, uv / repeat_m).rgb;

	float below_m = top_height - world_pos.y;
	if (use_edge && !(n.y >= n.x && n.y >= n.z)) {
		// Rows counted down from the top edge, so the first course of stones
		// starts exactly at the floor.
		vec2 euv = vec2(uv.x, below_m) / edge_repeat_m;
		vec3 edge = texture(edge_texture, euv).rgb;
		float w = 1.0 - smoothstep(edge_band_m, edge_band_m + edge_blend_m, below_m);
		rock = mix(rock, edge, w);
	}

	float depth = clamp(below_m / fade_depth_m, 0.0, 1.0);
	float light = pow(1.0 - depth, fade_curve) * top_brightness;
	ALBEDO = rock * light;
}
