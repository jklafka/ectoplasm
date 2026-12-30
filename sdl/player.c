// Window, input and sound through SDL3 on macOS and Linux. It has the
// functions that src/player.blood declares.
// No cartridge or emulated hardware state lives here.
#include <stddef.h>
#include <stdint.h>

#if __has_include(<SDL3/SDL.h>)
#include <SDL3/SDL.h>
#include "../native/device.h"
#include "../native/bar.h"
#ifdef __APPLE__
#include <copyfile.h>
#include "../mac/devices.h"
#include "../mac/menu.h"
#include "../mac/update.h"
#define COMMAND SDL_KMOD_GUI
#else
#define COMMAND SDL_KMOD_CTRL
#endif

// Ask for the library only when its headers were there to compile against, so
// that the tests build without SDL3.
#ifdef __ELF__
__asm__(".section .deplibs,\"MS\",%0x6fff4c04,1\n.asciz \"SDL3\"\n.previous");
#elifdef __APPLE__
__asm__(".linker_option \"-lSDL3\"");
#endif

// Input numbers match the names in src/controls.blood.
enum { up = 128, down, left, right, enter, tab, space, backspace, escape,
       shift, control, option, f1, pad = 192, banks = 4 };
// Sound is counted in samples, two for each moment.
enum { rate = 32768, target = 2048, start = 3072, most = 6144 };

static SDL_Window *window;
static SDL_Renderer *renderer;
static SDL_Texture *texture, *barTexture;
static SDL_AudioStream *stream;
static bool playing;
static Uint64 deadline, frameTime;
static int pictureWidth, pictureHeight;
static bool narrowPixels; // The console was made for a television.
static bool twoScreens; // One above the other, and the lower one feels touches.
static bool television = true;
static int lines; // Of the performance bar: 1 the console, 2 the computer.
static char consoleLine[160], deviceLine[160];
static bool playsBehind; // Go on while another app is in front.
static bool stale;   // The newest picture came while the window could not be seen.
static bool closing;
static bool fresh; // The game has just been opened.
static bool starting; // In the library shown at startup and after a game: Home.
static bool resting;  // At its top list.
static SDL_AtomicInt asking; // Open file dialogs.
typedef struct { bool importing; char path[]; } Selection;
static Selection *confirmed;
static void *chosen; // A cartridge picked in a menu or the dialog, or dropped on the window.
static Uint64 answers; // Status bits about other devices.
static char *games;  // The folder with the player's own copies of cartridges.

static Uint8 pressed[SDL_SCANCODE_COUNT]; // Input number for each held key.
static Uint64 taps[banks], current[banks];
static SDL_Gamepad *pads[2]; // In the order they came, so players keep their places.

static void set(Uint64 *bits, unsigned code) { bits[code / 64] |= 1ULL << (code % 64); }

// These settings are kept in a small text file.
static bool musicEnabled = true;
static char *settingsPath(void) {
    char *folder = SDL_GetPrefPath(NULL, "Ectoplasm"), *path = NULL;
    if (folder) SDL_asprintf(&path, "%splayer.conf", folder);
    SDL_free(folder);
    return path;
}

static void loadSettings(void) {
    char *path = settingsPath(), *text = path ? SDL_LoadFile(path, NULL) : NULL;
    float volume = 1;
    int shape = 1, enabled = 1, shown = 0, behind = 0;
    if (text && SDL_sscanf(text, "volume %f\ntelevision %d\nmusic %d\nperformance %d\nbackground %d", &volume, &shape, &enabled, &shown, &behind) >= 2) {
        lines = shown & 3;
        playsBehind = behind != 0;
        bar_set_volume(volume);
        television = shape;
        musicEnabled = enabled != 0;
    }
    SDL_free(text);
    SDL_free(path);
}

static void saveSettings(void) {
    char text[96], *path = settingsPath();
    int length = SDL_snprintf(text, sizeof text, "volume %.3f\ntelevision %d\nmusic %d\nperformance %d\nbackground %d\n",
                              bar_volume(), television, musicEnabled, lines, playsBehind);
    if (!path || !SDL_SaveFile(path, text, (size_t)length)) SDL_Log("Settings not saved: %s", SDL_GetError());
    SDL_free(path);
}

static bool ready(void) {
    if (SDL_WasInit(SDL_INIT_VIDEO)) return true;
    SDL_SetAppMetadata("Ectoplasm", NULL, "ectoplasm");
    if (!SDL_Init(SDL_INIT_VIDEO)) {
        SDL_Log("No window: %s", SDL_GetError());
        return false;
    }
    // Playing without a gamepad is better than not playing.
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD)) SDL_Log("No gamepads: %s", SDL_GetError());
    loadSettings();
#ifdef __APPLE__
    update_start();
#endif
    return true;
}

// Televisions stretched each dot of these consoles to 8:7.
static float pixelWidth(void) { return narrowPixels && television ? 8.0f / 7 : 1; }

static bool televisionShape(void) { return television; }

// Where the picture goes, in pixels of the window.
static SDL_FRect place(void) {
    int width = 0, height = 0;
    SDL_GetRenderOutputSize(renderer, &width, &height);
    float shape = pixelWidth();
    float scale = SDL_floorf(SDL_min(width / (pictureWidth * shape), (float)height / pictureHeight));
    if (scale < 1) scale = 1;
    float across = SDL_roundf(pictureWidth * shape * scale);
    return (SDL_FRect){SDL_floorf((width - across) / 2), SDL_floorf((height - pictureHeight * scale) / 2),
                       across, pictureHeight * scale};
}

static void clearInput(void) {
    SDL_zeroa(pressed);
    SDL_zeroa(taps);
    SDL_zeroa(current);
}

// The dialog may answer from another thread, so hand the path over whole.
static void selectFile(const char *path, bool importing) {
    Selection *item = SDL_malloc(sizeof *item + SDL_strlen(path) + 1);
    if (!item) return;
    item->importing = importing;
    SDL_memcpy(item->path, path, SDL_strlen(path) + 1);
    SDL_free(SDL_SetAtomicPointer(&chosen, item));
    SDL_Event wake = {.type = SDL_EVENT_USER};
    SDL_PushEvent(&wake);
}

static void choose(const char *path) { selectFile(path, false); }

void gba_window_stop_audio(void) {
    SDL_DestroyAudioStream(stream);
    stream = NULL;
    playing = false;
}

#ifdef __APPLE__
static void *nativeWindow(void) {
    return SDL_GetPointerProperty(SDL_GetWindowProperties(window), SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
}

void gba_window_pairing(const uint8_t *code, size_t length) {
    char *text = SDL_strndup((const char *)code, length);
    if (text) devices_pairing(text);
    SDL_free(text);
}

uint64_t gba_window_code(uint8_t *out, size_t capacity) { return devices_code(out, capacity); }
#else
// Without a menu bar and text fields the window's title does the work.
static char ownCode[32], typedCode[32], *caption;
static bool codeTyped;

static void showTitle(void) {
    char text[256];
    SDL_snprintf(text, sizeof text, "This device: %s    |    Type the other device's code: %s_    |    Escape stops",
                 ownCode, typedCode);
    if (window && (ownCode[0] || caption)) SDL_SetWindowTitle(window, ownCode[0] ? text : caption);
}

void gba_window_pairing(const uint8_t *code, size_t length) {
    SDL_strlcpy(ownCode, (const char *)code, SDL_min(length + 1, sizeof ownCode));
    typedCode[0] = 0;
    showTitle();
}

uint64_t gba_window_code(uint8_t *out, size_t capacity) {
    size_t length = codeTyped ? SDL_strlen(typedCode) : 0;
    if (length > capacity || !length) return 0;
    SDL_memcpy(out, typedCode, length);
    codeTyped = false;
    typedCode[0] = 0;
    showTitle();
    return length;
}

static void addToCode(char c) {
    size_t length = SDL_strlen(typedCode);
    if (!SDL_isalnum(c) && c != '-') return;
    if (length + 1 < sizeof typedCode) SDL_snprintf(typedCode + length, sizeof typedCode - length, "%c", SDL_toupper(c));
}

// While a code is shown, keys spell the other one instead of playing.
static bool typeCode(const SDL_KeyboardEvent *key) {
    if (!ownCode[0]) return false;
    SDL_Keycode code = SDL_GetKeyFromScancode(key->scancode, SDL_KMOD_NONE, false);
    if (key->mod & COMMAND) {
        if (code != SDLK_V) return false;
        char *text = SDL_GetClipboardText();
        for (char *c = text; c && *c; ++c) addToCode(*c);
        SDL_free(text);
    } else if (code == SDLK_ESCAPE) {
        ownCode[0] = 0;
        answers |= 1 << 13;
    } else if (code == SDLK_BACKSPACE) {
        size_t length = SDL_strlen(typedCode);
        if (length) typedCode[length - 1] = 0;
    } else if (code == SDLK_RETURN || code == SDLK_KP_ENTER) {
        codeTyped = true;
    } else if (code > 32 && code < 127) {
        addToCode((char)code);
    }
    showTitle();
    return true;
}
#endif

// Go on from another device? The first line is the question.
void gba_window_ask(const uint8_t *bytes, size_t length) {
    char *text = SDL_strndup((const char *)bytes, length);
    if (!text) return;
#ifdef __APPLE__
    devices_ask(nativeWindow(), text);
#else
    const SDL_MessageBoxButtonData buttons[] = {{SDL_MESSAGEBOX_BUTTON_ESCAPEKEY_DEFAULT, 0, "Not Now"},
                                                {SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT, 1, "Continue"}};
    const SDL_MessageBoxData box = {SDL_MESSAGEBOX_INFORMATION, window, "Another device", text, 2, buttons, NULL};
    int button = 0;
    if (!SDL_ShowMessageBox(&box, &button)) SDL_Log("No question: %s", SDL_GetError());
    answers |= button == 1 ? 1 << 14 : 1 << 15;
    clearInput();
#endif
    SDL_free(text);
}

void gba_window_busy(uint64_t busy) { (void)busy; } // Nothing here stops the loop early.
void gba_window_switched(const uint8_t *path, size_t length) { (void)path, (void)length; }

void gba_window_close(void) {
#ifdef __APPLE__
    if (window) devices_end(nativeWindow());
    menu_game("");
    menu_awake(false);
#endif
    for (int i = 0; i < 2; ++i) {
        SDL_CloseGamepad(pads[i]);
        pads[i] = NULL;
    }
    SDL_DestroyTexture(texture);
    SDL_DestroyTexture(barTexture);
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    texture = barTexture = NULL;
    bar_hide();
    renderer = NULL;
    window = NULL;
    clearInput();
}

static void fillPads(void) {
    int count = 0;
    SDL_JoystickID *ids = SDL_GetGamepads(&count);
    for (int i = 0; i < count; ++i) {
        if (SDL_GetGamepadFromID(ids[i])) continue; // Already in use.
        int slot = !pads[0] ? 0 : !pads[1] ? 1 : 2;
        if (slot < 2) pads[slot] = SDL_OpenGamepad(ids[i]);
    }
    SDL_free(ids);
}

// The largest zoom up to `most` that leaves the whole window on the screen.
static float zoomFor(int width, int height, float most) {
    SDL_DisplayID display = SDL_GetPrimaryDisplay();
    float density = SDL_GetDisplayContentScale(display);
#ifdef __APPLE__
    const SDL_DisplayMode *mode = SDL_GetDesktopDisplayMode(display);
    if (mode) density = mode->pixel_density;
#endif
    SDL_Rect room;
    if (density <= 0 || !SDL_GetDisplayUsableBounds(display, &room)) return most;
    float zoom = SDL_min((float)room.w / width, (room.h - 40.0f) / height); // The title bar needs some.
    zoom = SDL_floorf(zoom * density) / density; // Dots stay whole.
    return SDL_clamp(zoom, 1, most);
}

uint64_t gba_window_open(uint64_t width, uint64_t height, uint64_t clocks, uint64_t hertz, uint64_t shape) {
    if (!ready()) return 0;
    pictureWidth = (int)width;
    pictureHeight = (int)height;
    frameTime = (Uint64)((double)clocks / hertz * SDL_NS_PER_SECOND);
    narrowPixels = shape == 1;
    twoScreens = shape == 2;
    closing = stale = false;
    fresh = true;
    int across = (int)SDL_ceilf(width * pixelWidth());
    float zoom = zoomFor(across, (int)height, height > 300 ? 2 : height > 200 ? 3 : 4);
    window = SDL_CreateWindow("Ectoplasm", (int)(across * zoom), (int)(height * zoom),
        SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY);
    if (window) renderer = SDL_CreateRenderer(window, NULL);
    if (renderer)
        texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBX32, SDL_TEXTUREACCESS_STREAMING, (int)width, (int)height);
    if (!texture) {
        SDL_Log("No window: %s", SDL_GetError());
        gba_window_close();
        return 0;
    }
    SDL_SetTextureScaleMode(texture, SDL_SCALEMODE_NEAREST);
    // The player keeps time itself, since consoles and displays differ.
    SDL_SetRenderVSync(renderer, 0);
    SDL_SetWindowMinimumSize(window, (int)width, (int)height);
    fillPads();
    SDL_RaiseWindow(window);
#ifdef __APPLE__
    menu_lines(lines);
    menu_behind(playsBehind);
    menu_open(narrowPixels ? televisionShape : NULL, games, choose);
#endif
    deadline = SDL_GetTicksNS();
    return 1;
}

static unsigned keyCode(SDL_Scancode where) {
    switch (where) {
        case SDL_SCANCODE_UP: return up;
        case SDL_SCANCODE_DOWN: return down;
        case SDL_SCANCODE_LEFT: return left;
        case SDL_SCANCODE_RIGHT: return right;
        case SDL_SCANCODE_RETURN: case SDL_SCANCODE_KP_ENTER: return enter;
        case SDL_SCANCODE_TAB: return tab;
        case SDL_SCANCODE_SPACE: return space;
        case SDL_SCANCODE_BACKSPACE: return backspace;
        case SDL_SCANCODE_ESCAPE: return escape;
        default: break;
    }
    if (where >= SDL_SCANCODE_F1 && where <= SDL_SCANCODE_F12) return f1 + (where - SDL_SCANCODE_F1);
    // Others follow the layout. Ignore modifiers, so that holding Shift for
    // Select leaves the other keys alone.
    SDL_Keycode key = SDL_GetKeyFromScancode(where, SDL_KMOD_NONE, false);
    return key > 32 && key < 127 ? key : 0;
}

static void SDLCALL dialogDone(void *ctx, const char *const *files, int filter) {
    (void)ctx;
    (void)filter;
    SDL_AddAtomicInt(&asking, -1);
    if (!files) SDL_Log("No file dialog: %s", SDL_GetError());
    else if (files[0]) selectFile(files[0], true);
}

static void openDialog(void) {
    static const SDL_DialogFileFilter kinds[] = {{"Cartridges", "gba;gb;gbc;nes;sfc;smc;3ds;cci;cxi"}, {"All files", "*"}};
    const char *folder = NULL; // Where the user last was.
#ifndef __APPLE__
    // There is no menu with the games, so show their folder.
    if (games && SDL_GetPathInfo(games, NULL)) folder = games;
#endif
    SDL_AddAtomicInt(&asking, 1);
    SDL_ShowOpenFileDialog(dialogDone, NULL, window, kinds, 2, folder, false);
}

static void changeShape(void) {
    television = !television;
    saveSettings();
}

static void measureDevice(void) {
    int percent = -1, heat = -1;
    SDL_PowerState power = SDL_GetPowerInfo(NULL, &percent);
#ifdef __APPLE__
    heat = menu_heat();
#endif
    device_text(deviceLine, sizeof deviceLine, SDL_GetTicksNS() / 1e9, power == SDL_POWERSTATE_NO_BATTERY ? -1 : percent,
        power != SDL_POWERSTATE_ON_BATTERY, heat);
}

static void nameSettings(void);

static void changeLines(int line) {
    lines ^= line;
#ifdef __APPLE__
    menu_lines(lines);
#endif
    if (lines & 2) measureDevice();
    nameSettings();
    saveSettings();
}

static void changeBehind(void) {
    playsBehind = !playsBehind;
#ifdef __APPLE__
    menu_behind(playsBehind);
    menu_awake(playsBehind && !starting);
#endif
    nameSettings();
    saveSettings();
}

static void browse(bool inSetup, const char *focusGame);

// Commands that a menu bar would hold. True when the game should not see the key.
static bool shortcut(const SDL_KeyboardEvent *key) {
    if (!(key->mod & COMMAND)) return false;
#ifdef __APPLE__
    return true; // The menu bar has them.
#endif
    switch (SDL_GetKeyFromScancode(key->scancode, SDL_KMOD_NONE, false)) {
        case SDLK_COMMA: browse(true, NULL); return true;
        case SDLK_HOME: answers |= 4; return true;
        case SDLK_G: browse(false, NULL); return true;
        case SDLK_O: openDialog(); return true;
        case SDLK_F: SDL_SetWindowFullscreen(window, !(SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN)); return true;
        case SDLK_T: changeShape(); return true;
        case SDLK_1: changeLines(1); return true;
        case SDLK_2: changeLines(2); return true;
        case SDLK_P: answers |= 1 << 12; return true;
        case SDLK_Q: case SDLK_W: closing = true; return true;
        default: return false;
    }
}

// A light gun held at the pointer. Bits 0-7 are X, 8-15 Y, 16 the trigger and
// 17 reports that the gun is in use, which starts with the first click.
static bool gun, clicked;

static bool aim(float windowX, float windowY, SDL_FPoint *at) {
    SDL_FRect picture = place();
    SDL_RenderCoordinatesFromWindow(renderer, windowX, windowY, &at->x, &at->y);
    bool inside = at->x >= picture.x && at->y >= picture.y && at->x < picture.x + picture.w && at->y < picture.y + picture.h;
    at->x = (at->x - picture.x) * pictureWidth / picture.w;
    at->y = (at->y - picture.y) * pictureHeight / picture.h;
    return inside;
}

uint64_t gba_window_pointer(void) {
    float x = 0, y = 0;
    SDL_FPoint at;
    SDL_MouseButtonFlags buttons = SDL_GetMouseState(&x, &y);
    bool inside = SDL_GetMouseFocus() == window && aim(x, y, &at);
    bool held = clicked || ((buttons & SDL_BUTTON_LMASK) && !bar_held());
    clicked = false;
    if (inside && held) gun = true;
    if (!gun) return 0;
    uint64_t column = 0, row = 255; // Pointing away from the screen sees no light.
    if (inside) {
        column = (uint64_t)SDL_min(at.x, 255);
        row = (uint64_t)SDL_min(at.y, 254);
    }
    return column | row << 8 | (uint64_t)held << 16 | 1 << 17;
}

// Bits 0-15 are X and 16-31 Y on the lower screen, or all zero.
uint64_t gba_window_touch(void) {
    static bool touching;
    float x = 0, y = 0;
    SDL_FPoint at;
    SDL_MouseButtonFlags buttons = SDL_GetMouseState(&x, &y);
    aim(x, y, &at);
    at.x -= (pictureWidth - 320) / 2.0f;
    at.y -= pictureHeight - 240;
    bool inside = at.x >= 0 && at.x < 320 && at.y >= 0 && at.y < 240;
    bool held = clicked || ((buttons & SDL_BUTTON_LMASK) && !bar_held());
    // A touch begins on the lower screen and may then slide off it.
    touching = held && (touching || (clicked && inside));
    clicked = false;
    if (!touching) return 0;
    // The very corner would look like no touch.
    uint64_t column = (uint64_t)SDL_clamp(at.x, 1, 319), row = (uint64_t)SDL_clamp(at.y, 0, 239);
    return column | row << 16;
}

// The first gamepad's left stick, 16 bits each for X and Y, right and up positive.
uint64_t gba_window_stick(void) {
    if (!pads[0]) return 0;
    int x = SDL_GetGamepadAxis(pads[0], SDL_GAMEPAD_AXIS_LEFTX), y = SDL_GetGamepadAxis(pads[0], SDL_GAMEPAD_AXIS_LEFTY);
    return (uint64_t)(uint16_t)x | (uint64_t)(uint16_t)SDL_clamp(-y, -32767, 32767) << 16;
}

static void followPointer(void) {
    if (twoScreens) { // Games have touch buttons where the bar would be.
        bar_hide();
        return;
    }
    float x = 0, y = 0;
    int width = 0, height = 0;
    SDL_GetMouseState(&x, &y);
    SDL_GetWindowSize(window, &width, &height);
    bar_pointer(x, height - y, width, SDL_GetMouseFocus() == window, gun, SDL_GetTicksNS() / 1e9);
}

static bool pressBar(const SDL_MouseButtonEvent *button) {
    int height = 0;
    SDL_GetWindowSize(window, NULL, &height);
    return bar_press(button->x, height - button->y);
}

static void handle(const SDL_Event *event) {
    SDL_FPoint at;
    switch (event->type) {
        case SDL_EVENT_QUIT:
        case SDL_EVENT_WINDOW_CLOSE_REQUESTED: closing = true; break;
        case SDL_EVENT_WINDOW_FOCUS_LOST: clearInput(); break;
        case SDL_EVENT_DROP_FILE: selectFile(event->drop.data, true); break;
        case SDL_EVENT_KEY_UP: pressed[event->key.scancode] = 0; break;
        case SDL_EVENT_KEY_DOWN: {
            if (event->key.repeat) break;
#ifndef __APPLE__
            if (typeCode(&event->key)) break;
#endif
            if (shortcut(&event->key)) break;
            unsigned code = keyCode(event->key.scancode);
            pressed[event->key.scancode] = (Uint8)code;
            if (code) set(taps, code); // Keep taps shorter than a frame.
            break;
        }
        case SDL_EVENT_MOUSE_BUTTON_DOWN:
            if (event->button.button == SDL_BUTTON_LEFT && !pressBar(&event->button) &&
                aim(event->button.x, event->button.y, &at)) clicked = true;
            break;
        case SDL_EVENT_MOUSE_BUTTON_UP:
            if (event->button.button != SDL_BUTTON_LEFT || !bar_held()) break;
            followPointer();
            bar_release();
            saveSettings();
            break;
        case SDL_EVENT_GAMEPAD_ADDED: fillPads(); break;
        case SDL_EVENT_GAMEPAD_REMOVED:
            for (int i = 0; i < 2; ++i) {
                if (!pads[i] || SDL_GetGamepadID(pads[i]) != event->gdevice.which) continue;
                SDL_CloseGamepad(pads[i]);
                pads[i] = NULL;
            }
            // Someone playing alone is always the first player.
            if (!pads[0]) {
                pads[0] = pads[1];
                pads[1] = NULL;
            }
            fillPads();
            break;
        default: break;
    }
}

#include "library.h"

static void readPad(int index) {
    static const SDL_GamepadButton order[] = {
        SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_EAST, SDL_GAMEPAD_BUTTON_WEST, SDL_GAMEPAD_BUTTON_NORTH,
        SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER,
        SDL_GAMEPAD_BUTTON_INVALID, SDL_GAMEPAD_BUTTON_INVALID, // The triggers are axes.
        SDL_GAMEPAD_BUTTON_LEFT_STICK, SDL_GAMEPAD_BUTTON_RIGHT_STICK, SDL_GAMEPAD_BUTTON_START, SDL_GAMEPAD_BUTTON_BACK,
        SDL_GAMEPAD_BUTTON_DPAD_UP, SDL_GAMEPAD_BUTTON_DPAD_DOWN, SDL_GAMEPAD_BUTTON_DPAD_LEFT, SDL_GAMEPAD_BUTTON_DPAD_RIGHT,
    };
    const int edge = SDL_JOYSTICK_AXIS_MAX / 2;
    SDL_Gamepad *g = pads[index];
    if (!g) return;
    int x = SDL_GetGamepadAxis(g, SDL_GAMEPAD_AXIS_LEFTX), y = SDL_GetGamepadAxis(g, SDL_GAMEPAD_AXIS_LEFTY);
    bool state[SDL_arraysize(order)];
    for (size_t i = 0; i < SDL_arraysize(order); ++i) state[i] = SDL_GetGamepadButton(g, order[i]);
    state[6] = SDL_GetGamepadAxis(g, SDL_GAMEPAD_AXIS_LEFT_TRIGGER) > edge;
    state[7] = SDL_GetGamepadAxis(g, SDL_GAMEPAD_AXIS_RIGHT_TRIGGER) > edge;
    if (!twoScreens) { // Consoles without a stick.
        state[12] |= y < -edge;
        state[13] |= y > edge;
        state[14] |= x < -edge;
        state[15] |= x > edge;
    }
    for (unsigned i = 0; i < SDL_arraysize(order); ++i)
        if (state[i]) set(current, pad + index * 16 + layout.input[i]);
}

static void readInput(void) {
    SDL_memcpy(current, taps, sizeof current);
    for (int i = 0; i < SDL_SCANCODE_COUNT; ++i)
        if (pressed[i]) set(current, pressed[i]);
    SDL_Keymod mods = SDL_GetModState();
    if (mods & SDL_KMOD_SHIFT) set(current, shift);
    if (mods & SDL_KMOD_CTRL) set(current, control);
    if (mods & SDL_KMOD_ALT) set(current, option);
    readPad(0);
    readPad(1);
}

static int waitingSamples(void) { return stream ? SDL_GetAudioStreamQueued(stream) / (int)sizeof(int16_t) : 0; }

// Drawing a window that cannot be seen may wait for the display and slow the game.
static bool unseen(void) {
    return SDL_GetWindowFlags(window) & (SDL_WINDOW_OCCLUDED | SDL_WINDOW_MINIMIZED | SDL_WINDOW_HIDDEN);
}

// Only another app counts. A dialog of this one still pauses the game.
static bool goesOnBehind(void) {
    if (!playsBehind || SDL_GetAtomicInt(&asking) > 0) return false;
#ifdef __APPLE__
    return !menu_in_front();
#else
    return true;
#endif
}

static void draw(void);

// Bit 0 asks the player to quit. Bit 1 reports that the window lost focus.
// Bit 2 switches games or exits to Home. Bit 4 asks once for each
// game to go on from its automatic state. Bits 8 to 11 are clicks on the bar:
// pause, save state, load state and mute. Bits 12 to 16 are about other
// devices: pair, stop pairing, yes, no and forget them all. Bit 17 undoes a
// load. Bit 18 saves a state and 19 loads one, in the slot that bits 20 to 23 name.
// Bits 24 to 26 choose a frame limit, counted from 1. Bit 27 reports that
// another app is in front while the game goes on.
uint64_t gba_window_poll(void) {
    SDL_zeroa(taps);
    Uint64 now = SDL_GetTicksNS();
    if (now > deadline + SDL_NS_PER_SECOND / 10) deadline = now;
    // The computer's clock and the sound hardware drift apart. Change speed by
    // at most half a percent to keep about 30 ms of sound waiting.
    double off = playing ? (waitingSamples() - target) / (double)target : 0;
    deadline += (Uint64)(frameTime * (1 + 0.005 * SDL_clamp(off, -1, 1)));
    while (!closing && !SDL_GetAtomicPointer(&chosen)) {
        SDL_Event event;
        while (SDL_PollEvent(&event)) handle(&event);
        now = SDL_GetTicksNS();
        if (now >= deadline) break;
        // Events can wake us in whole milliseconds, so sleep the last one exactly.
        Uint64 left = deadline - now;
        if (left > 2 * SDL_NS_PER_MS) {
            if (SDL_WaitEventTimeout(&event, (Sint32)(left / SDL_NS_PER_MS) - 1)) handle(&event);
        } else {
            SDL_DelayPrecise(left);
        }
    }
#ifdef __APPLE__
    int command = menu_take();
    switch (command) {
        case menuHome: answers |= 4; break;
        case menuLibrary: browse(false, NULL); break;
        case menuSettings: browse(true, NULL); break;
        case menuOpen: openDialog(); break;
        case menuShape: changeShape(); break;
        case menuConsoleLine: changeLines(1); break;
        case menuDeviceLine: changeLines(2); break;
        case menuBehind: changeBehind(); break;
        case menuPair: answers |= 1 << 12; break;
        case menuForget: answers |= 1 << 16; break;
        case menuPause: answers |= 1 << 8; break;
        case menuMute: answers |= 1 << 11; break;
        case menuVolume:
            if (bar_muted()) answers |= 1 << 11;
            saveSettings();
            break;
        case menuUndo: answers |= 1 << 17; break;
        case menuNothing: break;
        default: // Bit 18 saves and 19 loads, with the slot from bit 20.
            if (command >= menuLimit) answers |= (Uint64)(command - menuLimit + 1) << 24;
            else if (command >= menuLoad) answers |= 1 << 19 | (Uint64)(command - menuLoad) << 20;
            else answers |= 1 << 18 | (Uint64)(command - menuSave) << 20;
    }
    answers |= devices_take();
    update_show(nativeWindow());
#endif
    if (closing) return 1;
    if (stale && !unseen()) draw();
    if (SDL_GetAtomicPointer(&chosen) && confirmGame()) return 4;
    uint64_t also = answers | (fresh ? 16 : 0);
    fresh = false;
    answers = 0;
    if (!(SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS)) {
        clearInput();
        bar_hide();
        if (goesOnBehind()) return also | 1 << 27;
        // The player ignores these while another window has the keyboard.
        answers = also & (15 << 8 | 1 << 17);
        return (also ^ answers) | 2;
    }
    readInput();
    followPointer();
    return also | bar_commands();
}

uint64_t gba_input_bank(uint64_t bank) { return bank < banks ? current[bank] : 0; }

// The first player's controller, or an empty name.
uint64_t gba_input_controller(uint8_t *out, size_t capacity) {
    const char *name = pads[0] ? SDL_GetGamepadName(pads[0]) : NULL;
    size_t length = name ? SDL_strlen(name) : 0;
    if (length > capacity) return 0;
    if (length) SDL_memcpy(out, name, length);
    return length;
}

// Copy the chosen cartridge's path and forget it. Zero returns to the library.
uint64_t gba_window_chosen(uint8_t *out, size_t capacity) {
    Selection *item = confirmed;
    confirmed = NULL;
    size_t length = item ? SDL_strlen(item->path) : 0;
    if (length > capacity) length = 0;
    if (length) SDL_memcpy(out, item->path, length);
    SDL_free(item);
    return length;
}

// Copy a cartridge that is too large to read whole. Zero when that fails.
uint64_t gba_window_copy(const uint8_t *from, size_t fromLength, const uint8_t *to, size_t toLength) {
    char *source = SDL_strndup((const char *)from, fromLength), *target = SDL_strndup((const char *)to, toLength);
    char *part = NULL; // An interrupted copy must not look like a game.
    bool done = false;
    if (source && target && SDL_asprintf(&part, "%s.blood.part", target) > 0) {
#ifdef __APPLE__
        // Where the disk can, both files share their contents and take no more space.
        done = copyfile(source, part, NULL, COPYFILE_CLONE) == 0;
#else
        done = SDL_CopyFile(source, part);
#endif
        done = done && SDL_RenamePath(part, target);
        if (!done) SDL_RemovePath(part);
    }
    SDL_free(source);
    SDL_free(target);
    SDL_free(part);
    return done;
}

// Making a game smaller takes seconds for the largest. Only then is there a window for it.
uint64_t gba_window_progress(const uint8_t *name, size_t length, uint64_t part) {
    static SDL_Window *box;
    static SDL_Renderer *paper;
    static Uint64 since;
    static bool stopped;
    if (!part) {
        since = SDL_GetTicks();
        stopped = false;
    }
    if (!stopped && part < 1000) {
        if (!box && SDL_GetTicks() - since > 400 && ready() &&
            (box = SDL_CreateWindow("Ectoplasm", 480, 120, SDL_WINDOW_HIGH_PIXEL_DENSITY)) &&
            (paper = SDL_CreateRenderer(box, NULL)))
            SDL_SetRenderLogicalPresentation(paper, 480, 120, SDL_LOGICAL_PRESENTATION_LETTERBOX);
        if (!paper) return 1;
        SDL_Event e;
        while (SDL_PollEvent(&e))
            if (e.type == SDL_EVENT_QUIT || e.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED ||
                (e.type == SDL_EVENT_KEY_DOWN && e.key.key == SDLK_ESCAPE)) stopped = true;
        SDL_SetRenderDrawColor(paper, 0x15, 0x12, 0x2b, 255);
        SDL_RenderClear(paper);
        SDL_SetRenderDrawColor(paper, 255, 255, 255, 255);
        SDL_RenderDebugText(paper, 20, 20, "Making this game take less space");
        SDL_RenderDebugTextFormat(paper, 20, 36, "%.*s", (int)SDL_min(length, 55), (const char *)name);
        SDL_RenderDebugText(paper, 20, 92, "Escape leaves it as it is for now");
        SDL_SetRenderDrawColor(paper, 0x34, 0x29, 0x58, 255);
        SDL_RenderFillRect(paper, &(SDL_FRect){20, 60, 440, 16});
        SDL_SetRenderDrawColor(paper, 0x74, 0xec, 0xe4, 255);
        SDL_RenderFillRect(paper, &(SDL_FRect){20, 60, 0.44f * part, 16});
        SDL_RenderPresent(paper);
    }
    if (stopped || part >= 1000) {
        SDL_DestroyRenderer(paper);
        SDL_DestroyWindow(box);
        paper = NULL;
        box = NULL;
    }
    return !stopped;
}

void gba_window_games(const uint8_t *folder, size_t length) {
    SDL_free(games);
    games = SDL_strndup((const char *)folder, length);
}

void gba_window_tell(const uint8_t *text, size_t length) {
    char *message = SDL_strndup((const char *)text, length);
    if (ready()) SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "This cartridge cannot be played.", message, NULL);
    SDL_free(message);
}

// The menu lists the save states next to this cartridge.
void gba_window_game(const uint8_t *path, size_t length) {
    char *text = SDL_strndup((const char *)path, length);
    activeSystem = text ? cartridgeSystem(text) : -1;
    if (activeSystem < 0) activeSystem = twoScreens ? Nintendo3DS : Advance;
    layout = loadLayout(activeSystem);
    fresh = !startOver;
    startOver = false;
#ifdef __APPLE__
    if (text) menu_game(text);
    menu_awake(playsBehind);
#endif
    SDL_free(text);
}

// Leave part of the frame for drawing and events.
uint64_t gba_window_has_time(void) { return SDL_GetTicksNS() < deadline + 12 * SDL_NS_PER_MS; }

void gba_window_title(const uint8_t *text, size_t length) {
    char *title = SDL_strndup((const char *)text, length);
#ifdef __APPLE__
    if (title) SDL_SetWindowTitle(window, title);
    SDL_free(title);
#else
    SDL_free(caption);
    caption = title;
    showTitle();
#endif
}

// Comes about once a second while a game runs.
void gba_window_performance(const uint8_t *text, size_t length) {
    SDL_strlcpy(consoleLine, (const char *)text, SDL_min(length + 1, sizeof consoleLine));
    if (lines & 2) measureDevice();
}

static void drawLines(void) {
    int width = 0, pixels = 0;
    SDL_GetWindowSize(window, &width, NULL);
    SDL_GetRenderOutputSize(renderer, &pixels, NULL);
    if (!lines || width == 0) return;
    const char *const texts[] = {lines & 1 ? consoleLine : NULL, lines & 2 ? deviceLine : NULL};
    // Each letter has 8 by 8 dots. Use the largest whole size that fits.
    size_t longest = 60;
    for (int i = 0; i < 2; ++i) if (texts[i]) longest = SDL_max(longest, SDL_strlen(texts[i]));
    float dot = SDL_clamp(SDL_floorf(pixels / (longest * 8 + 8.0f)), 1, SDL_ceilf(1.5f * pixels / width));
    size_t fits = SDL_max(pixels / (int)dot / 8 - 1, 1);
    SDL_SetRenderScale(renderer, dot, dot);
    SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND);
    float y = 0;
    for (int i = 0; i < 2; ++i) {
        // In a narrow window a line goes on in the next row, between two values.
        for (const char *rest = texts[i]; rest && *rest;) {
            size_t length = SDL_strlen(rest);
            if (length > fits) {
                length = fits;
                while (length && SDL_strncmp(rest + length, "  ", 2)) --length;
                if (!length) length = fits;
            }
            SDL_FRect row = {0, y, pixels / dot, 12};
            SDL_SetRenderDrawColor(renderer, 0, 0, 0, 160);
            SDL_RenderFillRect(renderer, &row);
            SDL_SetRenderDrawColor(renderer, 255, 255, 255, 255);
            SDL_RenderDebugTextFormat(renderer, 4, y + 2, "%.*s", (int)length, rest);
            y += row.h;
            rest += length;
            while (*rest == ' ') ++rest;
        }
    }
    SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_NONE);
    SDL_SetRenderScale(renderer, 1, 1);
}

static void drawBar(void) {
    int width = 0, height = 0, pixels = 0, lines = 0;
    SDL_GetWindowSize(window, &width, &height);
    SDL_GetRenderOutputSize(renderer, &pixels, &lines);
    BarPicture bar = bar_picture(width);
    if (bar.opacity == 0 || width == 0) return;
    if (!barTexture || barTexture->w != bar.width) {
        SDL_DestroyTexture(barTexture);
        barTexture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STREAMING, bar.width, barHeight);
        if (!barTexture) return;
        SDL_SetTextureScaleMode(barTexture, SDL_SCALEMODE_NEAREST);
        SDL_SetTextureBlendMode(barTexture, SDL_BLENDMODE_BLEND);
    }
    float dot = (float)(bar.unit * pixels / width);
    SDL_FRect at = {0, lines - barHeight * dot, bar.width * dot, barHeight * dot};
    SDL_UpdateTexture(barTexture, NULL, bar.pixels, bar.width * 4);
    SDL_SetTextureAlphaModFloat(barTexture, (float)bar.opacity);
    SDL_RenderTexture(renderer, barTexture, NULL, &at);
}

static void draw(void) {
    stale = false;
    SDL_FRect picture = place();
    SDL_SetRenderDrawColor(renderer, 64, 64, 64, 255);
    SDL_RenderClear(renderer);
    SDL_RenderTexture(renderer, texture, NULL, &picture);
    drawLines();
    drawBar();
    SDL_RenderPresent(renderer);
}

void gba_window_present(const uint8_t *pixels, size_t length) {
    if (length != (size_t)pictureWidth * pictureHeight * 4) return;
    SDL_UpdateTexture(texture, NULL, pixels, pictureWidth * 4);
    if (unseen()) stale = true;
    else draw();
}

// What is left to hear, where 1000 is the right amount.
uint64_t gba_window_sound_left(void) { return playing ? (uint64_t)waitingSamples() * 1000 / target : 1000; }

uint64_t gba_window_audio(const int16_t *samples, size_t count) {
    if (!stream) {
        const SDL_AudioSpec format = {SDL_AUDIO_S16, 2, rate};
        if (SDL_InitSubSystem(SDL_INIT_AUDIO))
            stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &format, NULL, NULL);
        if (!stream) {
            SDL_Log("No sound: %s", SDL_GetError());
            return 0;
        }
    }
    SDL_SetAudioStreamGain(stream, bar_gain());
    // Sound that piles up while the device starts would stay late for good.
    // Skip a little of it. Emptying the queue would leave a gap instead.
    if (playing && waitingSamples() > most) return 1;
    if (!SDL_PutAudioStreamData(stream, samples, (int)(count * sizeof *samples))) goto fail;
    if (!playing && waitingSamples() >= start) {
        if (!SDL_ResumeAudioStreamDevice(stream)) goto fail;
        playing = true;
    }
    return 1;
fail:
    SDL_Log("No sound: %s", SDL_GetError());
    gba_window_stop_audio();
    return 0;
}

#else
#include <stdio.h>

// Built without SDL3. Replays and tests still work.
uint64_t gba_window_open(uint64_t width, uint64_t height, uint64_t clocks, uint64_t hertz, uint64_t shape) {
    (void)width, (void)height, (void)clocks, (void)hertz, (void)shape;
    fputs("This build has no player. "
#ifdef __APPLE__
          "Run sh mac/sdl.sh and build again.\n",
#else
          "Install the SDL3 development files and build again.\n",
#endif
          stderr);
    return 0;
}
uint64_t gba_window_importing(void) { return 0; }
uint64_t gba_window_library(const uint8_t *name, size_t length) { (void)name; (void)length; gba_window_open(0, 0, 0, 0, 0); return 2; }
uint64_t gba_window_poll(void) { return 1; }
uint64_t gba_window_pointer(void) { return 0; }
uint64_t gba_window_touch(void) { return 0; }
uint64_t gba_window_stick(void) { return 0; }
uint64_t gba_window_sound_left(void) { return 1000; }
uint64_t gba_window_copy(const uint8_t *from, size_t fromLength, const uint8_t *to, size_t toLength) {
    (void)from, (void)fromLength, (void)to, (void)toLength;
    return 0;
}
uint64_t gba_window_progress(const uint8_t *name, size_t length, uint64_t part) { (void)name, (void)length, (void)part; return 1; }
uint64_t gba_input_bank(uint64_t bank) { (void)bank; return 0; }
uint64_t gba_input_controller(uint8_t *out, size_t capacity) { (void)out, (void)capacity; return 0; }
uint64_t gba_window_chosen(uint8_t *out, size_t capacity) { (void)out, (void)capacity; return 0; }
void gba_window_tell(const uint8_t *text, size_t length) { (void)text, (void)length; }
void gba_window_games(const uint8_t *folder, size_t length) { (void)folder, (void)length; }
void gba_window_game(const uint8_t *path, size_t length) { (void)path, (void)length; }
void gba_window_pairing(const uint8_t *code, size_t length) { (void)code, (void)length; }
uint64_t gba_window_code(uint8_t *out, size_t capacity) { (void)out, (void)capacity; return 0; }
void gba_window_ask(const uint8_t *text, size_t length) { (void)text, (void)length; }
void gba_window_busy(uint64_t busy) { (void)busy; }
void gba_window_switched(const uint8_t *path, size_t length) { (void)path, (void)length; }
uint64_t gba_window_has_time(void) { return 0; }
void gba_window_performance(const uint8_t *text, size_t length) { (void)text, (void)length; }
void gba_window_title(const uint8_t *text, size_t length) { (void)text, (void)length; }
void gba_window_present(const uint8_t *pixels, size_t length) { (void)pixels, (void)length; }
void gba_window_close(void) {}
uint64_t gba_window_audio(const int16_t *samples, size_t count) { (void)samples, (void)count; return 0; }
void gba_window_stop_audio(void) {}
#endif
