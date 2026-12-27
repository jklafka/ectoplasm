// Spirit Valley, in the original banner's pixel coordinates. Both hosts
// composite from the same still each frame, in opaque 0xAARRGGBB.
#pragma once
#include <math.h>
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum { valleyWidth = 768, valleyHeight = 256, valleyFrames = 150, valleyFrameMS = 80 };
typedef uint32_t Valley[valleyHeight][valleyWidth];

static int flame(uint32_t pixel) {
    int red = pixel >> 16 & 255, green = pixel >> 8 & 255;
    return green >= red + 12 || green >= 205;
}

static uint32_t valleyTint(uint32_t pixel, uint32_t color, int alpha) {
    uint32_t result = 0xff000000;
    for (int shift = 0; shift < 24; shift += 8) {
        int a = pixel >> shift & 255, b = color >> shift & 255;
        result |= (uint32_t)(a + (b - a) * alpha / 256) << shift;
    }
    return result;
}

// The canopy hangs down, while the firs bend from below. Track the dark
// silhouette against the brighter sky so only the foliage follows the wind.
static void swayTrees(Valley out, const Valley still, double t) {
    static const struct { int left, right, anchor, tip; unsigned redLimit; } branches[] = {
        {311, 324, 51, 66, 95}, {326, 338, 51, 61, 93}, {368, 390, 27, 45, 93},
        {396, 413, 23, 35, 94}, {678, 697, 11, 22, 88},
        {334, 347, 86, 67, 48}, {433, 449, 172, 150, 40},
        {393, 407, 201, 182, 52}, {477, 491, 191, 172, 48}
    };
    for (unsigned i = 0; i < sizeof branches / sizeof *branches; ++i) {
        int anchor = branches[i].anchor, length = branches[i].tip - anchor;
        double wind = 4 * t - branches[i].left * 0.023;
        for (int h = 1; h <= abs(length); ++h) {
            int y = anchor + (length > 0 ? h : -h);
            double reach = (double)h / abs(length);
            int dx = (int)round(reach * reach * (2 * sin(wind - reach * 0.4) + 0.6 * sin(7 * t + i)));
            if (!dx) continue;
            int left = branches[i].left, right = branches[i].right;
            while (left <= right && (still[y][left] >> 16 & 255) >= branches[i].redLimit) ++left;
            while (right >= left && (still[y][right] >> 16 & 255) >= branches[i].redLimit) --right;
            if (left > right) continue;
            // Reveal the neighboring sky along the trailing edge.
            for (int j = 0; j < abs(dx); ++j) {
                if (dx > 0) out[y][left + j] = still[y][left - 1];
                else out[y][right - j] = still[y][right + 1];
            }
            memcpy(&out[y][left + dx], &still[y][left], (right - left + 1) * sizeof(uint32_t));
        }
    }
}

// Overlapping banks of mist drift through the gaps between the ridges.
// Each fades out before wrapping. The dark foreground trees stay in front.
static void valleyMist(Valley out, double t) {
    static const struct { int x, y, radius, height; } banks[] = {
        {532, 127, 42, 6}, {591, 139, 32, 4}, {465, 173, 30, 6},
        {526, 187, 45, 8}, {426, 228, 49, 9}, {485, 221, 37, 6}
    };
    for (unsigned i = 0; i < sizeof banks / sizeof *banks; ++i) {
        double pass = fmod(t / (2 * M_PI) + i * 0.39, 1.0);
        int cx = banks[i].x + (int)round((pass - 0.5) * (36 + 6 * i));
        int radius = banks[i].radius, height = banks[i].height;
        double density = 90 * sin(M_PI * pass);
        for (int x = -radius; x <= radius; ++x) {
            double u = (double)x / radius;
            int cy = banks[i].y + (int)round(1.5 * sin(5 * u + t + i));
            for (int y = -height; y <= height; ++y) {
                double v = (double)y / height;
                double falloff = 1 - u * u - v * v;
                if (falloff <= 0) continue;
                uint32_t *p = &out[cy + y][cx + x];
                if ((*p >> 16 & 255) < 64) continue;
                *p = valleyTint(*p, 0xffefbcff, (int)(density * falloff * falloff));
            }
        }
    }
}

static void valleyFrame(Valley out, const Valley still, unsigned frame) {
    memcpy(out, still, sizeof(Valley));
    double t = (frame % valleyFrames) * (2 * M_PI / valleyFrames);

    swayTrees(out, still, t);
    valleyMist(out, t);

    // Keep each flame's painted silhouette. Only the cyan pixels travel,
    // leaving the dim halo on the forest. The tail lags behind the head.
    static const struct { int x, y, left, right, top, bottom; } wisps[] = {
        {134, 78, 118, 150, 36, 88}, {138, 180, 74, 155, 163, 191},
        {352, 220, 342, 393, 205, 228}, {611, 174, 603, 632, 150, 182},
        {696, 153, 687, 709, 129, 161}, {716, 109, 707, 736, 93, 117}
    };
    for (unsigned i = 0; i < sizeof wisps / sizeof *wisps; ++i) {
        double phase = (3 + i % 2) * t + i * 2.4;
        int dy = (int)round(3 * sin(phase));
        uint32_t shadow = still[wisps[i].y + 7][wisps[i].x - 9];
        for (int y = wisps[i].top; y < wisps[i].bottom; ++y) {
            for (int x = wisps[i].left; x < wisps[i].right; ++x) {
                if (flame(still[y][x])) out[y][x] = shadow;
            }
        }
        for (int y = wisps[i].top; y < wisps[i].bottom; ++y) {
            double trail = (wisps[i].y - y) * 0.045;
            int dx = (int)round(2 * sin(2 * t + i - trail) + sin(phase - trail));
            for (int x = wisps[i].left; x < wisps[i].right; ++x) {
                if (flame(still[y][x])) out[y + dy][x + dx] = still[y][x];
            }
        }
    }

    // Thin sunlit cloud edges cross the sky at different depths. Fade the
    // ends of each pass so the next cloud can enter without a visible cut.
    static const int clouds[][3] = {{445, 24, 32}, {514, 14, 40}, {470, 47, 29},
                                    {374, 66, 26}, {502, 60, 18}, {581, 27, 23}};
    for (unsigned i = 0; i < sizeof clouds / sizeof *clouds; ++i) {
        double pass = fmod(t / (2 * M_PI) + i * 0.37, 1.0);
        int x = clouds[i][0] + (int)round((pass - 0.5) * (48 + i * 5));
        int width = clouds[i][2], alpha = (int)(90 * sin(M_PI * pass));
        for (int row = 0; row < 6; ++row) {
            for (int j = 0; j < width - (row / 2) * 5; ++j) {
                uint32_t *p = &out[clouds[i][1] - row][x + (row / 2) * 8 + j];
                *p = valleyTint(*p, 0xffffadcf, alpha);
            }
        }
    }

    // A gust travels across the slope. Roots stay fixed and tips bend most.
    static const int plants[][3] = {{44,201,12}, {96,231,14}, {113,227,22}, {141,248,16},
        {162,242,14}, {206,255,13}, {268,222,21}, {282,224,11}, {325,249,14},
        {581,206,7}, {599,203,9}, {617,193,7}, {648,254,14}, {685,181,8},
        {704,211,12}, {721,250,15}, {739,201,12}, {751,238,17}};
    for (unsigned i = 0; i < sizeof plants / sizeof *plants; ++i) {
        int x = plants[i][0], y = plants[i][1], height = plants[i][2];
        double breeze = 2.4 * sin(4 * t - x * 0.023) + sin(7 * t + i);
        for (int blade = -1; blade <= 1; ++blade) {
            int tip = x;
            for (int h = 1; h <= (blade ? height / 2 : height); ++h) {
                tip = x + (int)round(blade * h * 0.65 + breeze * h * h / (height * height));
                out[y - h][tip] = height < 10 ? 0xfff3b177 : 0xff9961b6;
            }
            if (blade || height < 10) continue;
            int top = y - height;
            out[top][tip - 2] = out[top][tip - 1] = out[top - 1][tip] = 0xffdc79e2;
            out[top][tip] = out[top - 1][tip + 1] = 0xffffbcf1;
            out[top + 1][tip] = out[top][tip + 1] = 0xffac4abb;
        }
    }
}
