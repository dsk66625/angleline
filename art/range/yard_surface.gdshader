shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// All three finishes share a world-scale projection. RG stores the slope
// of the height field, B the intensity of the unpainted material.
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D contact_map : filter_linear, repeat_disable;
uniform float repeat_m = 4.0;
uniform float relief = 0.36;
uniform bool pavement = false;
uniform vec4 floor_rect;
varying vec2 surface_uv;
varying vec2 contact_uv;
varying vec3 tangent_view;
varying vec3 bitangent_view;
varying vec3 wall;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 a = abs(n);
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 bitangent = vec3(0.0, -1.0, 0.0);
	if (a.y > 0.65) {
		bitangent = vec3(0.0, 0.0, 1.0);
	} else if (a.x > a.z) {
		tangent = vec3(0.0, 0.0, 1.0);
	}
	surface_uv = (vec2(dot(p, tangent), dot(p, bitangent)) + vec2(0.79, 0.37)) / repeat_m;
	contact_uv = (p.xz - floor_rect.xy) * floor_rect.zw;
	tangent_view = mat3(VIEW_MATRIX) * tangent * relief;
	bitangent_view = mat3(VIEW_MATRIX) * bitangent * relief;
	float height = length(MODEL_MATRIX[1].xyz);
	wall = vec3(p.y, (0.5 - VERTEX.y) * height, 1.0 - a.y);
}

void fragment() {
	vec3 map = texture(surface_map, surface_uv).rgb;
	vec3 base = COLOR.rgb * (map.b * 0.78 + 0.23);
	if (pavement) {
		base *= texture(contact_map, contact_uv).r;
	} else {
		// A cool splash course at ground level and the soft shadow of a folded cap.
		float skirt = wall.z * (1.0 - smoothstep(0.0, 0.45, wall.x));
		float lip = wall.z * (1.0 - smoothstep(0.0, 0.095, wall.y));
		base *= 1.0 - vec3(0.40, 0.35, 0.33) * skirt - 0.19 * lip;
	}
	ALBEDO = base;
	NORMAL = normalize(NORMAL + tangent_view * (map.r * 2.0 - 1.0) +
			bitangent_view * (map.g * 2.0 - 1.0));
}
