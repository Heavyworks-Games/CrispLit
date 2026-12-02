#ifndef CRISP_WINDOW_INCLUDED
#define CRISP_WINDOW_INCLUDED

// Procedural windows: frame, mullions, transom and sashes, glass, an iron grille, curtains or
// blinds, and the room behind (interior mapping, van Dongen 2008) - all drawn from where the pixel
// is in its window, in metres, so they need no textures and fit any opening. The mesh carries
// that position (UV3: x, y 0..1 across the window, its width and height in metres) and the
// window's centre (UV4, object space), which seeds everything a window rolls: frame paint, pane
// count variant, room, furniture, light, curtains. Fine patterns (grille bars, blind slats,
// curtain folds) are box-filtered against the pixel footprint, so they fade to their average
// instead of shimmering at a distance.

float CrispWindowHash(float3 p)
{
    p = frac(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return frac((p.x + p.y) * p.z);
}

float CrispWindowNoise(float2 x)
{
    float2 i = floor(x), f = frac(x);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = CrispWindowHash(float3(i, 1.7));
    float b = CrispWindowHash(float3(i + float2(1, 0), 1.7));
    float c = CrispWindowHash(float3(i + float2(0, 1), 1.7));
    float d = CrispWindowHash(float3(i + float2(1, 1), 1.7));
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

// The share of a filter fw wide around x that bars bw wide, one every period (centred on its
// multiples), cover: the exact box filter of the bar pattern.
float CrispWindowBars(float x, float period, float bw, float fw)
{
    fw = max(fw, 1e-4);
    float2 u = (float2(x - 0.5 * fw, x + 0.5 * fw) + 0.5 * bw) / period;
    float2 covered = floor(u) * bw + min(frac(u) * period, bw);
    return saturate((covered.y - covered.x) / fw);
}

// The coverage of a line lw wide at signed distance c, for a pixel px wide.
float CrispWindowLine(float d, float c, float lw, float px)
{
    return min(saturate((0.5 * lw - abs(d - c)) / px + 0.5), lw / px);
}

struct CrispWindowLayout
{
    float frame;        // frame, mullion, transom or sash
    float sash;         // the inner sash band (a slightly different tone)
    float groove;       // dark joints: frame to sash, sash to glass
    float glassShade;   // the recess's shadow on the glass next to the frame
    float grille;       // exterior security grille
    float2 pane;        // which pane
};

float CrispWindowRoll(float seed, float salt) { return CrispWindowHash(float3(seed, salt, seed * 0.37 + salt)); }

// About _PaneWidth each; some windows one pane narrower or wider.
float CrispWindowPanes(float2 size, float seed)
{
    return max(1.0, round(size.x / max(_PaneWidth, 0.2) + (CrispWindowRoll(seed, 1.0) - 0.5) * 0.8));
}

CrispWindowLayout CrispWindowFrame(float2 p, float2 size, float seed, float px)
{
    CrispWindowLayout o = (CrispWindowLayout)0;
    float F = _FrameWidth, M = _MullionWidth, S = 0.025;

    float n = CrispWindowPanes(size, seed);
    float paneW = size.x / n;
    bool transom = size.y > 1.25 && CrispWindowRoll(seed, 2.0) < 0.75;
    float yT = size.y - clamp(size.y * 0.28, 0.3, 0.5);

    float dOuterX = min(p.x, size.x - p.x) - F;
    float dOuterY = min(p.y, size.y - p.y) - F;
    float dMullion = n > 1.0 ? abs(p.x - clamp(round(p.x / paneW), 1.0, n - 1.0) * paneW) - 0.5 * M : 1e3;
    float dTransom = transom ? abs(p.y - yT) - 0.5 * M : 1e3;
    // Signed distance to the nearest bar's edge: below zero in a bar, above it into the pane.
    float d = min(min(dOuterX, dMullion), min(dOuterY, dTransom));

    float bar = saturate(0.5 - d / px);
    o.frame = saturate(0.5 - (d - S) / px);
    o.sash = saturate(o.frame - bar);
    o.groove = saturate(CrispWindowLine(d, 0.0, 0.006, px) + CrispWindowLine(d, S + 0.003, 0.007, px));
    // The glass sits a few centimetres behind the frame: shadowed next to it, more under the top.
    float recess = saturate((d - S) / 0.05);
    float under = saturate((size.y - F - p.y) / 0.12);
    o.glassShade = lerp(0.55, 1.0, recess) * lerp(0.75, 1.0, under);
    o.pane = float2(floor(p.x / paneW), transom && p.y > yT ? 1.0 : 0.0);

    // A painted iron grille in front of some windows: bars every 12 cm, rails every 45 cm.
    if (CrispWindowRoll(seed, 3.0) < _GrilleChance)
    {
        float bars = CrispWindowBars(p.x - 0.5 * size.x, 0.13, 0.016, px);
        float rails = CrispWindowBars(p.y - 0.1, 0.45, 0.02, px);
        float border = saturate(0.5 - (min(min(p.x, size.x - p.x), min(p.y, size.y - p.y)) - 0.025) / px);
        o.grille = max(max(bars, rails), border);
    }
    return o;
}

half3 CrispWindowPalette(float h)
{
    if (h < 0.2) return half3(0.78, 0.72, 0.62);     // warm beige
    if (h < 0.4) return half3(0.62, 0.68, 0.60);     // pale green
    if (h < 0.6) return half3(0.70, 0.73, 0.78);     // pale blue
    if (h < 0.8) return half3(0.82, 0.80, 0.75);     // off white
    return half3(0.66, 0.55, 0.47);                   // ochre
}

half3 CrispWindowFabric(float h)
{
    if (h < 0.2) return half3(0.62, 0.52, 0.36);     // beige
    if (h < 0.35) return half3(0.48, 0.14, 0.11);    // faded red
    if (h < 0.5) return half3(0.22, 0.36, 0.38);     // teal
    if (h < 0.7) return half3(0.78, 0.76, 0.68);     // off white
    if (h < 0.85) return half3(0.52, 0.42, 0.18);    // mustard
    return half3(0.30, 0.30, 0.42);                   // dusty blue
}

half3 CrispWindowLightColor(float h)
{
    if (h < 0.55) return half3(1.00, 0.76, 0.52);    // warm bulb
    if (h < 0.80) return half3(1.00, 0.89, 0.76);    // neutral
    if (h < 0.97) return half3(0.82, 0.92, 1.00);    // cool fluorescent
    return half3(0.45, 0.60, 1.00);                   // a television in the dark
}

// Where along the ray (origin o, direction d) it enters the box, or a miss (x > y).
float2 CrispWindowRayBox(float3 o, float3 invD, float3 bmin, float3 bmax, out float3 normal)
{
    float3 t0 = (bmin - o) * invD, t1 = (bmax - o) * invD;
    float3 tmin = min(t0, t1), tmax = max(t0, t1);
    float tn = max(max(tmin.x, tmin.y), tmin.z);
    float tf = min(min(tmax.x, tmax.y), tmax.z);
    float3 s = invD >= 0.0 ? -1.0 : 1.0;
    normal = tmin.x >= tn ? float3(s.x, 0, 0) : (tmin.y >= tn ? float3(0, s.y, 0) : float3(0, 0, s.z));
    return float2(tn, tf);
}

// The radiance coming out through the glass at p (metres in the window) along -d, with d the view
// ray in window space (x along it, y up, z into the building). night: the night light's
// luminance; ambient: the light reaching the window from outside.
half3 CrispWindowInterior(float2 p, float2 size, float3 d, float seed, half night, half3 ambient, float px)
{
    // A wide window (a bay, a shop front) looks into several rooms, split at mullions, each with
    // its own dice; the last takes the panes left over.
    float panes = CrispWindowPanes(size, seed);
    float paneW = size.x / panes;
    float perRoom = max(1.0, round(0.8 * _Room.x / paneW));
    float rooms = max(1.0, round(panes / perRoom));
    float k = min(floor(floor(p.x / paneW) / perRoom), rooms - 1.0);
    float x0 = k * perRoom * paneW;
    float x1 = k == rooms - 1.0 ? size.x : x0 + perRoom * paneW;
    p.x -= x0;
    size.x = x1 - x0;
    seed += k * 31.0;

    float r1 = CrispWindowRoll(seed, 11.0), r2 = CrispWindowRoll(seed, 12.0), r3 = CrispWindowRoll(seed, 13.0);
    float r4 = CrispWindowRoll(seed, 14.0), r5 = CrispWindowRoll(seed, 15.0), r6 = CrispWindowRoll(seed, 16.0);
    float r7 = CrispWindowRoll(seed, 17.0), r8 = CrispWindowRoll(seed, 18.0), r9 = CrispWindowRoll(seed, 19.0);

    // The room, centred on the window.
    float sill = size.y > 1.9 ? 0.05 : _Room.w;
    float3 room = float3(rooms > 1.0 ? size.x : max(size.x + 0.8, _Room.x * lerp(0.8, 1.25, r1)),
                         max(_Room.y, size.y + sill + 0.2),
                         _Room.z * lerp(0.7, 1.3, r2));
    // Clamped into the box: at the split between two rooms rounding put the start a hair outside
    // it, the exit came out behind the start and the corner darkening below overflowed to Inf.
    float3 o = float3(clamp(p.x - 0.5 * size.x + 0.5 * room.x, 0.0, room.x), clamp(p.y + sill, 0.0, room.y), 0.0);
    float3 invD = float3(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0, 1.0) / max(abs(d), 1e-5);

    // Its walls, floor and ceiling.
    float3 tExit = (float3(d.x >= 0.0 ? room.x : 0.0, d.y >= 0.0 ? room.y : 0.0, room.z) - o) * invD;
    float t = max(min(tExit.x, min(tExit.y, tExit.z)), 0.0);
    float3 n = t == tExit.z ? float3(0, 0, -1) : (t == tExit.x ? float3(-sign(d.x), 0, 0) : float3(0, -sign(d.y), 0));
    int what = t == tExit.z ? 0 : (t == tExit.x ? 1 : (d.y > 0.0 ? 2 : 3));     // back, side, ceiling, floor

    // A low piece along the back wall (sofa, bed, sideboard) and a tall one by a side wall.
    float wA = min(lerp(1.0, 2.2, r3), room.x - 0.4);
    float aA = lerp(0.2, room.x - wA - 0.2, r4);
    float3 nA;
    float2 hitA = CrispWindowRayBox(o, invD, float3(aA, 0.0, room.z - lerp(0.5, 0.9, r5)), float3(aA + wA, lerp(0.45, 0.9, r6), room.z), nA);
    if (hitA.x <= hitA.y && hitA.x > 0.0 && hitA.x < t) { t = hitA.x; n = nA; what = 4; }
    if (r7 > 0.3)
    {
        bool left = r8 < 0.5;
        float z0 = room.z * lerp(0.25, 0.55, r9);
        float3 nB;
        float2 hitB = CrispWindowRayBox(o, invD, float3(left ? 0.0 : room.x - 0.55, 0.0, z0),
                                        float3(left ? 0.55 : room.x, lerp(1.6, 2.1, r9), min(z0 + lerp(0.8, 1.6, r1), room.z)), nB);
        if (hitB.x <= hitB.y && hitB.x > 0.0 && hitB.x < t) { t = hitB.x; n = nB; what = 5; }
    }
    float3 hit = o + d * t;

    float rWall = CrispWindowRoll(seed, 21.0), rFloor = CrispWindowRoll(seed, 22.0), rArt = CrispWindowRoll(seed, 23.0);
    half3 albedo;
    if (what == 0)
    {
        albedo = CrispWindowPalette(rWall);
        // A picture or a calendar on the back wall.
        float2 art = abs(hit.xy - float2(room.x * lerp(0.3, 0.7, rArt), 1.55)) - float2(lerp(0.2, 0.45, rArt), 0.25);
        if (rArt > 0.35 && max(art.x, art.y) < 0.0) albedo = max(art.x, art.y) > -0.03 ? half3(0.1, 0.08, 0.06) : CrispWindowFabric(frac(rArt * 7.1)) * 1.2;
    }
    else if (what == 1) albedo = CrispWindowPalette(rWall) * 0.95;
    else if (what == 2) albedo = half3(0.85, 0.85, 0.83);
    else if (what == 3)
    {
        albedo = rFloor < 0.55 ? half3(0.34, 0.24, 0.16) : half3(0.48, 0.47, 0.44);
        float2 rug = abs(hit.xz - float2(0.5 * room.x, 0.5 * room.z)) - float2(0.8, 0.6);
        if (rFloor > 0.4 && max(rug.x, rug.y) < 0.0) albedo = CrispWindowFabric(frac(rFloor * 5.3)) * 0.8;
    }
    else if (what == 4) albedo = r3 < 0.5 ? CrispWindowFabric(r5) * 0.7 : half3(0.30, 0.21, 0.14);
    else albedo = r8 < 0.6 ? half3(0.36, 0.26, 0.17) : half3(0.75, 0.74, 0.70);
    if (what <= 1 && hit.y < 0.08) albedo *= 0.6;          // skirting

    // Light: a ceiling lamp when the room is lit, and what comes in from outside.
    bool lit = CrispWindowRoll(seed, 31.0) < _LitRatio;
    half3 lightColor = CrispWindowLightColor(CrispWindowRoll(seed, 32.0)) * lerp(0.35, 1.2, CrispWindowRoll(seed, 33.0));
    half3 lamp = lit ? lightColor * (night * _RoomLight) : 0.0;
    float3 lampPos = float3(0.5 * room.x, room.y - 0.05, 0.5 * room.z);
    float3 toLamp = lampPos - hit;
    float d2 = dot(toLamp, toLamp);
    half nl = saturate(dot(n, toLamp * rsqrt(max(d2, 1e-4)))) * 0.85 + 0.15;
    half3 irradiance = lamp * (nl * 2.0 / (1.0 + d2 * 0.6));
    // The light from outside reaches less far in.
    half3 outside = ambient * (_RoomAmbient * lerp(1.0, 0.35, saturate(hit.z / room.z)));
    // Darker into the corners.
    float3 e = max(min(hit, room - hit), 0.0) + abs(n) * 1e3;
    half ao = 1.0 - 0.45 * exp(-min(e.x, min(e.y, e.z)) * 3.0);
    half3 radiance = albedo * (irradiance + outside) * ao;

    // The lamp itself, and the glow of a television on the back wall.
    if (what == 2 && lit && length(hit.xz - lampPos.xz) < 0.22) radiance = lamp * 3.0;
    if (lit && CrispWindowRoll(seed, 32.0) >= 0.97 && what == 0)
    {
        float2 tv = abs(hit.xy - float2(aA + 0.5 * wA, 1.05)) - float2(0.45, 0.27);
        if (max(tv.x, tv.y) < 0.0) radiance = lamp * 1.5;
    }

    // Curtains and blinds hang just behind the glass.
    float2 c = p + d.xy * (0.06 / max(d.z, 1e-3));
    half3 atWindow = lamp * (2.0 / (1.0 + 0.6 * (0.25 * room.z * room.z + 1.5))) + ambient * 0.35;
    float rc = CrispWindowRoll(seed, 41.0), rs = CrispWindowRoll(seed, 42.0);
    half3 fabric = CrispWindowFabric(CrispWindowRoll(seed, 43.0));
    if (rc < _BlindChance)
    {
        // A venetian blind let down part of the way: slats with thin gaps of room between them.
        float drop = size.y * lerp(0.3, 1.0, rs);
        if (c.y > size.y - drop)
        {
            float gaps = CrispWindowBars(c.y, 0.05, 0.01, px);
            half3 blind = half3(0.80, 0.78, 0.72) * atWindow * 0.9;
            radiance = lerp(blind, radiance, gaps * 0.6);
        }
    }
    else if (rc < _BlindChance + _CurtainChance)
    {
        float folds = 0.8 + 0.2 * sin(c.x * 6.2831853 / 0.14) * saturate(1.0 - px * 14.0);
        half3 curtain = fabric * atWindow * 0.8 * folds;
        if (rs < 0.25)
        {
            // A sheer net curtain across the whole window.
            radiance = lerp(radiance, half3(0.85, 0.85, 0.82) * atWindow * folds, 0.6);
        }
        else if (rs < 0.5)
        {
            // Drawn, with a gap where they meet.
            float gap = lerp(0.0, 0.2, CrispWindowRoll(seed, 44.0));
            if (abs(c.x - 0.5 * size.x) > 0.5 * gap) radiance = curtain;
        }
        else
        {
            // Open, gathered at both sides.
            float side = min(lerp(0.12, 0.3, CrispWindowRoll(seed, 44.0)) * size.x, 0.6);
            if (c.x < side || c.x > size.x - side) radiance = curtain;
        }
    }
    // Never more than a lamp can give, and never a NaN that a temporal effect would keep forever.
    // (Tested before the min: min() on the GPU turns a NaN into its other argument.)
    return all(radiance >= 0.0) ? min(radiance, 64.0) : 0.0;
}

#endif
