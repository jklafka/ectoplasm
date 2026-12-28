// Exercise the same modal picker with SDL's dummy video driver.
#include "player.c"
#include <assert.h>

static void key(SDL_Keycode code) {
    SDL_Event event = {.type = SDL_EVENT_KEY_DOWN};
    event.key.key = code;
    assert(SDL_PushEvent(&event));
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
    games = argv[1]; // Disposable directory containing a.gba and z.gba.
    const char *files[] = {"z.gba", NULL};
    dialogDone(NULL, files, 0);
    assert(confirmGame() && gba_window_importing());
    uint8_t path[4096] = {0};
    assert(gba_window_chosen(path, sizeof path) == 5);
    key(SDLK_ESCAPE); // Back from the imported console, then close Home.
    key(SDLK_ESCAPE);
    assert(gba_window_library(path, 5) == 0);
    key(SDLK_RETURN);
    assert(gba_window_library(path, 5) == 1 && !gba_window_importing());
    assert(gba_window_chosen(path, sizeof path) > 5);
    assert(SDL_strstr((char *)path, "/z.gba"));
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
    endMenu();
    gba_window_close();
    bar_pointer(180, 12, 960, true, false, 1);
    assert(bar_press(180, 12));
    bar_release();
    assert(bar_commands() == 4 && !gba_window_chosen(path, sizeof path));
    SDL_Quit();
}
