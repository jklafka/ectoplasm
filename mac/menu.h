#pragma once
#include <stdbool.h>

typedef enum { menuNothing, menuOpen, menuShape, menuPair, menuForget } MenuCommand;

// Add the menus once SDL has a window. `shape` tells whether pixels have
// television shape, and is null for a console without one. The Games menu
// lists the cartridges in `folder` and hands the chosen path to `play`. An
// empty path is the built-in game.
void menu_open(bool (*shape)(void), const char *folder, void (*play)(const char *path));
MenuCommand menu_take(void); // The command chosen since the last call.
