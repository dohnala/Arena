shader_type spatial;
// Dark border of the charge flame: the second pass over the same card as
// charge_flame.gdshader (same texture, same waving). It draws black, see-
// through by the texture's alpha (the flame's silhouette, grown and
// softened), so the flame stands out from the scene. Same look as the swing
// trail's border (sword_trail_border.gdshader).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/charge_flame.gdshaderinc"

// How dark the border makes the scene behind it (0: not at all, 1: black).
uniform float border_opacity : hint_range(0.0, 1.0) = 0.6;
// The border's reach into the silhouette's soft edge: it starts where the
// silhouette reaches border_start (higher: a thinner border) and is full
// where it reaches border_edge (further above border_start: a softer edge).
uniform float border_start : hint_range(0.0, 1.0) = 0.6;
uniform float border_edge : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	ALBEDO = vec3(0.0);
	float silhouette = texture(flame_texture, flame_uv(UV, TIME)).a;
	float border = smoothstep(border_start, border_edge, silhouette);
	ALPHA = border * border_opacity * flame_shown(UV) * strength;
}
