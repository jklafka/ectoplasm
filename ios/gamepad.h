#pragma once
#include <stdint.h>

void gamepad_read(uint64_t *bits); // Add the held buttons to a 256-bit set.

#include "../native/controller.h"
void gamepad_select(const char *path);
Layout gamepad_layout(int system);
void gamepad_save(int system, Layout layout);
