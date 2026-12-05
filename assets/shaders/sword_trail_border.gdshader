shader_type spatial;
// Dark border of the sword trail: the second pass over the same ribbon as
// sword_trail.gdshader (same texture, same mapping). It draws black,
// see-through by the texture's alpha channel (the flame's silhouette, grown
// and softened), so the flame sits on a soft dark border that follows its
// shape. The flame pass can only add light, so this is what darkens the
// scene around it.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D trail_texture : source_color, filter_linear_mipmap, repeat_disable;
// Same as in sword_trail.gdshader.
uniform float head = 0.99;
uniform float tail = 0.01;
uniform float flicker : hint_range(0.0, 0.1) = 0.02;
// How dark the border makes the scene behind it (0: not at all, 1: black).
uniform float border_opacity : hint_range(0.0, 1.0) = 0.6;
// The border's reach into the silhouette's soft edge: it starts where the
// silhouette reaches border_start (higher: a thinner border) and is full
// where it reaches border_edge (further above border_start: a softer edge).
uniform float border_start : hint_range(0.0, 1.0) = 0.6;
uniform float border_edge : hint_range(0.0, 1.0) = 0.85;
// Part of its life (0..1, at the end) over which the border fades out.
uniform float border_fade : hint_range(0.01, 1.0) = 0.25;
// Set by SwordFx every frame: how long ago the trail's front stopped growing,
// as a part of its lifetime (UV.x is measured from the front).
uniform float front_age = 0.0;

void fragment() {
	float u = mix(tail, head, UV.x);
	u += sin(UV.y * 17.0 + TIME * 23.0) * flicker * (1.0 - UV.x);
	ALBEDO = vec3(0.0);
	// How fresh the trail is here (1: new, 0: gone). The border stays full
	// while the flame burns and fades out only in its last part.
	float fresh = clamp((UV.x - front_age) / border_fade, 0.0, 1.0);
	float silhouette = texture(trail_texture, vec2(u, UV.y)).a;
	float border = smoothstep(border_start, border_edge, silhouette);
	ALPHA = border * border_opacity * fresh;
}
