/// Each character is a signed distance field: a formula for how far any point is from the body.
/// The fragment shader walks a ray toward the body and shades what it hits, so the
/// character can turn to any angle and there is no mesh to load.
///
/// Compiled at launch, because `swift build` alone does not compile .metal files.
let toyShaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct Vertex { float4 position [[position]]; float2 uv; };

vertex Vertex squareVertex(uint id [[vertex_id]]) {
    float2 corner = float2(id & 1, id >> 1) * 2 - 1;
    return { float4(corner, 0, 1), corner };
}

struct ToyUniforms {
    float4 feet[4];
    float4 tail[10];
    float4 look;     // head yaw, pitch, roll
    float4 body;     // yaw, bank, squash, low
    float4 face;     // pitch, blink, spin, eyes
    float4 misc;     // nod forward, nod up, character, softness
    float4 view;     // half width in body units, size of a pixel, pupils sideways, pupils up
};

enum Character { mochi, snow, anya, biscuit, mali, puff, twinkle };
enum Part { head = 1, torso = 2, tail = 3, collar = 4 };

// MARK: Shapes

float2 rotated(float2 v, float a) { float c = cos(a), s = sin(a); return float2(c * v.x + s * v.y, c * v.y - s * v.x); }

float ellipsoid(float3 p, float3 r) { float a = length(p / r), b = length(p / (r * r)); return a * (a - 1) / b; }

float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

/// A rounded rod that can taper.
float rod(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 q = p - a, d = b - a;
    float h = saturate(dot(q, d) / dot(d, d));
    return length(q - d * h) - mix(r1, r2, h);
}

/// Tip at the origin, base at height size.y.
float triangle(float2 p, float2 size) {
    p.x = abs(p.x);
    float2 a = p - size * saturate(dot(p, size) / dot(size, size));
    float2 b = p - size * float2(saturate(p.x / size.x), 1);
    float s = -sign(size.y);
    float2 d = min(float2(dot(a, a), s * (p.x * size.y - p.y * size.x)), float2(dot(b, b), s * (p.y - size.y)));
    return -sqrt(d.x) * sign(d.y);
}

float star(float2 p, float r, float depth) {
    const float2 k1 = float2(0.809017, -0.587785), k2 = float2(-k1.x, k1.y);
    p.x = abs(p.x);
    p -= 2 * max(dot(k1, p), 0.0) * k1;
    p -= 2 * max(dot(k2, p), 0.0) * k2;
    p.x = abs(p.x);
    p.y -= r;
    float2 edge = depth * float2(-k1.y, k1.x) - float2(0, 1);
    float h = clamp(dot(p, edge) / dot(edge, edge), 0.0, r);
    return length(p - edge * h) * sign(p.y * edge.x - p.x * edge.y);
}

// MARK: Paint

float spot(float2 p, float2 r) { return smoothstep(1.07, 0.93, length(p / r)); }
float ring(float2 p, float r, float w) { return smoothstep(w + 0.005, w - 0.005, abs(length(p) - r)); }
float stripe(float x, float w) { return smoothstep(w + 0.012, w - 0.012, abs(x)); }

float hash(float3 p) { p = fract(p * 0.3183 + 0.1) * 17; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }

float noise(float3 x) {
    float3 i = floor(x), f = fract(x);
    f = f * f * (3 - 2 * f);
    float2 o = float2(0, 1);
    return mix(mix(mix(hash(i), hash(i + o.yxx), f.x), mix(hash(i + o.xyx), hash(i + o.yyx), f.x), f.y),
               mix(mix(hash(i + o.xxy), hash(i + o.yxy), f.x), mix(hash(i + o.xyy), hash(i + o.yyy), f.x), f.y), f.z);
}

/// Tortoiseshell flecks: coarse patches broken up by fine ones.
float flecks(float3 p) { return 0.75 * noise(p * float3(5, 8, 6)) + 0.55 * noise(p * float3(12, 20.5, 14)); }

struct Paint { float3 color; float gloss; };

struct Toy {
    constant ToyUniforms &u;

    int character() const { return int(u.misc.z); }
    bool floats() const { return character() >= puff; }
    float blink() const { return u.face.y; }
    float eyes() const { return u.face.w; }
    float squash() const { return u.body.z; }
    /// The cartoon look: flat color, big eyes and only the markings that matter.
    bool isCartoon() const { return u.misc.w < 0.5; }

    /// A point on the face, measured from the middle of the closest eye.
    float2 toEye(float3 h) const {
        float2 a = float2(abs(h.z) - 0.20, h.y);
        return isCartoon() ? (a - float2(0.030, 0.012)) / 1.45 : a;
    }

    /// How far the pupil moves toward what the character looks at, in the units of `toEye`.
    float2 glance(float3 h) const { return float2(u.view.z * sign(h.z), u.view.w * (1 - blink())); }

    // MARK: Body

    float3 toHead(float3 p) const {
        if (floats()) return p - float3(0, character() == puff ? 0.60 : 0.72, 0);
        p -= float3(0.34 + u.misc.x, 0.70 + u.misc.y, 0);
        p.xz = rotated(p.xz, u.look.x);
        p.xy = rotated(p.xy, u.look.y);
        p.yz = rotated(p.yz, u.look.z);
        return p - float3(0.06, 0.30, 0);
    }

    float3 skull() const { return character() == biscuit ? float3(0.44, 0.40, 0.47) : float3(0.45, 0.42, 0.53); }
    float earScale() const { return character() == snow ? 1.16 : 1.0; }

    float3 toEar(float3 h) const {
        float3 q = float3(h.x - 0.03, h.y - 0.25, abs(h.z) - 0.265);
        q.xz = rotated(q.xz, 0.38);
        q.yz = rotated(q.yz, 0.20);
        return q / earScale();
    }

    float ears(float3 h) const {
        if (character() == biscuit) {
            float3 q = float3(h.x * 0.8, h.y, abs(h.z));
            return rod(q, float3(-0.03, 0.27, 0.36), float3(0.0, -0.10, 0.535), 0.085, 0.135);
        }
        float3 q = toEar(h);
        float cup = 0.64 * q.z * q.z, thickness = mix(0.085, 0.018, saturate(q.y / 0.30));
        float2 d = float2(triangle(float2(q.z, q.y - 0.285), float2(0.165, -0.33)), abs(q.x - cup) - thickness);
        return (min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - 0.042) * 0.9 * earScale();
    }

    float headDistance(float3 p) const {
        float3 h = toHead(p);
        float d = ellipsoid(h, skull());
        if (character() == biscuit) {
            d = melt(d, ellipsoid(h - float3(0.37, -0.15, 0), float3(0.19, 0.135, 0.19)), 0.10);
            return min(d, ears(h));
        }
        d = melt(d, ellipsoid(h - float3(0.36, -0.14, 0), float3(0.12, 0.10, 0.17)), 0.12);
        return melt(d, ears(h), 0.05);
    }

    float3 hip(int i) const { return float3(i < 2 ? 0.16 : -0.38, 0.36, i % 2 == 0 ? 0.155 : -0.155); }

    /// 0 while a front paw is near the ground, 1 once it is lifted to wash or wave.
    float raised(int i) const { return i < 2 ? smoothstep(0.30, 0.62, u.feet[i].y) : 0; }

    /// A point along a leg, from the hip (0) to the paw (1). A lifted leg curves at the elbow.
    float3 legPoint(int i, float t) const {
        float side = i % 2 == 0 ? 1.0 : -1.0;
        // A lifted arm starts higher on the chest, which keeps it short.
        float3 shoulder = hip(i) + float3(0.14, 0.14, 0.05 * side) * raised(i);
        float3 bend = float3(0.05, -0.08, 0.03 * side) * raised(i);
        return mix(shoulder, u.feet[i].xyz, t) + bend * 2 * t * (1 - t);
    }

    /// A straight leg needs only one piece.
    int legPieces(int i) const { return raised(i) > 0 ? 5 : 1; }

    float legDistance(float3 p, int i) const {
        int n = legPieces(i);
        float d = 1e3;
        for (int k = 0; k < n; k++) {
            float a = float(k) / n, b = float(k + 1) / n;
            d = min(d, rod(p, legPoint(i, a), legPoint(i, b), mix(0.115, 0.10, a), mix(0.115, 0.10, b)));
        }
        // A lifted paw is rounder than the arm, so it reads as a hand.
        float r = raised(i);
        return r > 0 ? melt(d, length(p - u.feet[i].xyz) - mix(0.10, 0.128, r), 0.05) : d;
    }

    float torsoDistance(float3 p) const {
        float d = ellipsoid(p - float3(-0.12, 0.44, 0), float3(0.47, 0.29, 0.29));
        for (int i = 0; i < 4; i++) d = melt(d, legDistance(p, i), 0.07);
        return d;
    }

    float tailDistance(float3 p) const {
        float d = 1e3;
        for (int i = 0; i < 9; i++) d = min(d, rod(p, u.tail[i].xyz, u.tail[i + 1].xyz, 0.09, 0.09));
        return d;
    }

    float3 charmPosition() const { return float3(0.455, 0.425, 0); }

    /// The band, then the charm that hangs from it.
    float2 collarDistance(float3 p) const {
        if (character() == mochi) return 1e3;
        float3 axis = normalize(float3(0.50, 0.86, 0)), q = p - float3(0.17, 0.615, 0);
        float h = dot(q, axis), r = length(q - axis * h) - 0.268;
        float band = length(max(abs(float2(r, h)) - float2(0.012, 0.030), 0.0)) - 0.020;
        float3 b = p - charmPosition();
        return float2(band, character() == snow ? ellipsoid(b, float3(0.055, 0.070, 0.085)) : length(b) - 0.078);
    }

    float cloudDistance(float3 p) const {
        float d = ellipsoid(p - float3(0, 0.50, 0), float3(0.40, 0.29, 0.64));
        d = melt(d, length(p - float3(-0.02, 0.66, 0.31)) - 0.29, 0.10);
        d = melt(d, length(p - float3(-0.02, 0.64, -0.34)) - 0.25, 0.10);
        return melt(d, length(p - float3(-0.03, 0.86, -0.02)) - 0.33, 0.10);
    }

    float starDistance(float3 p) const {
        float flat = star(float2(p.z, p.y - 0.72), 0.50, 0.55);
        float thickness = mix(0.17, 0.02, smoothstep(0.0, 0.48, length(p.yz - float2(0.72, 0))));
        float2 d = float2(flat, abs(p.x) - thickness);
        return (min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - 0.13) * 0.85;
    }

    /// Distances to the head, torso, tail and collar.
    float4 parts(float3 p) const {
        p.y /= squash();
        if (floats()) {
            float hands = min(length(p - u.feet[0].xyz), length(p - u.feet[1].xyz)) - 0.105;
            return float4(character() == puff ? cloudDistance(p) : starDistance(p), hands, 1e3, 1e3);
        }
        float2 c = collarDistance(p);
        return float4(headDistance(p), torsoDistance(p), tailDistance(p), min(c.x, c.y));
    }

    float distance(float3 p) const { float4 d = parts(p); return min(min(d.x, d.y), min(d.z, d.w)); }

    int nearest(float3 p) const {
        float4 d = parts(p);
        float m = min(min(d.x, d.y), min(d.z, d.w));
        return m == d.x ? head : m == d.y ? torso : m == d.z ? tail : collar;
    }

    float3 normal(float3 p) const {
        float2 e = float2(0.0015, -0.0015);
        return normalize(e.xyy * distance(p + e.xyy) + e.yyx * distance(p + e.yyx) + e.yxy * distance(p + e.yxy) + e.xxx * distance(p + e.xxx));
    }

    // MARK: Face

    float3 closedEyes(float3 c, float3 h, float3 lid) const {
        float2 a = toEye(h);
        float k;
        if (eyes() < 1.5) {
            k = ring(a + float2(0, 0.045), 0.072, 0.013) * step(-0.02, a.y);
        } else if (eyes() < 2.5) {
            k = ring(a - float2(0, 0.045), 0.072, 0.013) * step(a.y, 0.02);
        } else if (eyes() < 3.5) {
            float2 q = float2(a.x + 0.050, abs(a.y)), d = float2(0.100, 0.062);
            k = smoothstep(0.019, 0.009, length(q - d * saturate(dot(q, d) / dot(d, d))));
        } else {
            float r = length(a), turn = atan2(a.y, a.x * sign(h.z)) / (2 * M_PI_F);
            k = smoothstep(0.26, 0.16, abs(fract(r / 0.040 - turn + u.face.z) - 0.5)) * smoothstep(0.108, 0.100, r);
        }
        return mix(c, lid, k);
    }

    bool isAwake() const { return eyes() < 0.5 && blink() < 0.75; }

    float3 sparkle(float3 c, float3 h) const {
        float open = 1 - blink();
        float2 g = toEye(h);
        g.x *= sign(h.z);
        if (isCartoon()) return mix(c, 1, spot(g - float2(-0.022, 0.044 * open), float2(0.034, 0.038 * open)));
        c = mix(c, 1, spot(g - float2(-0.027, 0.045 * open), float2(0.031, 0.035 * open)));
        return mix(c, 1, 0.85 * spot(g - float2(0.030, -0.050 * open), float2(0.016, 0.017 * open)));
    }

    void buttonEyes(thread Paint &paint, float3 h, float3 ink) const {
        if (!isAwake()) { paint.color = closedEyes(paint.color, h, ink); return; }
        h.zy -= u.view.zw * float2(0.035, 0.030); // Buttons have no pupil, so the whole eye moves.
        float k = spot(toEye(h), float2(0.080, 0.112 * (1 - blink())));
        paint.color = sparkle(mix(paint.color, ink, k), h);
        paint.gloss = k;
    }

    void catEyes(thread Paint &paint, float3 h, float3 iris, float3 ink, float3 lid) const {
        if (!isAwake()) { paint.color = closedEyes(paint.color, h, lid); return; }
        float2 a = toEye(h);
        float open = 1 - blink(), k = spot(a, float2(0.090, 0.116 * open));
        float3 c = mix(paint.color, ink, k);
        if (isCartoon()) {
            c = mix(c, iris, spot(a, float2(0.078, 0.104 * open)));
            paint.color = sparkle(mix(c, ink, spot(a - glance(h) * float2(0.024, 0.026) - float2(0, 0.010 * open), float2(0.056, 0.080 * open))), h);
            return;
        }
        c = mix(c, iris, spot(a + float2(0, 0.006), float2(0.073, 0.096 * open)));
        c = mix(c, iris * 1.22, 0.6 * spot(a + float2(0, 0.048 * open), float2(0.050, 0.040 * open)));
        c = mix(c, ink, spot(a - glance(h) * float2(0.028, 0.024) - float2(0, 0.004), float2(0.043, 0.074 * open)));
        paint.color = sparkle(c, h);
        paint.gloss = k;
    }

    /// The small "w" under the nose.
    float3 mouth(float3 c, float3 h, float y, float3 ink) const {
        return h.y < y ? mix(c, ink, ring(float2(abs(h.z) - 0.042, h.y - y), 0.042, 0.010)) : c;
    }

    void simpleFace(thread Paint &paint, float3 h, float3 iris, float3 ink, float3 lid, float3 nose, float3 blush) const {
        paint.color = mix(paint.color, blush, 0.6 * spot(float2(abs(h.z) - 0.385, h.y + 0.180), float2(0.062, 0.040)));
        catEyes(paint, h, iris, ink, lid);
        paint.color = mix(paint.color, nose, spot(float2(h.z, h.y + 0.105), float2(0.036, 0.024)));
        paint.color = mouth(paint.color, h, -0.142, ink);
    }

    float innerEar(float3 h) const {
        float3 q = toEar(h);
        if (q.x <= 0 || ellipsoid(h, skull()) <= 0.012) return 0;
        return smoothstep(0.024, 0.0, triangle(float2(q.z, q.y - 0.235), float2(0.115, -0.24)));
    }

    // MARK: Coats

    struct Leg { float amount, along; int index; float3 local; };

    /// Where a point sits on the closest leg, so markings move with the leg.
    Leg leg(float3 p) const {
        Leg found = { 0, 0, 0, p };
        float best = 1e3;
        for (int i = 0; i < 4; i++) {
            int n = legPieces(i);
            for (int k = 0; k < n; k++) {
                float3 a = legPoint(i, float(k) / n), d = legPoint(i, float(k + 1) / n) - a, q = p - a;
                float h = saturate(dot(q, d) / dot(d, d)), r = length(q - d * h), along = (k + h) / n;
                if (r < best) { best = r; found = { 0, along, i, q - d * h + float3(i * 2.3, -along * 0.34, 0) }; }
            }
        }
        found.amount = smoothstep(0.02, 0.16, found.along) * smoothstep(0.19, 0.13, best);
        return found;
    }

    /// 0 at the root of the tail, 1 at the tip.
    float alongTail(float3 p) const {
        float best = 1e3, s = 0;
        for (int i = 0; i < 9; i++) {
            float3 a = u.tail[i].xyz, d = u.tail[i + 1].xyz - a;
            float h = saturate(dot(p - a, d) / dot(d, d)), r = length(p - a - d * h);
            if (r < best) { best = r; s = (i + h) / 9; }
        }
        return s;
    }

    /// A pink pad that shows on a lifted front paw, so the paw stands out on pale fur.
    float3 pawPad(float3 c, float3 p) const {
        float3 toe = u.feet[0].xyz;
        float pad = smoothstep(0.095, 0.070, length(p - toe - float3(0.08, 0.06, 0.04)));
        return mix(c, float3(1, 0.66, 0.70), pad * smoothstep(0.40, 0.55, toe.y));
    }

    Paint paintMochi(float3 p, int part) const {
        const float3 cream = float3(1, 0.975, 0.94), orange = float3(1, 0.70, 0.45), ink = float3(0.25, 0.16, 0.17);
        Paint paint = { cream, 0 };
        thread float3 &c = paint.color;
        if (part == torso) {
            c = mix(c, orange, smoothstep(1.03, 0.97, length((p - float3(-0.30, 0.70, 0.05)) / float3(0.30, 0.24, 0.26))));
            c = pawPad(c, p);
        } else if (part == tail) {
            c = mix(c, orange, smoothstep(0.62, 0.66, alongTail(p)));
        } else {
            float3 h = toHead(p);
            c = mix(c, orange, smoothstep(1.03, 0.97, length((h - float3(0.02, 0.42, 0.40)) / float3(0.46, 0.46, 0.42))));
            c = mix(c, float3(1, 0.66, 0.69), innerEar(h));
            if (h.x > 0.05) {
                c = mix(c, float3(1, 0.62, 0.65), 0.75 * spot(float2(abs(h.z) - 0.355, h.y + 0.135), float2(0.075, 0.048)));
                buttonEyes(paint, h, ink);
                c = mix(c, float3(0.95, 0.50, 0.55), spot(float2(h.z, h.y + 0.095), float2(0.040, 0.026)));
                c = mouth(c, h, -0.137, ink);
            }
        }
        return paint;
    }

    /// A lynx point: pale coat, dark points, tabby stripes, blue eyes.
    Paint paintSnow(float3 p, int part) const {
        const float3 cream = float3(0.985, 0.945, 0.885), taupe = float3(0.835, 0.745, 0.650);
        const float3 dark = float3(0.36, 0.295, 0.26), ink = float3(0.17, 0.13, 0.13);
        Paint paint = { taupe, 0 };
        thread float3 &c = paint.color;
        if (part == torso) {
            c = mix(cream, taupe, smoothstep(0.34, 0.52, p.y));
            float bars = stripe(sin(p.x * 15 + p.y * 3), 0.32) * smoothstep(0.42, 0.60, p.y);
            c = mix(c, mix(taupe, dark, 0.42), bars * 0.65);
            Leg l = leg(p);
            if (isCartoon()) {
                c = mix(cream, taupe, smoothstep(0.36, 0.40, p.y));
                c = mix(c, mix(taupe, dark, 0.60 * smoothstep(0.58, 0.64, l.along)), l.amount);
                return paint;
            }
            float3 fur = mix(taupe, mix(taupe, dark, 0.45), smoothstep(0.5, 1.0, l.along));
            fur = mix(fur, dark, 0.55 * max(stripe(l.along - 0.40, 0.05), stripe(l.along - 0.66, 0.05)));
            c = mix(c, fur, l.amount);
        } else if (part == tail) {
            float s = alongTail(p);
            if (isCartoon()) {
                c = mix(taupe, dark, max(smoothstep(0.70, 0.73, s), max(stripe(s - 0.36, 0.045), stripe(s - 0.54, 0.045))));
                return paint;
            }
            c = mix(taupe, mix(taupe, dark, 0.35), s);
            c = mix(c, dark, smoothstep(0.28, 0.42, s) * smoothstep(-0.1, 0.35, sin(s * 42)));
            c = mix(c, ink * 1.3, smoothstep(0.86, 0.92, s));
        } else {
            float3 h = toHead(p);
            c = mix(cream, taupe, smoothstep(-0.10, 0.16, h.y + 0.12 * smoothstep(0.22, -0.12, h.x)));
            float crown = smoothstep(0.10, 0.20, h.y) * smoothstep(-0.42, -0.20, h.x), z = abs(h.z) + 0.012 * sin(h.y * 26);
            if (isCartoon()) {
                float2 a = float2(abs(h.z), h.y);
                c = mix(cream, taupe, smoothstep(0.98, 1.02, length((a - float2(0.06, -0.24)) / float2(0.34, 0.21))));
                c = mix(c, dark, smoothstep(0.22, 0.25, h.y) * smoothstep(-0.22, -0.16, h.x) * max(stripe(a.x, 0.026), stripe(a.x - 0.115, 0.024)));
                c = mix(c, dark, h.y > 0.2 ? smoothstep(0.02, 0.05, ellipsoid(h, skull())) : 0);
                c = mix(c, float3(0.96, 0.74, 0.72), innerEar(h));
                if (h.x > 0.02) simpleFace(paint, h, float3(0.42, 0.72, 0.97), ink, ink, float3(0.90, 0.56, 0.50), float3(1, 0.62, 0.62));
                return paint;
            }
            float bars = max(stripe(z, 0.016), max(stripe(z - 0.075, 0.017), stripe(z - 0.155, 0.018) * smoothstep(0.16, 0.24, h.y)));
            c = mix(c, dark, 0.80 * crown * bars);
            if (h.y > 0.2) c = mix(c, mix(dark, taupe, 0.25), smoothstep(0.01, 0.06, ellipsoid(h, skull())));
            c = mix(c, float3(0.96, 0.74, 0.72), innerEar(h));
            if (h.x > 0.02) {
                float2 a = float2(abs(h.z), h.y);
                c = mix(c, float3(0.72, 0.585, 0.44), 0.85 * smoothstep(0.075, 0.035, a.x) * smoothstep(-0.12, -0.05, a.y) * smoothstep(0.14, 0.02, a.y));
                c = mix(c, cream, smoothstep(1.1, 0.85, length((a - float2(0.06, -0.17)) / float2(0.17, 0.09))));
                c = mix(c, dark, 0.8 * stripe(a.y - 0.02 - 0.35 * (a.x - 0.29), 0.012) * smoothstep(0.27, 0.30, a.x) * smoothstep(0.46, 0.38, a.x));
                c = mix(c, dark, 0.6 * stripe(a.y + 0.085 - 0.28 * (a.x - 0.29), 0.010) * smoothstep(0.29, 0.33, a.x) * smoothstep(0.47, 0.40, a.x));
                c = mix(c, float3(1, 0.66, 0.62), 0.42 * spot(a - float2(0.345, -0.155), float2(0.070, 0.040)));
                catEyes(paint, h, float3(0.46, 0.71, 0.93), ink, ink);
                c = mix(c, ink, 0.8 * spot(float2(h.z, h.y + 0.095), float2(0.052, 0.036)));
                c = mix(c, float3(0.90, 0.56, 0.50), spot(float2(h.z, h.y + 0.093), float2(0.038, 0.024)));
                c = mouth(c, h, -0.137, ink);
            }
        }
        return paint;
    }

    /// A tortoiseshell: near-black with marmalade flecks, white toes, amber eyes.
    Paint paintAnya(float3 p, int part) const {
        const float3 coal = float3(0.205, 0.150, 0.140), ginger = float3(0.80, 0.465, 0.215), gold = float3(0.97, 0.76, 0.52);
        const float3 white = float3(1, 0.97, 0.93), ink = float3(0.10, 0.07, 0.07);
        Paint paint = { coal, 0 };
        thread float3 &c = paint.color;
        if (part == torso) {
            if (isCartoon()) {
                c = mix(coal, ginger, smoothstep(0.56, 0.59, noise(p * float3(3.6, 4.6, 4.0) + 5.3) + 0.5 * smoothstep(-0.36, -0.52, p.x)));
                Leg l = leg(p);
                c = mix(c, mix(l.index > 1 ? ginger : coal, white, smoothstep(0.78, 0.81, l.along)), l.amount);
                return paint;
            }
            c = mix(coal, ginger, 0.92 * smoothstep(0.68, 0.94, flecks(p + 1.7) + 0.42 * smoothstep(-0.30, -0.54, p.x)));
            c = mix(c, white, smoothstep(1.1, 0.8, length((p - float3(0.33, 0.44, 0)) / float3(0.10, 0.10, 0.075))));
            Leg l = leg(p);
            float m = 0.75 * noise(l.local * 8 + l.index * 3.1) + 0.55 * noise(l.local * 17);
            float3 fur = l.index > 1 ? mix(ginger * 1.06, coal, 0.8 * smoothstep(0.80, 1.0, m) * (1 - l.along))
                                     : mix(coal, ginger, 0.92 * smoothstep(0.62, 0.88, m));
            fur = mix(fur, white, smoothstep(0.80, 0.90, l.along));
            c = mix(c, fur, l.amount);
        } else if (part == tail) {
            float s = alongTail(p);
            if (isCartoon()) { c = mix(coal, ginger, max(smoothstep(0.70, 0.73, s), stripe(s - 0.42, 0.07))); return paint; }
            c = mix(coal, mix(coal, ginger, 0.72), smoothstep(-0.35, 0.45, sin(s * 30 + 1)));
            c = mix(c, ginger, smoothstep(0.84, 0.92, s));
        } else {
            float3 h = toHead(p);
            if (isCartoon()) {
                float2 f = h.zy, a = float2(abs(h.z), h.y);
                float patch = max(smoothstep(1.03, 0.97, length((h - float3(0.10, 0.36, 0.24)) / float3(0.42, 0.34, 0.20))),
                                  smoothstep(1.03, 0.97, length((h - float3(-0.12, -0.10, -0.46)) / float3(0.36, 0.26, 0.24))));
                c = mix(coal, ginger, patch * (h.y > 0.2 ? smoothstep(0.05, 0.02, ellipsoid(h, skull())) : 1));
                c = mix(c, float3(0.86, 0.64, 0.64), innerEar(h));
                if (h.x > 0.02) {
                    c = mix(c, ginger, smoothstep(0.045, 0.030, abs(f.x - 0.02 - 0.30 * max(f.y, 0.0))) * smoothstep(-0.10, -0.07, f.y));
                    c = mix(c, gold, smoothstep(1.03, 0.97, length((a - float2(0.055, -0.180)) / float2(0.130, 0.085))));
                    simpleFace(paint, h, float3(1, 0.72, 0.20), ink, float3(1, 0.86, 0.70), float3(0.34, 0.20, 0.20), float3(0.95, 0.52, 0.42));
                }
                return paint;
            }
            c = mix(coal, ginger, 0.92 * smoothstep(0.66, 0.92, flecks(h + 0.6)));
            if (h.y > 0.2) c = mix(c, coal * 0.95, smoothstep(0.02, 0.06, ellipsoid(h, skull())));
            c = mix(c, float3(0.80, 0.60, 0.60), innerEar(h));
            if (h.x > 0.02) {
                float2 f = h.zy, a = float2(abs(h.z), h.y);
                float up = max(f.y, 0.0), blaze = abs(f.x - 0.075 - 0.30 * up + 0.030 * sin(h.y * 19)) - (0.052 + 0.12 * up);
                c = mix(c, ginger, smoothstep(0.012, -0.012, blaze) * smoothstep(-0.10, -0.06, f.y) * smoothstep(0.42, 0.34, f.y));
                c = mix(c, ginger, 0.95 * spot(f - float2(-0.325, -0.10), float2(0.105, 0.085)));
                c = mix(c, gold, smoothstep(1.08, 0.88, length((a - float2(0.055, -0.175)) / float2(0.125, 0.075))));
                c = mix(c, float3(0.93, 0.52, 0.42), 0.38 * spot(a - float2(0.355, -0.135), float2(0.070, 0.042)));
                catEyes(paint, h, float3(0.93, 0.66, 0.20), ink, float3(1, 0.86, 0.70));
                c = mix(c, float3(0.34, 0.20, 0.20), spot(float2(h.z, h.y + 0.095), float2(0.042, 0.027)));
                c = mouth(c, h, -0.137, ink);
            }
        }
        return paint;
    }

    Paint paintBiscuit(float3 p, int part) const {
        const float3 tan = float3(0.955, 0.775, 0.555), brown = float3(0.62, 0.385, 0.235), cream = float3(1, 0.965, 0.905);
        const float3 ink = float3(0.21, 0.14, 0.12);
        Paint paint = { tan, 0 };
        thread float3 &c = paint.color;
        if (part == torso) {
            c = mix(cream, tan, smoothstep(0.26, 0.40, p.y));
            c = mix(c, brown, smoothstep(1.03, 0.97, length((p - float3(-0.24, 0.68, 0.06)) / float3(0.30, 0.22, 0.27))));
            Leg l = leg(p);
            c = mix(c, mix(tan, cream, smoothstep(0.62, 0.74, l.along)), l.amount);
        } else if (part == tail) {
            c = mix(c, cream, smoothstep(0.66, 0.74, alongTail(p)));
        } else {
            float3 h = toHead(p);
            if (ears(h) < ellipsoid(h, skull()) - 0.004) { c = brown; return paint; }
            c = mix(c, brown, smoothstep(1.03, 0.97, length((h - float3(0.22, 0.12, 0.26)) / float3(0.30, 0.25, 0.17))));
            if (h.x > 0.05) {
                float2 a = float2(abs(h.z), h.y);
                c = mix(c, cream, smoothstep(1.04, 0.96, length((a - float2(0, -0.165)) / float2(0.20, 0.155))));
                c = mix(c, cream, smoothstep(0.045, 0.030, a.x) * step(-0.05, a.y));
                c = mix(c, float3(1, 0.60, 0.52), 0.55 * spot(a - float2(0.335, -0.125), float2(0.068, 0.044)));
                buttonEyes(paint, h, ink);
                float nose = spot(float2(h.z, h.y + 0.095), float2(0.070, 0.047));
                c = mix(c, ink, nose);
                paint.gloss = max(paint.gloss, nose);
                c = mix(c, float3(0.96, 0.47, 0.50), spot(float2(h.z, h.y + 0.232), float2(0.036, 0.048)) * step(h.y, -0.195));
                c = mouth(c, h, -0.158, ink);
            }
        }
        return paint;
    }

    /// A Khao Manee: all white, with one blue eye and one amber eye.
    Paint paintMali(float3 p, int part) const {
        const float3 snow = float3(1, 0.995, 0.985), pink = float3(1, 0.68, 0.72), ink = float3(0.20, 0.15, 0.18);
        Paint paint = { snow, 0 };
        thread float3 &c = paint.color;
        if (part == torso) c = pawPad(c, p);
        if (part != head) return paint;
        float3 h = toHead(p);
        c = mix(c, pink, innerEar(h));
        if (h.x > 0.02) {
            float3 iris = h.z > 0 ? float3(0.36, 0.70, 1.0) : float3(0.98, 0.72, 0.18);
            simpleFace(paint, h, iris, ink, ink, float3(0.95, 0.52, 0.60), float3(1, 0.60, 0.66));
        }
        return paint;
    }

    Paint paintFloater(float3 p, int part) const {
        const float3 ink = float3(0.24, 0.19, 0.27);
        float3 h = toHead(p);
        bool isCloud = character() == puff;
        Paint paint = { isCloud ? mix(float3(0.80, 0.89, 1), float3(1), smoothstep(0.25, 0.75, p.y))
                                : mix(float3(1, 0.74, 0.25), float3(1, 0.905, 0.50), smoothstep(0.30, 1.05, p.y)), 0 };
        if (part == head && h.x > 0.02) {
            paint.color = mix(paint.color, float3(1, 0.58, 0.64), 0.65 * spot(float2(abs(h.z) - 0.325, h.y + 0.135), float2(0.068, 0.044)));
            buttonEyes(paint, h, ink);
            paint.color = mouth(paint.color, h, -0.120, ink);
        }
        return paint;
    }

    Paint paintCollar(float3 p) const {
        float2 d = collarDistance(p);
        if (d.x < d.y) {
            return { character() == snow ? float3(0.10, 0.21, 0.20) : character() == anya ? float3(0.97, 0.46, 0.56) : character() == mali ? float3(0.88, 0.17, 0.22) : float3(0.30, 0.60, 0.80), 0 };
        }
        float3 b = p - charmPosition();
        if (character() == snow) return { mix(float3(0.50, 0.66, 0.80), float3(0.12, 0.16, 0.22), spot(b.zy - float2(-0.030, 0.012), 0.011)), 0.9 };
        return { mix(float3(1, 0.84, 0.33), float3(0.35, 0.24, 0.10), stripe(b.y + 0.022, 0.006) * step(abs(b.z), 0.055)), 0.9 };
    }

    Paint paint(float3 p, int part) const {
        p.y /= squash();
        if (part == collar) return paintCollar(p);
        switch (character()) {
        case mochi: return paintMochi(p, part);
        case snow: return paintSnow(p, part);
        case anya: return paintAnya(p, part);
        case biscuit: return paintBiscuit(p, part);
        case mali: return paintMali(p, part);
        default: return paintFloater(p, part);
        }
    }

    float3 outlineColor() const {
        switch (character()) {
        case snow: return float3(0.30, 0.235, 0.22);
        case anya: return float3(0.44, 0.30, 0.25); // Lighter than the coat, or it would vanish.
        case biscuit: return float3(0.31, 0.20, 0.16);
        case puff: return float3(0.35, 0.43, 0.61);
        case mali: return float3(0.40, 0.34, 0.42);
        case twinkle: return float3(0.54, 0.34, 0.16);
        default: return float3(0.35, 0.24, 0.23);
        }
    }

    // MARK: Drawing

    float4 draw(float2 uv) const {
        const float tilt = 0.36; // The camera looks down a little.
        float yaw = u.body.x, low = u.body.w, pitch = u.face.x, soft = u.misc.w, pixel = u.view.y;
        float3 forward = float3(0, -sin(tilt), -cos(tilt)), up = float3(0, cos(tilt), -sin(tilt));
        float2 s = rotated(uv * u.view.x, u.body.y);
        float3 eye = float3(s.x, 0.66, 0) + up * s.y - forward * 3;

        // Into the character's own space: turned, then reared up, then sunk.
        float2 pivot = floats() ? float2(0, 0.6) : float2(-0.38, 0.10);
        float3 origin = eye, ray = forward;
        origin.xz = rotated(origin.xz, yaw);
        ray.xz = rotated(ray.xz, yaw);
        origin.xy = rotated(origin.xy - pivot, pitch) + pivot + float2(0, low);
        ray.xy = rotated(ray.xy, pitch);

        float t = 1.4, best = 1e3, bestT = t;
        float4 passed = 1e3;
        bool hit = false;
        for (int i = 0; i < 80 && t < 5; i++) {
            float4 d = parts(origin + ray * t);
            float m = min(min(d.x, d.y), min(d.z, d.w));
            passed = min(passed, d);
            if (m < best) { best = m; bestT = t; }
            if (m < 0.0012) { hit = true; break; }
            t += m * 0.86;
        }
        float line = mix(0.036, 0.006, soft);
        float cover = hit ? 1 : 1 - smoothstep(line - pixel * 0.5, line + pixel, best);

        float2 ground = (eye - forward * (eye.y / forward.y)).xz;
        ground = rotated(ground, yaw);
        float rear = floats() ? 0 : smoothstep(0.1, 0.6, pitch);
        float2 center = float2(floats() ? 0 : -0.04 - 0.42 * rear, 0), size = floats() ? float2(0.44, 0.62) : float2(0.74 - 0.26 * rear, 0.46);
        float shadow = (floats() ? 0.17 : 0.24) * smoothstep(1.0, 0.15, length((ground - center) / size));

        float3 color = outlineColor();
        if (hit || soft > 0.5) {
            float3 p = origin + ray * bestT, n = normal(p);
            int part = nearest(p);
            Paint coat = paint(p, part);
            float3 light = normalize(float3(-0.45, 0.85, 0.65));
            light.xz = rotated(light.xz, yaw);
            light.xy = rotated(light.xy, pitch);
            float lit = dot(n, light), rim = 1 - max(dot(n, -ray), 0.0);
            float open = saturate(0.5 + 0.5 * distance(p + n * 0.16) / 0.16);
            if (soft > 0.5) {
                color = coat.color * mix(float3(0.72, 0.60, 0.66), float3(1.05, 1.03, 1), saturate((lit + 0.55) / 1.55)) * mix(0.72, 1.0, open);
                // Dark fur needs a brighter rim to stand out on dark windows.
                color += (character() == anya ? 0.34 : 0.13) * pow(rim, 3) * float3(1, 0.90, 0.82);
                color += coat.gloss * 0.35 * pow(max(dot(n, normalize(light - ray)), 0.0), 40);
            } else {
                color = coat.color * mix(float3(0.93, 0.86, 0.87), float3(1), smoothstep(-0.30, -0.22, lit));
                // Lines where one part passes in front of another.
                float other = part == head ? 1e3 : part == torso ? min(passed.x, min(passed.z, passed.w)) : passed.x;
                color = mix(color, outlineColor(), 1 - smoothstep(0.020 - pixel, 0.020 + pixel, other));
            }
        }
        float behind = shadow * (1 - cover);
        return float4(saturate(color) * cover + float3(0.10, 0.14, 0.25) * behind, cover + behind);
    }
};

fragment float4 toyFragment(Vertex in [[stage_in]], constant ToyUniforms &u [[buffer(0)]]) {
    Toy toy = { u };
    return toy.draw(in.uv);
}

// MARK: Yarn

struct YarnUniforms { float3x3 orientation; float softness, pixel; };

fragment float4 yarnFragment(Vertex in [[stage_in]], constant YarnUniforms &u [[buffer(0)]]) {
    float2 s = in.uv * 1.5;
    float r = length(s), line = mix(0.16, 0.0, u.softness);
    float cover = 1 - smoothstep(1 + line - u.pixel, 1 + line + u.pixel, r);
    float shadow = 0.26 * smoothstep(1.0, 0.2, length((s - float2(0.12, -0.92)) / float2(1.15, 0.42)));
    float3 color = float3(0.42, 0.16, 0.20);
    if (r < 1) {
        float3 n = float3(s, sqrt(1 - r * r)), q = transpose(u.orientation) * n;
        float3 a = normalize(float3(0.9, 0.3, 0.2)), b = normalize(float3(-0.3, 0.8, 0.5)), c = normalize(float3(0.1, -0.5, 0.9));
        float3 d = abs(float3(dot(q, a), dot(q, b), dot(q, c)));
        float3 axis = d.x < d.y && d.x < d.z ? a : d.y < d.z ? b : c;
        float strand = sin(acos(clamp(dot(q, axis), -1.0, 1.0)) * 34);
        float3 wool = mix(float3(0.80, 0.24, 0.32), float3(0.97, 0.47, 0.50), smoothstep(-0.7, 0.6, strand));
        float lit = dot(normalize(n + float3(0, 0.12 * strand, 0)), normalize(float3(-0.45, 0.75, 0.55)));
        color = u.softness > 0.5 ? wool * mix(float3(0.55, 0.45, 0.52), float3(1.12), saturate((lit + 0.5) / 1.5))
                                 : wool * mix(float3(0.80, 0.72, 0.76), float3(1), smoothstep(-0.05, 0.08, lit));
    }
    float behind = shadow * (1 - cover);
    return float4(saturate(color) * cover + float3(0.10, 0.14, 0.25) * behind, cover + behind);
}
"""#
