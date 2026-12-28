#include "bar.h"

enum { columns = 1024, margin = 6, slider = 32, top = 5, rows = 7 };
enum part { nothing, pauseButton, saveButton, loadButton, homeButton, speaker, volumeSlider, parts };

static uint8_t picture[columns * barHeight * 4];
static double volume = 1, shownUntil, clock, lastX, lastY;
static int across = columns;  // Columns in use.
static double unit = 2;
static enum part over, held;
static bool near;             // The pointer is on the bar.
static uint64_t commands;
static bool paused, muted;
static int slot = 1, limit;

static const char *const playIcon[rows] = {"#......", "###....", "#####..", "#######", "#####..", "###....", "#......"};
static const char *const pauseIcon[rows] = {"##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##"};
static const char *const soundIcon[rows] = {"...#....", "..##..#.", "####...#", "####...#", "####...#", "..##..#.", "...#...."};
static const char *const quietIcon[rows] = {"...#....", "..##....", "####.#.#", "####..#.", "####.#.#", "..##....", "...#...."};
static const char *const house[rows] = {
    "....#....", "...###...", "..#####..", ".#######.", "#########", ".##...##.", ".##...##."};
static const char *const saveWord[rows] = {
    ".####..###..#...#.#####", "#.....#...#.#...#.#....", "#.....#...#.#...#.#....", ".###..#####.#...#.####.",
    "....#.#...#.#...#.#....", "....#.#...#..#.#..#....", "####..#...#...#...#####"};
static const char *const loadWord[rows] = {
    "#......###...###..####.", "#.....#...#.#...#.#...#", "#.....#...#.#...#.#...#", "#.....#...#.#####.#...#",
    "#.....#...#.#...#.#...#", "#.....#...#.#...#.#...#", "#####..###..#...#.####."};

// The player reports what the buttons should show. Bit 0 is paused, 1 muted
// bits 4 to 7 are the save state slot and 8 to 10 the frame limit.
void gba_window_state(uint64_t state) {
    paused = state & 1;
    muted = state & 2;
    slot = state >> 4 & 15;
    limit = state >> 8 & 7;
}

static void extent(enum part part, int *from, int *size) {
    switch (part) {
        case pauseButton: *from = margin; *size = 7; break;
        case saveButton: *from = 22; *size = 23; break;
        case loadButton: *from = 54; *size = 23; break;
        case homeButton: *from = 86; *size = 9; break;
        case speaker: *from = across - margin - slider - 14; *size = 8; break;
        default: *from = across - margin - slider; *size = slider; break;
    }
}

static void measure(double width) {
    unit = width < 320 ? 1 : 2;
    across = (int)(width / unit + 0.999);
    if (across > columns) {
        across = columns;
        unit = width / columns;
    }
    if (across < 1) across = 1;
}

static enum part find(double x, double y) {
    if (y < 0 || y >= barHeight * unit) return nothing;
    for (enum part part = pauseButton; part < parts; ++part) {
        int from, size;
        extent(part, &from, &size);
        if (x >= (from - 4) * unit && x < (from + size + 4) * unit) return part;
    }
    return nothing;
}

static void slide(double x) {
    volume = (x / unit - (across - margin - slider)) / slider;
    if (volume < 0) volume = 0;
    if (volume > 1) volume = 1;
}

void bar_pointer(double x, double y, double width, bool inside, bool aiming, double now) {
    measure(width);
    clock = now;
    near = inside && y >= 0 && y < barHeight * unit;
    bool moved = x != lastX || y != lastY;
    lastX = x;
    lastY = y;
    over = inside ? find(x, y) : nothing;
    if (held == volumeSlider) slide(x);
    if (held || near || (inside && moved && !aiming)) shownUntil = now + 2;
}

bool bar_press(double x, double y) {
    if (clock >= shownUntil || y < 0 || y >= barHeight * unit) return false;
    held = find(x, y);
    if (held == volumeSlider) {
        slide(x);
        if (muted) commands |= 1 << 11;
    }
    return true;
}

void bar_release(void) {
    if (held && held == over) {
        if (held == pauseButton) commands |= 1 << 8;
        if (held == saveButton) commands |= 1 << 9;
        if (held == loadButton) commands |= 1 << 10;
        if (held == homeButton) commands |= 4; // Switch games without choosing a replacement.
        if (held == speaker) commands |= 1 << 11;
    }
    held = nothing;
}

bool bar_held(void) { return held; }

void bar_hide(void) {
    shownUntil = 0;
    held = over = nothing;
    commands = 0;
}

uint64_t bar_commands(void) {
    uint64_t result = commands;
    commands = 0;
    return result;
}

bool bar_paused(void) { return paused; }
bool bar_muted(void) { return muted; }
int bar_slot(void) { return slot; }
int bar_limit(void) { return limit; }
double bar_volume(void) { return volume; }
void bar_set_volume(double value) { volume = value < 0 ? 0 : value > 1 ? 1 : value; }
// Loudness is heard by ratio, so a square spreads it evenly over the slider.
float bar_gain(void) { return (float)(volume * volume); }

static void fill(int x, int y, int width, int height, uint8_t shade, uint8_t alpha) {
    for (int row = y; row < y + height; ++row)
        for (int column = x < 0 ? 0 : x; column < x + width && column < across; ++column) {
            uint8_t *dot = picture + (row * across + column) * 4;
            dot[0] = dot[1] = dot[2] = shade;
            dot[3] = alpha;
        }
}

static void icon(const char *const art[rows], enum part part) {
    int from, size;
    extent(part, &from, &size);
    if (over == part) fill(from - 4, 2, size + 8, barHeight - 4, 80, 255);
    for (int y = 0; y < rows; ++y)
        for (int x = 0; x < size; ++x)
            if (art[y][x] == '#') fill(from + x, top + y, 1, 1, 255, 255);
}

BarPicture bar_picture(double width) {
    measure(width);
    double left = (shownUntil - clock) * 4; // Fade for a quarter of a second.
    BarPicture result = {picture, across, unit, left < 0 ? 0 : left > 1 ? 1 : left};
    if (result.opacity == 0) return result;
    fill(0, 0, across, barHeight, 0, 130);
    icon(paused ? playIcon : pauseIcon, pauseButton);
    icon(saveWord, saveButton);
    icon(loadWord, loadButton);
    icon(house, homeButton);
    icon(muted || volume == 0 ? quietIcon : soundIcon, speaker);
    int from, size;
    extent(volumeSlider, &from, &size);
    int level = muted ? 0 : (int)(volume * size + 0.5);
    fill(from, top + 2, size, 3, 120, 255);
    fill(from, top + 2, level, 3, 255, 255);
    fill(from + (level > size - 2 ? size - 2 : level), top, 2, rows, 255, 255);
    return result;
}
