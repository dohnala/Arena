shader_type spatial;
// Repeating floor strip (borders, trims) painted on the floor.
// Use on a 1x1 PlaneMesh and set the node's Scale X to the length in metres
// (Scale Z = width). The texture repeats every `repeat_length_m` along the
// strip instead of stretching, and is anchored to the strip's centre so
// it grows evenly in both directions.
// Lies 1 cm above the floor; the floor grime decal still covers it as long as
// the mesh is on render layer 2.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D strip_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Metres covered by one repeat of the texture along the strip.
uniform float repeat_length_m = 16.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

varying float along_m;

void vertex() {
	// Distance along the strip's local X axis, in world metres.
	vec3 axis = MODEL_MATRIX[0].xyz;
	along_m = VERTEX.x * length(axis);
}

void fragment() {
	vec2 uv = vec2(along_m / repeat_length_m + 0.5, UV.y);
	vec4 c = texture(strip_texture, uv);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = roughness;
}
