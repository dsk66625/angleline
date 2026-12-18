shader_type sky;

// Sunlit cirrus above a dusty coastal horizon. Static to keep the reflection
// cubemap cached. Project onto a plane at altitude, so there is no azimuth seam.
uniform float desert = 0.0;
uniform sampler2D climate : filter_linear_mipmap, repeat_enable;

void sky() {
    vec3 ray = EYEDIR;
    float h = max(ray.y, 0.0);
    vec3 zenith = mix(vec3(0.11, 0.41, 0.64), vec3(0.105, 0.405, 0.71), desert);
    vec3 sky = mix(vec3(0.97, 0.90, 0.79), zenith, pow(h, mix(0.22, 0.255, desert)));
    vec3 sun = normalize(vec3(-0.401, 0.731, 0.552));
    float glow = max(0.0, dot(ray, sun));
    vec2 p = ray.xz / (h + 0.085);
    p = mat2(vec2(0.23, 0.14),vec2(-0.09, 0.40)) * p;
    vec3 vapor = texture(climate, p * 0.31).rgb;
    float wisps = texture(climate, p * 0.71 + 0.10 * vapor.rg).r;
    float cloud = smoothstep(0.525, 0.89, vapor.r * 0.75 + wisps * 0.25 + (vapor.g - 0.5) * 0.14);
    cloud *= smoothstep(0.065, 0.27, h);
    sky = mix(sky, vec3(1.0, 0.985, 0.946), cloud * mix(0.46, 0.64, desert));
    sky += vec3(0.27, 0.21, 0.15) * pow(glow, 12.0) + vec3(0.45) * pow(glow, 185.0);
    sky += vec3(1.0, 0.94, 0.78) * smoothstep(0.99979, 0.9999, glow);
    COLOR = mix(sky, vec3(0.64, 0.53, 0.43), smoothstep(0.0, 0.2, -ray.y));
}
