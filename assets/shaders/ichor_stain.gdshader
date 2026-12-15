shader_type spatial;
// A floor stain of IchorSpray: an ichor_splat_*.png on a flat quad lying
// just above the floor (not a decal: the floor is one mesh, and the Mobile
// renderer takes at most 8 decals per mesh, already used by the level).
// Lit, with a wet shine; `fade` (per stain) fades it in and out.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D splat : source_color, filter_linear_mipmap, repeat_disable;
instance uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 color = texture(splat, UV);
	ALBEDO = color.rgb;
	ALPHA = color.a * fade;
	// Wet: a faint sheen from the level's lights (kept low: sharper and it
	// mirrors the bright sky, and the stain turns white from above).
	ROUGHNESS = 0.45;
	SPECULAR = 0.15;
}
