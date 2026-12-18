shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://art/viewmodel/perspective.gdshaderinc"

// Material numbers follow VmWeapons.materials(). Keep the normals authored in
// mesh space, including when the left hand has a negative determinant. Using
// the double-sided rasterizer's face normal would invert the left glove.
uniform int finish = 0;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 view_normal;
varying vec3 coord;
varying vec3 weights;

void vertex() {
	POSITION = viewmodel_clip(PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	view_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
	coord = VERTEX * (finish == 5 ? vec3(6.5, 6.5, 3.2) : vec3(7.5));
	vec3 n = NORMAL * NORMAL;
	n *= n;
	weights = n / max(n.x + n.y + n.z, 0.001);
}

void fragment() {
	// Stable local projections keep the grain attached through a reload or spin.
	vec4 grain = texture(detail_map, coord.zy) * weights.x
		+ texture(detail_map, coord.zx) * weights.y
		+ texture(detail_map, coord.xy) * weights.z;
	vec3 n = normalize(view_normal);
	vec3 base = COLOR.rgb;
	float gloss = 0.05;
	float relief = grain.a;
	float polish = 0.0;
	if (finish == 1 || finish == 2) { // blued steel, honed steel
		relief = grain.r;
		base *= 1.0 + (grain.r - 0.5) * 0.47;
		gloss = finish == 2 ? 0.36 : 0.16;
		polish = finish == 2 ? 1.0 : 0.42;
	} else if (finish == 3) { // twill
		base *= 1.0 + (grain.b - 0.5) * 0.46 + (grain.a - 0.5) * 0.24;
		relief = grain.b;
		gloss = 0.015;
	} else if (finish == 4) { // leather
		base *= 1.0 + (grain.a - 0.5) * 0.47;
		gloss = 0.071;
	} else if (finish == 5) { // oiled walnut
		relief = grain.g;
		base *= 1.0 + (grain.g - 0.5) * vec3(0.54, 0.62, 0.73);
		gloss = 0.095;
		polish = 0.20;
	} else if (finish == 6) { // coated objective and ocular glass
		vec2 uv = (coord.xy / 7.5 - vec2(0.0, 0.098)) / 0.0185;
		float v = uv.y - 0.32 * uv.x;
		float sheen = smoothstep(-0.34, 0.83, v) * (1.0 - smoothstep(0.75, 1.10, v));
		base = mix(vec3(0.023, 0.055, 0.085), vec3(0.12, 0.48, 0.54), sheen);
		base += vec3(0.27, 0.45, 0.57) * (1.0 - smoothstep(0.0, 0.15, abs(v - 0.49)));
		base *= 1.0 - smoothstep(0.80, 1.05, length(uv)) * 0.6;
		gloss = 0.13;
		polish = 0.8;
	} else { // moulded polymer
		base *= 1.0 + (grain.a - 0.5) * 0.32;
		gloss = 0.085;
		polish = 0.18;
	}

	// Scene light still supplies directional shading and shadow. A broad key
	// and a cool edge reflection are confined to the first-person surfaces.
	vec2 slopes = vec2(dFdx(relief), dFdy(relief));
	n = normalize(n - vec3(slopes * 0.18, 0.0));
	float facing = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float edge = pow(1.0 - facing, 3.0);
	float key = max(dot(n, vec3(-0.53, 0.75, 0.39)), 0.0);
	vec3 r = reflect(-VIEW, n);
	float bounce = max(dot(r, vec3(-0.74, 0.60, 0.30)), 0.0);
	float strip = max(1.0 - abs(r.y - 0.46 + 0.18 * r.x), 0.0);
	float spec = (0.12 + 0.68 * edge + pow(bounce, 5.0) + polish * pow(strip, 12.0)) * gloss;
	NORMAL = n;
	ROUGHNESS = 0.80 - 0.40 * polish;
	ALBEDO = base * 0.55;
	EMISSION = base * (0.40 + 0.29 * key + 0.12 * n.y)
		+ vec3(0.81, 0.90, 1.0) * spec * (0.64 + 0.72 * relief);
}
