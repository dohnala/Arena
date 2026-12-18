shader_type spatial;
// One drop of IchorSpray: a dark, wet blob on a quad stretched along its
// flight (round at the head, tapering to a tail). Near-black green with a
// small sickly-green sheen on one side, so it reads against dark floors.
// Warrior blood uses a black rim. A zero border preserves the Husk's sheen.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 deep_color : source_color = vec3(0.02, 0.04, 0.02);
uniform vec3 sheen_color : source_color = vec3(0.2, 0.27, 0.12);
uniform float border : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	// x across the drop (-1..1), y along it (0 = tail, 1 = head).
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	// Width along the drop: a round head tapering into a thin tail.
	float head = 0.72;
	float width = p.y > head ? sqrt(max(1.0 - pow((p.y - head) / (1.0 - head), 2.0), 0.0)) : pow(p.y / head, 1.6);
	float inside = 1.0 - smoothstep(width * 0.8, width, abs(p.x));
	// The sheen: a highlight towards one side of the head.
	float sheen = smoothstep(0.35, 0.0, length(vec2(p.x + 0.3, (p.y - 0.82) * 2.0)));
	ALBEDO = mix(deep_color, sheen_color, sheen * 0.7);
	if (border > 0.0) {
		float edge = min(width - abs(p.x), (1.0 - p.y) * 4.0);
		ALBEDO *= smoothstep(border - 0.09, border + 0.09, edge);
	}
	ALPHA = inside * COLOR.a;
}
