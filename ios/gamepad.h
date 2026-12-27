#pragma once
#include <stdbool.h>
#include <stdint.h>

void gamepad_read(uint64_t *bits, bool ownStick); // Add the held buttons to a 256-bit set.
uint64_t gamepad_stick(void);     // The first left stick, 16 bits each for X and Y.

#include "../native/controller.h"
void gamepad_select(const char *path);
Layout gamepad_layout(int system);
void gamepad_save(int system, Layout layout);
