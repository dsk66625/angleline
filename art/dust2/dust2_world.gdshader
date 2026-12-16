shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nra_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float uv_scale = 0.28;
uniform float normal_strength = 0.72;
uniform float macro_variation = 0.075;
uniform float bottom_dust_strength = 0.0;
uniform float top_shade_strength = 0.0;
uniform vec3 dust_color : source_color = vec3(0.79, 0.71, 0.58);
uniform float ao_strength = 0.65;

varying vec2 v_puv;
varying vec3 v_world_pos;
varying vec3 v_view_n;
varying vec3 v_view_t;
varying vec3 v_view_b;
varying float v_local_y;
varying float v_is_wall;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 an = abs(wn);

	// 1-tap dominant-axis planar UV & orthonormal view-space TBN hoisted to vertex() (zero fragment branching or mat4 mul!)
	vec3 wT;
	vec3 wB;
	if (an.y >= an.x && an.y >= an.z) {
		v_puv = wp.xz * uv_scale;
		wT = vec3(1.0, 0.0, 0.0);
		wB = vec3(0.0, 0.0, 1.0);
	} else if (an.x >= an.z) {
		v_puv = vec2(wp.z, -wp.y) * uv_scale;
		wT = vec3(0.0, 0.0, 1.0);
		wB = vec3(0.0, -1.0, 0.0);
	} else {
		v_puv = vec2(wp.x, -wp.y) * uv_scale;
		wT = vec3(1.0, 0.0, 0.0);
		wB = vec3(0.0, -1.0, 0.0);
	}
	wT = normalize(wT - wn * dot(wT, wn));
	wB = normalize(wB - wn * dot(wB, wn));

	v_world_pos = wp;
	v_view_n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	v_view_t = normalize((VIEW_MATRIX * vec4(wT, 0.0)).xyz) * normal_strength;
	v_view_b = normalize((VIEW_MATRIX * vec4(wB, 0.0)).xyz) * normal_strength;
	v_local_y = VERTEX.y + 0.5;
	v_is_wall = 1.0 - smoothstep(0.55, 0.85, an.y);
}

void fragment() {
	vec3 tex_alb = texture(albedo_tex, v_puv).rgb;
	vec4 nra = texture(nra_tex, v_puv);

	// Branchless, trig-free world-space macro tonal variation (breaks up tiling at 2 ALU ops!)
	float w1 = abs(fract(v_world_pos.x * 0.041 + v_world_pos.z * 0.029) * 2.0 - 1.0) - 0.5;
	float w2 = abs(fract(v_world_pos.z * 0.037 - v_world_pos.y * 0.053) * 2.0 - 1.0) - 0.5;
	vec3 col = tex_alb * tint_color.rgb * COLOR.rgb * (1.0 + (w1 + w2) * macro_variation);

	if (bottom_dust_strength > 0.001) {
		float bot = (1.0 - smoothstep(0.0, 0.26, v_local_y)) * v_is_wall;
		col = mix(col, dust_color * (0.90 + 0.10 * nra.a), bot * bottom_dust_strength);
		float contact = (1.0 - smoothstep(0.0, 0.06, v_local_y)) * v_is_wall;
		col *= 1.0 - contact * 0.12 * bottom_dust_strength;
	}
	if (top_shade_strength > 0.001) {
		float top_g = smoothstep(0.84, 1.0, v_local_y) * v_is_wall;
		col *= 1.0 - top_g * 0.11 * top_shade_strength;
	}

	float micro_ao = mix(1.0, nra.a, ao_strength);
	ALBEDO = col * mix(1.0, micro_ao, 0.35);
	AO = micro_ao;

	vec2 nxy = nra.rg * 2.0 - 1.0;
	NORMAL = normalize(v_view_n + v_view_t * nxy.x + v_view_b * nxy.y);
}
