// March mask. brightness < -0.5 is the flag (pulse is identity there), so
// the shader ABI does not grow a uniform. time is the march clock in seconds.
float shinyMarchMask(vec2 p, vec2 size) {
    if (brightness >= -0.5)
        return 1.0;
    vec2  q      = p / max(size * 0.5, vec2(1.0));
    float ang    = atan(q.y, q.x) / TAU + 0.5;
    float stripe = fract(ang * 14.0 - time * 0.6);
    float dash   = smoothstep(0.0, 0.08, stripe) * smoothstep(0.52, 0.44, stripe);
    return mix(1.0, dash, 0.85);
}
