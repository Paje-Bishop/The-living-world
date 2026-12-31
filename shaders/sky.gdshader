shader_type sky;

uniform float daylight = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += noise(p) * a; p *= 2.1; a *= 0.5; }
	return v;
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(vec3(0.76, 0.84, 0.90), vec3(0.24, 0.47, 0.80), pow(up, 0.55));
	if (EYEDIR.y > 0.02) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.15) * 1.4 + vec2(TIME * 0.008, 0.0);
		float cloud = smoothstep(0.48, 0.78, fbm(uv)) * smoothstep(0.02, 0.2, EYEDIR.y);
		col = mix(col, vec3(0.98, 0.96, 0.93), cloud * 0.9);
	}
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		col += vec3(1.0, 0.85, 0.55) * (pow(d, 900.0) * 2.0 + pow(d, 12.0) * 0.18);
	}
	COLOR = mix(vec3(0.015, 0.025, 0.06) + col * 0.04, col, daylight);
}
