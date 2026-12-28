// What the player costs the computer or phone it runs on.
#pragma once
#include <stdbool.h>
#include <stddef.h>

// One line for the performance bar. Call it about once a second. `battery` is
// in percent or -1 without one, and `heat` counts from 0 to 3, or -1 when unknown.
void device_text(char *out, size_t size, double now, int battery, bool plugged, int heat);

// Percent of a full battery used in an hour, or 0 while that is not known yet.
// Levels come in steps, so it counts from one step to a later one.
double battery_drain(double now, int battery, bool plugged);
