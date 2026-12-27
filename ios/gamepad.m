// Gamepads for iOS. They fill the last 64 of the 256 input bits.
// The order matches the names in src/controls.blood.
#import "gamepad.h"
#import <GameController/GameController.h>

// The emulator reads a snapshot while UIKit edits the saved profile.
static Layout active;
static int selected;

static NSString *layoutKey(int system) {
    return [NSString stringWithFormat:@"Controller-%d", system];
}

Layout gamepad_layout(int system) {
    NSData *data = [NSUserDefaults.standardUserDefaults dataForKey:layoutKey(system)];
    return readLayout(data.bytes, data.length);
}

void gamepad_select(const char *path) {
    @synchronized (GCController.class) {
        selected = cartridgeSystem(path);
        if (selected < 0) selected = Advance;
        active = gamepad_layout(selected);
    }
}

void gamepad_save(int system, Layout layout) {
    @synchronized (GCController.class) {
        [NSUserDefaults.standardUserDefaults setObject:[NSData dataWithBytes:&layout length:sizeof layout] forKey:layoutKey(system)];
        if (system == selected) active = layout;
    }
}

// One gamepad is always the first. With several, keep the order they came in,
// so that players do not trade places.
static GCController *controller(unsigned index) {
    NSMutableArray<GCController *> *found = [NSMutableArray array];
    for (GCController *c in GCController.controllers)
        if (c.extendedGamepad) [found addObject:c];
    if (found.count < 2) return index ? nil : GCController.current;
    return found[index];
}

static void readPad(uint64_t *bits, unsigned index, Layout layout, bool ownStick) {
    GCExtendedGamepad *g = controller(index).extendedGamepad;
    if (!g) return;
    GCControllerDirectionPad *stick = g.leftThumbstick;
    const float edge = ownStick ? 2 : 0.5; // Some consoles read the stick by itself.
    const bool state[] = {
        g.buttonA.pressed, g.buttonB.pressed, g.buttonX.pressed, g.buttonY.pressed,
        g.leftShoulder.pressed, g.rightShoulder.pressed, g.leftTrigger.pressed, g.rightTrigger.pressed,
        g.leftThumbstickButton.pressed, g.rightThumbstickButton.pressed,
        g.buttonMenu.pressed, g.buttonOptions.pressed,
        g.dpad.up.pressed || stick.yAxis.value > edge, g.dpad.down.pressed || stick.yAxis.value < -edge,
        g.dpad.left.pressed || stick.xAxis.value < -edge, g.dpad.right.pressed || stick.xAxis.value > edge,
    };
    for (unsigned i = 0; i < sizeof state / sizeof *state; ++i)
        if (state[i]) bits[3] |= 1ULL << (index * 16 + layout.input[i]);
}

uint64_t gamepad_stick(void) {
    GCControllerDirectionPad *stick = controller(0).extendedGamepad.leftThumbstick;
    int x = stick.xAxis.value * 32767, y = stick.yAxis.value * 32767;
    if (abs(x) < 4000 && abs(y) < 4000) return 0; // At rest. The touch controls count then.
    return (uint64_t)(uint16_t)x | (uint64_t)(uint16_t)y << 16;
}

void gamepad_read(uint64_t *bits, bool ownStick) {
    Layout layout;
    @synchronized (GCController.class) { layout = active; }
    readPad(bits, 0, layout, ownStick);
    readPad(bits, 1, layout, ownStick);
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
