// =============================================================================
//  cyberpunk-cursor.glsl — neon cursor for Ghostty 1.4 (cursor uniforms)
//
//  Cyan → magenta cursor block with a hot rim, a soft halo and one continuous
//  gradient comet trail from the previous cursor position to the current one.
//  The trail has no packets or gaps: it tapers and fades smoothly to nothing
//  at the far end. There is no HUD crosshair.
//
//  Everything else is the terminal, untouched (alpha preserved).
//
//  Cursor body (colour inside the block): CURSOR_FILL at the top.
//    0 = static neon cyan → magenta gradient
//    1 = flat theme cursor colour
//    2 = flat custom colour
//    3 = custom two-colour gradient
//    4 = neon gradient circulating around the block (default)
//  Mode 4 spins the conic gradient continuously in one direction.
//
//  Tuning: constants at the top. Needs the animation loop for the tail
//  (custom-shader-animation = true, the default).
//
//  ghostty/config:
//      custom-shader = ?"~/.config/ghostty/shaders/cyberpunk-cursor.glsl"
// =============================================================================

// ---------------------------------------------------------------- tunables --
#define NEON_CYAN     vec3(0.05, 0.92, 1.00)
#define NEON_MAGENTA  vec3(1.00, 0.14, 0.72)
#define NEON_VIOLET   vec3(0.52, 0.28, 1.00)

// ------------------------------------------------------- cursor body style --
// Fill inside the cursor block. Pick one and recompile by reloading Ghostty:
//   0 = static neon cyan → magenta gradient
//   1 = flat theme cursor colour
//   2 = flat custom colour (CURSOR_SOLID)
//   3 = custom two-colour gradient (CURSOR_A → CURSOR_B)
//   4 = neon gradient circulating around the block (default)
#define CURSOR_FILL 4

#define CURSOR_A      NEON_CYAN
#define CURSOR_B      NEON_MAGENTA
#define CURSOR_SOLID  vec3(0.80, 0.95, 1.00)

const float CURSOR_DRIFT     = 0.0;   // 0 = static gradient; 0.10 = slow hue wander
const float CURSOR_SPREAD    = 0.70;  // how much of the block the gradient spans
const float CURSOR_SPIN      = 0.32;  // turns/s — rotation speed for mode 4
const float CURSOR_BREATHE   = 0.10;  // brightness pulse inside the block
const float CURSOR_SCANLINES = 0.08;  // holo scanlines inside the block
const float CURSOR_SWEEP     = 0.16;  // moving highlight inside the block
const float CURSOR_RIM       = 0.78;  // hot rim on the block edge

const float TRAIL_LIFE    = 0.42;  // s — trail is fully gone after this
const float TRAIL_TAU     = 0.18;  // s — exponential fade constant
const float TRAIL_BODY    = 1.05;  // trail body brightness
const float TRAIL_CORE    = 0.55;  // white centre line brightness
const float TRAIL_FADE    = 1.15;  // gradient falloff towards the far end
const float PULSE_LIFE    = 0.32;  // s — landing shockwave duration on jumps
const float PULSE_RADIUS  = 38.0;  // px — max radius of jump shockwave
const float PULSE_GAIN    = 0.62;  // jump shockwave brightness
const float GLITCH_TIME   = 0.13;  // s — faint RGB-split burst length
const float GLITCH_AMOUNT = 0.55;  // 0 = off
const float GLOW_RIM      = 0.72;  // tight halo at the cursor edge
const float GLOW_HALO     = 0.24;  // wide soft halo
const float RADIUS        = 64.0;  // px — halo reach around the cursor

// ---------------------------------------------------------------- helpers --

float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec3 srgbEncode(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 srgbDecode(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Cursor rects are vec4(x, y, w, h) where (x, y) is the -X / +Y corner.
// The same math works in the Y-up (OpenGL) and Y-down (Metal) frames.
vec2 rectMin(vec4 c)    { return vec2(c.x, c.y - c.w); }
vec2 rectCenter(vec4 c) { return vec2(c.x + c.z * 0.5, c.y - c.w * 0.5); }

// Signed distance to an axis-aligned rect in px (< 0 inside).
float sdRect(vec2 p, vec4 c) {
    vec2 d = abs(p - rectCenter(c)) - c.zw * 0.5;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

vec3 neon(float t) {
    t = clamp(t, 0.0, 1.0);
    return t < 0.5 ? mix(NEON_CYAN, NEON_MAGENTA, t * 2.0)
                   : mix(NEON_MAGENTA, NEON_VIOLET, t * 2.0 - 1.0);
}

// Same palette, but closed in a loop: cyan → magenta → violet → cyan.
// fract() makes it wrap seamlessly, so the gradient can rotate forever.
vec3 neonCycle(float t) {
    t = fract(t);
    return t < 0.3333 ? mix(NEON_CYAN, NEON_MAGENTA, t * 3.0)
         : t < 0.6667 ? mix(NEON_MAGENTA, NEON_VIOLET, (t - 0.3333) * 3.0)
                      : mix(NEON_VIOLET, NEON_CYAN, (t - 0.6667) * 3.0);
}

// Terminal colour at px position q, straight alpha (the texture is premultiplied).
vec3 fetch(vec2 q) {
    vec4 t = texture(iChannel0, q / iResolution.xy);
    return t.rgb / max(t.a, 1e-3);
}

// Looks at the cursor rect and tells:
//   x = hits among 9 taps inside the rect (corners, edge midpoints, centre)
//   y = hits among 8 taps on the rect border (two per edge, 0.5 px inside)
//   z = 0 when the frame is linear light, 1 when it is native sRGB
// A tap hits when its colour equals the configured cursor colour in either space.
vec3 probeCursor() {
    vec3 cc = iCurrentCursorColor.rgb, ccLin = srgbDecode(cc);
    vec2 mn = rectMin(iCurrentCursor), sz = iCurrentCursor.zw;
    vec3 r = vec3(0.0);
    float sumNative = 0.0, sumLinear = 0.0;
    for (int k = 0; k < 17; k++) {
        vec2 uv;
        if (k < 9) {
            int i = k % 3, j = k / 3;
            uv = vec2(i == 1 ? 0.5 : (i == 2 ? 0.9 : 0.1),
                      j == 1 ? 0.5 : (j == 2 ? 0.9 : 0.1));
        } else {
            int e = k - 9;
            float f = (e % 2 == 0) ? 0.3 : 0.7;
            uv = e < 2 ? vec2(f, 0.5 / sz.y)
                : e < 4 ? vec2(f, 1.0 - 0.5 / sz.y)
                : e < 6 ? vec2(0.5 / sz.x, f)
                : vec2(1.0 - 0.5 / sz.x, f);
        }
        vec3 s = fetch(mn + sz * uv);
        float dN = min(distance(s, cc), 0.3), dL = min(distance(s, ccLin), 0.3);
        if (dN < 0.09 || dL < 0.09) r += (k < 9) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
        sumNative += dN;
        sumLinear += dL;
    }
    r.z = (sumLinear < sumNative) ? 0.0 : 1.0;
    return r;
}

// Fallback for a style we cannot sample: a surface corner against the
// configured background colour (the corner is background when there is padding).
bool linearByCorner() {
    vec3 s = fetch(vec2(1.0));
    float dN = distance(s, iBackgroundColor), dL = distance(s, srgbDecode(iBackgroundColor));
    return min(dN, dL) < 0.12 ? dL < dN : true;
}

// ------------------------------------------------------------------- main --

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 tex = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 cur = iCurrentCursor;
    if (cur.z <= 0.0 || cur.w <= 0.0) { fragColor = tex; return; }

    vec2 center = rectCenter(cur);
    vec2 toC = fragCoord - center;

    float t = iTime - iTimeFocus;                      // animation clock
    float age = iTime - iTimeCursorChange;             // time since the last move
    bool focused = iFocus > 0;
    int style = iCurrentCursorStyle;

    // ---- trail geometry: one beam from the previous cursor centre to the
    // current one, the full length of the jump
    bool hasTrail = false;
    vec2 dir = vec2(1.0, 0.0);
    float jump = 0.0, cellStep = 1.0, tailLen = 0.0;
    vec4 prev = iPreviousCursor;
    if (focused && age < TRAIL_LIFE && prev.z > 0.0 && prev.w > 0.0) {
        vec2 delta = center - rectCenter(prev);
        jump = length(delta);
        if (jump > 1.0) {
            dir = delta / jump;
            cellStep = abs(dir.x) >= abs(dir.y) ? max(cur.z, prev.z) : max(cur.w, prev.w);
            // ignore wobbles smaller than a cell (block ↔ bar shape change)
            if (jump > 0.75 * cellStep) {
                hasTrail = true;
                tailLen = jump;
            }
        }
    }

    // s: 0 = head, 1 = far end. The beam is widest at the head and tapers to a
    // point, with no wobble or packets - one unbroken line.
    float s = 0.0, dTrail = 1e6;
    if (hasTrail) {
        s = clamp(dot(center - fragCoord, dir) / tailLen, 0.0, 1.0);
        float r = max(0.34 * clamp(min(cur.z, cur.w), 6.0, 40.0) * pow(1.0 - s, 0.7), 0.8);
        vec2 q = center - dir * (s * tailLen);
        dTrail = length(fragCoord - q) - r;
    }

    // ---- early out: only the halo and the short tail do real work
    float dOut = max(sdRect(fragCoord, cur), 0.0);
    if (dOut > RADIUS && dTrail > 28.0) { fragColor = tex; return; }

    // ---- which colour space is the frame in, and is the cursor really there?
    bool linearSpace = true, present = true;
    if (!focused || style == CURSORSTYLE_BLOCK) {
        vec3 p = probeCursor();
        linearSpace = p.z < 0.5;
        present = focused ? p.x >= 4.0 : (p.y >= 6.0 || p.x >= 4.0);
    } else if (style == CURSORSTYLE_LOCK) {
        linearSpace = linearByCorner();
        present = iCursorVisible != 0;
    } else {                                    // focused bar / underline: thin
        vec3 p = probeCursor();
        linearSpace = p.z < 0.5;
        present = p.x + p.y >= 2.0 && (iCursorVisible != 0 || p.x >= 4.0);
    }
    if (!present) { fragColor = tex; return; }

    // From here on we work in display (sRGB) space with straight alpha.
    float alpha = tex.a;
    vec3 col = fetch(fragCoord);
    if (linearSpace) col = srgbEncode(col);

    float fade = exp(-age / TRAIL_TAU) * (1.0 - smoothstep(TRAIL_LIFE * 0.6, TRAIL_LIFE, age));
    float hops = jump / cellStep;
    float energy = hasTrail
        ? clamp(0.35 + 0.65 * hops / 3.0, 0.0, 1.0) * inversesqrt(1.0 + hops / 25.0)
        : 0.0;
    float glitch = hasTrail ? GLITCH_AMOUNT
        * (1.0 - smoothstep(0.0, GLITCH_TIME, age))
        * clamp(0.25 + 0.75 * (hops - 1.0) / 4.0, 0.0, 1.0) : 0.0;

    // ---- faint glitch burst: a few rows jump sideways for a moment
    if (glitch > 0.001 && (dOut < 40.0 || dTrail < 24.0)) {
        float mTrail = exp(-max(dTrail, 0.0) / 10.0);
        float mEnds = exp(-dOut / 10.0);
        float tick = floor(t * 60.0);
        float row = floor(fragCoord.y / 3.0);
        float h1 = hash21(vec2(row, tick));
        float h2 = hash21(vec2(row * 1.37, tick + 31.0));
        float slice = step(0.94, h1) * (h2 - 0.5) * 14.0 * glitch * smoothstep(0.05, 0.3, max(mEnds, mTrail));
        vec2 q = fragCoord + vec2(slice, 0.0);
        float split = (0.25 + 0.7 * mTrail) * glitch;
        vec3 shifted = fetch(q), shiftedR = fetch(q + vec2(split, 0.0)), shiftedB = fetch(q - vec2(split, 0.0));
        if (linearSpace) {
            shifted = srgbEncode(shifted);
            shiftedR = srgbEncode(shiftedR);
            shiftedB = srgbEncode(shiftedB);
        }
        col = vec3(shiftedR.r, shifted.g, shiftedB.b);
    }

    // Cursor body colour. CURSOR_FILL at the top of the file picks the mode.
    // x-based, so the gradient looks the same with Y up or down.
    float side = clamp((fragCoord.x - rectMin(cur).x) / max(cur.z, 1.0) * CURSOR_SPREAD
                       + 0.15 + CURSOR_DRIFT * sin(t * 1.6), 0.0, 1.0);
    vec3 cursorTint;
#if CURSOR_FILL == 1
    cursorTint = iCurrentCursorColor.rgb;
#elif CURSOR_FILL == 2
    cursorTint = CURSOR_SOLID;
#elif CURSOR_FILL == 3
    cursorTint = mix(CURSOR_A, CURSOR_B, side);
#elif CURSOR_FILL == 4
    // conic (angular) gradient: the colour circulates around the block
    vec2 pc = fragCoord - center;
    float ang = atan(pc.y, pc.x) * 0.15915494 + 0.5;   // 1 / (2π), then 0..1
    cursorTint = neonCycle(ang + t * CURSOR_SPIN);
#else
    cursorTint = neon(side);
#endif

    // ---- cursor itself: body fill, glyph pixels stay dark
    float dCur = sdRect(fragCoord, cur);
    if (dCur < 0.0) {
        float m = 1.0 - smoothstep(0.10, 0.32, distance(col, iCurrentCursorColor.rgb));
        vec2 lp = (fragCoord - rectMin(cur)) / cur.zw;
        vec3 fill = cursorTint * (1.0 + CURSOR_BREATHE * sin(t * 3.3));
        fill *= 1.0 - CURSOR_SCANLINES * step(mod(fragCoord.y, 3.0), 1.0);
        float band = exp(-pow((fract(lp.y - t * 0.7) - 0.5) * 7.0, 2.0));
        fill += vec3(CURSOR_SWEEP) * band;                         // sweeping highlight
        float border = 1.0 - smoothstep(0.0, 1.0, -dCur);
        fill = mix(fill, vec3(0.85, 1.0, 1.0), border * CURSOR_RIM); // hot rim
        if (!focused) fill = mix(vec3(dot(fill, vec3(0.33))) * vec3(0.62, 0.70, 0.85), fill, 0.2);
        col = mix(col, fill, m);
    }

    // ---- neon halo + focus flare + jump shockwave ring
    float breathe = 0.92 + 0.08 * sin(t * 2.8);
    float focusFlare = focused ? (1.0 + 0.55 * exp(-max(t, 0.0) / 0.16)) : 1.0;
    vec3 light = cursorTint * (GLOW_RIM * exp(-dOut / 2.4) + GLOW_HALO * exp(-dOut / 14.0))
               * breathe * focusFlare * smoothstep(0.0, 1.2, dOut);

    if (hasTrail && hops >= 1.5 && age < PULSE_LIFE) {
        float pt = clamp(age / PULSE_LIFE, 0.0, 1.0);
        float pEase = 1.0 - pow(1.0 - pt, 2.5);
        float pR = mix(0.45 * max(cur.z, cur.w), PULSE_RADIUS, pEase);
        float pDist = abs(length(toC) - pR);
        float pRing = exp(-pow(pDist / 2.2, 2.0)) * (1.0 - pt) * energy;
        vec3 pCol = neonCycle(atan(toC.y, toC.x) * 0.15915494 + t * 0.4);
        light += mix(pCol, vec3(0.86, 0.98, 1.0), 0.30) * pRing * PULSE_GAIN;
    }
    if (!focused) light *= 0.3;

    // ---- continuous comet trail: flowing cyan → violet → magenta ribbon with
    // hot plasma core, tapering and fading smoothly to zero
    if (hasTrail) {
        float dT = max(dTrail, 0.0);
        float k = fade * energy * smoothstep(0.0, 1.2, dOut);
        float along = pow(1.0 - s, TRAIL_FADE);
        vec3 trailCol = neonCycle(t * 0.25 + s * 0.65);
        light += trailCol * exp(-dT / 6.0) * k * TRAIL_BODY * along;
        light += vec3(0.88, 0.99, 1.0) * exp(-dT / 1.4) * k * TRAIL_CORE * along * along;
    }

    // Back to premultiplied alpha in the frame's colour space.
    col += light;
    if (linearSpace) col = srgbDecode(col);
    float la = max(light.r, max(light.g, light.b));
    fragColor = vec4(col * alpha, alpha + (1.0 - alpha) * la);
}
