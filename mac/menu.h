#pragma once
#include <stdbool.h>

typedef enum { menuNothing, menuOpen, menuShape } MenuCommand;

// Add the menus once SDL has a window. `shape` tells whether pixels have
// television shape, and is null for a console without one.
void menu_open(bool (*shape)(void));
MenuCommand menu_take(void); // The command chosen since the last call.
