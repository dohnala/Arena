shader_type spatial;
// Dark basalt with one incandescent fracture. Vertex red measures tip height.
void fragment() {
	float hot = smoothstep(0.28, 0.65, COLOR.r);
	ALBEDO = vec3(0.065, 0.033, 0.055);
	ROUGHNESS = 0.85;
	EMISSION = vec3(4.0, 0.55, 0.025) * hot + vec3(0.03, 0.009, 0.015);
}
