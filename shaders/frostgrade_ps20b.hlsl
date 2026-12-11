// Frost Grade - cold dithered duotone screen filter for Garry's Mod.
//
// Pipeline per pixel:
//   frosted glass -> greyscale -> darken -> contrast -> glow on bright spots
//   -> gradient map (deep indigo -> periwinkle -> lavender white)
//   -> random dither to a few colour levels (the crunchy speckle)
//
// Constants (set in the VMT / from Lua, tunable without recompiling):
//   $c0: x = 1/screen width, y = 1/screen height, z = warm light pass-through (0 = off), w = how orange a pixel must be to count as warm
//   $c1: x = frost radius (px), y = frost strength (0..1), z = noise/dither amount (0..1), w = luminosity shift
//   $c2: x = contrast, y = colour levels per channel, z = glow strength, w = glow radius (px)
//   $c3: x = view yaw (radians), y = horizontal FOV (radians), z = colour strength (0..1), w = exposure (brightness gain, set from Lua)
//
// The palette hue comes from the direction each screen column looks at, so the
// frame is a smooth gradient (green-blue -> blue -> violet) that slides as you turn.

#include "common.hlsl"

#define TexelSize     Constants0.xy
#define WarmStrength  Constants0.z
#define WarmThreshold Constants0.w
#define FrostRadius   Constants1.x
#define FrostStrength Constants1.y
#define NoiseAmount   Constants1.z
#define Luminosity    Constants1.w
#define Contrast      Constants2.x
#define Levels        Constants2.y
#define GlowStrength  Constants2.z
#define GlowRadius    Constants2.w
#define ViewYaw       Constants3.x
#define HorizFov      Constants3.y
#define ColorStrength Constants3.z
#define Exposure      Constants3.w

static const float3 LUMA = float3(0.299, 0.587, 0.114);

// Glow taps: two rings of 4, the outer one rotated 45 degrees.
static const float2 GLOW_TAPS[8] =
{
    float2( 0.5,  0.0), float2(-0.5,  0.0), float2( 0.0,  0.5), float2( 0.0, -0.5),
    float2( 0.71, 0.71), float2(-0.71, 0.71), float2( 0.71,-0.71), float2(-0.71,-0.71)
};

// Sine-free hash (stable on all GPUs), returns 0..1
float hash12(float2 p)
{
    float3 p3 = frac(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return frac((p3.x + p3.y) * p3.z);
}

// Cold hue for a world direction (radians): ~0.47 (green-blue) .. ~0.79 (violet).
float coldHue(float angle)
{
    return 0.63 + 0.10 * sin(angle)
                + 0.04 * sin(2.0 * angle + 2.0)
                + 0.02 * sin(3.0 * angle + 4.0);
}

float3 hueToRgb(float h)
{
    return saturate(abs(frac(h + float3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0);
}

float3 hsv(float h, float s, float v)
{
    return v * lerp(float3(1.0, 1.0, 1.0), hueToRgb(h), s);
}

float4 main( PS_INPUT i ) : COLOR
{
    float2 pixel = floor(i.uv / TexelSize);

    // --- Frosted glass: every pixel grabs a random neighbour within the radius.
    float2 jitter = float2(hash12(pixel), hash12(pixel + 71.7)) * 2.0 - 1.0;
    float3 sharp   = tex2D(TexBase, i.uv).rgb;
    float3 frosted = tex2D(TexBase, i.uv + jitter * FrostRadius * TexelSize).rgb;
    float3 src = lerp(sharp, frosted, FrostStrength);
    float g = dot(src, LUMA);

    // How strongly orange this pixel is (candle and fire light), independent of
    // brightness. Neutral and cold light, and ordinary browns, stay below the threshold.
    float peak = max(max(src.r, src.g), 0.02);
    float warm = saturate(((src.r - src.b) / peak - WarmThreshold) * 4.0) * saturate(peak * 10.0) * step(src.b, src.g);

    // --- Auto exposure: Lua measures how bright the scene is and lifts dark maps.
    // Curve instead of a plain multiply, so darks lift a lot and whites do not blow out.
    g = 1.0 - pow(max(1.0 - g, 0.0001), Exposure);

    // --- Darken, then contrast around mid grey
    g = saturate(g + Luminosity);
    g = saturate((g - 0.5) * Contrast + 0.5);

    // --- Glow: soft halo around lamps, windows, sky
    float glow = 0.0;
    for (int t = 0; t < 8; t++)
    {
        float2 offs = GLOW_TAPS[t] * GlowRadius * TexelSize;
        float l = dot(tex2D(TexBase, i.uv + offs).rgb, LUMA);
        glow += saturate((l - 0.6) * 2.5);
    }
    g = saturate(g + glow * 0.125 * GlowStrength);

    // --- Gradient map: deep indigo -> periwinkle -> lavender white
    float angle = ViewYaw - (i.uv.x - 0.5) * HorizFov;
    float h = coldHue(angle);
    float3 dark  = hsv(h,        0.80, 0.09);
    float3 mid   = hsv(h + 0.02, 0.55, 0.62);
    float3 light = hsv(h + 0.04, 0.14, 1.00);
    float3 mapped = g < 0.5 ? lerp(dark, mid, g * 2.0)
                            : lerp(mid, light, g * 2.0 - 1.0);
    float3 color = lerp(float3(g, g, g), mapped, ColorStrength);

    // --- Warm light pass-through (off unless WarmStrength > 0): candle-lit areas
    // keep an amber tint, with the same brightness the gradient map gave them.
    float3 amber = hsv(0.075, 0.72, saturate(g * 1.05 + 0.05));
    color = lerp(color, amber, warm * WarmStrength);

    // --- Random dither to a few levels: crunchy speckle. Fixed to the screen
    // (not re-rolled over time), so it doesn't flicker.
    float2 seed = pixel + 113.0;
    float3 n = float3(hash12(seed), hash12(seed + 17.3), hash12(seed + 41.9)) - 0.5;
    color = floor(color * Levels + 0.5 + n * NoiseAmount * 2.0) / Levels;

    return float4(saturate(color), 1.0);
}
