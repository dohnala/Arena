shader_type spatial;
// One dust puff of DustPuffs (GPU particles): a soft, clumpy blob turned to
// the camera, lit by the scene, coloured and faded by the particle's colour.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

// Breaks the round blob into clumps (each puff samples its own part of it).
uniform sampler2D noise_texture : filter_linear, repeat_enable;
// How soft the puff's edge is (0: hard, 1: all fade).
uniform float softness : hint_range(0.0, 1.0) = 0.45;
// How much the noise eats into the edge.
uniform float clumps : hint_range(0.0, 1.5) = 0.7;
// How far (m, per metre of puff) a puff is drawn towards the camera, so the
// floor doesn't cut through the half of it below the ground.
uniform float lift : hint_range(0.0, 2.0) = 0.6;
// Set by DustPuffs: a puff's size (m) at scale 1.
uniform float size = 0.7;

varying vec2 noise_offset;

void vertex() {
	// Faces the camera, keeping the particle's size and its spin
	// (INSTANCE_CUSTOM.x), like StandardMaterial3D's particle billboard.
	mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float spin = INSTANCE_CUSTOM.x;
	world = world * mat4(vec4(cos(spin), -sin(spin), 0.0, 0.0), vec4(sin(spin), cos(spin), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	MODELVIEW_MATRIX[3].z += lift * size * length(MODEL_MATRIX[0].xyz);
	noise_offset = vec2(float(INSTANCE_ID) * 0.371, float(INSTANCE_ID) * 0.613);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;  // 0 in the middle, 1 at the edge
	float n = texture(noise_texture, UV * 0.7 + noise_offset).r;
	float shape = 1.0 - smoothstep(1.0 - softness, 1.0, d + (n - 0.5) * clumps);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = shape * COLOR.a;
}
