// Minimal libretro host for an explicitly selected, trusted reference library.
// The library and ROM are independent inputs. No ROM controls library loading.
#define _GNU_SOURCE // For strndup and dlopen on Linux.
#include <dlfcn.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

struct game_info { const char *path; const void *data; size_t size; const char *meta; };
typedef bool (*environment_cb)(unsigned, void *);
typedef void (*video_cb)(const void *, unsigned, unsigned, size_t);
typedef size_t (*audio_cb)(const int16_t *, size_t);
typedef void (*poll_cb)(void);
typedef int16_t (*input_cb)(unsigned, unsigned, unsigned, unsigned);

static void *library;
static void (*run_frame)(void);
static void (*unload_game)(void);
static void (*deinit)(void);
static unsigned format;
static uint64_t buttons;
static uint16_t pixels[240 * 160];
static bool valid;

static bool environment(unsigned command, void *data) {
    if (command == 10 && data) { // SET_PIXEL_FORMAT
        unsigned requested = *(unsigned *)data;
        if (requested > 2) return false;
        format = requested;
        return true;
    }
    return false;
}

static size_t audio(const int16_t *samples, size_t frames) {
    (void)samples;
    return frames;
}
static void poll_buttons(void) {}
static int16_t input(unsigned port, unsigned device, unsigned index, unsigned id) {
    static const unsigned ids[] = {8, 0, 2, 3, 7, 6, 4, 5, 11, 10};
    if (port || device != 1 || index) return 0;
    for (unsigned i = 0; i < 10; ++i)
        if (ids[i] == id) return (buttons >> i) & 1;
    return 0;
}

static void video(const void *data, unsigned w, unsigned h, size_t pitch) {
    if (!data) return; // Duplicate the previous frame.
    valid = w == 240 && h == 160 && pitch >= w * (format == 1 ? 4 : 2);
    if (!valid) return;
    for (unsigned y = 0; y < h; ++y) {
        const uint8_t *row = (const uint8_t *)data + y * pitch;
        for (unsigned x = 0; x < w; ++x) {
            // XRGB8888, RGB565 and 0RGB1555 normalized to GBA BGR555.
            unsigned p = format == 1 ? ((const uint32_t *)row)[x] : ((const uint16_t *)row)[x];
            unsigned r = p >> (format == 1 ? 19 : format == 2 ? 11 : 10);
            unsigned g = p >> (format == 1 ? 11 : format == 2 ? 6 : 5);
            unsigned b = format == 1 ? p >> 3 : p;
            pixels[y * w + x] = (r & 31) | ((g & 31) << 5) | ((b & 31) << 10);
        }
    }
}

uint64_t gba_reference_open(const uint8_t *path, size_t len, const uint8_t *rom, size_t size) {
    if (library || !len || path[0] != '/' || memchr(path, 0, len)) return 0;
    char *file = strndup((const char *)path, len);
    if (!file) return 0;
    library = dlopen(file, RTLD_NOW | RTLD_LOCAL);
    free(file);
    if (!library) return 0;
    unsigned (*version)(void) = dlsym(library, "retro_api_version");
    void (*init)(void) = dlsym(library, "retro_init");
    bool (*load)(const struct game_info *) = dlsym(library, "retro_load_game");
    void (*set_env)(environment_cb) = dlsym(library, "retro_set_environment");
    void (*set_video)(video_cb) = dlsym(library, "retro_set_video_refresh");
    void (*set_audio)(audio_cb) = dlsym(library, "retro_set_audio_sample_batch");
    void (*set_poll)(poll_cb) = dlsym(library, "retro_set_input_poll");
    void (*set_input)(input_cb) = dlsym(library, "retro_set_input_state");
    run_frame = dlsym(library, "retro_run");
    unload_game = dlsym(library, "retro_unload_game");
    deinit = dlsym(library, "retro_deinit");
    if (!version || version() != 1 || !init || !load || !set_env || !set_video ||
        !set_audio || !set_poll || !set_input || !run_frame || !unload_game || !deinit) goto fail;
    valid = false;
    format = 0;
    set_env(environment);
    set_video(video);
    set_audio(audio);
    set_poll(poll_buttons);
    set_input(input);
    init();
    struct game_info game = {"test.gba", rom, size, NULL};
    if (load(&game)) return 1;
    deinit();
fail:
    dlclose(library);
    library = NULL;
    return 0;
}

uint64_t gba_reference_frame(uint64_t mask, uint16_t *out, size_t count) {
    if (!library || count != 240 * 160) return 0;
    buttons = mask;
    run_frame();
    if (!valid) return 0;
    memcpy(out, pixels, sizeof pixels);
    return 1;
}

void gba_reference_close(void) {
    unload_game();
    deinit();
    dlclose(library);
    library = NULL;
}
