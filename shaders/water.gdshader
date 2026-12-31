shader_type spatial;
render_mode cull_disabled;

uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform float daylight = 1.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(TIME * 1.1 + world.x * 0.4) * 0.03 + cos(TIME * 0.9 + world.z * 0.5) * 0.03;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float ripples(vec2 p) {
	return noise(p * 0.8 + TIME * vec2(0.35, 0.2)) + 0.5 * noise(p * 2.1 - TIME * vec2(0.3, 0.45));
}

void fragment() {
	float e = 0.15;
	float h = ripples(world.xz);
	vec3 n = normalize(vec3((h - ripples(world.xz + vec2(e, 0))) * 0.7, 1.0, (h - ripples(world.xz + vec2(0, e))) * 0.7));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	vec2 map_uv = (world.xz + 100.5) / 201.0;
	bool inside = map_uv == clamp(map_uv, vec2(0.0), vec2(1.0));
	float depth = inside ? max(0.0, -texture(ground_height, map_uv).r) : 4.0;

	float fresnel = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec3 body = mix(vec3(0.07, 0.19, 0.15), vec3(0.006, 0.040, 0.065), smoothstep(0.1, 2.0, depth));
	float foam = smoothstep(0.16, 0.0, depth - 0.07 * noise(world.xz * 3.0 + TIME * 0.6));

	ALBEDO = mix(body * (1.0 - fresnel), vec3(0.75), foam);
	// The sky mirrored in the surface.
	EMISSION = vec3(0.30, 0.46, 0.66) * fresnel * (1.0 - foam) * mix(0.08, 1.0, daylight);
	ROUGHNESS = 0.08;
	ALPHA = clamp(mix(0.35, 0.95, smoothstep(0.0, 1.4, depth)) + fresnel + foam, 0.0, 1.0);
}
