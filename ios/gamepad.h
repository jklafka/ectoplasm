#pragma once
#include <stdint.h>

void gamepad_read(uint64_t *bits); // Add the held buttons to a 256-bit set.
