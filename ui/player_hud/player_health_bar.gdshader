shader_type canvas_item;
// Player health bar fill (see player_health_hud.gd), drawn underneath the
// frame texture, which has a see-through hole where the bar goes. All
// positions are in frame-texture pixels. The fill and trail end in a slanted
// edge parallel to the bar's slanted right end, antialiased like the enemy bars.

uniform sampler2D fill_texture : source_color, filter_linear_mipmap;
uniform vec2 rect_position;
uniform vec2 rect_size;
// Where the slanted edge crosses the bar's top (y = bar_top) when empty and full.
uniform float empty_x;
uniform float full_x;
uniform float bar_top;
uniform float bar_height;
// Horizontal shift of the edge per pixel down (it leans like "/").
uniform float slant;
uniform float fill_value : hint_range(0.0, 1.0) = 1.0;
uniform float trail_value : hint_range(0.0, 1.0) = 1.0;
uniform vec4 track_color : source_color = vec4(0.09, 0.06, 0.06, 1.0);
uniform vec4 trail_color : source_color = vec4(1.0, 0.96, 0.9, 1.0);
// Brightens only the red fill (hit flash).
uniform float fill_flash = 0.0;

float covered(float x, float y, float value, float w) {
	float edge = mix(empty_x, full_x, value) - slant * (y - bar_top);
	return clamp((edge - x) / w + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = rect_position + UV * rect_size;
	float w = max(fwidth(p.x), 1e-4);
	vec2 fill_uv = vec2((p.x - (empty_x - slant * bar_height)) / (full_x - empty_x + slant * bar_height),
			(p.y - bar_top) / bar_height);
	vec3 fill = texture(fill_texture, clamp(fill_uv, 0.0, 1.0)).rgb * (1.0 + fill_flash);
	vec3 color = track_color.rgb;
	color = mix(color, trail_color.rgb, covered(p.x, p.y, trail_value, w));
	color = mix(color, fill, covered(p.x, p.y, fill_value, w));
	COLOR = vec4(color, 1.0);
}
