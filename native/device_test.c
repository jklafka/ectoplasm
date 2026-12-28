#include "device.h"
#include <assert.h>
#include <string.h>

int main(void) {
    // The first step may have begun long before, so two are needed.
    assert(battery_drain(100, 80, false) == 0);
    assert(battery_drain(130, 79, false) == 0);
    assert(battery_drain(400, 79, false) == 0);
    assert(battery_drain(490, 78, false) == 10);
    assert(battery_drain(500, 78, false) == 10);
    assert(battery_drain(850, 76, false) == 15);
    // Charging starts over.
    assert(battery_drain(900, 76, true) == 0);
    assert(battery_drain(910, 76, false) == 0);
    assert(battery_drain(920, 75, false) == 0);
    assert(battery_drain(930, -1, false) == 0);
    char text[160];
    device_text(text, sizeof text, 1000, 42, true, 2);
    assert(strstr(text, "RAM") && strstr(text, "Heat hot") && strstr(text, "Battery 42% plugged in"));
    device_text(text, sizeof text, 1001, -1, false, -1);
    assert(!strstr(text, "Heat") && !strstr(text, "Battery"));
    return 0;
}
