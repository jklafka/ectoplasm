// Spirit Valley, in the original banner's pixel coordinates. Both hosts
// composite from the same still each frame, in opaque 0xAARRGGBB.
#pragma once
#include <math.h>
#include <stdint.h>
#include <string.h>

enum { valleyWidth = 768, valleyHeight = 256, valleyFrames = 150, valleyFrameMS = 80 };
typedef uint32_t Valley[valleyHeight][valleyWidth];

static int flame(uint32_t pixel) {
    int red = pixel >> 16 & 255, green = pixel >> 8 & 255;
    return green >= red + 12 || green >= 205;
}

static void valleyFrame(Valley out, const Valley still, unsigned frame) {
    memcpy(out, still, sizeof(Valley));
    double t = (frame % valleyFrames) * (2 * M_PI / valleyFrames);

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
                uint32_t color = 0xffffadcf, blended = 0xff000000;
                for (int shift = 0; shift < 24; shift += 8) {
                    int a = *p >> shift & 255, b = color >> shift & 255;
                    blended |= (uint32_t)(a + (b - a) * alpha / 256) << shift;
                }
                *p = blended;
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
