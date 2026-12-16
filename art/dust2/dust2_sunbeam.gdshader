shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 beam_color : source_color = vec3(1.0, 0.90, 0.68);
uniform float intensity = 0.14;

void fragment() {
	// Soft cross-section fade + vertical falloff + Fresnel grazing fade (zero hard quad edges!)
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	across = smoothstep(0.0, 0.85, across);
	float along = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));
	float view_fade = smoothstep(0.08, 0.55, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float a = across * across * along * view_fade * intensity;
	ALBEDO = beam_color * a;
	ALPHA = 1.0;
}
