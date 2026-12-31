shader_type spatial;
render_mode cull_disabled;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(TIME * 1.1 + world.x * 0.4) * 0.04 + cos(TIME * 0.9 + world.z * 0.5) * 0.04;
}

void fragment() {
	float a = sin(world.x * 1.3 + TIME * 1.4) + sin((world.x + world.z) * 0.7 - TIME);
	float b = cos(world.z * 1.1 + TIME * 1.2) + sin((world.z - world.x) * 0.9 + TIME * 0.8);
	vec3 n = normalize(vec3(a * 0.06, 1.0, b * 0.06));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(vec3(0.015, 0.13, 0.17), vec3(0.22, 0.45, 0.58), fresnel);
	ROUGHNESS = 0.12;
	// Open sea is solid, which hides where the sea floor ends.
	ALPHA = mix(mix(0.74, 0.96, fresnel), 1.0, smoothstep(76.0, 92.0, length(world.xz)));
}
