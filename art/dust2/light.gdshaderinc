// Static contact map. Face rectangles are fetched per vertex, leaving just one
// filtered sample per fragment. Row zero is neutral for unbaked meshes.
uniform sampler2D light_index : filter_nearest, repeat_disable;
uniform sampler2D light_map : filter_linear, repeat_disable;
varying vec2 v_light;

vec2 decode_pair(vec4 code) {
    vec4 bytes = floor(code * 255.0 + 0.5);
    return bytes.xz * 256.0 + bytes.yw;
}

vec2 face_light_uv(vec3 p, vec3 n, float row) {
    int axis = abs(n.x) > 0.5 ? 0 : (abs(n.y) > 0.5 ? 1 : 2);
    int face = 2 * axis + (n[axis] < 0.0 ? 1 : 0);
    ivec2 index = ivec2(face * 2, int(row + 0.5));
    vec2 origin = decode_pair(texelFetch(light_index, index, 0));
    vec2 span = decode_pair(texelFetch(light_index, index + ivec2(1, 0), 0));
    vec2 uv = (axis == 0 ? p.zy : (axis == 1 ? p.xz : p.xy)) + 0.5;
    return (origin + 0.5 + uv * span) / vec2(textureSize(light_map, 0));
}

float baked_gain(vec2 uv) {
    return texture(light_map, uv).r * (255.0 / 128.0);
}
