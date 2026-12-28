#pragma once
#include <stdbool.h>

// Look for a newer release in the background, now and every few hours, and put
// it in place of this app.
void update_start(void);
// What the last look is doing. `updateReady` means that a newer version is in
// place and opens the next time. Both name that version. Costs nothing to ask.
typedef enum { updateNone, updateDownloading, updateReady } UpdateState;
UpdateState update_state(const char **version);
// Say the same in the title of this NSWindow.
void update_show(void *window);
// True once a newer version is in place and will open when this app has quit.
// Call it only while quitting would lose nothing, and then quit.
bool update_restart(void);
