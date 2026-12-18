shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://art/dust2/light.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nra_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float normal_strength = 0.85;
uniform float metallic_val = 0.0;
uniform float roughness_scale = 1.0;
uniform float bottom_dust_strength = 0.22;
uniform vec3 dust_color : source_color = vec3(0.78, 0.70, 0.56);

varying float v_local_y;

void vertex() {
	v_light = face_light_uv(VERTEX, NORMAL, INSTANCE_CUSTOM.x);
	v_local_y = VERTEX.y + 0.5;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 tex_alb = texture(albedo_tex, uv).rgb;
	vec4 nra = texture(nra_tex, uv);

	vec3 col = tex_alb * tint_color.rgb * COLOR.rgb;
	if (bottom_dust_strength > 0.001) {
		float bot = 1.0 - smoothstep(0.0, 0.22, v_local_y);
		col = mix(col, dust_color, bot * bottom_dust_strength);
	}

	float gain = baked_gain(v_light);
	ALBEDO = col * mix(1.0, nra.a, 0.30) * min(gain, 1.0);
	EMISSION = vec3(1.0, 0.74, 0.42) * max(gain - 1.0, 0.0) * col;
	AO = mix(1.0, nra.a, 0.75);
	ROUGHNESS = clamp(nra.b * roughness_scale, 0.06, 0.99);
	METALLIC = metallic_val;

	vec2 nxy = nra.rg * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.001));
	NORMAL_MAP = vec3(nra.rg, nz * 0.5 + 0.5);
	NORMAL_MAP_DEPTH = normal_strength;
}
