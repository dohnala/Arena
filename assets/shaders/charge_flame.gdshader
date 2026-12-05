shader_type spatial;
// Flame sheath around the sword while charging (see ChargeFx): one card laid
// along the blade and turned to the camera, the flame's point at the blade's
// tip and its tongues streaming back past the hand. Additive and unshaded like
// the swing trail, so the bright core feeds the level's glow. The texture's
// alpha isn't used here: charge_flame_border.gdshader (the next pass) draws
// it as a thin dark border around the flame.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/charge_flame.gdshaderinc"

// Brightness; above 1 the core blooms with the level's glow.
uniform float intensity : hint_range(0.0, 6.0) = 1.8;

void fragment() {
	vec3 fire = texture(flame_texture, flame_uv(UV, TIME)).rgb;
	ALBEDO = fire * intensity * flame_shown(UV) * strength;
}
