shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec3 cloud_center = vec3(0.0);
uniform float cloud_radius = 4.1;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
varying vec3 v_world;

float billow(vec3 p) {
	float n1 = sin(p.x * 1.15 + p.z * 0.85) * cos(p.y * 1.35 - p.x * 0.65);
	float n2 = sin(p.z * 2.35 - p.y * 1.90 + p.x * 1.10) * 0.5;
	float n3 = cos(p.x * 3.80 + p.y * 3.10 - p.z * 2.75) * 0.25;
	return (n1 + n2 + n3) * 0.55;
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = billow(wpos * 0.55 + vec3(0.0, -TIME * 0.35, 0.0));
	VERTEX += NORMAL * (w * 0.22);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Two skew projections of a common density field soften the joins between
// overlapping puffs. Only colour varies. Bloom geometry, fully opaque hold
// and the final radial fade retain the same gameplay visibility envelope.
void fragment() {
	// Evaluate density on a single smooth shell along the eye ray. All puffs
	// under one pixel receive the same colour, independent of instance order.
	vec3 ray = normalize(v_world - CAMERA_POSITION_WORLD);
	vec3 offset = (CAMERA_POSITION_WORLD - cloud_center) / cloud_radius;
	vec3 nearest = offset - dot(offset, ray) * ray;
	float edge = dot(nearest, nearest);
	vec3 rel = nearest - ray * sqrt(max(1.28 - edge, 0.05));
	vec3 p = rel * 4.1 - vec3(0.03, 0.16, 0.015) * TIME;
	vec2 a = vec2(p.x + p.z * 0.38, p.y - p.z * 0.35);
	vec2 b = vec2(p.z - p.x * 0.44, p.y + p.x * 0.32);
	vec2 flow = texture(noise_map, a * 0.085 + vec2(0.0, TIME * 0.004)).rg - 0.5;
	vec2 rolling = texture(noise_map, b * 0.135 + flow * 0.13).rg - 0.5;
	vec2 dust = texture(noise_map, a * 0.24 + rolling * 0.16).rg - 0.5;
	float variation = dot(flow, vec2(0.55, 0.13)) + dot(rolling, vec2(0.50, 0.15)) + dot(dust, vec2(0.16, 0.09));
	vec3 light_dir = vec3(-0.401, 0.731, 0.552);
	float scatter = dot(rel, light_dir) * 0.23 + min(edge, 1.0) * 0.29;
	float height = rel.y * 0.38 + 0.24;
	float radiance = smoothstep(-0.23, 1.17, height + scatter + variation);
	vec3 col = mix(vec3(0.302, 0.334, 0.381), vec3(0.832, 0.81, 0.764), radiance);
	ALBEDO = col;
	ALPHA = 1.0;
	if (fade_alpha < 0.995) {
		float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 1.6);
		ALPHA = clamp(fade_alpha * (1.0 - fresnel * 0.35), 0.0, 1.0);
	}
}
