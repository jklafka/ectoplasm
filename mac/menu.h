#pragma once
#include <stdbool.h>

typedef enum {
    menuNothing, menuSettings, menuLibrary, menuOpen, menuShape, menuPair, menuForget, menuPause, menuMute, menuVolume, menuUndo,
    menuSave = 32, // Plus the number of a slot.
    menuLoad = 64, // The same.
    menuLimit = 96, // Plus the choice, as in src/limits.blood.
} MenuCommand;

// Add the menus once SDL has a window. `shape` tells whether pixels have
// television shape, and is null for a console without one. The Games menu
// lists the cartridges in `folder` and hands the chosen path to `play`. An
// empty path is the built-in game.
void menu_open(bool (*shape)(void), const char *folder, void (*play)(const char *path));
bool menu_reduce_motion(void);
void menu_game(const char *path); // The cartridge being played, whose save states are listed. Empty for none.
MenuCommand menu_take(void); // The command chosen since the last call.
