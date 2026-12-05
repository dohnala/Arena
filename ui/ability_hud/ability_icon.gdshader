shader_type canvas_item;
// Ability icon (see ability_hud.gd), drawn under the diamond frame: the square
// painting cut to the frame's diamond. While the ability can't be used (on
// cooldown) the whole icon is greyed out and dark; the seconds left on top
// say how long.

// Half-diagonal of the diamond the icon is cut to, in UV (0.5 = the corners
// of the square). A little larger than the frame's opening; the frame hides
// the edge.
uniform float radius = 0.41;
// How much of the painting fits: >1 shows more of it (smaller). Past 1.22 the
// diamond reaches beyond the painting; that part is filled with the colour of
// the painting's corners, blending in softly.
uniform float zoom = 1.0;
// Moves the painting (in painting widths), to centre its subject.
uniform vec2 offset = vec2(0.0);
// 1 while the ability can't be used: greyed out and dark.
uniform float unusable : hint_range(0.0, 1.0) = 0.0;
// How bright the greyed-out icon still is.
uniform float unusable_brightness : hint_range(0.0, 1.0) = 0.3;
// Ready flash, 0..1.
uniform float flash = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	float d = abs(p.x) + abs(p.y);
	float w = fwidth(d);
	float mask = 1.0 - smoothstep(radius - w, radius + w, d);
	// The painting; beyond its edges, the colour of its corners.
	vec2 uv = p * zoom + 0.5 - offset;
	vec3 corners = (texture(TEXTURE, vec2(0.03, 0.03)).rgb + texture(TEXTURE, vec2(0.97, 0.03)).rgb
			+ texture(TEXTURE, vec2(0.03, 0.97)).rgb + texture(TEXTURE, vec2(0.97, 0.97)).rgb) / 4.0;
	vec2 outside = max(abs(uv - 0.5) - 0.44, 0.0) / 0.06;
	vec3 color = mix(texture(TEXTURE, clamp(uv, 0.0, 1.0)).rgb, corners, clamp(length(outside), 0.0, 1.0));

	float grey = dot(color, vec3(0.3, 0.59, 0.11));
	color = mix(color, vec3(grey) * unusable_brightness, unusable);
	color += flash * vec3(1.0, 0.9, 0.7) * 0.8;
	// Not multiplied by COLOR: that already holds the texture colour.
	COLOR = vec4(color, mask);
}
