shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

#include "res://art/viewmodel/perspective.gdshaderinc"

void vertex() {
	// A single view-aligned quad. Retain depth testing so the sights cover
	// the base of the flare when seen along the barrel.
	vec4 center = MODELVIEW_MATRIX[3];
	center.xy += VERTEX.xy;
	POSITION = viewmodel_clip(PROJECTION_MATRIX * center);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float theta = atan(p.y, p.x + 0.00001);
	float lobes = 0.5 + 0.5 * cos(5.0 * theta + TIME * 28.0 + 0.8 * sin(3.0 * theta));
	float flare = 0.23 + 0.54 * pow(lobes, 3.0) + 0.09 * sin(11.0 * theta + radius * 13.0);
	float body = 1.0 - smoothstep(0.09, max(0.14, flare), radius);
	float core = 1.0 - smoothstep(0.04, 0.29, radius);
	float haze = max(0.0, 1.0 - radius);
	ALBEDO = mix(vec3(1.0, 0.39, 0.045), vec3(1.0, 0.87, 0.50), core);
	ALPHA = min(1.0, 0.93 * body + 0.60 * haze * haze);
}
