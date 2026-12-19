shader_type spatial;
// The player-colour marking at the feet, styled like the enemy landing warning
// (landing_warning.gdshader) but without its fill: a thin rim and a soft halo, both
// scaled by the same overall opacity. Rim and halo widths are the warning's at its
// 3 m jump radius, converted to metres so the border is equally thick on this small circle.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(1.0);
// Radius of the rim's centre line, in metres. The plane must reach 0.3 m beyond it,
// where the halo has faded out; a smaller plane cuts the halo off in a square.
uniform float radius = 0.7;
// The landing warning multiplies its alpha by 0.65.
uniform float opacity : hint_range(0.0, 1.0) = 0.65;
varying vec2 floor_point;

void vertex() {
	floor_point = VERTEX.xz;
}

void fragment() {
	float r = length(floor_point);
	float aa = max(fwidth(r), 0.002);
	float boundary = r - radius;
	float edge = abs(boundary);
	float rim = 1.0 - smoothstep(0.018, 0.036 + 1.2 * aa, edge);
	float halo = exp(-edge * 20.0);
	ALBEDO = colour;
	ALPHA = opacity * clamp(0.25 * halo + rim, 0.0, 1.0);
}
