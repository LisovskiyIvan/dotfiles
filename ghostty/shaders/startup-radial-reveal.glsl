// =============================================================================
//  startup-radial-reveal.glsl — cyberpunk startup reveal for Ghostty
//
//  A neon ring sweeps out from the viewport centre while the terminal fades in
//  behind a blocky, rippling edge with brief RGB-split glitch slices and
//  scanlines. All effects stop at REVEAL_DURATION; after that the frame is
//  passed through unchanged and terminal content is never modified. iTime is
//  per-surface, so each new surface replays the reveal.
//
//  Loaded in ghostty/config AFTER cyberpunk-cursor.glsl: shaders run in order
//  and each one sees the previous one's output in iChannel0, so the reveal
//  animates the already cursor-decorated frame.
// =============================================================================

const float REVEAL_DURATION = 1.1;   // s — time from first frame to full reveal
const float REVEAL_FEATHER  = 0.16;  // normalized radius — width of the soft edge
const float REVEAL_EASE     = 3.0;   // ease-out exponent (3 = easeOutCubic)
const vec3  NEON_CYAN       = vec3(0.10, 0.95, 1.00);
const vec3  NEON_MAGENTA    = vec3(1.00, 0.15, 0.80);
const float RING_WIDTH      = 0.030; // normalized radius — neon ring thickness
const float RING_GAIN       = 0.85;  // additive glow strength (also adds alpha)
const float GLITCH_PX       = 6.0;   // px — max horizontal slice displacement
const float SCANLINE        = 0.10;  // scanline darkening during the reveal
const float PIXEL           = 6.0;   // px — block size for noise and glitch rows
const float NOISE_AMOUNT    = 0.05;  // normalized radius — noisy edge jitter

float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    if (iTime >= REVEAL_DURATION) { fragColor = texture(iChannel0, fragCoord/iResolution.xy); return; }

    vec2 center = 0.5 * iResolution.xy;
    vec2 delta = fragCoord - center;
    float r = length(delta) / length(center);            // 1.0 at corners
    float angle = atan(delta.y, delta.x);

    float t = clamp(iTime / REVEAL_DURATION, 0.0, 1.0);
    float eased = 1.0 - pow(1.0 - t, REVEAL_EASE);
    float radius = eased * (1.0 + REVEAL_FEATHER);
    float activity = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.82, 1.0, t));

    // Blocky noise plus a small angular ripple break up the moving edge.
    float n = hash21(floor(fragCoord / PIXEL));
    float rr = radius + activity * ((n - 0.5) * NOISE_AMOUNT
                                    + 0.012 * sin(angle * 13.0 + iTime * 8.0));
    float reveal = 1.0 - smoothstep(rr - REVEAL_FEATHER, rr, r);

    // Short RGB-split slices, localized to the edge via a Gaussian in d = r-rr.
    float d = r - rr;
    float edge = exp(-pow(d / 0.14, 2.0)) * activity;
    float h = hash21(vec2(floor(fragCoord.y / PIXEL), floor(iTime * 24.0)));
    float shift = edge * GLITCH_PX * (h - 0.5) / iResolution.x;
    float split = edge * 1.5 / iResolution.x;
    vec2 uv = fragCoord / iResolution.xy;
    vec4 sr = texture(iChannel0, clamp(uv + vec2(shift + split, 0.0), 0.0, 1.0));
    vec4 sg = texture(iChannel0, clamp(uv + vec2(shift, 0.0), 0.0, 1.0));
    vec4 sb = texture(iChannel0, clamp(uv + vec2(shift - split, 0.0), 0.0, 1.0));
    vec3 sampleRGB = vec3(sr.r, sg.g, sb.b);
    float sampleA = sg.a;

    // Neon ring riding the boundary, cyan → magenta around the viewport.
    float ring = exp(-pow(d / RING_WIDTH, 2.0)) * activity;
    vec3 ringColor = mix(NEON_CYAN, NEON_MAGENTA,
                         0.5 + 0.5 * sin(angle * 3.0 + iTime * 4.0));

    // Scanlines only while the animation is running.
    float scan = 1.0 - SCANLINE * activity * step(mod(fragCoord.y, 3.0), 1.0);

    // Premultiplied output: additive glow must add alpha too.
    vec3 col = sampleRGB * reveal * scan;
    float a = sampleA * reveal;
    float glowA = clamp(ring * RING_GAIN, 0.0, 1.0);
    fragColor = vec4(col + ringColor * glowA, clamp(a + glowA, 0.0, 1.0));
}
