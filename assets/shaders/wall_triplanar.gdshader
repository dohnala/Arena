shader_type spatial;
// Wall material for box walls of any size.
// - Side faces use `side_texture` (e.g. bricks), top faces `top_texture`
//   (e.g. capstones), chosen per face from its world-space direction.
// - Both are projected in world space, so walls of any length/height stay
//   seamless and line up with each other; brick rows start at floor level.
// - Normal maps are converted into the right orientation for every face.
// - The lower part of the wall is darkened, as if grime collected there.
// Works on axis-aligned walls (rotated in 90-degree steps).

group_uniforms Sides;
uniform sampler2D side_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Metres covered by one repeat of the side texture (both directions).
uniform float side_repeat_m = 3.0;

group_uniforms Top;
uniform sampler2D top_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float top_repeat_m = 2.0;

group_uniforms Surface;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

group_uniforms BaseGrime;
// World height of the floor the walls stand on.
uniform float floor_height = 0.0;
// How high above the floor the darkening reaches (metres).
uniform float base_dark_height = 1.2;
uniform float base_dark_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec4 base_dark_color : source_color = vec4(0.10, 0.08, 0.09, 1.0);
group_uniforms;

group_uniforms TopFold;
// When on, the top face continues the SIDE texture over the top edge of the
// wall's inner face (its local +X side), so the stones flow seamlessly from
// the visible face onto the top. The outer edge, which the camera doesn't
// see, takes the mismatch. When off, the top uses top_texture as before.
uniform bool fold_top = true;
// Wall thickness along its local X axis (BoxMesh size.x), in metres.
// Per wall (instance) value: set automatically by the StoneWall script, or by
// hand under Instance Shader Parameters on the MeshInstance3D.
instance uniform float wall_thickness_m = 1.0;
group_uniforms;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 local_pos;
varying vec3 inner_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_pos = VERTEX;
	inner_normal = normalize((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
}

// Texture "right" direction for a vertical face with world normal fn.
vec3 side_tangent(vec3 fn) {
	return abs(fn.x) > abs(fn.z) ? vec3(0.0, 0.0, -sign(fn.x)) : vec3(sign(fn.z), 0.0, 0.0);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 an = abs(n);

	vec3 face_n;   // face normal (world)
	vec3 t;        // world direction of texture u (right)
	vec3 up;       // world direction of texture "up" (green channel)
	vec3 albedo;
	vec3 nt;

	if (an.y >= an.x && an.y >= an.z && fold_top && n.y > 0.0) {
		// Top face folded from the inner face: same u as the inner face, and v
		// keeps going past the top edge by the distance from that face.
		vec3 inner = abs(inner_normal.x) > abs(inner_normal.z)
			? vec3(sign(inner_normal.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(inner_normal.z));
		face_n = vec3(0.0, 1.0, 0.0);
		t = side_tangent(inner);
		up = -inner;
		float dist_from_inner = wall_thickness_m * 0.5 - local_pos.x;
		vec2 uv = vec2(dot(world_pos, t), -(world_pos.y - floor_height) - dist_from_inner) / side_repeat_m;
		albedo = texture(side_texture, uv).rgb;
		nt = texture(side_normal, uv).rgb;
	} else if (an.y >= an.x && an.y >= an.z) {
		// Top (or bottom) face with its own texture, laid out like the floor (u = X, v = Z).
		face_n = vec3(0.0, sign(n.y), 0.0);
		t = vec3(1.0, 0.0, 0.0);
		up = vec3(0.0, 0.0, -1.0);
		vec2 uv = world_pos.xz / top_repeat_m;
		albedo = texture(top_texture, uv).rgb;
		nt = texture(top_normal, uv).rgb;
	} else {
		// Side face: bricks, u runs to the right as seen from outside the face,
		// v runs downward from floor level.
		face_n = an.x > an.z ? vec3(sign(n.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(n.z));
		t = side_tangent(face_n);
		up = vec3(0.0, 1.0, 0.0);
		vec2 uv = vec2(dot(world_pos, t), -(world_pos.y - floor_height)) / side_repeat_m;
		albedo = texture(side_texture, uv).rgb;
		nt = texture(side_normal, uv).rgb;

		// Grime collecting near the floor.
		float h = world_pos.y - floor_height;
		float d = (1.0 - smoothstep(0.0, base_dark_height, h)) * base_dark_strength;
		albedo = mix(albedo, base_dark_color.rgb, d);
	}

	// Godot imports normal maps as two-channel (RG) textures, so blue is not
	// stored: rebuild Z from X and Y.
	vec2 nxy = nt.rg * 2.0 - 1.0;
	float nz = sqrt(max(0.0, 1.0 - dot(nxy, nxy)));
	nxy *= normal_scale;
	vec3 world_n = normalize(t * nxy.x + up * nxy.y + face_n * nz);

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
}
