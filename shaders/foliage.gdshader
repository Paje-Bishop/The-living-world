shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sway = 0.05;

varying float variety;


void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = sin(TIME * 1.5 + world.x * 0.3 + world.z * 0.22) + 0.35 * sin(TIME * 3.7 + world.x + world.y);
	VERTEX.x += wind * sway * clamp(VERTEX.y, 0.0, 1.5);
	// No two plants quite the same colour.
	variety = fract(sin(dot(floor(world.xz * 0.45), vec2(12.99, 78.23))) * 43758.5);
}

void fragment() {
	vec4 tex = texture(albedo_map, UV);
	// Keep leaves from thinning out as the mipmaps get smaller.
	vec2 texels = UV * vec2(textureSize(albedo_map, 0));
	vec2 dx = dFdx(texels);
	vec2 dy = dFdy(texels);
	float level = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = tex.a * (1.0 + level * 0.3);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = tex.rgb * pow(COLOR.rgb, vec3(2.2)) * mix(vec3(0.85, 0.92, 0.9), vec3(1.18, 1.1, 0.85), variety);
	// Light both faces the same way.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = ALBEDO * 0.45;
	ROUGHNESS = 1.0;
}
