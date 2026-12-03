shader_type canvas_item;
// Ability icon (see ability_hud.gd), drawn under the diamond frame: the square
// painting cut to the frame's diamond, plus the cooldown.
//
// While on cooldown the icon is dark and grey except for a part that sweeps
// back in clockwise from the top corner, and a bar along the inside of the
// frame fills the same way. Positions along the diamond's edge are measured
// along the edge itself (not by angle), so the bar moves at an even speed.

// Half-diagonal of the diamond the icon is cut to, in UV (0.5 = the corners
// of the square). A little larger than the frame's opening; the frame hides
// the edge.
uniform float radius = 0.41;
// Where the cooldown bar starts, inside the frame's opening (at 0.403).
uniform float bar_inner = 0.345;
// How much of the painting fits: >1 shows more of it (smaller). Past 1.22 the
// diamond reaches beyond the painting; that part is filled with the colour of
// the painting's corners, blending in softly.
uniform float zoom = 1.0;
// Moves the painting (in painting widths), to centre its subject.
uniform vec2 offset = vec2(0.0);
// Cooldown still to go: 1 = just used, 0 = ready.
uniform float cooldown : hint_range(0.0, 1.0) = 0.0;
// Ready flash, 0..1.
uniform float flash = 0.0;
uniform vec4 bar_color : source_color = vec4(0.25, 0.9, 0.75, 1.0);
uniform vec4 track_color : source_color = vec4(0.08, 0.05, 0.04, 1.0);

// 0..1 around the diamond's edge, clockwise from the top corner.
float edge_progress(vec2 p) {
	vec2 n = p / max(abs(p.x) + abs(p.y), 1e-5);
	float q;
	if (n.x >= 0.0 && n.y < 0.0) {
		q = n.x;
	} else if (n.x > 0.0 && n.y >= 0.0) {
		q = 1.0 + n.y;
	} else if (n.x <= 0.0 && n.y > 0.0) {
		q = 2.0 - n.x;
	} else {
		q = 3.0 - n.y;
	}
	return q / 4.0;
}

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

	if (cooldown > 0.0) {
		bool recovered = edge_progress(p) < 1.0 - cooldown;
		if (!recovered) {
			float grey = dot(color, vec3(0.3, 0.59, 0.11));
			color = vec3(grey) * 0.3;
		}
		// A thin dark line between the icon and the bar.
		float line = smoothstep(bar_inner - 0.014 - w, bar_inner - 0.014 + w, d);
		color = mix(color, track_color.rgb, line);
		float bar = smoothstep(bar_inner - w, bar_inner + w, d);
		color = mix(color, recovered ? bar_color.rgb : track_color.rgb, bar);
	}
	color += flash * vec3(1.0, 0.9, 0.7) * 0.8;
	// Not multiplied by COLOR: that already holds the texture colour.
	COLOR = vec4(color, mask);
}
