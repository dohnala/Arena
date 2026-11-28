shader_type spatial;
// Unlit painted backdrop on a card that faces the camera (QuadMesh, rotated
// like the camera). It sits beyond the arena and below floor level.
// - Fades into `dark_color` with world depth, like the abyss mass, so the
//   player never sees a bottom.
// - Its left, right and top edges also fade out, so the card has no visible
//   border.
render_mode unshaded, fog_disabled, cull_back;

uniform sampler2D backdrop_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness : hint_range(0.0, 2.0) = 0.7;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Colour it fades into; keep it equal to the environment's background colour.
uniform vec4 dark_color : source_color = vec4(0.03, 0.02, 0.04, 1.0);

group_uniforms DepthFade;
// World height where the backdrop is at full brightness...
uniform float fade_top_y = 0.0;
// ...and where it has faded completely into dark_color.
uniform float fade_bottom_y = -20.0;
// Above 1 the darkness creeps up faster.
uniform float fade_curve = 1.5;

group_uniforms EdgeFade;
// Part of the card (0..0.5) faded out at its left/right and top edges.
uniform float edge_fade_x : hint_range(0.0, 0.5) = 0.15;
uniform float edge_fade_top : hint_range(0.0, 0.5) = 0.12;
group_uniforms;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(backdrop_texture, UV).rgb * tint.rgb * brightness;

	float h = clamp((world_pos.y - fade_bottom_y) / (fade_top_y - fade_bottom_y), 0.0, 1.0);
	float depth_k = pow(h, fade_curve);

	float edge_k = smoothstep(0.0, edge_fade_x, UV.x)
		* smoothstep(0.0, edge_fade_x, 1.0 - UV.x)
		* smoothstep(0.0, edge_fade_top, UV.y);

	ALBEDO = mix(dark_color.rgb, col, depth_k * edge_k);
}
