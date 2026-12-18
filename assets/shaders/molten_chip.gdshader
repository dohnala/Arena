shader_type spatial;
// Vertex red measures tip height. Cold landing debris uses the midtones
// and lighter ridges sampled from ravager_dark.png without its molten seams.
uniform bool cold = false;
uniform vec3 basalt : source_color = vec3(0.173, 0.118, 0.157);
uniform vec3 ridge : source_color = vec3(0.282, 0.188, 0.243);

void fragment() {
	float hot = smoothstep(0.28, 0.65, COLOR.r);
	ALBEDO = cold ? mix(basalt, ridge, hot) : vec3(0.065, 0.033, 0.055);
	ROUGHNESS = 0.85;
	EMISSION = cold ? vec3(0.0) : vec3(4.0, 0.55, 0.025) * hot + vec3(0.03, 0.009, 0.015);
}
