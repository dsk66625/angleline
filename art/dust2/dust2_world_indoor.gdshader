shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nra_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float uv_scale = 0.36;
uniform float normal_strength = 0.75;
uniform float macro_variation = 0.06;
uniform float ao_strength = 0.65;
uniform float indoor_lamp_glow = 0.44;

varying vec2 v_puv;
varying vec3 v_world_pos;
varying vec3 v_view_n;
varying vec3 v_view_t;
varying vec3 v_view_b;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wT = normalize(vec3(1.0, 0.0, 0.0) - wn * wn.x);
	vec3 wB = normalize(vec3(0.0, 0.0, 1.0) - wn * wn.z);
	v_world_pos = wp;
	v_puv = wp.xz * uv_scale;
	v_view_n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	v_view_t = normalize((VIEW_MATRIX * vec4(wT, 0.0)).xyz) * normal_strength;
	v_view_b = normalize((VIEW_MATRIX * vec4(wB, 0.0)).xyz) * normal_strength;
}

void fragment() {
	vec3 tex_alb = texture(albedo_tex, v_puv).rgb;
	vec4 nra = texture(nra_tex, v_puv);

	float w1 = abs(fract(v_world_pos.x * 0.041 + v_world_pos.z * 0.029) * 2.0 - 1.0) - 0.5;
	vec3 col = tex_alb * tint_color.rgb * COLOR.rgb * (1.0 + w1 * macro_variation);
	float micro_ao = mix(1.0, nra.a, ao_strength);
	ALBEDO = col * mix(1.0, micro_ao, 0.35);
	AO = micro_ao;

	vec2 nxy = nra.rg * 2.0 - 1.0;
	NORMAL = normalize(v_view_n + v_view_t * nxy.x + v_view_b * nxy.y);

	// Zero-OmniLight warm golden lantern pools inside B Tunnels & Bedroom
	float glow = 0.0;
	vec3 d1 = v_world_pos - vec3(-43.18, 4.95, -5.33);
	float a1 = clamp(1.0 - dot(d1, d1) * 0.0208, 0.0, 1.0);
	glow += a1 * a1;
	vec3 d2 = v_world_pos - vec3(-29.97, 4.95, -5.33);
	float a2 = clamp(1.0 - dot(d2, d2) * 0.0208, 0.0, 1.0);
	glow += a2 * a2;
	vec3 d3 = v_world_pos - vec3(-16.76, 1.32, -10.92);
	float a3 = clamp(1.0 - dot(d3, d3) * 0.0238, 0.0, 1.0);
	glow += a3 * a3;
	vec3 d4 = v_world_pos - vec3(21.39, 4.88, 11.94);
	float a4 = clamp(1.0 - dot(d4, d4) * 0.0278, 0.0, 1.0);
	glow += a4 * a4;
	vec3 d6 = v_world_pos - vec3(-39.50, 1.14, -4.95);
	float a6 = clamp(1.0 - dot(d6, d6) * 0.0357, 0.0, 1.0);
	glow += a6 * a6 * 1.25;
	EMISSION = vec3(1.0, 0.88, 0.66) * col * glow * indoor_lamp_glow;
}
