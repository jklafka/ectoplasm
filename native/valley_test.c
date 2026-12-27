// Exercise the real artwork, including the transition back to frame zero.
#include "valley.h"
#include <SDL3/SDL.h>
#include <assert.h>

static Valley first, current;

static int changes(int x, int y, int w, int h) {
    for (int row = y; row < y + h; ++row)
        if (memcmp(&first[row][x], &current[row][x], w * sizeof(uint32_t))) return 1;
    return 0;
}

int main(void) {
    SDL_Surface *image = SDL_LoadBMP("assets/valley.bmp");
    assert(image && image->w == valleyWidth && image->h == valleyHeight);
    SDL_Surface *base = SDL_ConvertSurface(image, SDL_PIXELFORMAT_ARGB8888);
    assert(base && base->pitch == valleyWidth * 4);
    valleyFrame(first, base->pixels, 0);
    for (unsigned i = 1; i <= valleyFrames; ++i) {
        valleyFrame(current, base->pixels, i);
        assert(!changes(50, 92, 365, 67)); // Lettering
        assert(!changes(646, 110, 34, 76)); // Hiker
        if (i == 20) {
            assert(changes(119, 51, 30, 36)); // Wisp
            assert(changes(430, 6, 130, 54)); // Sky
            assert(changes(247, 190, 46, 35)); // Flowers
            assert(changes(575, 185, 48, 23)); // Grass
        }
    }
    assert(!memcmp(first, current, sizeof first));
    SDL_DestroySurface(base);
    SDL_DestroySurface(image);
    return 0;
}
