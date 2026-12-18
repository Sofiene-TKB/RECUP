#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Deep nebula: three layers of glowing filaments drifting toward the viewer.
// Same maths as the prototype validated with the user (value noise, domain warping, ridged filaments).

static float nb_hash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float nb_noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = nb_hash(i);
    float b = nb_hash(i + float2(1.0, 0.0));
    float c = nb_hash(i + float2(0.0, 1.0));
    float d = nb_hash(i + float2(1.0, 1.0));
    return a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y;
}

static float nb_fbm(float2 p, int octaves) {
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < octaves; i++) {
        s += a * nb_noise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return s;
}

static float nb_ridged(float2 p, int octaves) {
    float s = 0.0;
    float a = 0.55;
    for (int i = 0; i < octaves; i++) {
        float n = 1.0 - abs(2.0 * nb_noise(p) - 1.0);
        s += a * n * n;
        p = p * 2.1 + float2(3.3, 7.9);
        a *= 0.5;
    }
    return s;
}

// size: view size in points; time: seconds
// deep/mid/hot/alt: theme colours (0…1)
// tilt: phone tilt (-1…1); pulse: heartbeat 0…1 (1 = beat); breath: -1 exhale … 1 inhale
// glow: overall brightness multiplier
[[ stitchable ]] half4 nebula(float2 position, half4 color, float2 size, float time,
                              float3 deep, float3 mid, float3 hot, float3 alt,
                              float2 tilt, float pulse, float breath, float glow) {
    float2 uv = (position - size * 0.5) / size.y;
    // breathing: the whole space expands on the inhale; heartbeat: a short throb
    uv *= 1.0 - 0.045 * breath - 0.018 * pulse;

    float3 col = float3(0.0);
    for (int L = 0; L < 3; L++) {
        float fl = float(L);
        float ph = fract(time * 0.035 + fl / 3.0);
        float z = 0.6 + ph * 2.4;
        float fade = pow(sin(ph * 3.14159), 1.5);
        float depth = ph;                                 // near layers move more with the tilt
        float2 par = tilt * (0.02 + 0.10 * depth);
        float2 p = (uv + par) * 3.0 / z + float2(fl * 7.3, fl * 3.1);

        float qx = nb_fbm(p + float2(0.1 * time * 0.4, 0.0), 4);
        float qy = nb_fbm(p + float2(5.2, -0.08 * time * 0.4), 4);
        float r = nb_ridged(p + 3.0 * float2(qx, qy), 4);
        float mask = clamp((nb_fbm(p * 0.45 + float2(1.7, -2.3), 3) - 0.30) * 2.6, 0.0, 1.0);
        float fil = pow(clamp((r - 0.40) * 2.6, 0.0, 1.0), 2.0) * mask;
        float cloud = clamp(nb_fbm(p * 0.7 + 2.0 * float2(qx, qy), 3) - 0.38, 0.0, 1.0) * 1.6 * mask;
        float e = nb_fbm(p * 1.6 + 4.0 * float2(qx, qy), 3);
        float line = pow(1.0 - abs(2.0 * e - 1.0), 18.0) * mask;
        float tint = clamp(qx * 1.6 - 0.4, 0.0, 1.0);
        float3 midc = mix(mid, alt, tint);

        float3 layer = cloud * deep * 1.8
                     + fil * midc * 1.9                     // includes the glow the prototype got from bloom
                     + fil * fil * fil * hot * 1.6
                     + line * (hot * 0.6 + midc * 0.9) * 1.8;
        col += layer * fade;
    }

    col *= glow * (1.0 + 0.22 * pulse + 0.10 * breath);

    // vignette
    float d = length(uv);
    col *= clamp(1.15 - d * 0.9, 0.0, 1.0);

    // contrast, saturation and soft tone mapping (as in the prototype)
    float lum = (col.r + col.g + col.b) / 3.0;
    col = lum + (col - lum) * 1.6;
    col = pow(max(col, float3(0.0)), float3(1.45)) * 1.5;
    col = 1.0 - exp(-col * 1.2);
    return half4(half3(col), 1.0h);
}
