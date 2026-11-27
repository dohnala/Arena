shader_type spatial;
// Floor patch with an ornament painted on it.
// Tiles use world X/Z (same 1 m grid as the world-triplanar floor material),
// the ornament is stretched once over the mesh using its own UVs.
// Being part of the surface (not a decal), it gets covered by grime decals.

uniform sampler2D tiles_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tiles_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ornament_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Metres covered by one repeat of tiles_texture (4x4 tiles of 1 m = 4).
uniform float tiles_repeat_m = 4.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
// Strength of the tile normal map (same meaning as StandardMaterial3D normal scale).
uniform float normal_scale : hint_range(0.0, 2.0) = 0.4;
// How much the painted ornament flattens the tile bumps under it (1 = fully flat).
uniform float ornament_flatten : hint_range(0.0, 1.0) = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tile_uv = world_pos.xz / tiles_repeat_m;
	vec3 tiles = texture(tiles_texture, tile_uv).rgb;
	vec4 ornament = texture(ornament_texture, UV);
	ALBEDO = mix(tiles, ornament.rgb, ornament.a);
	ROUGHNESS = roughness;

	vec3 tile_n = texture(tiles_normal, tile_uv).rgb;
	NORMAL_MAP = mix(tile_n, vec3(0.5, 0.5, 1.0), ornament.a * ornament_flatten);
	NORMAL_MAP_DEPTH = normal_scale;
}
