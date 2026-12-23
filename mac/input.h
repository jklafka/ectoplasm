#pragma once
#import <AppKit/AppKit.h>

void input_begin(void);          // Start a frame and forget earlier taps.
bool input_key(NSEvent *event);  // Returns true for Command-Q and Command-W.
void input_end(void);            // Sample modifier keys and the gamepad.
void input_clear(void);
