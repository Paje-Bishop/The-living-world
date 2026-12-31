shader_type spatial;
render_mode specular_disabled;

uniform sampler2D ground_grass : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D ground_grass_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D ground_sand : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap;

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 uv = world.xz;
	float patch_a = noise(uv * 0.09);
	float patch_b = noise(uv * 0.35 + 7.0);

	// Two scales of the same photo hide the repeat.
	vec3 near_tex = texture(ground_grass, uv * 0.22).rgb;
	vec3 wide_tex = texture(ground_grass, uv * 0.047).rgb;
	float detail = dot(near_tex, vec3(0.333)) / 0.16;
	vec3 meadow = mix(vec3(0.046, 0.098, 0.022), vec3(0.108, 0.160, 0.040), patch_a) * clamp(detail, 0.55, 1.6);
	vec3 grass = mix(meadow, near_tex * wide_tex * 3.0, smoothstep(0.62, 0.88, patch_b) * 0.35);

	vec3 sand = mix(texture(ground_sand, uv * 0.3).rgb, vec3(0.52, 0.41, 0.23), 0.5);
	sand *= mix(0.55, 1.0, smoothstep(-0.1, 0.45, world.y));  // wet at the edge

	// Cliffs are mapped from the sides so they don't stretch.
	vec3 w = abs(world_normal);
	vec2 side_uv = (w.x > w.z ? world.zy : world.xy) * 0.16;
	vec3 stone = mix(texture(rock, uv * 0.16).rgb, texture(rock, side_uv).rgb, smoothstep(0.75, 0.5, w.y));

	stone = mix(vec3(dot(stone, vec3(0.3, 0.59, 0.11))), stone, 0.45);

	float ragged = (patch_b - 0.5) * 0.5;
	float s = clamp(COLOR.r + ragged * step(0.02, COLOR.r), 0.0, 1.0);
	float r = clamp(COLOR.g + ragged * step(0.02, COLOR.g), 0.0, 1.0);
	vec3 col = mix(grass, sand, s);
	col = mix(col, stone, r);
	col = mix(col, stone * 1.6 + vec3(0.04), COLOR.b);
	ALBEDO = col;
	ROUGHNESS = 1.0;

	NORMAL_MAP = mix(texture(ground_grass_normal, uv * 0.22).rgb, texture(rock_normal, uv * 0.16).rgb, r);
	NORMAL_MAP_DEPTH = 0.8;
	TANGENT = normalize((VIEW_MATRIX * vec4(cross(world_normal, vec3(0, 0, 1)), 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(cross(vec3(1, 0, 0), world_normal), 0.0)).xyz);
}
