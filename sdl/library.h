// Modal library and controller settings, drawn in the player's SDL window.
#include "../native/controller.h"
#include "../native/valley.h"

// The library owns a separate stream, closed before the player starts.
static SDL_AudioStream *music;
static Uint8 *track;
static Uint32 trackSize, position;

static void SDLCALL loopMusic(void *context, SDL_AudioStream *output, int needed, int total) {
    (void)context;
    (void)total;
    while (needed > 0) {
        int bytes = SDL_min(needed, (int)(trackSize - position));
        if (!SDL_PutAudioStreamData(output, track + position, bytes)) break;
        position = (position + bytes) % trackSize;
        needed -= bytes;
    }
}

// Packaged assets live beside the executable (in Resources on macOS).
// A source build can also find them from the checkout or its target folder.
static char *assetPath(const char *name) {
    const char *base = SDL_GetBasePath();
    const char *folders[] = {base, "assets/", base};
    const char *prefix[] = {"", "", "../assets/"};
    for (int i = 0; i < 3; ++i) {
        char *path = NULL;
        if (folders[i] && SDL_asprintf(&path, "%s%s%s", folders[i], prefix[i], name) > 0 &&
            SDL_GetPathInfo(path, NULL)) return path;
        SDL_free(path);
    }
    return NULL;
}

static void startMusic(void) {
    if (!musicEnabled) return;
    char *path = NULL;
    SDL_AudioSpec spec;
    SDL_PathInfo info;
    if (games) SDL_asprintf(&path, "%s/home.wav", games);
    if (!path || !SDL_GetPathInfo(path, NULL)) {
        SDL_free(path);
        path = assetPath("home.wav");
    }
    bool loaded = path && SDL_GetPathInfo(path, &info) && info.type == SDL_PATHTYPE_FILE &&
        info.size <= 16 * 1024 * 1024 && SDL_LoadWAV(path, &spec, &track, &trackSize);
    SDL_free(path);
    if (!loaded || !trackSize || !SDL_InitSubSystem(SDL_INIT_AUDIO)) return;
    position = 0;
    music = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, loopMusic, NULL);
    if (music) {
        SDL_SetAudioStreamGain(music, 0.25f * bar_gain());
        SDL_ResumeAudioStreamDevice(music);
    } else SDL_QuitSubSystem(SDL_INIT_AUDIO);
}

static void stopMusic(void) {
    if (music) {
        SDL_DestroyAudioStream(music);
        music = NULL;
        SDL_QuitSubSystem(SDL_INIT_AUDIO);
    }
    SDL_free(track);
    track = NULL;
}

static int activeSystem = Advance;
static Layout layout;

static char *layoutPath(int system) {
    char *folder = SDL_GetPrefPath(NULL, "Ectoplasm"), *path = NULL;
    if (folder) SDL_asprintf(&path, "%scontroller-%d", folder, system);
    SDL_free(folder);
    return path;
}

static Layout loadLayout(int system) {
    char *path = layoutPath(system);
    size_t size = 0;
    void *bytes = path ? SDL_LoadFile(path, &size) : NULL;
    Layout result = readLayout(bytes, size);
    SDL_free(bytes);
    SDL_free(path);
    return result;
}

typedef struct {
    char *path, *title;
    int system;
    SDL_Time played;
} Game;

// A game's name in lists: the file's, without its folder and type.
static char *gameTitle(const char *path) {
    const char *name = SDL_strrchr(path, '/'), *end;
    name = name ? name + 1 : path;
    end = cartridgeSystem(name) >= 0 ? SDL_strrchr(name, '.') : NULL;
    return SDL_strndup(name, end && end != name ? (size_t)(end - name) : SDL_strlen(name));
}

static SDL_Time written(const char *path, const char *ending) {
    char *own = NULL;
    SDL_PathInfo info = {0};
    if (*path && SDL_asprintf(&own, "%s.blood.%s", path, ending) > 0) SDL_GetPathInfo(own, &info);
    SDL_free(own);
    return info.type == SDL_PATHTYPE_FILE && info.size ? info.modify_time : 0;
}

static SDL_Time lastPlayed(const char *path) { return written(path, "state0"); }

static int SDLCALL newest(const void *a, const void *b) {
    const Game *x = a, *y = b;
    if (x->played != y->played) return x->played > y->played ? -1 : 1;
    return SDL_strcasecmp(x->path, y->path);
}

static int SDLCALL alphabetical(const void *a, const void *b) {
    return SDL_strcasecmp(((const Game *)a)->path, ((const Game *)b)->path);
}

static void ink(unsigned rgb) {
    SDL_SetRenderDrawColor(renderer, rgb >> 16, rgb >> 8, rgb, 255);
}

static SDL_Texture *banner;
static SDL_Surface *landscape;
static Valley *animation;
static Uint64 bannerTick;

static void drawBanner(void) {
    Uint64 tick = SDL_GetTicks() / valleyFrameMS;
    if (animation && tick != bannerTick) {
        bannerTick = tick;
        valleyFrame(*animation, landscape->pixels, tick % valleyFrames);
        SDL_UpdateTexture(banner, NULL, animation, valleyWidth * 4);
    }
    SDL_RenderTexture(renderer, banner, NULL, &(SDL_FRect){0, 0, 480, 160});
}

// Packages carry their version in a small file. Other builds have none.
static const char *ownVersion(void) {
    static char version[24];
    if (version[0]) return version;
    char *path = assetPath("version.txt"), *text = path ? SDL_LoadFile(path, NULL) : NULL;
    char number[16] = "";
    if (text) SDL_sscanf(text, "%15[0-9.]", number);
    if (number[0]) SDL_snprintf(version, sizeof version, "v%s", number);
    else SDL_strlcpy(version, "dev build", sizeof version);
    SDL_free(text);
    SDL_free(path);
    return version;
}

// Before a restart into a new version there is time to read about it and to say no.
enum { restartSeconds = 10, noRestart = -1 };
static Uint64 restartAt; // Zero while nothing counts down.
static bool postponed;   // Until the app is opened again.

// The seconds left until a restart. Setting `restartAt` to zero starts over.
static int countdown(bool ready, Uint64 now) {
    if (!ready || postponed) {
        restartAt = 0;
        return noRestart;
    }
    if (!restartAt) restartAt = now + restartSeconds * 1000;
    return now < restartAt ? (int)((restartAt - now + 999) / 1000) : 0;
}

static const SDL_FRect notice = {12, 162, 456, 22};

static void drawNotice(int left) {
    char text[64], version[32] = "a new version";
#ifdef __APPLE__
    const char *coming;
    if (update_state(&coming) == updateReady) SDL_snprintf(version, sizeof version, "v%s", coming);
#endif
    SDL_snprintf(text, sizeof text, "Restarting into %s in %d s", version, left);
    ink(0x74ece4);
    SDL_RenderFillRect(renderer, &notice);
    ink(0x15122b);
    SDL_RenderDebugText(renderer, 20, 169, text);
    SDL_RenderDebugText(renderer, 356, 169, "Esc: Not now");
}

// In the banner's lower right corner: this version, and one on its way.
static void drawVersion(void) {
    char text[80], news[48] = "";
#ifdef __APPLE__
    const char *version;
    UpdateState update = update_state(&version);
    if (update == updateDownloading)
        SDL_snprintf(news, sizeof news, "Downloading v%s%-3.*s", version, (int)(SDL_GetTicks() / 400 % 4), "...");
    else if (update == updateReady)
        SDL_snprintf(news, sizeof news, resting && !postponed ? "v%s is ready" : "v%s opens next time", version);
    else if (update_done() && SDL_GetTicks() < 15000) SDL_strlcpy(news, "Updated", sizeof news);
#endif
    SDL_snprintf(text, sizeof text, "%s%s%s", ownVersion(), news[0] ? "  " : "", news);
    float width = 8.0f * SDL_strlen(text) + 10;
    ink(news[0] ? 0x74ece4 : 0x342958);
    SDL_RenderFillRect(renderer, &(SDL_FRect){474 - width, 141, width, 14});
    ink(news[0] ? 0x15122b : 0xddd5f6);
    SDL_RenderDebugText(renderer, 479 - width, 144, text);
}

static void beginMenu(void) {
    SDL_SetRenderLogicalPresentation(renderer, 480, 366, SDL_LOGICAL_PRESENTATION_LETTERBOX);
    char *path = assetPath("valley.bmp");
    SDL_Surface *image = path ? SDL_LoadBMP(path) : NULL;
    SDL_free(path);
    if (image) {
        bool animate = image->w == valleyWidth && image->h == valleyHeight;
#ifdef __APPLE__
        if (menu_reduce_motion()) animate = false;
#endif
        if (animate) landscape = SDL_ConvertSurface(image, SDL_PIXELFORMAT_ARGB8888);
        if (landscape && landscape->pitch == valleyWidth * 4) animation = SDL_malloc(sizeof(Valley));
        if (animation) {
            bannerTick = SDL_MAX_UINT64;
            banner = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,
                                       valleyWidth, valleyHeight);
        }
        if (!banner) {
            SDL_free(animation);
            animation = NULL;
            banner = SDL_CreateTextureFromSurface(renderer, image);
        }
        SDL_DestroySurface(image);
        SDL_SetTextureScaleMode(banner, SDL_SCALEMODE_NEAREST);
    }
}

static void endMenu(void) {
    SDL_free(animation);
    animation = NULL;
    SDL_DestroySurface(landscape);
    landscape = NULL;
    SDL_DestroyTexture(banner);
    banner = NULL;
    SDL_SetRenderLogicalPresentation(renderer, 0, 0, SDL_LOGICAL_PRESENTATION_DISABLED);
    clearInput();
    deadline = SDL_GetTicksNS();
}

// Negative results leave the current list.
enum { goBack = -1, pickedFile = -2 };
enum { visible = 9, top = 188, height = 17, footerTop = 342, buttonWidth = 92 };
static const struct { const char *label; SDL_Keycode key; } buttons[] = {
    {"Up", SDLK_UP}, {"Down", SDLK_DOWN}, {"Enter: Go", SDLK_RETURN}, {"O: Import", SDLK_O}, {"Esc: Back", SDLK_ESCAPE}
};

// Rows and footer buttons share the renderer's 480 by 366 coordinates.
static int menuHit(float x, float y, int first, int count) {
    if (x < 12 || x >= 468) return -1;
    if (y >= footerTop && y < footerTop + 19) {
        int offset = (int)(x - 12);
        return offset % buttonWidth < buttonWidth - 4 ? count + offset / buttonWidth : -1;
    }
    if (y < top || y >= top + visible * height) return -1;
    int offset = (int)(y - top);
    int row = first + offset / height;
    return offset % height < height - 2 && row < count ? row : -1;
}

static void settings(void);
static bool inSettings;

static int pickRow(const char *title, const char *const *rows, int count, int selected) {
    int hover = -1;
    int first = 0;
    while (!closing && !SDL_GetAtomicPointer(&chosen)) {
        int left = noRestart;
#ifdef __APPLE__
        // Restart into a new version, but only in front, and not in the middle of a click or a dialog.
        left = countdown(resting && (SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS) && !SDL_GetAtomicInt(&asking) &&
                         !SDL_GetMouseState(NULL, NULL) && update_waiting(), SDL_GetTicks());
        if (left == 0) {
            if (update_restart()) {
                closing = true;
                break;
            }
            postponed = true;
            left = noRestart;
        }
#endif
        first = SDL_clamp(first, selected - visible + 1, selected);
        ink(0x15122b);
        SDL_RenderClear(renderer);
        ink(0xffffff);
        if (banner) drawBanner();
        else SDL_RenderDebugText(renderer, 200, 76, "Ectoplasm");
        drawVersion();
        ink(0x74ece4);
        SDL_RenderDebugTextFormat(renderer, 18, 170, "%.43s", title);
        SDL_RenderDebugTextFormat(renderer, 382, 170, "%d / %d", selected + 1, count);
        if (left != noRestart) drawNotice(left);
        for (int i = first; i < count && i < first + visible; ++i) {
            int y = top + (i - first) * height;
            ink(i == selected ? 0x62459a : i == hover ? 0x45346d : 0x241e40);
            SDL_RenderFillRect(renderer, &(SDL_FRect){12, y, 456, height - 2});
            ink(i == selected ? 0xffffff : 0xddd5f6);
            SDL_RenderDebugTextFormat(renderer, 20, y + 4, "%s %.51s", i == selected ? ">" : " ", rows[i]);
        }
        // Home has nothing to go back to.
        for (int i = 0; i < (int)SDL_arraysize(buttons) - resting; ++i) {
            int x = 12 + i * buttonWidth;
            ink(hover == count + i ? 0x62459a : 0x342958);
            SDL_RenderFillRect(renderer, &(SDL_FRect){x, footerTop, buttonWidth - 4, 19});
            ink(0xddd5f6);
            SDL_RenderDebugText(renderer, x + 44 - 4 * SDL_strlen(buttons[i].label), footerTop + 5, buttons[i].label);
        }
        SDL_RenderPresent(renderer);
        SDL_Event e;
        if (!SDL_WaitEventTimeout(&e, animation ? valleyFrameMS : 200)) continue;
        SDL_Keycode key = 0;
        // Whoever is busy in the list gets the whole time again.
        if (e.type == SDL_EVENT_KEY_DOWN || e.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN || e.type == SDL_EVENT_MOUSE_WHEEL)
            restartAt = 0;
        if (e.type == SDL_EVENT_KEY_DOWN) {
            key = e.key.key;
            if (e.key.repeat && key != SDLK_UP && key != SDLK_DOWN) continue;
            if ((e.key.mod & COMMAND) && key == SDLK_Q) closing = true;
        } else if (e.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN) {
            switch (e.gbutton.button) {
                case SDL_GAMEPAD_BUTTON_DPAD_UP: key = SDLK_UP; break;
                case SDL_GAMEPAD_BUTTON_DPAD_DOWN: key = SDLK_DOWN; break;
                case SDL_GAMEPAD_BUTTON_SOUTH: key = SDLK_RETURN; break;
                case SDL_GAMEPAD_BUTTON_EAST: key = SDLK_ESCAPE; break;
            }
        } else if (e.type == SDL_EVENT_MOUSE_WHEEL) key = e.wheel.y > 0 ? SDLK_UP : SDLK_DOWN;
        else if (e.type == SDL_EVENT_MOUSE_MOTION || e.type == SDL_EVENT_MOUSE_BUTTON_DOWN) {
            bool click = e.type == SDL_EVENT_MOUSE_BUTTON_DOWN;
            if (click && e.button.button != SDL_BUTTON_LEFT) continue;
            if (!SDL_ConvertEventToRenderCoordinates(renderer, &e)) continue;
            hover = click ? menuHit(e.button.x, e.button.y, first, count)
                          : menuHit(e.motion.x, e.motion.y, first, count);
            if (click && left != noRestart && SDL_PointInRectFloat(&(SDL_FPoint){e.button.x, e.button.y}, &notice))
                key = SDLK_ESCAPE;
            if (click && hover >= 0) {
                if (hover < count) return hover;
                key = buttons[hover - count].key;
            }
        } else if (e.type == SDL_EVENT_WINDOW_MOUSE_LEAVE) {
            hover = -1;
        } else handle(&e);
#ifdef __APPLE__
        int command = menu_take();
        if (music && command == menuVolume) {
            SDL_SetAudioStreamGain(music, 0.25f * bar_gain());
            saveSettings();
        }
        if (music && command == menuMute) {
            if (SDL_AudioStreamDevicePaused(music)) SDL_ResumeAudioStreamDevice(music);
            else SDL_PauseAudioStreamDevice(music);
        }
        if (command == menuOpen) key = SDLK_O;
        if (command == menuConsoleLine) changeLines(1);
        if (command == menuDeviceLine) changeLines(2);
        if (command == menuBehind) changeBehind();
        if (command == menuSettings && !inSettings) {
            settings();
            continue;
        }
#endif
        if (left != noRestart && key == SDLK_ESCAPE) {
            postponed = true;
            continue;
        }
        switch (key) {
            case SDLK_UP: selected = (selected + count - 1) % count; break;
            case SDLK_DOWN: selected = (selected + 1) % count; break;
            case SDLK_PAGEUP: selected = SDL_max(0, selected - visible); break;
            case SDLK_PAGEDOWN: selected = SDL_min(count - 1, selected + visible); break;
            case SDLK_RETURN: case SDLK_KP_ENTER: return selected;
            case SDLK_ESCAPE:
                if (resting) break; // Escape never closes the app.
                return goBack;
            case SDLK_O: openDialog(); break;
        }
    }
    return closing ? goBack : pickedFile;
}

static void controllers(void) {
    int system = 0;
    for (;;) {
        system = pickRow("Settings / Controller", systemNames, SystemCount, system);
        if (system < 0) return;
        Layout edited = loadLayout(system);
        int row = 0;
        for (;;) {
            char labels[16][40];
            const char *rows[18];
            for (int i = 0; i < 16; ++i) {
                SDL_snprintf(labels[i], sizeof labels[i], "%-12s ->  %s", buttonNames[i], buttonNames[edited.input[i]]);
                rows[i] = labels[i];
            }
            rows[16] = "Restore defaults";
            rows[17] = "Back";
            row = pickRow(systemNames[system], rows, 18, row);
            if (row < 0 || row == 17) break;
            if (row == 16) edited = standardLayout;
            else {
                int input = pickRow("Map to input (swaps assignments)", buttonNames, 16, edited.input[row]);
                if (input < 0) continue;
                assignButton(&edited, row, input);
            }
            char *path = layoutPath(system);
            if (!path || !SDL_SaveFile(path, &edited, sizeof edited))
                SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "Settings", "Could not save controller settings.", window);
            SDL_free(path);
            if (system == activeSystem) layout = edited;
        }
    }
}

#ifdef __APPLE__
#define COMPUTER "Mac"
#else
#define COMPUTER "Computer"
#endif
enum { controllerRow, consoleRow, computerRow, behindRow, settingCount };
static const char *settingRows[settingCount] = {"Controller"};

// Menus and shortcuts can change these while they are on the screen.
static void nameSettings(void) {
    settingRows[consoleRow] = lines & 1 ? "Console performance: On" : "Console performance: Off";
    settingRows[computerRow] = lines & 2 ? COMPUTER " performance: On" : COMPUTER " performance: Off";
    settingRows[behindRow] = playsBehind ? "Keep playing in background: On" : "Keep playing in background: Off";
}

static void settings(void) {
    bool rested = resting;
    resting = false;
    inSettings = true;
    nameSettings();
    int row = 0;
    while ((row = pickRow("Settings", settingRows, settingCount, row)) >= 0) {
        if (row == controllerRow) controllers();
        else if (row == consoleRow) changeLines(1);
        else if (row == computerRow) changeLines(2);
        else changeBehind();
    }
    inSettings = false;
    resting = rested;
}

// The games of one system, or with -1 those played before.
static void pickGame(const char *title, Game *list, int count, int system, const char *focus) {
    const char **rows = SDL_calloc(count + 1, sizeof *rows);
    const Game **found = SDL_calloc(count + 1, sizeof *found);
    int matches = 0, selected = 0;
    if (count) SDL_qsort(list, count, sizeof *list, system < 0 ? newest : alphabetical);
    for (int i = 0; rows && found && i < count; ++i) {
        if (system < 0 ? !list[i].played : list[i].system != system) continue;
        if (focus && !SDL_strcmp(SDL_strrchr(list[i].path, '/') + 1, focus)) selected = matches;
        found[matches] = &list[i];
        rows[matches++] = list[i].title;
    }
    if (!matches) {
        const char *empty[] = {"No games yet. Back to library"};
        pickRow(title, empty, 1, 0);
    } else {
        int row = pickRow(title, rows, matches, selected);
        if (row >= 0) choose(found[row]->path);
    }
    SDL_free(rows);
    SDL_free(found);
}

// Systems first, then the games of one. `focus` names a game to begin at.
static void pickSystem(Game *list, int count, const char *focus) {
    int system = focus ? cartridgeSystem(focus) : 0;
    while (!closing && !SDL_GetAtomicPointer(&chosen)) {
        if (!focus) system = pickRow("Library", systemNames, SystemCount, system);
        if (system < 0) return;
        pickGame(systemNames[system], list, count, system, focus);
        focus = NULL;
    }
}

static void browse(bool inSetup, const char *focusGame) {
    beginMenu();
    if (inSetup) settings();
    else {
        int total = 0, count = 0;
        char **names = SDL_GlobDirectory(games, "*", 0, &total);
        Game *list = SDL_calloc(total + 1, sizeof *list);
        for (int i = 0; i < total && list; ++i) {
            int system = cartridgeSystem(names[i]);
            if (system < 0 || names[i][0] == '.') continue;
            char *path = NULL;
            SDL_PathInfo info;
            if (SDL_asprintf(&path, "%s/%s", games, names[i]) < 0) continue;
            if (!SDL_GetPathInfo(path, &info) || info.type != SDL_PATHTYPE_FILE) {
                SDL_free(path);
                continue;
            }
            list[count++] = (Game){path, gameTitle(path), system, system == Nintendo3DS ? written(path, "sav") : lastPlayed(path)};
        }
        SDL_free(names);
        enum { recentRow, libraryRow, importRow, settingsRow, musicRow };
        const char *home[] = {"Recently Played", "Library", "Import cartridge...", "Settings", NULL};
        int section = count ? recentRow : importRow;
        if (focusGame) section = libraryRow;
        while (!closing && !SDL_GetAtomicPointer(&chosen)) {
            home[musicRow] = musicEnabled ? "Home music: On" : "Home music: Off";
            resting = starting && !focusGame;
            if (!focusGame) section = pickRow(starting ? "Home" : "Games", home, musicRow + starting, section);
            resting = false;
            if (section < 0) break;
            if (section == recentRow) pickGame(home[section], list, count, -1, NULL);
            else if (section == libraryRow) pickSystem(list, count, focusGame);
            else if (section == importRow) openDialog();
            else if (section == settingsRow) settings();
            else {
                musicEnabled = !musicEnabled;
                if (musicEnabled) startMusic();
                else stopMusic();
                saveSettings();
            }
            focusGame = NULL;
        }
        for (int i = 0; i < count; ++i) {
            SDL_free(list[i].path);
            SDL_free(list[i].title);
        }
        SDL_free(list);
    }
    endMenu();
}

// Ask before handing the selection to Blood, so Back leaves the current game intact.
static bool startOver;
static bool confirmGame(void) {
    Selection *item = SDL_SetAtomicPointer(&chosen, NULL);
    if (!item) return false;
    if (item->importing && cartridgeSystem(item->path) < 0) {
        SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "Import", "Choose a supported cartridge file.", window);
        SDL_free(item);
        return false;
    }
    const char *path = item->path;
    startOver = false;
    if (!item->importing && lastPlayed(path)) {
        const char *options[] = {"Continue where you left off", "Power On (keep battery save)", "Cancel"};
        beginMenu();
        char *name = gameTitle(path);
        int answer = pickRow(name ? name : path, options, 3, 0);
        SDL_free(name);
        endMenu();
        if (answer < 0 || answer == 2) {
            SDL_free(item);
            return false;
        }
        startOver = answer == 1;
    }
    confirmed = item;
    return true;
}

uint64_t gba_window_importing(void) {
    return confirmed && confirmed->importing;
}

uint64_t gba_window_library(const uint8_t *name, size_t length) {
    if (!gba_window_open(240, 183, 1, 60, 0)) return 2;
    SDL_SetWindowTitle(window, "Ectoplasm Library");
    starting = true;
    startMusic();
    char *focus = length ? SDL_strndup((const char *)name, length) : NULL;
    do {
        browse(false, focus);
        SDL_free(focus);
        focus = NULL;
        if (!SDL_GetAtomicPointer(&chosen)) break;
    } while (!closing && !confirmGame());
    starting = false;
    stopMusic();
    bool picked = !closing && confirmed;
    gba_window_close();
    return picked;
}
