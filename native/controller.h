#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#ifdef _WIN32
#define strcasecmp _stricmp
#else
#include <strings.h>
#endif

// Profiles translate physical buttons to the pad inputs in controls.blood.
// Both players share a layout but retain their separate input banks.
enum System { GameBoy, Advance, Nintendo, SuperNintendo, Nintendo3DS, SystemCount };
static const char *const systemNames[] = {"Game Boy / Color", "Game Boy Advance", "NES", "Super Nintendo", "Nintendo 3DS"};
static const char *const buttonNames[] = {
    "A", "B", "X", "Y", "L1", "R1", "L2", "R2", "L3", "R3", "Start", "Select", "Up", "Down", "Left", "Right"
};

static inline int cartridgeSystem(const char *path) {
    const char *ext = strrchr(path, '.');
    if (!ext) return -1;
    if (!strcasecmp(ext, ".gb") || !strcasecmp(ext, ".gbc")) return GameBoy;
    if (!strcasecmp(ext, ".gba")) return Advance;
    if (!strcasecmp(ext, ".nes")) return Nintendo;
    if (!strcasecmp(ext, ".sfc") || !strcasecmp(ext, ".smc")) return SuperNintendo;
    if (!strcasecmp(ext, ".3ds") || !strcasecmp(ext, ".cci") || !strcasecmp(ext, ".cxi")) return Nintendo3DS;
    return -1;
}

typedef struct { uint8_t input[16]; } Layout;
static const Layout standardLayout = {{0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15}};

static inline Layout readLayout(const void *bytes, size_t size) {
    if (!bytes || size != sizeof(Layout)) return standardLayout;
    Layout layout;
    memcpy(&layout, bytes, size);
    unsigned seen = 0;
    for (int i = 0; i < 16; ++i) {
        if (layout.input[i] >= 16) return standardLayout;
        seen |= 1u << layout.input[i];
    }
    return seen == 0xffff ? layout : standardLayout;
}

// Swap assignments to keep every input reachable.
static inline void assignButton(Layout *layout, int physical, int input) {
    for (int i = 0; i < 16; ++i) {
        if (layout->input[i] != input) continue;
        layout->input[i] = layout->input[physical];
        layout->input[physical] = input;
        return;
    }
}
