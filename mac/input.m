// Host keys and gamepads as one 256-bit set. Blood maps the bits to actions.
// Input numbers match the names in src/controls.blood.
#import "gamepad.h"
#import "input.h"
#import <Carbon/Carbon.h> // Key code constants only.

enum { up = 128, down, left, right, enter, tab, space, backspace, escape,
       shift, control, option, f1, banks = 4 };

static uint8_t pressed[256]; // Input number for each held hardware key.
static uint64_t taps[banks], current[banks];

static void set(uint64_t *bits, unsigned code) { bits[code / 64] |= 1ULL << (code % 64); }

static unsigned keyCode(NSEvent *event) {
    // Named keys have the same hardware code on every keyboard layout.
    static const uint8_t function[] = {kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
        kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12};
    switch (event.keyCode) {
        case kVK_UpArrow: return up;
        case kVK_DownArrow: return down;
        case kVK_LeftArrow: return left;
        case kVK_RightArrow: return right;
        case kVK_Return: case kVK_ANSI_KeypadEnter: return enter;
        case kVK_Tab: return tab;
        case kVK_Space: return space;
        case kVK_Delete: return backspace;
        case kVK_Escape: return escape;
    }
    for (unsigned i = 0; i < sizeof function; ++i)
        if (event.keyCode == function[i]) return f1 + i;
    // Others follow the layout. Ignore modifiers, so that holding Shift for
    // Select leaves the other keys alone.
    NSString *text = [event charactersByApplyingModifiers:0].lowercaseString;
    if (text.length != 1) return 0;
    unichar c = [text characterAtIndex:0];
    return c > 32 && c < 127 ? c : 0;
}

void input_begin(void) { memset(taps, 0, sizeof taps); }

void input_clear(void) {
    memset(pressed, 0, sizeof pressed);
    memset(taps, 0, sizeof taps);
    memset(current, 0, sizeof current);
}

void input_key(NSEvent *event) {
    // Release by hardware key, since the character may have changed meanwhile.
    uint8_t *slot = &pressed[event.keyCode & 255];
    if (event.type == NSEventTypeKeyUp) {
        *slot = 0;
        return;
    }
    unsigned code = keyCode(event);
    if (!code || event.isARepeat || (event.modifierFlags & NSEventModifierFlagCommand)) return;
    *slot = code;
    set(taps, code); // Keep taps shorter than a frame.
}

void input_end(void) {
    memcpy(current, taps, sizeof current);
    for (unsigned i = 0; i < 256; ++i)
        if (pressed[i]) set(current, pressed[i]);
    NSEventModifierFlags flags = NSEvent.modifierFlags;
    if (flags & NSEventModifierFlagShift) set(current, shift);
    if (flags & NSEventModifierFlagControl) set(current, control);
    if (flags & NSEventModifierFlagOption) set(current, option);
    gamepad_read(current);
}

uint64_t gba_input_bank(uint64_t bank) { return bank < banks ? current[bank] : 0; }
