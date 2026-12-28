// Runs the emulator on its own thread and gives it the functions that
// src/player.blood declares. UIKit stays on the main thread.
// No cartridge or emulated hardware state lives here.
#import "host.h"
#import "gamepad.h"
#include "../native/bar.h"
#import <QuartzCore/QuartzCore.h>
#include <pthread.h>

// From the Blood library.
extern uint8_t gba_player_run(const uint8_t *path, size_t length, const uint8_t *games, size_t games_length,
                              uint64_t history);
extern uint8_t gba_player_speed(const uint8_t *path, size_t length);
extern int32_t blood_last_trap_code(void);
extern const char *blood_last_trap_msg(void);

int64_t sound_waiting(void); // In sound.m.
extern void sound_rest(int samples);
void gba_window_stop_audio(void);

enum { quit = 1, unfocused = 2, another = 4, save = 8, carryOn = 16, banks = 4 };

static id<HostScreen> screen; // Main thread only.

// The lock guards everything from here to the emulator's own variables.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t changed = PTHREAD_COND_INITIALIZER;
static uint64_t held[banks], taps[banks];
static double stickX, stickY;
static uint64_t touching, touched;     // Bit 32 tells a touch from none.
static BOOL speedShown;
static int drawing;
static BOOL paused, hidden, opened, skipResume;
static uint64_t answers;      // Status bits to hand over once.
static NSString *entered;     // A pairing code.
static BOOL sending;          // A game is on its way to another device.
static double hiddenSince;
static void (^whenSaved)(void);
static NSString *playing = @"", *before = @"", *next; // Next is nil when no change was asked for.
static CGImageRef picture;             // The newest one, until the screen takes it.

// Only the emulator's thread uses these.
static uint64_t current[banks];
static double deadline, frameTime;
static size_t pictureWidth, pictureHeight;
static int pictureShape, soundRest = 2048;
static uint64_t currentTouch, currentStick;
static NSString *broken; // Do not carry on where this game stopped working.

static NSString *text(const uint8_t *bytes, size_t length) {
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] ?: @"";
}

static void onScreen(void (^work)(void)) { dispatch_async(dispatch_get_main_queue(), work); }

static void report(NSString *title, NSString *message) { onScreen(^{ [screen tell:title message:message]; }); }

static void *run(void *first) {
    pthread_setname_np("emulator");
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
    NSString *path = CFBridgingRelease(first);
    for (;;) {
        @autoreleasepool {
            pthread_mutex_lock(&lock);
            playing = path;
            pthread_mutex_unlock(&lock);
            NSData *name = [path dataUsingEncoding:NSUTF8StringEncoding];
            NSData *games = [Library.folder dataUsingEncoding:NSUTF8StringEncoding];
            uint8_t code = gba_player_run(name.bytes ?: (const void *)"", name.length, games.bytes, games.length, 64 << 20);
            BOOL failed = code || blood_last_trap_code();
            if (failed) {
                NSLog(@"The player ended with code %d. %s", code, blood_last_trap_msg() ?: "");
                broken = host_game();
                NSString *why = code == 1 ? @"The game did something Ectoplasm cannot do yet. It will start from the beginning next time."
                    : code == 2 ? @"The cartridge or its save file does not have the expected size."
                    : code == 3 ? @"A file could not be read or written." : @"Ectoplasm ran into a problem.";
                report(@"The game was stopped.", why);
                if (!broken.length) return NULL; // Not even the built-in game works.
            }
            pthread_mutex_lock(&lock);
            path = failed || !next ? @"" : next;
            next = nil;
            pthread_mutex_unlock(&lock);
        }
    }
}

void host_screen(id<HostScreen> to) { screen = to; }

static void launch(void *(*work)(void *), NSString *path) {
    pthread_t thread;
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setstacksize(&attributes, 8 << 20); // As much as a main thread has.
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    pthread_create(&thread, &attributes, work, (void *)CFBridgingRetain(path));
    pthread_attr_destroy(&attributes);
}

void host_start(NSString *path, BOOL resume) {
    skipResume = !resume;
    launch(run, path);
}

void host_play(NSString *path, BOOL resume) {
    pthread_mutex_lock(&lock);
    next = [path copy];
    skipResume = !resume;
    pthread_mutex_unlock(&lock);
}

void host_hold(const uint64_t *bits) {
    pthread_mutex_lock(&lock);
    for (int i = 0; i < banks; ++i) {
        taps[i] |= bits[i] & ~held[i]; // Keep taps shorter than a frame.
        held[i] = bits[i];
    }
    pthread_mutex_unlock(&lock);
}

void host_tap(unsigned code) {
    pthread_mutex_lock(&lock);
    taps[code / 64] |= 1ULL << (code % 64);
    pthread_mutex_unlock(&lock);
}

void host_stick(double x, double y) {
    pthread_mutex_lock(&lock);
    stickX = x;
    stickY = y;
    pthread_mutex_unlock(&lock);
}

void host_touch(int x, int y) {
    pthread_mutex_lock(&lock);
    touching = x < 0 ? 0 : 1ULL << 32 | (uint64_t)y << 16 | (uint64_t)MAX(x, 1); // The corner would look like no touch.
    if (touching) touched = touching; // Keep taps shorter than a frame.
    pthread_mutex_unlock(&lock);
}

void host_drawing(int way) {
    pthread_mutex_lock(&lock);
    drawing = way;
    pthread_mutex_unlock(&lock);
}

void host_speed(BOOL shown) {
    pthread_mutex_lock(&lock);
    speedShown = shown;
    pthread_mutex_unlock(&lock);
    if (!shown) [screen showSpeed:@""];
}

static void *measure(void *path) {
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
    NSData *name = [CFBridgingRelease(path) dataUsingEncoding:NSUTF8StringEncoding];
    exit(gba_player_speed(name.bytes, name.length));
}

void host_measure(NSString *path) { launch(measure, path); }

void host_pause(BOOL now) {
    pthread_mutex_lock(&lock);
    paused = now;
    pthread_mutex_unlock(&lock);
}

void host_hide(void (^saved)(void)) {
    pthread_mutex_lock(&lock);
    hidden = YES;
    hiddenSince = CACurrentMediaTime();
    whenSaved = [saved copy];
    pthread_mutex_unlock(&lock);
}

void host_show(void) {
    pthread_mutex_lock(&lock);
    hidden = NO;
    pthread_cond_signal(&changed);
    pthread_mutex_unlock(&lock);
}

void host_status(uint64_t bits) {
    pthread_mutex_lock(&lock);
    answers |= bits;
    pthread_mutex_unlock(&lock);
}

void host_code(NSString *code) {
    pthread_mutex_lock(&lock);
    entered = [code copy];
    pthread_mutex_unlock(&lock);
}

NSString *host_game(void) {
    pthread_mutex_lock(&lock);
    NSString *path = playing;
    pthread_mutex_unlock(&lock);
    return path;
}

uint64_t gba_window_open(uint64_t width, uint64_t height, uint64_t clocks, uint64_t rate, uint64_t shape) {
    pictureWidth = width;
    pictureHeight = height;
    frameTime = (double)clocks / rate;
    deadline = CACurrentMediaTime();
    opened = YES;
    pictureShape = (int)shape;
    // Nintendo 3DS games often take two frames' time for one picture and none for the next.
    soundRest = shape == twoScreens ? 5120 : 2048;
    sound_rest(soundRest);
    onScreen(^{ [screen openWidth:width height:height shape:(int)shape]; });
    return 1;
}

void gba_window_close(void) {}

static void waitForFrame(void) {
    double now = CACurrentMediaTime();
    if (now - deadline > 0.1) deadline = now;
    // The display timer and the sound hardware drift apart. Change speed by
    // at most half a percent to keep the right amount of sound waiting.
    int64_t waiting = sound_waiting();
    double off = waiting < 0 ? 0 : (waiting - soundRest) / (double)soundRest;
    deadline += frameTime * (1 + 0.005 * MAX(-1, MIN(1, off)));
    if (deadline > now) [NSThread sleepForTimeInterval:deadline - now];
}

// Report every second how many pictures the player made in it.
static void countPicture(BOOL playable) {
    static double since;
    static int count;
    double now = CACurrentMediaTime();
    if (!playable || now - since > 3) { // Paused, or just switched on.
        since = now;
        count = 0;
        return;
    }
    ++count;
    if (now - since < 1) return;
    NSString *speed = [NSString stringWithFormat:@"%.0f of %.0f", count / (now - since), 1 / frameTime];
    since = now;
    count = 0;
    onScreen(^{ [screen showSpeed:speed]; });
}

// The bits are explained in src/player.blood and sdl/player.c.
uint64_t gba_window_poll(void) {
    static BOOL saved; // The state was written since the app went out of sight.
    static BOOL resting; // What the pause button shows. A reset or another game ends a pause too.
    @autoreleasepool {
        if (resting != bar_paused()) {
            BOOL now = resting = bar_paused();
            onScreen(^{ [screen showPaused:now]; });
        }
        waitForFrame();
        pthread_mutex_lock(&lock);
        memset(current, 0, sizeof current);
        // Give a game that is on its way to another device a moment to arrive.
        BOOL wait = sending && CACurrentMediaTime() < hiddenSince + 5;
        if (hidden && saved && !wait) {
            // The last poll asked for the save, and the player is back for more.
            if (whenSaved) onScreen(whenSaved);
            whenSaved = nil;
            while (hidden) pthread_cond_wait(&changed, &lock);
        }
        uint64_t status = answers;
        answers = 0;
        BOOL first = hidden && !saved;
        saved = hidden;
        if (hidden) status |= unfocused | (first ? save : 0);
        else if (paused) status |= unfocused;
        else {
            for (int i = 0; i < banks; ++i) current[i] = held[i] | taps[i];
            memset(taps, 0, sizeof taps);
            gamepad_read(current, pictureShape == twoScreens);
        }
        BOOL playable = !hidden && !paused;
        currentTouch = playable ? (touching ?: touched) & 0xffffffff : 0;
        touched = 0;
        currentStick = playable ? gamepad_stick() : 0;
        if (playable && !currentStick)
            currentStick = (uint16_t)(int16_t)(stickX * 32767) | (uint64_t)(uint16_t)(int16_t)(stickY * 32767) << 16;
        BOOL showSpeed = speedShown;
        if (opened && !skipResume && ![playing isEqual:broken]) status |= carryOn;
        if (opened) { broken = nil; skipResume = NO; }
        opened = NO;
        // The built-in game has no path to hand over, so end and start again.
        if (next && !hidden) status |= save | (next.length ? another : quit);
        pthread_mutex_unlock(&lock);
        if (showSpeed) countPicture(playable);
        return status;
    }
}

uint64_t gba_input_bank(uint64_t bank) { return bank < banks ? current[bank] : 0; }
uint64_t gba_window_pointer(void) { return 0; } // No light gun yet.
uint64_t gba_window_touch(void) { return currentTouch; }
uint64_t gba_window_stick(void) { return currentStick; }
uint64_t gba_window_drawing(void) {
    pthread_mutex_lock(&lock);
    int way = drawing;
    pthread_mutex_unlock(&lock);
    return way;
}

// What is left to hear, where 1000 is the right amount.
uint64_t gba_window_sound_left(void) {
    int64_t waiting = sound_waiting();
    return waiting < 0 ? 1000 : waiting * 1000 / soundRest;
}
uint64_t gba_window_copy(const uint8_t *from, size_t fromLength, const uint8_t *to, size_t toLength) {
    @autoreleasepool {
        return [NSFileManager.defaultManager copyItemAtPath:text(from, fromLength) toPath:text(to, toLength) error:nil];
    }
}
uint64_t gba_window_has_time(void) { return CACurrentMediaTime() < deadline + 0.012; }

// Copy the chosen cartridge's path and forget it. Zero means it is too long.
uint64_t gba_window_chosen(uint8_t *out, size_t capacity) {
    @autoreleasepool {
        pthread_mutex_lock(&lock);
        NSData *path = [next dataUsingEncoding:NSUTF8StringEncoding];
        before = playing;
        playing = next ?: @"";
        next = nil;
        pthread_mutex_unlock(&lock);
        if (path.length > capacity) return 0;
        [path getBytes:out length:path.length];
        return path.length;
    }
}

uint64_t gba_window_importing(void) { return 0; }
uint64_t gba_window_library(const uint8_t *name, size_t length) { return 0; } // UIKit owns the picker.
void gba_window_game(const uint8_t *path, size_t length) {
    @autoreleasepool { gamepad_select(length || pictureShape != twoScreens ? text(path, length).UTF8String : ".3ds"); }
}
void gba_window_games(const uint8_t *folder, size_t length) {} // library.m has them.

void gba_window_pairing(const uint8_t *code, size_t length) {
    @autoreleasepool {
        NSString *shown = text(code, length);
        onScreen(^{ [screen pairing:shown]; });
    }
}

uint64_t gba_window_code(uint8_t *out, size_t capacity) {
    @autoreleasepool {
        pthread_mutex_lock(&lock);
        NSData *code = [entered dataUsingEncoding:NSUTF8StringEncoding];
        entered = nil;
        pthread_mutex_unlock(&lock);
        if (!code.length || code.length > capacity) return 0;
        [code getBytes:out length:code.length];
        return code.length;
    }
}

void gba_window_ask(const uint8_t *bytes, size_t length) {
    @autoreleasepool {
        NSString *question = text(bytes, length);
        onScreen(^{ [screen ask:question]; });
    }
}

void gba_window_busy(uint64_t busy) {
    pthread_mutex_lock(&lock);
    sending = busy != 0;
    pthread_mutex_unlock(&lock);
}

// The player opened another game by itself, from another device.
void gba_window_switched(const uint8_t *path, size_t length) {
    @autoreleasepool {
        pthread_mutex_lock(&lock);
        playing = text(path, length);
        pthread_mutex_unlock(&lock);
    }
}

uint64_t gba_window_device(uint8_t *out, size_t capacity) {
    @autoreleasepool {
        NSData *name = [UIDevice.currentDevice.name dataUsingEncoding:NSUTF8StringEncoding];
        size_t length = MIN(name.length, capacity);
        [name getBytes:out length:length];
        return length;
    }
}

void gba_window_tell(const uint8_t *bytes, size_t length) {
    @autoreleasepool {
        pthread_mutex_lock(&lock);
        playing = before; // The player goes back to the last game.
        pthread_mutex_unlock(&lock);
        // More than one line starts with a title.
        NSString *message = text(bytes, length), *title = @"This cartridge cannot be played.";
        NSRange end = [message rangeOfString:@"\n"];
        if (end.length) {
            title = [message substringToIndex:end.location];
            message = [message substringFromIndex:NSMaxRange(end)];
        }
        report(title, message);
    }
}

// The title is a program name and sometimes a bar and a notice.
void gba_window_title(const uint8_t *bytes, size_t length) {
    @autoreleasepool {
        NSArray<NSString *> *parts = [text(bytes, length) componentsSeparatedByString:@"    "];
        NSString *notice = parts.count == 3 ? parts[2] : @"";
        onScreen(^{ [screen showNotice:notice]; });
    }
}

void gba_window_present(const uint8_t *pixels, size_t length) {
    @autoreleasepool {
        if (length != pictureWidth * pictureHeight * 4) return;
        CGDataProviderRef data = CGDataProviderCreateWithCFData(
            (__bridge CFDataRef)[NSData dataWithBytes:pixels length:length]);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGImageRef image = CGImageCreate(pictureWidth, pictureHeight, 8, 32, pictureWidth * 4, rgb,
            (CGBitmapInfo)kCGImageAlphaNoneSkipLast, data, NULL, false, kCGRenderingIntentDefault);
        CGColorSpaceRelease(rgb);
        CGDataProviderRelease(data);
        pthread_mutex_lock(&lock);
        CGImageRef missed = picture;
        picture = image;
        pthread_mutex_unlock(&lock);
        if (missed) {
            // The main thread was busy. It will take this one instead.
            CGImageRelease(missed);
            return;
        }
        onScreen(^{
            pthread_mutex_lock(&lock);
            CGImageRef newest = picture;
            picture = NULL;
            pthread_mutex_unlock(&lock);
            [screen showPicture:newest];
            CGImageRelease(newest);
        });
    }
}
