#pragma once
#include <stddef.h>
#include <stdint.h>

// The windows for pairing and for the question whether to go on from another
// device. None of them stops the player's loop. Main thread only.
void devices_pairing(const char *code);              // Show this device's code. Empty closes the panel.
void devices_ask(void *window, const char *question); // A sheet on the player's window.
void devices_end(void *window);                      // The window closes, so take the sheet away.
uint64_t devices_take(void);                         // Answers since the last call, as status bits.
size_t devices_code(uint8_t *out, size_t capacity);  // A code that was entered, once.
