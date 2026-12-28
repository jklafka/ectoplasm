// Where 3DS triangles are always drawn by the processor. See chip.m.
#include <stddef.h>
#include <stdint.h>

uint64_t gba_chip_open(void) { return 0; }
void gba_chip_texture(uint64_t at, const uint32_t *dots, size_t count) { (void)at, (void)dots, (void)count; }
uint64_t gba_chip_draw(const uint32_t *round, size_t rounds, const uint32_t *shapes, size_t shapeCount, const uint32_t *paints, size_t paintCount,
                       const uint32_t *extra, size_t extraCount, uint32_t *color, size_t colorCount, uint32_t *depth, size_t depthCount) {
    (void)round, (void)rounds, (void)shapes, (void)shapeCount, (void)paints, (void)paintCount;
    (void)extra, (void)extraCount, (void)color, (void)colorCount, (void)depth, (void)depthCount;
    return 0;
}
