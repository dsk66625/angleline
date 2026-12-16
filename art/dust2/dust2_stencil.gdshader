shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D stencil_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 0.92);

void fragment() {
	vec4 s = texture(stencil_tex, UV);
	ALBEDO = s.rgb * tint_color.rgb;
	ALPHA = s.a * tint_color.a;
	ROUGHNESS = 0.95;
}
