shader_type spatial;
// First pass of a charge afterimage (see ChargeGhosts): draws nothing but
// depth, so the colour pass (charge_ghost.gdshader, drawn after it) only
// shows the ghost's front surface and the ghost reads as one see-through
// silhouette instead of showing its arms and body through each other.
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
