#include <stddef.h>
#include <stdint.h>

// Windows supports local play. The optional reference and LAN backends use POSIX.
uint64_t gba_reference_open(const uint8_t *path, size_t len, const uint8_t *rom, size_t size) { return 0; }
uint64_t gba_reference_frame(uint64_t mask, uint16_t *out, size_t count) { return 0; }
void gba_reference_close(void) {}
void gba_window_net_stop(void) {}
uint64_t gba_window_net_start(void) { return 0; }
void gba_window_net_name(const uint8_t *name, size_t length) {}
uint64_t gba_window_net_found(uint8_t *out, size_t capacity) { return 0; }
uint64_t gba_window_net_accept(void) { return 0; }
uint64_t gba_window_net_connect(const uint8_t *address, size_t length, uint64_t port) { return 0; }
uint64_t gba_window_net_receive(uint64_t connection, uint8_t *out, size_t capacity) { return 0; }
uint64_t gba_window_net_send(uint64_t connection, const uint8_t *bytes, size_t length) { return 0; }
void gba_window_net_close(uint64_t connection) {}
uint64_t gba_window_device(uint8_t *out, size_t capacity) { return 0; }
