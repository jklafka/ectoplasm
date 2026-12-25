// Gamepads for macOS and iOS. They fill the last 64 of the 256 input bits.
// The order matches the names in src/controls.blood.
#import "gamepad.h"
#import <GameController/GameController.h>

// One gamepad is always the first. With several, keep the order they came in,
// so that players do not trade places.
static GCController *controller(unsigned index) {
    NSMutableArray<GCController *> *found = [NSMutableArray array];
    for (GCController *c in GCController.controllers)
        if (c.extendedGamepad) [found addObject:c];
    if (found.count < 2) return index ? nil : GCController.current;
    return found[index];
}

static void readPad(uint64_t *bits, unsigned index) {
    GCExtendedGamepad *g = controller(index).extendedGamepad;
    if (!g) return;
    GCControllerDirectionPad *stick = g.leftThumbstick;
    const float edge = 0.5;
    const bool state[] = {
        g.buttonA.pressed, g.buttonB.pressed, g.buttonX.pressed, g.buttonY.pressed,
        g.leftShoulder.pressed, g.rightShoulder.pressed, g.leftTrigger.pressed, g.rightTrigger.pressed,
        g.leftThumbstickButton.pressed, g.rightThumbstickButton.pressed,
        g.buttonMenu.pressed, g.buttonOptions.pressed,
        g.dpad.up.pressed || stick.yAxis.value > edge, g.dpad.down.pressed || stick.yAxis.value < -edge,
        g.dpad.left.pressed || stick.xAxis.value < -edge, g.dpad.right.pressed || stick.xAxis.value > edge,
    };
    for (unsigned i = 0; i < sizeof state / sizeof *state; ++i)
        if (state[i]) bits[3] |= 1ULL << (index * 16 + i);
}

void gamepad_read(uint64_t *bits) {
    readPad(bits, 0);
    readPad(bits, 1);
}

// The first player's controller, or an empty name.
uint64_t gba_input_controller(uint8_t *out, size_t capacity) {
    @autoreleasepool {
        NSString *name = controller(0).vendorName;
        NSUInteger used = 0;
        [name getBytes:out maxLength:capacity usedLength:&used encoding:NSUTF8StringEncoding
            options:0 range:NSMakeRange(0, name.length) remainingRange:NULL];
        return used;
    }
}
