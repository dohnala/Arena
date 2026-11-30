shader_type spatial;
render_mode cull_disabled;
// Hanging cloth banner on a subdivided PlaneMesh (orientation Face Z, so the
// plane faces +Z and its top edge is at +height/2). The vertex shader bends the
// flat sheet into vertical folds that grow from the rod downwards, so the cloth
// catches light unevenly and casts a real shadow. Torn edges come from the
// texture's alpha (alpha scissor, which also works in the shadow pass).

uniform sampler2D cloth_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Size of the PlaneMesh in local units (must match the mesh).
uniform vec2 cloth_size = vec2(1.6, 3.2);
// Number of folds across the width.
uniform float fold_count = 2.5;
// How far the folds stick out (local units, crest to valley).
uniform float fold_depth = 0.07;
// Fraction of the height (from the top) over which the folds fade in below the rod.
uniform float fold_start = 0.12;
// Extra distance from the wall at the bottom edge, so the cloth hangs slightly forward.
uniform float bottom_lift = 0.05;
// How much fold valleys are darkened (0 = only the lighting shades them).
uniform float fold_shade : hint_range(0.0, 1.0) = 0.25;
// Gentle movement, as if from a draught. 0 = still.
uniform float sway_amount = 0.25;
uniform float sway_speed = 0.7;

varying float fold_amount;

void vertex() {
	// 0 at the rod, 1 at the bottom edge.
	float down = clamp((cloth_size.y * 0.5 - VERTEX.y) / cloth_size.y, 0.0, 1.0);
	float ramp = smoothstep(0.0, fold_start, down) * (0.7 + 0.3 * down);
	float k = TAU * fold_count / cloth_size.x;
	float phase = VERTEX.x * k + sin(TIME * sway_speed + down * 2.0) * sway_amount * down;
	float s = sin(phase);
	// Always in front of the plane (never pushed into the wall).
	VERTEX.z += ramp * fold_depth * 0.5 * (1.0 + s) + bottom_lift * down;

	// Normal of the displaced surface (x slope from the folds, y slope from the lift).
	float dzdx = ramp * fold_depth * 0.5 * k * cos(phase);
	float dzdy = -bottom_lift / cloth_size.y;
	NORMAL = normalize(vec3(-dzdx, -dzdy, 1.0));
	fold_amount = 0.5 * (1.0 + s) * ramp + (1.0 - ramp);
}

void fragment() {
	vec4 tex = texture(cloth_texture, UV);
	ALBEDO = tex.rgb * (1.0 - fold_shade * (1.0 - fold_amount));
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.95;
}
