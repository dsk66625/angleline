shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D face : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying float front;

void vertex() {
	UV = VERTEX.xz * 0.5 + 0.5;
	front = max(0.0, NORMAL.y);
}

void fragment() {
	vec3 print_color = texture(face, UV).rgb;
	ALBEDO = mix(vec3(0.11, 0.17, 0.20), print_color, front);
	EMISSION = print_color * front * 0.12;
}
