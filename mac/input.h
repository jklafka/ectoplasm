#pragma once
#import <AppKit/AppKit.h>

void input_begin(void);          // Start a frame and forget earlier taps.
void input_key(NSEvent *event);  // Command shortcuts belong to the menu.
void input_end(void);            // Sample modifier keys and the gamepad.
void input_clear(void);
