#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The open wormhole, drawn procedurally: `eventHorizon` is the standing puddle inside the gate, and `gateLight` its
// light on the stone around it. Both are SwiftUI colour effects on a plain shape, in view points with y down.
// Coordinates inside are in lip radii from the centre of the gate.

namespace {

float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

/// Smooth value noise in 0…1.
float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), u.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
}

/// Four octaves of noise, 0…~1.
float fbm(float2 p) {
    float value = 0, amplitude = 0.5;
    for (int octave = 0; octave < 4; octave++) {
        value += amplitude * noise(p);
        p = p * 2.03 + float2(1.7, 9.2);
        amplitude *= 0.5;
    }
    return value;
}

float2 rotate(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

/// Light focused by the ripples: bright ridges where warped noise crosses its midpoint, like light on the floor of a
/// pool. The higher `sharpness`, the thinner the ridges.
float caustics(float2 p, float time, float sharpness) {
    float2 warp = float2(fbm(p + time * 0.25), fbm(p + float2(5.2, 1.3) - time * 0.2));
    float n = noise(p * 1.4 + warp * 2.6 + time * 0.15);
    float ridges = 1 - abs(n * 2 - 1);
    return pow(ridges, sharpness);
}

} // namespace

/// The event horizon, as in the show: a pool of steel-blue light, brightest at the centre, its surface a choppy sea
/// seen from above, glinting where wave crests catch the light. The glints are dense and bright at the centre, and
/// fewer, dimmer and stretched along the rim toward the edge, as if the pool bulged slightly toward the viewer. No
/// rings: it moves like open water.
/// - bounds: the shape's rect; the pool fills its inscribed circle.
/// - surge: the kawoosh's aftershock, 1 as the pool forms and 0 once it has settled; it whips the water up.
[[ stitchable ]] half4 eventHorizon(float2 position, half4 color, float4 bounds, float time, float surge) {
    float radius = min(bounds.z, bounds.w) * 0.5;
    float2 uv = (position - bounds.xy - bounds.zw * 0.5) / radius;
    float r = length(uv);
    if (r > 1.0) { return half4(0); }
    float energy = saturate(surge);

    // The slight bulge: the surface is spread out toward the rim, so its waves crowd and stretch along it there.
    float2 direction = r > 1e-4 ? uv / r : float2(0);
    float2 p = direction * (r + 0.55 * r * r * r) * 11.0;
    float t = time * (0.8 + 0.7 * energy);

    // A choppy sea: two layers of warped noise drifting different ways.
    float2 warp = float2(fbm(p * 0.45 + float2(t * 0.18, -t * 0.12)),
                         fbm(p * 0.45 + float2(3.1, 1.7) - t * 0.15));
    float a = noise(p + warp * 2.2 + float2(t * 0.35, t * 0.1));
    float b = noise(p * 1.7 - warp * 1.6 + float2(-t * 0.28, t * 0.32));

    // Glints on the wave crests: thin, broken highlights where each layer crosses its midpoint, kept only where the
    // other layer is high, so they come in fragments rather than a web.
    float crestA = (1 - abs(a * 2 - 1)) * smoothstep(0.35, 0.65, b);
    float crestB = (1 - abs(b * 2 - 1)) * smoothstep(0.4, 0.7, a) * 0.92;
    float crest = max(crestA, crestB);
    float threshold = 0.74 + 0.17 * r - 0.06 * energy;
    float glint = smoothstep(threshold, threshold + 0.07, crest) * (1 - 0.6 * r) * (1 + 0.6 * energy);
    float bloom = smoothstep(threshold - 0.14, threshold + 0.04, crest) * (1 - 0.7 * r); // soft light round each glint

    // Steel blue at the rim to a soft periwinkle glow at the centre, darker in the troughs. Matched to the show's
    // daylight pool, which stays blue right out to the lip.
    float3 rim = float3(0.15, 0.22, 0.38);
    float3 middle = float3(0.24, 0.31, 0.50);
    float3 centre = float3(0.52, 0.60, 0.80);
    float3 base = mix(rim, middle, 1 - smoothstep(0.3, 1.0, r));
    base = mix(base, centre, exp(-r * r * 3.2) * 0.8);
    base *= (0.86 + 0.28 * a) * (1 + 0.25 * energy);

    float3 rgb = base + bloom * float3(0.25, 0.4, 0.75) * 0.35 + glint * float3(0.72, 0.85, 1.0) * 1.15;
    rgb += float3(0.18, 0.26, 0.45) * smoothstep(0.93, 1.0, r) * 0.5; // light catching the very edge

    // Anti-aliased rim, and only where the shape itself is drawn.
    float alpha = (1 - smoothstep(0.985, 1.0, r)) * float(color.a);
    return half4(half3(rgb * alpha), half(alpha));
}

/// The pool's light on the gate around it: a soft blue glow falling off from the lip, and caustics playing over the
/// stone nearest the pool. Additive (alpha 0, so it only adds light) and masked to the gate's stone by the caller.
/// - bounds: the shape's rect, centred on the gate.
/// - lip: the lip's radius as a fraction of the shape's half-width.
/// - strength: 1 for a settled pool; more while it surges.
[[ stitchable ]] half4 gateLight(float2 position, half4 color, float4 bounds, float lip, float time, float strength) {
    float2 uv = (position - bounds.xy - bounds.zw * 0.5) / (min(bounds.z, bounds.w) * 0.5 * lip);
    float r = length(uv);
    if (r < 0.97) { return half4(0); } // the pool itself
    float beyond = r - 1;
    float glow = exp(-beyond * 3.5) * 0.3;
    // Soft, broad reflections rather than the pool's own sharp caustics, which on stone read as lightning.
    float shimmer = caustics(uv * 2.2, time * 0.8, 2.5) * exp(-beyond * 6) * 0.35;
    float3 rgb = (float3(0.22, 0.52, 1.0) * glow + float3(0.45, 0.75, 1.0) * shimmer) * strength * float(color.a);
    return half4(half3(rgb), 0);
}
