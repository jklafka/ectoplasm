// Exercise the same modal picker with SDL's dummy video driver.
#include "player.c"
#include <assert.h>

static void key(SDL_Keycode code) {
    SDL_Event event = {.type = SDL_EVENT_KEY_DOWN};
    event.key.key = code;
    assert(SDL_PushEvent(&event));
}

static void quit(void) {
    SDL_Event event = {.type = SDL_EVENT_QUIT};
    assert(SDL_PushEvent(&event));
}

static bool titled(const char *path, const char *title) {
    char *found = gameTitle(path);
    bool same = !SDL_strcmp(found, title);
    SDL_free(found);
    return same;
}

static void click(float x, float y) {
    SDL_Event event = {.type = SDL_EVENT_MOUSE_BUTTON_DOWN};
    event.button.button = SDL_BUTTON_LEFT;
    event.button.windowID = SDL_GetWindowID(window);
    assert(SDL_RenderCoordinatesToWindow(renderer, x, y, &event.button.x, &event.button.y));
    assert(SDL_PushEvent(&event));
}

int main(int argc, char **argv) {
    assert(argc == 2);
    assert(SDL_Init(SDL_INIT_VIDEO));
    // A package has its version in a file beside the player.
    char *file = NULL;
    assert(SDL_asprintf(&file, "%sversion.txt", SDL_GetBasePath()) > 0);
    assert(!SDL_GetPathInfo(file, NULL) && SDL_SaveFile(file, "1.20.3\n", 7));
    assert(!SDL_strcmp(ownVersion(), "v1.20.3"));
    assert(SDL_RemovePath(file));
    SDL_free(file);
    games = argv[1]; // Disposable directory containing a.gba and z.gba.
    musicEnabled = false;
    startMusic();
    assert(!music && !track);
    musicEnabled = true;
    startMusic();
    assert(music && trackSize == 24 * 48000 * 2 * sizeof(Sint16));
    stopMusic();
    // A local WAV takes precedence over the bundled music.
    const Uint8 wav[44 + 800] = {
        'R','I','F','F',68,3,0,0,'W','A','V','E','f','m','t',' ',16,0,0,0,
        1,0,1,0,64,31,0,0,128,62,0,0,2,0,16,0,'d','a','t','a',32,3,0,0
    };
    char *song = NULL;
    assert(SDL_asprintf(&song, "%s/home.wav", games) > 0);
    assert(!SDL_GetPathInfo(song, NULL) && SDL_SaveFile(song, wav, sizeof wav));
    startMusic();
    assert(music && trackSize == 800);
    SDL_Delay(120);
    stopMusic();
    assert(!music && !track);
    assert(SDL_RemovePath(song));
    SDL_free(song);
    char *state = NULL, *cart = NULL;
    assert(SDL_asprintf(&state, "%s/z.gba.blood.state0", games) > 0);
    assert(!SDL_GetPathInfo(state, NULL) && SDL_SaveFile(state, "x", 1));
    assert(SDL_asprintf(&cart, "%s/z.gba", games) > 0);
    const char *files[] = {cart, NULL};
    dialogDone(NULL, files, 0);
    assert(confirmGame() && gba_window_importing());
    uint8_t path[4096] = {0};
    assert(gba_window_chosen(path, sizeof path) == SDL_strlen(cart));
    const uint8_t name[] = "z.gba";
    key(SDLK_ESCAPE); // Back from the imported console and the library.
    key(SDLK_ESCAPE);
    key(SDLK_ESCAPE); // Home stays open, so Return still opens its Library row.
    key(SDLK_RETURN);
    key(SDLK_RETURN); // The first system, which has no games.
    quit();
    assert(gba_window_library(name, 5) == 0);
    key(SDLK_RETURN); // Choose the highlighted cartridge.
    key(SDLK_RETURN); // Only now should the resume prompt appear.
    assert(gba_window_library(name, 5) == 1 && !gba_window_importing());
    assert(gba_window_chosen(path, sizeof path) > 5);
    assert(SDL_strcmp((char *)path, cart) == 0);
    assert(SDL_RemovePath(state));
    SDL_free(state);
    SDL_free(cart);
    // Lists leave out folders and the kind of file, but no other dots.
    assert(titled("/a.b/Dr. Example v1.1.gba", "Dr. Example v1.1") && titled("/a.b/plain", "plain"));
    assert(titled("x.3DS", "x") && titled("Game No. 2", "Game No. 2"));
    assert(menuHit(12, 188, 3, 4) == 3);
    assert(menuHit(12, 205, 3, 4) == -1);
    assert(menuHit(470, 347, 0, 4) == -1);
    for (int i = 0; i < 5; ++i) assert(menuHit(50 + i * 92, 350, 0, 4) == 4 + i);
    assert(gba_window_open(240, 160, 1, 60, 0));
    beginMenu();
    const char *rows[] = {"A", "B"};
    click(40, 209);
    assert(pickRow("Test", rows, 2, 0) == 1);
    click(144, 350); // Down
    click(240, 350); // Select
    assert(pickRow("Test", rows, 2, 0) == 1);
    click(428, 350);
    assert(pickRow("Test", rows, 2, 0) == goBack);
    // Settings switch the performance lines and playing on behind other apps.
    lines = 0;
    playsBehind = false;
    key(SDLK_DOWN);
    key(SDLK_RETURN);
    key(SDLK_DOWN);
    key(SDLK_RETURN);
    key(SDLK_DOWN);
    key(SDLK_RETURN);
    key(SDLK_ESCAPE);
    settings();
    assert(lines == 3 && playsBehind && SDL_strstr(settingRows[behindRow], ": On"));
    lines = 0;
    playsBehind = false;
    loadSettings();
    assert(lines == 3 && playsBehind);
    endMenu();
    // Without the keyboard the game waits, unless it may go on. A dialog always stops it.
    SDL_Window *other = SDL_CreateWindow("Other", 64, 64, 0);
    assert(other && SDL_RaiseWindow(other));
    SDL_PumpEvents();
    assert(!(SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS));
    assert((gba_window_poll() & (2 | 1 << 27)) == 1 << 27);
    SDL_SetAtomicInt(&asking, 1);
    assert((gba_window_poll() & (2 | 1 << 27)) == 2);
    SDL_SetAtomicInt(&asking, 0);
    changeBehind();
    assert((gba_window_poll() & (2 | 1 << 27)) == 2);
    changeLines(3);
    SDL_DestroyWindow(other);
    gba_window_close();
    bar_pointer(180, 12, 960, true, false, 1);
    assert(bar_press(180, 12));
    bar_release();
    assert(bar_commands() == 4 && !gba_window_chosen(path, sizeof path));
    // A restart waits ten seconds, again after each key, and not at all once put off.
    assert(countdown(false, 5000) == noRestart);
    assert(countdown(true, 5000) == 10 && countdown(true, 5001) == 10 && countdown(true, 14001) == 1);
    restartAt = 0;
    assert(countdown(true, 14500) == 10 && countdown(true, 24500) == 0);
    assert(countdown(false, 24600) == noRestart && countdown(true, 30000) == 10);
    postponed = true;
    assert(countdown(true, 60000) == noRestart);
    SDL_Quit();
}
