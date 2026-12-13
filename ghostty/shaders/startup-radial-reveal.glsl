// =============================================================================
//  startup-radial-reveal.glsl — cyberpunk startup reveal for Ghostty
//
//  A crisp neon energy ring (cyan → violet → magenta, matching
//  cyberpunk-cursor.glsl) sweeps out from the viewport centre while the
//  terminal materializes behind a tight, luminous wavefront with subtle
//  chromatic prism slices and faint scanlines. Colors are authored in sRGB and
//  decoded when Ghostty renders in linear light so the neon stays saturated
//  instead of washing out to pastel.
//
//  All effects stop at REVEAL_DURATION; after that the frame is passed
//  through unchanged. iTime is per-surface, so each new surface replays it.
//
//  Loaded in ghostty/config AFTER cyberpunk-cursor.glsl: shaders run in order
//  and each one sees the previous one's output in iChannel0.
// =============================================================================

const float REVEAL_DURATION = 1.65;  // s — time from first frame to full reveal
const float REVEAL_FEATHER  = 0.13;  // normalized radius — edge fade width
const float REVEAL_EASE     = 2.6;   // ease-out exponent

// Neon loop palette (sRGB, matched to cyberpunk-cursor.glsl)
const vec3 NEON_CYAN    = vec3(0.05, 0.92, 1.00);
const vec3 NEON_VIOLET  = vec3(0.52, 0.28, 1.00);
const vec3 NEON_MAGENTA = vec3(1.00, 0.14, 0.72);
const vec3 CORE_TINT    = vec3(0.86, 0.98, 1.00);

const float RING_SPIN       = 0.25;  // turns/s — gradient rotation around ring
const float RING_CORE_WIDTH = 0.006; // normalized radius — sharp laser filament
const float RING_HALO_WIDTH = 0.030; // normalized radius — soft neon bloom
const float RING_CORE_GAIN  = 0.72;  // filament intensity
const float RING_HALO_GAIN  = 0.65;  // outer bloom intensity
const float INNER_WASH      = 0.09;  // subtle energy tint trailing behind ring

const float GLITCH_PX       = 7.0;   // px — max horizontal slice displacement
const float CHROMA_SPLIT_PX = 2.6;   // px — RGB prism fringe at the wavefront
const float SLICE_PX        = 3.0;   // px — height of glitch slices
const float SCANLINE        = 0.05;  // subtle scanlines during the reveal

float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec3 srgbDecode(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Smooth 3-stop closed neon loop: cyan → violet → magenta → cyan (no grey midpoint).
vec3 neonCycle(float t) {
    t = fract(t);
    return t < 0.3333 ? mix(NEON_CYAN, NEON_VIOLET, t * 3.0)
         : t < 0.6667 ? mix(NEON_VIOLET, NEON_MAGENTA, (t - 0.3333) * 3.0)
                      : mix(NEON_MAGENTA, NEON_CYAN, (t - 0.6667) * 3.0);
}

// Detect whether iChannel0 is in linear light (Linux) or native sRGB (Metal).
bool linearByCorner() {
    vec4 t = texture(iChannel0, vec2(1.0) / iResolution.xy);
    vec3 s = t.rgb / max(t.a, 1e-3);
    float dN = distance(s, iBackgroundColor);
    float dL = distance(s, srgbDecode(iBackgroundColor));
    return min(dN, dL) < 0.12 ? dL < dN : true;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    if (iTime >= REVEAL_DURATION) {
        fragColor = texture(iChannel0, uv);
        return;
    }

    vec2 center = 0.5 * iResolution.xy;
    vec2 delta = fragCoord - center;
    float r = length(delta) / length(center);              // 1.0 at corners
    float angle = atan(delta.y, delta.x);
    float ang01 = angle * 0.15915494 + 0.5;                // 0..1 around ring

    float t = clamp(iTime / REVEAL_DURATION, 0.0, 1.0);
    float eased = 1.0 - pow(1.0 - t, REVEAL_EASE);
    float radius = eased * (1.0 + REVEAL_FEATHER);
    float activity = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.76, 1.0, t));

    // Sleek moving wavefront with a subtle harmonic shimmer (no blocky static).
    float rr = radius + activity * 0.0045 * sin(angle * 7.0 - iTime * 7.0);
    float reveal = 1.0 - smoothstep(rr - REVEAL_FEATHER, rr, r);

    // Localized thin glitch slices + RGB prism split right on the wavefront.
    float d = r - rr;
    float edge = exp(-pow(d / 0.085, 2.0)) * activity;
    float tick = floor(iTime * 30.0);
    float row = floor(fragCoord.y / SLICE_PX);
    float gate = step(0.88, hash21(vec2(row, tick)));
    float h = hash21(vec2(row * 1.73, tick + 19.0));
    float shift = edge * gate * GLITCH_PX * (h - 0.5) / iResolution.x;
    float split = edge * CHROMA_SPLIT_PX / iResolution.x;

    vec2 uvMin = 0.5 / iResolution.xy;
    vec2 uvMax = 1.0 - uvMin;
    vec4 sr = texture(iChannel0, clamp(uv + vec2(shift + split, 0.0), uvMin, uvMax));
    vec4 sg = texture(iChannel0, clamp(uv + vec2(shift, 0.0), uvMin, uvMax));
    vec4 sb = texture(iChannel0, clamp(uv + vec2(shift - split, 0.0), uvMin, uvMax));
    vec3 sampleRGB = vec3(sr.r, sg.g, sb.b);
    float sampleA = sg.a;

    // Two-layer ring: crisp luminous filament + deep saturated neon bloom.
    vec3 ringSRGB = neonCycle(ang01 + iTime * RING_SPIN);
    vec3 coreSRGB = mix(ringSRGB, CORE_TINT, 0.65);

    float core = exp(-pow(d / RING_CORE_WIDTH, 2.0)) * activity;
    float halo = exp(-pow(d / RING_HALO_WIDTH, 2.0)) * activity;
    float wash = exp(-max(-d, 0.0) / 0.065) * reveal * activity * INNER_WASH;

    bool linearSpace = linearByCorner();
    vec3 ringCol = linearSpace ? srgbDecode(ringSRGB) : ringSRGB;
    vec3 coreCol = linearSpace ? srgbDecode(coreSRGB) : coreSRGB;

    // Scanlines only while the reveal is active.
    float scan = 1.0 - SCANLINE * activity * step(mod(fragCoord.y, 3.0), 1.0);

    // Premultiplied output in the frame's colour space.
    vec3 baseRGB = sampleRGB * reveal * scan;
    float baseA = sampleA * reveal;

    float coreStrength = core * RING_CORE_GAIN;
    float haloStrength = halo * RING_HALO_GAIN + wash;
    vec3 glowRGB = ringCol * haloStrength + coreCol * coreStrength;
    float glowA = clamp(haloStrength + coreStrength, 0.0, 1.0);

    fragColor = vec4(clamp(baseRGB + glowRGB, 0.0, 1.0), clamp(baseA + glowA, 0.0, 1.0));
}
