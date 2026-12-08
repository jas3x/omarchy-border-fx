// March mask. A negative brightness is the flag (pulse is identity there)
// and its magnitude is the march speed, so the shader ABI does not grow a
// uniform. time is the march clock in seconds.
float shinyMarchMask(vec2 p, vec2 size) {
    if (brightness >= 0.0)
        return 1.0;
    float speed  = max(-brightness, 0.05);
    vec2  q      = p / max(size * 0.5, vec2(1.0));
    float ang    = atan(q.y, q.x) / TAU + 0.5;
    float stripe = fract(ang * 14.0 - time * speed * 0.6);
    float dash   = smoothstep(0.0, 0.08, stripe) * smoothstep(0.52, 0.44, stripe);
    return mix(1.0, dash, 0.85);
}
