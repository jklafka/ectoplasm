#pragma once
#include <stdbool.h>

// Look for a newer release in the background, now and every few hours, and put
// it in place of this app.
void update_start(void);
// True once a newer version is in place and will open when this app has quit.
// Call it only while quitting would lose nothing, and then quit.
bool update_restart(void);
