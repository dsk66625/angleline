shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, diffuse_lambert, specular_disabled;

uniform sampler2D letters : filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	float mask = texture(letters, UV).r;
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.19;
	ALPHA = smoothstep(0.12, 0.84, mask);
}
