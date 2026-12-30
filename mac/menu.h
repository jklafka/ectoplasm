#pragma once
#include <stdbool.h>

typedef enum {
    menuNothing, menuConsoleLine, menuDeviceLine, menuSettings, menuLibrary, menuHome, menuOpen, menuShape, menuPair, menuForget, menuPause, menuMute, menuVolume, menuUndo, menuBehind,
    menuSave = 32, // Plus the number of a slot.
    menuLoad = 64, // The same.
    menuLimit = 96, // Plus the choice, as in src/limits.blood.
} MenuCommand;

// Add the menus once SDL has a window. `shape` tells whether pixels have
// television shape, and is null for a console without one. The Games menu
// lists the cartridges in `folder` and hands the chosen path to `play`.
void menu_open(bool (*shape)(void), const char *folder, void (*play)(const char *path));
bool menu_reduce_motion(void);
void menu_game(const char *path); // The cartridge being played, whose save states are listed. Empty for none.
void menu_lines(int shown);        // Which lines of the performance bar show: 1 the console, 2 the computer.
void menu_behind(bool on);         // Whether games go on while another app is in front.
void menu_awake(bool on);          // Keep macOS from slowing this app down behind others.
bool menu_in_front(void);          // Whether this is the app in use.
int menu_heat(void);               // How hot the Mac is, from 0 to 3.
MenuCommand menu_take(void); // The command chosen since the last call.
