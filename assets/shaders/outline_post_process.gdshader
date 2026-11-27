shader_type spatial;
// Full-screen ink outline post-process (needs the Forward+ renderer).
// Put on a 2x2 QuadMesh (Flip Faces on) that is a child of the Camera3D.
// Lines are drawn where depth jumps (silhouettes) or where surface
// direction changes sharply (creases, wall/floor corners).
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, repeat_disable, filter_nearest;

group_uniforms Line;
uniform vec4 line_color : source_color = vec4(0.04, 0.02, 0.05, 1.0);
// Line width in screen pixels (at 1080p; scales with resolution).
uniform float line_thickness : hint_range(0.5, 6.0, 0.1) = 3.0;
uniform float line_opacity : hint_range(0.0, 1.0) = 0.9;

group_uniforms Sensitivity;
// Higher = more outlines from depth jumps (object silhouettes).
uniform float depth_sensitivity : hint_range(0.0, 1.0) = 0.5;
// Higher = more outlines from angle changes (creases, corners, steps).
uniform float normal_sensitivity : hint_range(0.0, 1.0) = 0.5;
group_uniforms;

void vertex() {
	// Cover the whole screen, at the near plane, regardless of the camera.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_projection) {
	float d = texture(depth_texture, uv).x;
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -view.z / view.w;
}

vec3 view_normal(vec2 uv) {
	return normalize(texture(normal_roughness_texture, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	// Keep the line width consistent across resolutions (1080p reference).
	float px_scale = VIEWPORT_SIZE.y / 1080.0;
	vec2 offset = vec2(line_thickness * px_scale) / VIEWPORT_SIZE;

	vec2 uv_l = SCREEN_UV - vec2(offset.x, 0.0);
	vec2 uv_r = SCREEN_UV + vec2(offset.x, 0.0);
	vec2 uv_u = SCREEN_UV - vec2(0.0, offset.y);
	vec2 uv_d = SCREEN_UV + vec2(0.0, offset.y);

	// Depth edges: second derivative of linear depth, relative to distance,
	// so flat floors seen at an angle don't produce lines.
	float dc = linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float dl = linear_depth(uv_l, INV_PROJECTION_MATRIX);
	float dr = linear_depth(uv_r, INV_PROJECTION_MATRIX);
	float du = linear_depth(uv_u, INV_PROJECTION_MATRIX);
	float dd = linear_depth(uv_d, INV_PROJECTION_MATRIX);
	float depth_change = (abs(dl + dr - 2.0 * dc) + abs(du + dd - 2.0 * dc)) / max(dc, 0.001);
	float depth_threshold = mix(0.1, 0.002, depth_sensitivity);
	float depth_edge = smoothstep(depth_threshold, depth_threshold * 2.0, depth_change);

	// Normal edges: how much the surface direction differs from neighbours.
	vec3 nc = view_normal(SCREEN_UV);
	float normal_change = max(
		max(1.0 - dot(nc, view_normal(uv_l)), 1.0 - dot(nc, view_normal(uv_r))),
		max(1.0 - dot(nc, view_normal(uv_u)), 1.0 - dot(nc, view_normal(uv_d))));
	float normal_threshold = mix(0.9, 0.05, normal_sensitivity);
	float normal_edge = smoothstep(normal_threshold, normal_threshold * 1.5, normal_change);

	float edge = max(depth_edge, normal_edge);

	ALBEDO = line_color.rgb;
	ALPHA = edge * line_opacity * line_color.a;
}
