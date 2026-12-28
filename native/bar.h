// The see-through bar at the bottom of the window, shared by every player.
// Positions are in points from the bottom left corner of the window.
#pragma once
#include <stdbool.h>
#include <stdint.h>

enum { barHeight = 17 }; // Rows in the picture of the bar.

typedef struct {
    const uint8_t *pixels; // RGBA, right for straight and premultiplied alpha.
    int width;             // Columns. There are barHeight rows.
    double unit;           // Points for each dot.
    double opacity;        // Zero while hidden.
} BarPicture;

// Report the pointer once per frame. While a light gun is in use only the
// bottom of the window brings the bar up. Time is in seconds.
void bar_pointer(double x, double y, double width, bool inside, bool aiming, double now);
bool bar_press(double x, double y); // True when the bar takes the click.
void bar_release(void);
bool bar_held(void);
void bar_hide(void);
uint64_t bar_commands(void);        // Clicks since the last call, as status bits for the player.
BarPicture bar_picture(double width);

double bar_volume(void);            // Zero to one, as the slider shows it.
void bar_set_volume(double volume);
bool bar_paused(void);              // What the player reported last.
bool bar_muted(void);
int bar_slot(void);                 // The save state slot in use.
int bar_limit(void);                // The frame limit: 0 automatic, 1 none, 2 for 30 and 3 for 20 a second.
float bar_gain(void);               // The same as a factor for the sound.
