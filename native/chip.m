// Draws the triangles of the PICA200 on the graphics chip of an Apple device.
// The shader does for each dot exactly what src/ctr_raster.blood does. That
// file draws them where there is no such chip, and lays out the words read here.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

static NSString *const source = @R"(
#include <metal_stdlib>
using namespace metal;

// What all triangles of a round share, as in src/ctr_chip.blood.
struct Round { uint width, height, first, colorKind, colorSize, depthSize; };
enum { shapeWords = 46, paintWords = 88 };
typedef device const uint *Words;

struct Place { float4 at [[position]]; uint shape [[flat]]; };
struct Dot { uint color [[color(0)]]; uint depth [[color(1)]]; };

static float number(Words w, uint i) { return as_type<float>(w[i]); }
static float3 three(Words w, uint i) { return float3(number(w, i), number(w, i + 1), number(w, i + 2)); }
static float less(float a, float b) { return a < b ? a : b; }
static float more(float a, float b) { return a > b ? a : b; }
static uint byte(float v) { return uint(less(more(v, 0), 1) * 255 + 0.5f); }

static uint passes(uint kind, uint value, uint limit) {
    switch (kind) {
        case 0: return false;
        case 1: return true;
        case 2: return value == limit;
        case 3: return value != limit;
        case 4: return value < limit;
        case 5: return value <= limit;
        case 6: return value > limit;
        default: return value >= limit;
    }
}

// Colours in memory, and as words with red highest.
static uint colorOf(uint v, uint kind) {
    switch (kind) {
        case 0: return v;
        case 1: return v << 8 | 255;
        case 2: return (v >> 11) * 0x21 >> 2 << 24 | (((v >> 5) & 63) * 0x41 >> 4) << 16 | ((v & 31) * 0x21 >> 2) << 8 | 255;
        case 3: return (v >> 11) * 0x21 >> 2 << 24 | (((v >> 6) & 31) * 0x21 >> 2) << 16 | (((v >> 1) & 31) * 0x21 >> 2) << 8 | (v & 1) * 255;
        default: return ((v >> 12) * 17) << 24 | (((v >> 8) & 15) * 17) << 16 | (((v >> 4) & 15) * 17) << 8 | (v & 15) * 17;
    }
}

static uint valueOf(uint c, uint kind) {
    switch (kind) {
        case 0: return c;
        case 1: return c >> 8;
        case 2: return (c >> 16 & 0xf800) | (c >> 13 & 0x7e0) | (c >> 11 & 31);
        case 3: return (c >> 16 & 0xf800) | (c >> 13 & 0x7c0) | (c >> 10 & 62) | (c >> 7 & 1);
        default: return (c >> 16 & 0xf000) | (c >> 12 & 0xf00) | (c >> 8 & 0xf0) | (c >> 4 & 15);
    }
}

// Where a dot is in tiles of 8 by 8.
static uint placeOf(uint2 at, constant Round &r) {
    uint x = at.x & 7, y = at.y & 7;
    uint in = (x & 1) | (y & 1) << 1 | (x & 2) << 1 | (y & 2) << 2 | (x & 4) << 2 | (y & 4) << 3;
    return ((at.y & ~7u) - r.first) * r.width + (at.x & ~7u) * 8 + in;
}

static uint readDot(Words w, uint place, uint size) {
    if (size == 4) return w[place];
    uint at = place * size, word = w[at >> 2] >> ((at & 3) * 8);
    if (size == 2) return word & 0xffff;
    if ((at & 3) > 1) word |= w[(at >> 2) + 1] << (32 - (at & 3) * 8);
    return word & 0xffffff;
}

// The first and last draw cover the picture, to fetch and to store it.
vertex float4 whole(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0.5, 1); }

fragment Dot fetch(float4 at [[position]], constant Round &r [[buffer(0)]], Words color [[buffer(1)]], Words depth [[buffer(2)]]) {
    uint place = placeOf(uint2(at.xy), r);
    return {colorOf(readDot(color, place, r.colorSize), r.colorKind), r.depthSize ? readDot(depth, place, r.depthSize) : 0};
}

fragment void store(float4 at [[position]], Dot now, constant Round &r [[buffer(0)]], device uint *color [[buffer(1)]], device uint *depth [[buffer(2)]]) {
    uint place = placeOf(uint2(at.xy), r);
    color[place] = valueOf(now.color, r.colorKind);
    if (r.depthSize) depth[place] = now.depth;
}

vertex Place corner(uint i [[vertex_id]], constant Round &r [[buffer(0)]], Words shapes [[buffer(1)]]) {
    Words shape = shapes + i / 3 * shapeWords;
    float2 at = float2(as_type<int>(shape[i % 3 * 2]), as_type<int>(shape[i % 3 * 2 + 1])) / 8;
    return {float4(at / float2(r.width, r.height) - 1, 0.5, 1), i / 3};
}

static int wrapped(int at, int size, uint kind) {
    if (kind == 0) return clamp(at, 0, size - 1);
    if (kind == 1) return at < 0 || at >= size ? -1 : at;
    if (kind == 2) return at & (size - 1);
    int turn = at & (size * 2 - 1);
    return turn >= size ? size * 2 - 1 - turn : turn;
}

static uint texel(Words u, Words dots, int x, int y) { return x < 0 || y < 0 ? u[7] : dots[u[1] + uint(y) * u[2] + uint(x)]; }

static uint picture(Words u, Words dots, float s, float t) {
    if (!(s > -100000 && s < 100000 && t > -100000 && t < 100000)) return 0;
    int wide = u[2], high = u[3];
    float x = s * wide, y = t * high;
    if (!u[6]) return texel(u, dots, wrapped(int(floor(x)), wide, u[4]), wrapped(int(floor(y)), high, u[5]));
    float left = floor(x - 0.5f), low = floor(y - 0.5f);
    uint partX = uint((x - 0.5f - left) * 256), partY = uint((y - 0.5f - low) * 256);
    int x0 = wrapped(int(left), wide, u[4]), x1 = wrapped(int(left) + 1, wide, u[4]);
    int y0 = wrapped(int(low), high, u[5]), y1 = wrapped(int(low) + 1, high, u[5]);
    uint4 four = {texel(u, dots, x0, y0), texel(u, dots, x1, y0), texel(u, dots, x0, y1), texel(u, dots, x1, y1)};
    uint4 part = {(256 - partX) * (256 - partY), partX * (256 - partY), (256 - partX) * partY, partX * partY};
    uint out = 0;
    for (uint i = 0; i < 32; i += 8) {
        uint4 v = (four >> i & 255) * part;
        out |= (v.x + v.y + v.z + v.w) >> 16 << i;
    }
    return out;
}

// Light, as in src/ctr_light.blood.
static float3 unit(float3 a) {
    float size = dot(a, a);
    return size > 0 ? a * (1 / sqrt(size)) : a;
}

static float entry(Words table, uint which, uint place, float rest) {
    uint word = table[which * 256 + (place & 255)];
    float add = float(word >> 12 & 0x7ff) / 2048;
    return float(word & 0xfff) / 4096 + (word & 0x800000 ? -add : add) * rest;
}

static float shaped(Words l, Words table, uint which, uint from, thread const float *angles, bool sides) {
    uint at = from * 4, kind = l[6] >> at & 7;
    float x = kind < 6 ? angles[kind] : 0, value;
    if (!(l[5] >> at & 2)) {
        float size = less((sides ? abs(x) : more(x, 0)) * 256, 256);
        uint place = min(uint(size), 255u);
        value = entry(table, which, place, size - place);
    } else {
        float size = less(more(x * 128, -128), 128), place = less(floor(size), 127);
        value = entry(table, which, uint(int(place)), size - place);
    }
    switch (l[7] >> at & 7) {
        case 0: return value;
        case 1: return value * 2;
        case 2: return value * 4;
        case 3: return value * 8;
        case 6: return value * 0.25f;
        case 7: return value * 0.5f;
        default: return 0;
    }
}

static uint2 lit(Words l, Words table, float4 q, float3 view, uint bump) {
    float x = q.x, y = q.y, z = q.z, w = q.w, size = dot(q, q), by = size > 0 ? 1 / size : 0;
    float3 face = float3(2 * (x * z + y * w), 2 * (y * z - x * w), w * w + z * z - x * x - y * y) * by;
    float3 along = float3(x * x + w * w - y * y - z * z, 2 * (x * y + z * w), 2 * (x * z - y * w)) * by;
    if (l[10] == 1 || l[10] == 2) {
        float3 beside = float3(2 * (x * y - z * w), w * w + y * y - x * x - z * z, 2 * (y * z + x * w)) * by;
        float bx = float(bump >> 24) / 127.5f - 1, bye = float(bump >> 16 & 255) / 127.5f - 1;
        float bz = l[12] ? float(bump >> 8 & 255) / 127.5f - 1 : sqrt(more(1 - bx * bx - bye * bye, 0));
        float3 way = along * bx + beside * bye + face * bz;
        if (l[10] == 1) face = way; else along = way;
    }
    float3 eye = unit(view), spread = three(l, 0), bright = 0;
    float2 clear = 1;
    uint tables = l[4], shines = l[13];
    for (uint i = 0; i < l[3]; ++i) {
        Words b = l + 16 + i * 28;
        float3 away = three(b, 12) + (b[18] ? float3(0) : view), to = unit(away);
        float facing = dot(to, face), share = b[19] ? abs(facing) : more(facing, 0), part = 1;
        float angles[6] = {0, 0, 0, facing, dot(to, three(b, 15)), 0};
        if (b[23]) {
            float far = less(more(sqrt(dot(away, away)) * number(b, 25) + number(b, 24), 0), 1) * 256;
            uint place = min(uint(far), 255u);
            part = entry(table, 16 + b[26], place, far - place);
        }
        bool ends = l[9] && i + 1 == l[3] && (tables & 8);
        if (b[22] || shines || ends) {
            float3 between = to + eye, half_ = unit(between);
            float size = dot(between, between);
            angles[0] = dot(face, half_);
            angles[1] = dot(eye, half_);
            angles[2] = dot(face, eye);
            angles[5] = dot(along, half_) - dot(along, face) * angles[0];
            if (b[22]) part *= shaped(l, table, 8 + b[26], 2, angles, b[19]);
            if (shines && (share > 0 || !l[8])) {
                float first = tables & 1 ? shaped(l, table, 0, 0, angles, b[19]) : 1;
                float second = tables & 2 ? shaped(l, table, 1, 1, angles, b[19]) : 1;
                float narrow = size > 0 ? less(share / size, 1) : 0;
                if (b[20]) first *= narrow;
                if (b[21]) second *= narrow;
                float3 mirror = tables & 64 ? shaped(l, table, 6, 6, angles, b[19]) : 1;
                if (tables & 32) mirror.y = shaped(l, table, 5, 5, angles, b[19]);
                if (tables & 16) mirror.z = shaped(l, table, 4, 4, angles, b[19]);
                bright += (three(b, 0) * first + three(b, 3) * second * mirror) * part;
            }
            if (ends) {
                float value = shaped(l, table, 3, 3, angles, b[19]);
                if (l[9] & 1) clear.x = value;
                if (l[9] & 2) clear.y = value;
            }
        }
        spread += (three(b, 6) * share + three(b, 9)) * part;
    }
    return {byte(spread.x) << 24 | byte(spread.y) << 16 | byte(spread.z) << 8 | byte(clear.x),
            byte(bright.x) << 24 | byte(bright.y) << 16 | byte(bright.z) << 8 | byte(clear.y)};
}

// The steps that mix the colour. A word is a vector here, red first.
static uint4 apart(uint v) { return uint4(v >> 24, v >> 16 & 255, v >> 8 & 255, v & 255); }
static uint together(uint4 v) { return v.x << 24 | v.y << 16 | v.z << 8 | v.w; }

static uint3 operand(uint4 v, uint kind) {
    uint3 out;
    switch (kind >> 1) {
        case 1: out = v.www; break;
        case 2: out = v.xxx; break;
        case 4: out = v.yyy; break;
        case 6: out = v.zzz; break;
        default: out = v.xyz;
    }
    return kind & 1 ? 255 - out : out;
}

static uint opacity(uint4 v, uint kind) {
    uint out = kind >> 1 == 0 ? v.w : kind >> 1 == 1 ? v.x : kind >> 1 == 2 ? v.y : v.z;
    return kind & 1 ? 255 - out : out;
}

template <typename T> static T mix(uint kind, T a, T b, T d, uint scale) {
    T v;
    switch (kind) {
        case 1: v = a * b / 255; break;
        case 2: v = min(a + b, 255u); break;
        case 3: v = min(max(a + b, 128u) - 128, 255u); break;
        case 4: v = (a * d + b * (255 - d)) / 255; break;
        case 5: v = max(a, b) - b; break;
        case 8: v = min((a * b + 255 * d) / 255, 255u); break;
        case 9: v = min(a + b, 255u) * d / 255; break;
        default: v = a;
    }
    return min(v << scale, 255u);
}

static uint mixed(Words p, thread uint *sources) {
    uint count = p[10];
    if (!count) return sources[0];
    sources[13] = p[11];
    uint next = p[11];
    sources[15] = sources[p[56] >> 8 & 15];
    for (uint i = 0; i < count; ++i) {
        Words s = p + 56 + i * 5;
        uint from = s[0], parts = s[1], kind = s[2] & 255, scale = s[2] >> 16 & 255;
        sources[14] = s[3];
        if (i == 0 && (from >> 8 & 15) == 14) sources[15] = s[3];
        uint3 a = operand(apart(sources[from & 15]), parts & 15), b = operand(apart(sources[from >> 4 & 15]), parts >> 4 & 15);
        uint4 out;
        if (kind == 6 || kind == 7) {
            int3 each = ((int3(a) * 2 - 255) * (int3(b) * 2 - 255) + 128) / 256;
            out = min(uint(clamp(each.x + each.y + each.z, 0, 255)) << scale, 255u);
        } else out.xyz = mix(kind, a, b, operand(apart(sources[from >> 8 & 15]), parts >> 8 & 15), scale);
        if (kind != 7) out.w = mix(s[2] >> 8 & 255, opacity(apart(sources[from >> 16 & 15]), parts >> 12 & 7),
            opacity(apart(sources[from >> 20 & 15]), parts >> 16 & 7), opacity(apart(sources[from >> 24 & 15]), parts >> 20 & 7), s[2] >> 24);
        sources[15] = together(out);
        sources[13] = next;
        if (s[4] & 1) next = (next & 255) | (sources[15] & 0xffffff00);
        if (s[4] & 2) next = (next & 0xffffff00) | (sources[15] & 255);
    }
    return sources[15];
}

static uint fogged(Words table, uint fog, uint color, float depth) {
    float at = less(more(depth, 0), 1) * 128;
    uint index = min(uint(at), 127u), entry = table[index];
    int change = entry & 0x1fff;
    if (change > 4095) change -= 8192;
    float part = float(entry >> 13 & 0x7ff) + float(change) * (at - index);
    uint amount = uint(less(more(part / 2047, 0), 1) * 255);
    return together(uint4((apart(color).xyz * amount + apart(fog).xyz * (255 - amount)) / 255, color & 255));
}

static uint4 factor(uint kind, uint4 a, uint4 old, uint4 fixed) {
    if (kind > 13) return uint4(uint3(min(a.w, 255 - old.w)), 255);
    uint4 out;
    switch (kind >> 1) {
        case 0: out = 0; break;
        case 1: out = a; break;
        case 2: out = old; break;
        case 3: out = a.w; break;
        case 4: out = old.w; break;
        case 5: out = fixed; break;
        default: out = fixed.w;
    }
    return kind & 1 ? 255 - out : out;
}

template <typename T> static T blend(uint kind, T a, T b, T x, T y) {
    switch (kind) {
        case 1: return (max(x, y) - y) / 255;
        case 2: return (max(x, y) - x) / 255;
        case 3: return min(a, b);
        case 4: return max(a, b);
        default: return min((x + y) / 255, 255u);
    }
}

static uint blended(uint how, uint fixedWord, uint newWord, uint oldWord) {
    uint4 a = apart(newWord), old = apart(oldWord), fixed = apart(fixedWord);
    uint3 rgb = blend(how & 7, a.xyz, old.xyz, a.xyz * factor(how >> 16 & 15, a, old, fixed).xyz, old.xyz * factor(how >> 20 & 15, a, old, fixed).xyz);
    uint w = blend(how >> 8 & 7, a.w, old.w, a.w * factor(how >> 24 & 15, a, old, fixed).w, old.w * factor(how >> 28, a, old, fixed).w);
    return together(uint4(rgb, w));
}

static uint logic(uint kind, uint a, uint b) {
    switch (kind) {
        case 0: return 0;
        case 1: return a & b;
        case 2: return a & ~b;
        case 3: return a;
        case 4: return ~0u;
        case 5: return ~a;
        case 6: return b;
        case 7: return ~b;
        case 8: return ~(a & b);
        case 9: return a | b;
        case 10: return ~(a | b);
        case 11: return a ^ b;
        case 12: return ~(a ^ b);
        case 13: return ~a & b;
        case 14: return a | ~b;
        default: return ~a | b;
    }
}

static uint marked(uint kind, uint now, uint wanted) {
    switch (kind) {
        case 0: return now;
        case 1: return 0;
        case 2: return wanted;
        case 3: return min(now + 1, 255u);
        case 4: return now ? now - 1 : 0;
        case 5: return now ^ 255;
        case 6: return (now + 1) & 255;
        default: return (now + 255) & 255;
    }
}

static float along(Words s, uint i, float2 at) { return number(s, i) + number(s, i + 1) * at.x + number(s, i + 2) * at.y; }

fragment Dot paint(Place in [[stage_in]], Dot now, constant Round &r [[buffer(0)]], Words shapes [[buffer(1)]], Words paints [[buffer(2)]],
                   Words extra [[buffer(3)]], Words dots [[buffer(4)]]) {
    Words s = shapes + in.shape * shapeWords, p = paints + s[8] * paintWords;
    int x = int(in.at.x), y = int(r.height) - 1 - int(in.at.y);
    if (x < as_type<int>(p[5]) || y < as_type<int>(p[6]) || x > as_type<int>(p[7]) || y > as_type<int>(p[8])) return now;
    float2 at = float2(x - as_type<int>(s[6]), y - as_type<int>(s[7]));
    float w = 1 / along(s, 10, at), depth = along(s, 13, at);
    if (p[4]) depth *= w;
    depth = less(more(depth, 0), 1);
    uint newDepth = uint(depth * (p[1] == 0 ? 65535.0f : 16777215.0f)), old = now.depth;
    bool near = passes(p[2], newDepth, old & 0xffffff);
    if (!near && !p[14]) return now;
    uint sources[16] = {};
    if (p[9]) sources[0] = byte(along(s, 16, at) * w) << 24 | byte(along(s, 19, at) * w) << 16 | byte(along(s, 22, at) * w) << 8 | byte(along(s, 25, at) * w);
    for (uint i = 0; i < 3; ++i) {
        Words u = p + 32 + i * 8;
        if (u[0]) sources[3 + i] = picture(u, dots, along(s, 28 + i * 6, at) * w, along(s, 31 + i * 6, at) * w);
    }
    if (p[28]) {
        Words l = extra + p[29], q = extra + s[9];
        float2 far = float2(x, y);
        float4 turn = float4(along(q, 0, far), along(q, 3, far), along(q, 6, far), along(q, 9, far)) * w;
        float3 view = float3(along(q, 12, far), along(q, 15, far), along(q, 18, far)) * w;
        uint2 both = lit(l, extra + p[30], turn, view, sources[3 + min(l[11], 2u)]);
        sources[1] = both.x;
        sources[2] = both.y;
    }
    uint color = mixed(p, sources);
    if (p[24]) color = fogged(extra + p[27], p[26], color, p[25] ? 1 - depth : depth);
    if (!passes(p[12], color & 255, p[13])) return now;
    uint mark = old >> 24;
    if (p[14]) {
        uint rules = p[15], ops = p[16], wanted = rules >> 16 & 255, mask = rules >> 24, writes = rules >> 8 & 255;
        bool good = passes(rules >> 4 & 7, wanted & mask, mark & mask);
        uint result = marked(!good ? ops & 7 : !near ? ops >> 4 & 7 : ops >> 8 & 7, mark, wanted);
        mark = (mark & ~writes) | (result & writes);
        if (p[17]) now.depth = (old & 0xffffff) | mark << 24;
        if (!good || !near) return now;
    }
    if (p[3]) now.depth = newDepth | (r.depthSize == 4 ? mark << 24 : 0);
    uint mask = p[18];
    if (!mask) return now;
    uint out = p[19] ? color : p[20] ? blended(p[21], p[22], color, now.color) : logic(p[23], color, now.color);
    // Memory keeps fewer bits of some colours.
    now.color = colorOf(valueOf((out & mask) | (now.color & ~mask), r.colorKind), r.colorKind);
    return now;
}
)";

enum { heapWords = 12 << 20 }; // For textures. Without use they take no memory.

static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLRenderPipelineState> fetching, painting, storing;
static id<MTLBuffer> heap, colors, depths, shapeBuffer, paintBuffer, extraBuffer;
static id<MTLTexture> surfaces[2];

static id<MTLRenderPipelineState> pipeline(id<MTLLibrary> library, NSString *vertex, NSString *fragment) {
    MTLRenderPipelineDescriptor *how = [MTLRenderPipelineDescriptor new];
    how.vertexFunction = [library newFunctionWithName:vertex];
    how.fragmentFunction = [library newFunctionWithName:fragment];
    how.colorAttachments[0].pixelFormat = how.colorAttachments[1].pixelFormat = MTLPixelFormatR32Uint;
    NSError *error = nil;
    id<MTLRenderPipelineState> state = [device newRenderPipelineStateWithDescriptor:how error:&error];
    if (!state) NSLog(@"No drawing on the graphics chip: %@", error.localizedDescription);
    return state;
}

static id<MTLBuffer> room(id<MTLBuffer> now, size_t bytes) {
    if (now.length >= bytes && now) return now;
    return [device newBufferWithLength:bytes + bytes / 2 + 65536 options:MTLResourceStorageModeShared];
}

static id<MTLBuffer> filled(id<MTLBuffer> now, const uint32_t *words, size_t count) {
    now = room(now, count * 4);
    memcpy(now.contents, words, count * 4);
    return now;
}

// How many words there are for textures, or 0 without a chip that can do this.
uint64_t gba_chip_open(void) {
#if TARGET_OS_SIMULATOR
    return 0; // It cannot read the dot that a shader replaces.
#endif
    static dispatch_once_t once;
    dispatch_once(&once, ^{ @autoreleasepool {
        device = MTLCreateSystemDefaultDevice();
        // Shaders must be able to read the dot they replace.
        if (![device supportsFamily:MTLGPUFamilyApple4]) return;
        MTLCompileOptions *options = [MTLCompileOptions new];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        options.fastMathEnabled = NO;
#pragma clang diagnostic pop
        NSError *error = nil;
        id<MTLLibrary> library = [device newLibraryWithSource:source options:options error:&error];
        if (!library) { NSLog(@"No drawing on the graphics chip: %@", error.localizedDescription); return; }
        fetching = pipeline(library, @"whole", @"fetch");
        painting = pipeline(library, @"corner", @"paint");
        storing = pipeline(library, @"whole", @"store");
        if (!fetching || !painting || !storing) return;
        queue = [device newCommandQueue];
        heap = [device newBufferWithLength:heapWords * 4ull options:MTLResourceStorageModeShared];
    } });
    return heap ? heapWords : 0;
}

void gba_chip_texture(uint64_t at, const uint32_t *dots, size_t count) {
    if (heap && at + count <= heapWords) memcpy((uint32_t *)heap.contents + at, dots, count * 4);
}

// Draw on some lines of a picture and its depths. Afterwards each has a word for
// every dot. `round` is the struct Round and then the number of lines.
uint64_t gba_chip_draw(const uint32_t *round, size_t rounds, const uint32_t *shapes, size_t shapeCount, const uint32_t *paints, size_t paintCount,
                       const uint32_t *extra, size_t extraCount, uint32_t *color, size_t colorCount, uint32_t *depth, size_t depthCount) {
    enum { shapeWords = 46 };
    if (!heap || rounds != 7 || !shapeCount) return 0;
    @autoreleasepool {
        // The last tiles can reach below the picture. Their memory must stay as it is.
        uint32_t width = round[0], height = round[1], tall = (height + 7) & ~7u, lines = round[6], colorSize = round[4], depthSize = round[5];
        size_t dots = (size_t)width * lines;
        if (colorCount < dots || depthCount < (depthSize ? dots : 0)) return 0;
        if (surfaces[0].width != width || surfaces[0].height != tall) {
            MTLTextureDescriptor *what = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR32Uint width:width height:tall mipmapped:NO];
            what.usage = MTLTextureUsageRenderTarget;
            what.storageMode = MTLStorageModeMemoryless;
            for (int i = 0; i < 2; ++i) surfaces[i] = [device newTextureWithDescriptor:what];
        }
        // What comes out has its own place, since some parts are done before others are fetched.
        colors = room(colors, dots * 8);
        depths = room(depths, dots * 8);
        shapeBuffer = filled(shapeBuffer, shapes, shapeCount);
        paintBuffer = filled(paintBuffer, paints, paintCount);
        extraBuffer = filled(extraBuffer, extra, extraCount);
        if (!surfaces[0] || !surfaces[1] || !colors || !depths || !shapeBuffer || !paintBuffer || !extraBuffer) return 0;
        memcpy(colors.contents, color, dots * colorSize);
        memcpy(depths.contents, depth, dots * depthSize);

        MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor new];
        for (int i = 0; i < 2; ++i) {
            pass.colorAttachments[i].texture = surfaces[i];
            pass.colorAttachments[i].loadAction = MTLLoadActionDontCare;
            pass.colorAttachments[i].storeAction = MTLStoreActionDontCare;
        }
        id<MTLCommandBuffer> work = [queue commandBuffer];
        id<MTLRenderCommandEncoder> pen = [work renderCommandEncoderWithDescriptor:pass];
        [pen setScissorRect:(MTLScissorRect){0, round[2], width, MIN(lines, tall - round[2])}];
        [pen setVertexBytes:round length:24 atIndex:0];
        [pen setFragmentBytes:round length:24 atIndex:0];
        [pen setFragmentBuffer:colors offset:0 atIndex:1];
        [pen setFragmentBuffer:depths offset:0 atIndex:2];
        [pen setRenderPipelineState:fetching];
        [pen drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];

        [pen setRenderPipelineState:painting];
        [pen setViewport:(MTLViewport){0, 0, width, height, 0, 1}];
        [pen setVertexBuffer:shapeBuffer offset:0 atIndex:1];
        [pen setFragmentBuffer:shapeBuffer offset:0 atIndex:1];
        [pen setFragmentBuffer:paintBuffer offset:0 atIndex:2];
        [pen setFragmentBuffer:extraBuffer offset:0 atIndex:3];
        [pen setFragmentBuffer:heap offset:0 atIndex:4];
        [pen drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:shapeCount / shapeWords * 3];

        [pen setRenderPipelineState:storing];
        [pen setViewport:(MTLViewport){0, 0, width, tall, 0, 1}];
        [pen setFragmentBuffer:colors offset:dots * 4 atIndex:1];
        [pen setFragmentBuffer:depths offset:dots * 4 atIndex:2];
        [pen drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [pen endEncoding];
        [work commit];
        [work waitUntilCompleted];
        if (work.status != MTLCommandBufferStatusCompleted) {
            NSLog(@"The graphics chip did not draw: %@", work.error.localizedDescription);
            return 0;
        }
        memcpy(color, (uint32_t *)colors.contents + dots, dots * 4);
        if (depthSize) memcpy(depth, (uint32_t *)depths.contents + dots, dots * 4);
        return 1;
    }
}
