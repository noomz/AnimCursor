// Generated from Sources/AnimCursorToys/ToyShader.swift by scripts/site-shader.py. Do not edit.
/** The number that the shader knows each character by. */
export const characters = {"mochi": 0, "snow": 1, "anya": 2, "biscuit": 3, "mali": 4, "puff": 5, "twinkle": 6};
export const toyShader = `#version 300 es
precision highp float;
in vec2 uv;
out vec4 result;
float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
// smoothstep, but also defined when it goes down from a to b, as the app's shader often does.
float ramp(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3.0 - 2.0 * t); }
struct ToyUniforms { vec4 feet[4]; vec4 tail[10]; vec4 look, body, face, misc, view; };
uniform ToyUniforms u;
const int mochi = 0;
const int snow = 1;
const int anya = 2;
const int biscuit = 3;
const int mali = 4;
const int puff = 5;
const int twinkle = 6;
const int head = 1;
const int torso = 2;
const int tail = 3;
const int collar = 4;

vec2 rotated(vec2 v, float a) { float c = cos(a), s = sin(a); return vec2(c * v.x + s * v.y, c * v.y - s * v.x); }
float ellipsoid(vec3 p, vec3 r) { float a = length(p / r), b = length(p / (r * r)); return a * (a - 1.0) / b; }
float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * float(k) * 0.25; }
float rod(vec3 p, vec3 a, vec3 b, float r1, float r2) {
    vec3 q = p - a, d = b - a;
    float h = saturate(dot(q, d) / dot(d, d));
    return length(q - d * h) - mix(r1, r2, h);
}
float triangle(vec2 p, vec2 size) {
    p.x = abs(p.x);
    vec2 a = p - size * saturate(dot(p, size) / dot(size, size));
    vec2 b = p - size * vec2(saturate(p.x / size.x), 1.0);
    float s = -sign(size.y);
    vec2 d = min(vec2(dot(a, a), s * (p.x * size.y - p.y * size.x)), vec2(dot(b, b), s * (p.y - size.y)));
    return -sqrt(d.x) * sign(d.y);
}
float star(vec2 p, float r, float depth) {
    const vec2 k1 = vec2(0.809017, -0.587785), k2 = vec2(-k1.x, k1.y);
    p.x = abs(p.x);
    p -= 2.0 * max(dot(k1, p), 0.0) * k1;
    p -= 2.0 * max(dot(k2, p), 0.0) * k2;
    p.x = abs(p.x);
    p.y -= r;
    vec2 edge = depth * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
    float h = clamp(dot(p, edge) / dot(edge, edge), 0.0, r);
    return length(p - edge * h) * sign(p.y * edge.x - p.x * edge.y);
}
float spot(vec2 p, vec2 r) { return ramp(1.07, 0.93, length(p / r)); }
float ring(vec2 p, float r, float w) { return ramp(w + 0.005, w - 0.005, abs(length(p) - r)); }
float stripe(float x, float w) { return ramp(w + 0.012, w - 0.012, abs(x)); }
float hash(vec3 p) { p = fract(p * 0.3183 + 0.1) * 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
    vec3 i = floor(x), f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    vec2 o = vec2(0.0, 1.0);
    return mix(mix(mix(hash(i), hash(i + o.yxx), f.x), mix(hash(i + o.xyx), hash(i + o.yyx), f.x), f.y),
               mix(mix(hash(i + o.xxy), hash(i + o.yxy), f.x), mix(hash(i + o.xyy), hash(i + o.yyy), f.x), f.y), f.z);
}
float flecks(vec3 p) { return 0.75 * noise(p * vec3(5.0, 8.0, 6.0)) + 0.55 * noise(p * vec3(12.0, 20.5, 14.0)); }
struct Paint { vec3 color; float gloss; };
    int character() { return int(u.misc.z); }
    bool floats() { return character() >= puff; }
    float blink() { return u.face.y; }
    float eyes() { return u.face.w; }
    float squash() { return u.body.z; }
    bool isCartoon() { return u.misc.w < 0.5; }
    vec2 toEye(vec3 h) {
        vec2 a = vec2(abs(h.z) - 0.20, h.y);
        return isCartoon() ? (a - vec2(0.030, 0.012)) / 1.45 : a;
    }
    vec2 glance(vec3 h) { return vec2(u.view.z * sign(h.z), u.view.w * (1.0 - blink())); }
    vec3 toHead(vec3 p) {
        if (floats()) return p - vec3(0.0, character() == puff ? 0.60 : 0.72, 0.0);
        p -= vec3(0.34 + u.misc.x, 0.70 + u.misc.y, 0.0);
        p.xz = rotated(p.xz, u.look.x);
        p.xy = rotated(p.xy, u.look.y);
        p.yz = rotated(p.yz, u.look.z);
        return p - vec3(0.06, 0.30, 0.0);
    }
    vec3 skull() { return character() == biscuit ? vec3(0.44, 0.40, 0.47) : vec3(0.45, 0.42, 0.53); }
    float earScale() { return character() == snow ? 1.16 : 1.0; }
    vec3 toEar(vec3 h) {
        vec3 q = vec3(h.x - 0.03, h.y - 0.25, abs(h.z) - 0.265);
        q.xz = rotated(q.xz, 0.38);
        q.yz = rotated(q.yz, 0.20);
        return q / earScale();
    }
    float ears(vec3 h) {
        if (character() == biscuit) {
            vec3 q = vec3(h.x * 0.8, h.y, abs(h.z));
            return rod(q, vec3(-0.03, 0.27, 0.36), vec3(0.0, -0.10, 0.535), 0.085, 0.135);
        }
        vec3 q = toEar(h);
        float cup = 0.64 * q.z * q.z, thickness = mix(0.085, 0.018, saturate(q.y / 0.30));
        vec2 d = vec2(triangle(vec2(q.z, q.y - 0.285), vec2(0.165, -0.33)), abs(q.x - cup) - thickness);
        return (min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - 0.042) * 0.9 * earScale();
    }
    float headDistance(vec3 p) {
        vec3 h = toHead(p);
        float d = ellipsoid(h, skull());
        if (character() == biscuit) {
            d = melt(d, ellipsoid(h - vec3(0.37, -0.15, 0.0), vec3(0.19, 0.135, 0.19)), 0.10);
            return min(d, ears(h));
        }
        d = melt(d, ellipsoid(h - vec3(0.36, -0.14, 0.0), vec3(0.12, 0.10, 0.17)), 0.12);
        return melt(d, ears(h), 0.05);
    }
    vec3 hip(int i) { return vec3(i < 2 ? 0.16 : -0.38, 0.36, i % 2 == 0 ? 0.155 : -0.155); }
    float raised(int i) { return i < 2 ? ramp(0.30, 0.62, u.feet[i].y) : 0.0; }
    vec3 legPoint(int i, float t) {
        float side = i % 2 == 0 ? 1.0 : -1.0;
        vec3 shoulder = hip(i) + vec3(0.14, 0.14, 0.05 * side) * raised(i);
        vec3 bend = vec3(0.05, -0.08, 0.03 * side) * raised(i);
        return mix(shoulder, u.feet[i].xyz, t) + bend * 2.0 * t * (1.0 - t);
    }
    int legPieces(int i) { return raised(i) > 0.0 ? 5 : 1; }
    float legDistance(vec3 p, int i) {
        int n = legPieces(i);
        float d = 1e3;
        for (int k = 0; k < n; k++) {
            float a = float(k) / float(n), b = float(k + 1) / float(n);
            d = min(d, rod(p, legPoint(i, a), legPoint(i, b), mix(0.115, 0.10, a), mix(0.115, 0.10, b)));
        }
        float r = raised(i);
        return r > 0.0 ? melt(d, length(p - u.feet[i].xyz) - mix(0.10, 0.128, r), 0.05) : d;
    }
    float torsoDistance(vec3 p) {
        float d = ellipsoid(p - vec3(-0.12, 0.44, 0.0), vec3(0.47, 0.29, 0.29));
        for (int i = 0; i < 4; i++) d = melt(d, legDistance(p, i), 0.07);
        return d;
    }
    float tailDistance(vec3 p) {
        float d = 1e3;
        for (int i = 0; i < 9; i++) d = min(d, rod(p, u.tail[i].xyz, u.tail[i + 1].xyz, 0.09, 0.09));
        return d;
    }
    vec3 charmPosition() { return vec3(0.455, 0.425, 0.0); }
    vec2 collarDistance(vec3 p) {
        if (character() == mochi) return vec2(1e3);
        vec3 axis = normalize(vec3(0.50, 0.86, 0.0)), q = p - vec3(0.17, 0.615, 0.0);
        float h = dot(q, axis), r = length(q - axis * h) - 0.268;
        float band = length(max(abs(vec2(r, h)) - vec2(0.012, 0.030), 0.0)) - 0.020;
        vec3 b = p - charmPosition();
        return vec2(band, character() == snow ? ellipsoid(b, vec3(0.055, 0.070, 0.085)) : length(b) - 0.078);
    }
    float cloudDistance(vec3 p) {
        float d = ellipsoid(p - vec3(0.0, 0.50, 0.0), vec3(0.40, 0.29, 0.64));
        d = melt(d, length(p - vec3(-0.02, 0.66, 0.31)) - 0.29, 0.10);
        d = melt(d, length(p - vec3(-0.02, 0.64, -0.34)) - 0.25, 0.10);
        return melt(d, length(p - vec3(-0.03, 0.86, -0.02)) - 0.33, 0.10);
    }
    float starDistance(vec3 p) {
        float outline = star(vec2(p.z, p.y - 0.72), 0.50, 0.55);
        float thickness = mix(0.17, 0.02, ramp(0.0, 0.48, length(p.yz - vec2(0.72, 0.0))));
        vec2 d = vec2(outline, abs(p.x) - thickness);
        return (min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - 0.13) * 0.85;
    }
    vec4 parts(vec3 p) {
        p.y /= squash();
        if (floats()) {
            float hands = min(length(p - u.feet[0].xyz), length(p - u.feet[1].xyz)) - 0.105;
            return vec4(character() == puff ? cloudDistance(p) : starDistance(p), hands, 1e3, 1e3);
        }
        vec2 c = collarDistance(p);
        return vec4(headDistance(p), torsoDistance(p), tailDistance(p), min(c.x, c.y));
    }
    float nearestSurface(vec3 p) { vec4 d = parts(p); return min(min(d.x, d.y), min(d.z, d.w)); }
    int nearest(vec3 p) {
        vec4 d = parts(p);
        float m = min(min(d.x, d.y), min(d.z, d.w));
        return m == d.x ? head : m == d.y ? torso : m == d.z ? tail : collar;
    }
    vec3 normal(vec3 p) {
        vec2 e = vec2(0.0015, -0.0015);
        return normalize(e.xyy * nearestSurface(p + e.xyy) + e.yyx * nearestSurface(p + e.yyx) + e.yxy * nearestSurface(p + e.yxy) + e.xxx * nearestSurface(p + e.xxx));
    }
    vec3 closedEyes(vec3 c, vec3 h, vec3 lid) {
        vec2 a = toEye(h);
        float k;
        if (eyes() < 1.5) {
            k = ring(a + vec2(0.0, 0.045), 0.072, 0.013) * step(-0.02, a.y);
        } else if (eyes() < 2.5) {
            k = ring(a - vec2(0.0, 0.045), 0.072, 0.013) * step(a.y, 0.02);
        } else if (eyes() < 3.5) {
            vec2 q = vec2(a.x + 0.050, abs(a.y)), d = vec2(0.100, 0.062);
            k = ramp(0.019, 0.009, length(q - d * saturate(dot(q, d) / dot(d, d))));
        } else {
            float r = length(a), turn = atan(a.y, a.x * sign(h.z)) / (2.0 * 3.14159265);
            k = ramp(0.26, 0.16, abs(fract(r / 0.040 - turn + u.face.z) - 0.5)) * ramp(0.108, 0.100, r);
        }
        return mix(c, lid, k);
    }
    bool isAwake() { return eyes() < 0.5 && blink() < 0.75; }
    vec3 sparkle(vec3 c, vec3 h) {
        float open = 1.0 - blink();
        vec2 g = toEye(h);
        g.x *= sign(h.z);
        if (isCartoon()) return mix(c, vec3(1.0), spot(g - vec2(-0.022, 0.044 * open), vec2(0.034, 0.038 * open)));
        c = mix(c, vec3(1.0), spot(g - vec2(-0.027, 0.045 * open), vec2(0.031, 0.035 * open)));
        return mix(c, vec3(1.0), 0.85 * spot(g - vec2(0.030, -0.050 * open), vec2(0.016, 0.017 * open)));
    }
    void buttonEyes(inout Paint paint, vec3 h, vec3 ink) {
        if (!isAwake()) { paint.color = closedEyes(paint.color, h, ink); return; }
        h.zy -= u.view.zw * vec2(0.035, 0.030); 
        float k = spot(toEye(h), vec2(0.080, 0.112 * (1.0 - blink())));
        paint.color = sparkle(mix(paint.color, ink, k), h);
        paint.gloss = k;
    }
    void catEyes(inout Paint paint, vec3 h, vec3 iris, vec3 ink, vec3 lid) {
        if (!isAwake()) { paint.color = closedEyes(paint.color, h, lid); return; }
        vec2 a = toEye(h);
        float open = 1.0 - blink(), k = spot(a, vec2(0.090, 0.116 * open));
        vec3 c = mix(paint.color, ink, k);
        if (isCartoon()) {
            c = mix(c, iris, spot(a, vec2(0.078, 0.104 * open)));
            paint.color = sparkle(mix(c, ink, spot(a - glance(h) * vec2(0.024, 0.026) - vec2(0.0, 0.010 * open), vec2(0.056, 0.080 * open))), h);
            return;
        }
        c = mix(c, iris, spot(a + vec2(0.0, 0.006), vec2(0.073, 0.096 * open)));
        c = mix(c, iris * 1.22, 0.6 * spot(a + vec2(0.0, 0.048 * open), vec2(0.050, 0.040 * open)));
        c = mix(c, ink, spot(a - glance(h) * vec2(0.028, 0.024) - vec2(0.0, 0.004), vec2(0.043, 0.074 * open)));
        paint.color = sparkle(c, h);
        paint.gloss = k;
    }
    vec3 mouth(vec3 c, vec3 h, float y, vec3 ink) {
        return h.y < y ? mix(c, ink, ring(vec2(abs(h.z) - 0.042, h.y - y), 0.042, 0.010)) : c;
    }
    void simpleFace(inout Paint paint, vec3 h, vec3 iris, vec3 ink, vec3 lid, vec3 nose, vec3 blush) {
        paint.color = mix(paint.color, blush, 0.6 * spot(vec2(abs(h.z) - 0.385, h.y + 0.180), vec2(0.062, 0.040)));
        catEyes(paint, h, iris, ink, lid);
        paint.color = mix(paint.color, nose, spot(vec2(h.z, h.y + 0.105), vec2(0.036, 0.024)));
        paint.color = mouth(paint.color, h, -0.142, ink);
    }
    float innerEar(vec3 h) {
        vec3 q = toEar(h);
        if (q.x <= 0.0 || ellipsoid(h, skull()) <= 0.012) return 0.0;
        return ramp(0.024, 0.0, triangle(vec2(q.z, q.y - 0.235), vec2(0.115, -0.24)));
    }
    struct Leg { float amount, along; int index; vec3 local; };
    Leg leg(vec3 p) {
        Leg found = Leg(0.0, 0.0, 0, p);
        float best = 1e3;
        for (int i = 0; i < 4; i++) {
            int n = legPieces(i);
            for (int k = 0; k < n; k++) {
                vec3 a = legPoint(i, float(k) / float(n)), d = legPoint(i, float(k + 1) / float(n)) - a, q = p - a;
                float h = saturate(dot(q, d) / dot(d, d)), r = length(q - d * h), along = (float(k) + h) / float(n);
                if (r < best) { best = r; found = Leg(0.0, along, i, q - d * h + vec3(float(i) * 2.3, -along * 0.34, 0.0)); }
            }
        }
        found.amount = ramp(0.02, 0.16, found.along) * ramp(0.19, 0.13, best);
        return found;
    }
    float alongTail(vec3 p) {
        float best = 1e3, s = 0.0;
        for (int i = 0; i < 9; i++) {
            vec3 a = u.tail[i].xyz, d = u.tail[i + 1].xyz - a;
            float h = saturate(dot(p - a, d) / dot(d, d)), r = length(p - a - d * h);
            if (r < best) { best = r; s = (float(i) + h) / 9.0; }
        }
        return s;
    }
    vec3 pawPad(vec3 c, vec3 p) {
        vec3 toe = u.feet[0].xyz;
        float pad = ramp(0.095, 0.070, length(p - toe - vec3(0.08, 0.06, 0.04)));
        return mix(c, vec3(1.0, 0.66, 0.70), pad * ramp(0.40, 0.55, toe.y));
    }
    Paint paintMochi(vec3 p, int part) {
        const vec3 cream = vec3(1.0, 0.975, 0.94), orange = vec3(1.0, 0.70, 0.45), ink = vec3(0.25, 0.16, 0.17);
        Paint paint = Paint(cream, 0.0);
        if (part == torso) {
            paint.color = mix(paint.color, orange, ramp(1.03, 0.97, length((p - vec3(-0.30, 0.70, 0.05)) / vec3(0.30, 0.24, 0.26))));
            paint.color = pawPad(paint.color, p);
        } else if (part == tail) {
            paint.color = mix(paint.color, orange, ramp(0.62, 0.66, alongTail(p)));
        } else {
            vec3 h = toHead(p);
            paint.color = mix(paint.color, orange, ramp(1.03, 0.97, length((h - vec3(0.02, 0.42, 0.40)) / vec3(0.46, 0.46, 0.42))));
            paint.color = mix(paint.color, vec3(1.0, 0.66, 0.69), innerEar(h));
            if (h.x > 0.05) {
                paint.color = mix(paint.color, vec3(1.0, 0.62, 0.65), 0.75 * spot(vec2(abs(h.z) - 0.355, h.y + 0.135), vec2(0.075, 0.048)));
                buttonEyes(paint, h, ink);
                paint.color = mix(paint.color, vec3(0.95, 0.50, 0.55), spot(vec2(h.z, h.y + 0.095), vec2(0.040, 0.026)));
                paint.color = mouth(paint.color, h, -0.137, ink);
            }
        }
        return paint;
    }
    Paint paintSnow(vec3 p, int part) {
        const vec3 cream = vec3(0.985, 0.945, 0.885), taupe = vec3(0.835, 0.745, 0.650);
        const vec3 dark = vec3(0.36, 0.295, 0.26), ink = vec3(0.17, 0.13, 0.13);
        Paint paint = Paint(taupe, 0.0);
        if (part == torso) {
            paint.color = mix(cream, taupe, ramp(0.34, 0.52, p.y));
            float bars = stripe(sin(p.x * 15.0 + p.y * 3.0), 0.32) * ramp(0.42, 0.60, p.y);
            paint.color = mix(paint.color, mix(taupe, dark, 0.42), bars * 0.65);
            Leg l = leg(p);
            if (isCartoon()) {
                paint.color = mix(cream, taupe, ramp(0.36, 0.40, p.y));
                paint.color = mix(paint.color, mix(taupe, dark, 0.60 * ramp(0.58, 0.64, l.along)), l.amount);
                return paint;
            }
            vec3 fur = mix(taupe, mix(taupe, dark, 0.45), ramp(0.5, 1.0, l.along));
            fur = mix(fur, dark, 0.55 * max(stripe(l.along - 0.40, 0.05), stripe(l.along - 0.66, 0.05)));
            paint.color = mix(paint.color, fur, l.amount);
        } else if (part == tail) {
            float s = alongTail(p);
            if (isCartoon()) {
                paint.color = mix(taupe, dark, max(ramp(0.70, 0.73, s), max(stripe(s - 0.36, 0.045), stripe(s - 0.54, 0.045))));
                return paint;
            }
            paint.color = mix(taupe, mix(taupe, dark, 0.35), s);
            paint.color = mix(paint.color, dark, ramp(0.28, 0.42, s) * ramp(-0.1, 0.35, sin(s * 42.0)));
            paint.color = mix(paint.color, ink * 1.3, ramp(0.86, 0.92, s));
        } else {
            vec3 h = toHead(p);
            paint.color = mix(cream, taupe, ramp(-0.10, 0.16, h.y + 0.12 * ramp(0.22, -0.12, h.x)));
            float crown = ramp(0.10, 0.20, h.y) * ramp(-0.42, -0.20, h.x), z = abs(h.z) + 0.012 * sin(h.y * 26.0);
            if (isCartoon()) {
                vec2 a = vec2(abs(h.z), h.y);
                paint.color = mix(cream, taupe, ramp(0.98, 1.02, length((a - vec2(0.06, -0.24)) / vec2(0.34, 0.21))));
                paint.color = mix(paint.color, dark, ramp(0.22, 0.25, h.y) * ramp(-0.22, -0.16, h.x) * max(stripe(a.x, 0.026), stripe(a.x - 0.115, 0.024)));
                paint.color = mix(paint.color, dark, h.y > 0.2 ? ramp(0.02, 0.05, ellipsoid(h, skull())) : 0.0);
                paint.color = mix(paint.color, vec3(0.96, 0.74, 0.72), innerEar(h));
                if (h.x > 0.02) simpleFace(paint, h, vec3(0.42, 0.72, 0.97), ink, ink, vec3(0.90, 0.56, 0.50), vec3(1.0, 0.62, 0.62));
                return paint;
            }
            float bars = max(stripe(z, 0.016), max(stripe(z - 0.075, 0.017), stripe(z - 0.155, 0.018) * ramp(0.16, 0.24, h.y)));
            paint.color = mix(paint.color, dark, 0.80 * crown * bars);
            if (h.y > 0.2) paint.color = mix(paint.color, mix(dark, taupe, 0.25), ramp(0.01, 0.06, ellipsoid(h, skull())));
            paint.color = mix(paint.color, vec3(0.96, 0.74, 0.72), innerEar(h));
            if (h.x > 0.02) {
                vec2 a = vec2(abs(h.z), h.y);
                paint.color = mix(paint.color, vec3(0.72, 0.585, 0.44), 0.85 * ramp(0.075, 0.035, a.x) * ramp(-0.12, -0.05, a.y) * ramp(0.14, 0.02, a.y));
                paint.color = mix(paint.color, cream, ramp(1.1, 0.85, length((a - vec2(0.06, -0.17)) / vec2(0.17, 0.09))));
                paint.color = mix(paint.color, dark, 0.8 * stripe(a.y - 0.02 - 0.35 * (a.x - 0.29), 0.012) * ramp(0.27, 0.30, a.x) * ramp(0.46, 0.38, a.x));
                paint.color = mix(paint.color, dark, 0.6 * stripe(a.y + 0.085 - 0.28 * (a.x - 0.29), 0.010) * ramp(0.29, 0.33, a.x) * ramp(0.47, 0.40, a.x));
                paint.color = mix(paint.color, vec3(1.0, 0.66, 0.62), 0.42 * spot(a - vec2(0.345, -0.155), vec2(0.070, 0.040)));
                catEyes(paint, h, vec3(0.46, 0.71, 0.93), ink, ink);
                paint.color = mix(paint.color, ink, 0.8 * spot(vec2(h.z, h.y + 0.095), vec2(0.052, 0.036)));
                paint.color = mix(paint.color, vec3(0.90, 0.56, 0.50), spot(vec2(h.z, h.y + 0.093), vec2(0.038, 0.024)));
                paint.color = mouth(paint.color, h, -0.137, ink);
            }
        }
        return paint;
    }
    Paint paintAnya(vec3 p, int part) {
        const vec3 coal = vec3(0.205, 0.150, 0.140), ginger = vec3(0.80, 0.465, 0.215), gold = vec3(0.97, 0.76, 0.52);
        const vec3 white = vec3(1.0, 0.97, 0.93), ink = vec3(0.10, 0.07, 0.07);
        Paint paint = Paint(coal, 0.0);
        if (part == torso) {
            if (isCartoon()) {
                paint.color = mix(coal, ginger, ramp(0.56, 0.59, noise(p * vec3(3.6, 4.6, 4.0) + 5.3) + 0.5 * ramp(-0.36, -0.52, p.x)));
                Leg l = leg(p);
                paint.color = mix(paint.color, mix(l.index > 1 ? ginger : coal, white, ramp(0.78, 0.81, l.along)), l.amount);
                return paint;
            }
            paint.color = mix(coal, ginger, 0.92 * ramp(0.68, 0.94, flecks(p + 1.7) + 0.42 * ramp(-0.30, -0.54, p.x)));
            paint.color = mix(paint.color, white, ramp(1.1, 0.8, length((p - vec3(0.33, 0.44, 0.0)) / vec3(0.10, 0.10, 0.075))));
            Leg l = leg(p);
            float m = 0.75 * noise(l.local * 8.0 + float(l.index) * 3.1) + 0.55 * noise(l.local * 17.0);
            vec3 fur = l.index > 1 ? mix(ginger * 1.06, coal, 0.8 * ramp(0.80, 1.0, m) * (1.0 - l.along))
                                     : mix(coal, ginger, 0.92 * ramp(0.62, 0.88, m));
            fur = mix(fur, white, ramp(0.80, 0.90, l.along));
            paint.color = mix(paint.color, fur, l.amount);
        } else if (part == tail) {
            float s = alongTail(p);
            if (isCartoon()) { paint.color = mix(coal, ginger, max(ramp(0.70, 0.73, s), stripe(s - 0.42, 0.07))); return paint; }
            paint.color = mix(coal, mix(coal, ginger, 0.72), ramp(-0.35, 0.45, sin(s * 30.0 + 1.0)));
            paint.color = mix(paint.color, ginger, ramp(0.84, 0.92, s));
        } else {
            vec3 h = toHead(p);
            if (isCartoon()) {
                vec2 f = h.zy, a = vec2(abs(h.z), h.y);
                float patches = max(ramp(1.03, 0.97, length((h - vec3(0.10, 0.36, 0.24)) / vec3(0.42, 0.34, 0.20))),
                                  ramp(1.03, 0.97, length((h - vec3(-0.12, -0.10, -0.46)) / vec3(0.36, 0.26, 0.24))));
                paint.color = mix(coal, ginger, patches * (h.y > 0.2 ? ramp(0.05, 0.02, ellipsoid(h, skull())) : 1.0));
                paint.color = mix(paint.color, vec3(0.86, 0.64, 0.64), innerEar(h));
                if (h.x > 0.02) {
                    paint.color = mix(paint.color, ginger, ramp(0.045, 0.030, abs(f.x - 0.02 - 0.30 * max(f.y, 0.0))) * ramp(-0.10, -0.07, f.y));
                    paint.color = mix(paint.color, gold, ramp(1.03, 0.97, length((a - vec2(0.055, -0.180)) / vec2(0.130, 0.085))));
                    simpleFace(paint, h, vec3(1.0, 0.72, 0.20), ink, vec3(1.0, 0.86, 0.70), vec3(0.34, 0.20, 0.20), vec3(0.95, 0.52, 0.42));
                }
                return paint;
            }
            paint.color = mix(coal, ginger, 0.92 * ramp(0.66, 0.92, flecks(h + 0.6)));
            if (h.y > 0.2) paint.color = mix(paint.color, coal * 0.95, ramp(0.02, 0.06, ellipsoid(h, skull())));
            paint.color = mix(paint.color, vec3(0.80, 0.60, 0.60), innerEar(h));
            if (h.x > 0.02) {
                vec2 f = h.zy, a = vec2(abs(h.z), h.y);
                float up = max(f.y, 0.0), blaze = abs(f.x - 0.075 - 0.30 * up + 0.030 * sin(h.y * 19.0)) - (0.052 + 0.12 * up);
                paint.color = mix(paint.color, ginger, ramp(0.012, -0.012, blaze) * ramp(-0.10, -0.06, f.y) * ramp(0.42, 0.34, f.y));
                paint.color = mix(paint.color, ginger, 0.95 * spot(f - vec2(-0.325, -0.10), vec2(0.105, 0.085)));
                paint.color = mix(paint.color, gold, ramp(1.08, 0.88, length((a - vec2(0.055, -0.175)) / vec2(0.125, 0.075))));
                paint.color = mix(paint.color, vec3(0.93, 0.52, 0.42), 0.38 * spot(a - vec2(0.355, -0.135), vec2(0.070, 0.042)));
                catEyes(paint, h, vec3(0.93, 0.66, 0.20), ink, vec3(1.0, 0.86, 0.70));
                paint.color = mix(paint.color, vec3(0.34, 0.20, 0.20), spot(vec2(h.z, h.y + 0.095), vec2(0.042, 0.027)));
                paint.color = mouth(paint.color, h, -0.137, ink);
            }
        }
        return paint;
    }
    Paint paintBiscuit(vec3 p, int part) {
        const vec3 tan = vec3(0.955, 0.775, 0.555), brown = vec3(0.62, 0.385, 0.235), cream = vec3(1.0, 0.965, 0.905);
        const vec3 ink = vec3(0.21, 0.14, 0.12);
        Paint paint = Paint(tan, 0.0);
        if (part == torso) {
            paint.color = mix(cream, tan, ramp(0.26, 0.40, p.y));
            paint.color = mix(paint.color, brown, ramp(1.03, 0.97, length((p - vec3(-0.24, 0.68, 0.06)) / vec3(0.30, 0.22, 0.27))));
            Leg l = leg(p);
            paint.color = mix(paint.color, mix(tan, cream, ramp(0.62, 0.74, l.along)), l.amount);
        } else if (part == tail) {
            paint.color = mix(paint.color, cream, ramp(0.66, 0.74, alongTail(p)));
        } else {
            vec3 h = toHead(p);
            if (ears(h) < ellipsoid(h, skull()) - 0.004) { paint.color = brown; return paint; }
            paint.color = mix(paint.color, brown, ramp(1.03, 0.97, length((h - vec3(0.22, 0.12, 0.26)) / vec3(0.30, 0.25, 0.17))));
            if (h.x > 0.05) {
                vec2 a = vec2(abs(h.z), h.y);
                paint.color = mix(paint.color, cream, ramp(1.04, 0.96, length((a - vec2(0.0, -0.165)) / vec2(0.20, 0.155))));
                paint.color = mix(paint.color, cream, ramp(0.045, 0.030, a.x) * step(-0.05, a.y));
                paint.color = mix(paint.color, vec3(1.0, 0.60, 0.52), 0.55 * spot(a - vec2(0.335, -0.125), vec2(0.068, 0.044)));
                buttonEyes(paint, h, ink);
                float nose = spot(vec2(h.z, h.y + 0.095), vec2(0.070, 0.047));
                paint.color = mix(paint.color, ink, nose);
                paint.gloss = max(paint.gloss, nose);
                paint.color = mix(paint.color, vec3(0.96, 0.47, 0.50), spot(vec2(h.z, h.y + 0.232), vec2(0.036, 0.048)) * step(h.y, -0.195));
                paint.color = mouth(paint.color, h, -0.158, ink);
            }
        }
        return paint;
    }
    Paint paintMali(vec3 p, int part) {
        const vec3 snow = vec3(1.0, 0.995, 0.985), pink = vec3(1.0, 0.68, 0.72), ink = vec3(0.20, 0.15, 0.18);
        Paint paint = Paint(snow, 0.0);
        if (part == torso) paint.color = pawPad(paint.color, p);
        if (part != head) return paint;
        vec3 h = toHead(p);
        paint.color = mix(paint.color, pink, innerEar(h));
        if (h.x > 0.02) {
            vec3 iris = h.z > 0.0 ? vec3(0.36, 0.70, 1.0) : vec3(0.98, 0.72, 0.18);
            simpleFace(paint, h, iris, ink, ink, vec3(0.95, 0.52, 0.60), vec3(1.0, 0.60, 0.66));
        }
        return paint;
    }
    Paint paintFloater(vec3 p, int part) {
        const vec3 ink = vec3(0.24, 0.19, 0.27);
        vec3 h = toHead(p);
        bool isCloud = character() == puff;
        Paint paint = Paint(isCloud ? mix(vec3(0.80, 0.89, 1.0), vec3(1.0), ramp(0.25, 0.75, p.y))
                                : mix(vec3(1.0, 0.74, 0.25), vec3(1.0, 0.905, 0.50), ramp(0.30, 1.05, p.y)), 0.0);
        if (part == head && h.x > 0.02) {
            paint.color = mix(paint.color, vec3(1.0, 0.58, 0.64), 0.65 * spot(vec2(abs(h.z) - 0.325, h.y + 0.135), vec2(0.068, 0.044)));
            buttonEyes(paint, h, ink);
            paint.color = mouth(paint.color, h, -0.120, ink);
        }
        return paint;
    }
    Paint paintCollar(vec3 p) {
        vec2 d = collarDistance(p);
        if (d.x < d.y) {
            return Paint(character() == snow ? vec3(0.10, 0.21, 0.20) : character() == anya ? vec3(0.97, 0.46, 0.56) : character() == mali ? vec3(0.88, 0.17, 0.22) : vec3(0.30, 0.60, 0.80), 0.0);
        }
        vec3 b = p - charmPosition();
        if (character() == snow) return Paint(mix(vec3(0.50, 0.66, 0.80), vec3(0.12, 0.16, 0.22), spot(b.zy - vec2(-0.030, 0.012), vec2(0.011))), 0.9);
        return Paint(mix(vec3(1.0, 0.84, 0.33), vec3(0.35, 0.24, 0.10), stripe(b.y + 0.022, 0.006) * step(abs(b.z), 0.055)), 0.9);
    }
    Paint paint(vec3 p, int part) {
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
    vec3 outlineColor() {
        switch (character()) {
        case snow: return vec3(0.30, 0.235, 0.22);
        case anya: return vec3(0.44, 0.30, 0.25); 
        case biscuit: return vec3(0.31, 0.20, 0.16);
        case puff: return vec3(0.35, 0.43, 0.61);
        case mali: return vec3(0.40, 0.34, 0.42);
        case twinkle: return vec3(0.54, 0.34, 0.16);
        default: return vec3(0.35, 0.24, 0.23);
        }
    }
    vec4 draw(vec2 uv) {
        const float tilt = 0.36; 
        float yaw = u.body.x, low = u.body.w, pitch = u.face.x, soft = u.misc.w, pixel = u.view.y;
        vec3 forward = vec3(0.0, -sin(tilt), -cos(tilt)), up = vec3(0.0, cos(tilt), -sin(tilt));
        vec2 s = rotated(uv * u.view.x, u.body.y);
        vec3 eye = vec3(s.x, 0.66, 0.0) + up * s.y - forward * 3.0;
        vec2 pivot = floats() ? vec2(0.0, 0.6) : vec2(-0.38, 0.10);
        vec3 origin = eye, ray = forward;
        origin.xz = rotated(origin.xz, yaw);
        ray.xz = rotated(ray.xz, yaw);
        origin.xy = rotated(origin.xy - pivot, pitch) + pivot + vec2(0.0, low);
        ray.xy = rotated(ray.xy, pitch);
        float t = 1.4, best = 1e3, bestT = t;
        vec4 passed = vec4(1e3);
        bool hit = false;
        for (int i = 0; i < 80 && t < 5.0; i++) {
            vec4 d = parts(origin + ray * t);
            float m = min(min(d.x, d.y), min(d.z, d.w));
            passed = min(passed, d);
            if (m < best) { best = m; bestT = t; }
            if (m < 0.0012) { hit = true; break; }
            t += m * 0.86;
        }
        float line = mix(0.036, 0.006, soft);
        float cover = hit ? 1.0 : 1.0 - ramp(line - pixel * 0.5, line + pixel, best);
        vec2 ground = (eye - forward * (eye.y / forward.y)).xz;
        ground = rotated(ground, yaw);
        float rear = floats() ? 0.0 : ramp(0.1, 0.6, pitch);
        vec2 center = vec2(floats() ? 0.0 : -0.04 - 0.42 * rear, 0.0), size = floats() ? vec2(0.44, 0.62) : vec2(0.74 - 0.26 * rear, 0.46);
        float shadow = (floats() ? 0.17 : 0.24) * ramp(1.0, 0.15, length((ground - center) / size));
        vec3 color = outlineColor();
        if (hit || soft > 0.5) {
            vec3 p = origin + ray * bestT, n = normal(p);
            int part = nearest(p);
            Paint coat = paint(p, part);
            vec3 light = normalize(vec3(-0.45, 0.85, 0.65));
            light.xz = rotated(light.xz, yaw);
            light.xy = rotated(light.xy, pitch);
            float lit = dot(n, light), rim = 1.0 - max(dot(n, -ray), 0.0);
            float open = saturate(0.5 + 0.5 * nearestSurface(p + n * 0.16) / 0.16);
            if (soft > 0.5) {
                color = coat.color * mix(vec3(0.72, 0.60, 0.66), vec3(1.05, 1.03, 1.0), saturate((lit + 0.55) / 1.55)) * mix(0.72, 1.0, open);
                color += (character() == anya ? 0.34 : 0.13) * pow(rim, 3.0) * vec3(1.0, 0.90, 0.82);
                color += coat.gloss * 0.35 * pow(max(dot(n, normalize(light - ray)), 0.0), 40.0);
            } else {
                color = coat.color * mix(vec3(0.93, 0.86, 0.87), vec3(1.0), ramp(-0.30, -0.22, lit));
                float other = part == head ? 1e3 : part == torso ? min(passed.x, min(passed.z, passed.w)) : passed.x;
                color = mix(color, outlineColor(), 1.0 - ramp(0.020 - pixel, 0.020 + pixel, other));
            }
        }
        float behind = shadow * (1.0 - cover);
        return vec4(saturate(color) * cover + vec3(0.10, 0.14, 0.25) * behind, cover + behind);
    }
void main() { result = draw(uv); }
`;
export const yarnShader = `#version 300 es
precision highp float;
in vec2 uv;
out vec4 result;
float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
// smoothstep, but also defined when it goes down from a to b, as the app's shader often does.
float ramp(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3.0 - 2.0 * t); }
struct YarnUniforms { mat3 orientation; float softness, pixel; };
uniform YarnUniforms u;
void main() {
    vec2 s = uv * 1.5;
    float r = length(s), line = mix(0.16, 0.0, u.softness);
    float cover = 1.0 - ramp(1.0 + line - u.pixel, 1.0 + line + u.pixel, r);
    float shadow = 0.26 * ramp(1.0, 0.2, length((s - vec2(0.12, -0.92)) / vec2(1.15, 0.42)));
    vec3 color = vec3(0.42, 0.16, 0.20);
    if (r < 1.0) {
        vec3 n = vec3(s, sqrt(1.0 - r * r)), q = transpose(u.orientation) * n;
        vec3 a = normalize(vec3(0.9, 0.3, 0.2)), b = normalize(vec3(-0.3, 0.8, 0.5)), c = normalize(vec3(0.1, -0.5, 0.9));
        vec3 d = abs(vec3(dot(q, a), dot(q, b), dot(q, c)));
        vec3 axis = d.x < d.y && d.x < d.z ? a : d.y < d.z ? b : c;
        float strand = sin(acos(clamp(dot(q, axis), -1.0, 1.0)) * 34.0);
        vec3 wool = mix(vec3(0.80, 0.24, 0.32), vec3(0.97, 0.47, 0.50), ramp(-0.7, 0.6, strand));
        float lit = dot(normalize(n + vec3(0.0, 0.12 * strand, 0.0)), normalize(vec3(-0.45, 0.75, 0.55)));
        color = u.softness > 0.5 ? wool * mix(vec3(0.55, 0.45, 0.52), vec3(1.12), saturate((lit + 0.5) / 1.5))
                                 : wool * mix(vec3(0.80, 0.72, 0.76), vec3(1.0), ramp(-0.05, 0.08, lit));
    }
    float behind = shadow * (1.0 - cover);
    result = vec4(saturate(color) * cover + vec3(0.10, 0.14, 0.25) * behind, cover + behind);
}
`;
