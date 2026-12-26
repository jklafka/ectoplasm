// Main-thread AppKit bridge. No cartridge or emulated hardware state lives here.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import "input.h"
#import "../native/bar.h"

int64_t sound_waiting(void); // In sound.m.

static NSWindow *window;
static CALayer *screenLayer, *barLayer;
static double deadline, frameTime;
static size_t pictureWidth, pictureHeight;
static bool narrowPixels; // The console was made for a television.
static NSString *chosen;  // A cartridge picked from the menu or Finder.
static NSString *const shapeSetting = @"TelevisionShape";
static NSString *const volumeSetting = @"Volume";

// Televisions stretched each dot of these consoles to 8:7.
static CGFloat pixelWidth(void) {
    return narrowPixels && [NSUserDefaults.standardUserDefaults boolForKey:shapeSetting] ? 8.0 / 7 : 1;
}

@interface PlayerMenu : NSObject <NSApplicationDelegate, NSMenuItemValidation>
@end

@implementation PlayerMenu
- (void)openCartridge:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.message = @"Choose a .gba, .gb, .gbc, .nes or .sfc cartridge file.";
    if ([panel runModal] == NSModalResponseOK) chosen = panel.URL.path;
}
- (void)toggleShape:(id)sender {
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    [settings setBool:![settings boolForKey:shapeSetting] forKey:shapeSetting];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action != @selector(toggleShape:)) return YES;
    item.state = [NSUserDefaults.standardUserDefaults boolForKey:shapeSetting];
    return narrowPixels;
}
- (BOOL)application:(NSApplication *)app openFile:(NSString *)path {
    chosen = path;
    return YES;
}
// The player saves its state first, then exits on its own.
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    if (!window) return NSTerminateNow;
    [window close];
    return NSTerminateCancel;
}
@end

static PlayerMenu *menu;

static NSMenuItem *submenu(NSString *title) {
    NSMenuItem *item = [NSMenuItem new];
    item.submenu = [[NSMenu alloc] initWithTitle:title];
    [NSApp.mainMenu addItem:item];
    return item;
}

static void startApplication(void) {
    if (menu) return;
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [NSUserDefaults.standardUserDefaults registerDefaults:@{shapeSetting: @YES, volumeSetting: @1}];
    bar_set_volume([NSUserDefaults.standardUserDefaults doubleForKey:volumeSetting]);
    menu = [PlayerMenu new];
    NSApp.delegate = menu;
    NSApp.mainMenu = [NSMenu new];
    [submenu(@"Ectoplasm").submenu addItemWithTitle:@"Quit Ectoplasm" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *file = submenu(@"File").submenu;
    [file addItemWithTitle:@"Open…" action:@selector(openCartridge:) keyEquivalent:@"o"].target = menu;
    [file addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    NSMenu *view = submenu(@"View").submenu;
    [view addItemWithTitle:@"Television Pixel Shape" action:@selector(toggleShape:) keyEquivalent:@""].target = menu;
    [view addItemWithTitle:@"Enter Full Screen" action:@selector(toggleFullScreen:) keyEquivalent:@"f"]
        .keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    [NSApp finishLaunching];
}

uint64_t gba_window_open(uint64_t width, uint64_t height, uint64_t clocks, uint64_t rate, uint64_t television) {
    pictureWidth = width;
    pictureHeight = height;
    frameTime = (double)clocks / rate;
    narrowPixels = television;
    CGFloat zoom = height > 200 ? 3 : 4;
    @autoreleasepool {
        startApplication();
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, ceil(width * pixelWidth()) * zoom, height * zoom)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                      NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        if (!window) return 0;
        window.releasedWhenClosed = NO;
        window.contentMinSize = NSMakeSize(width, height);
        window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
        window.contentView.wantsLayer = YES;
        window.contentView.layer.backgroundColor = NSColor.darkGrayColor.CGColor;
        screenLayer = [CALayer layer];
        screenLayer.magnificationFilter = kCAFilterNearest;
        screenLayer.minificationFilter = kCAFilterNearest;
        [window.contentView.layer addSublayer:screenLayer];
        barLayer = [CALayer layer];
        barLayer.magnificationFilter = kCAFilterNearest;
        [window.contentView.layer addSublayer:barLayer];
        [window center];
        [window makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        deadline = CACurrentMediaTime();
        return 1;
    }
}

// A light gun held at the pointer. Bits 0-7 are X, 8-15 Y, 16 the trigger and
// 17 reports that the gun is in use, which starts with the first click.
static bool gun, clicked;

uint64_t gba_window_pointer(void) {
    CGRect picture = screenLayer.frame;
    NSPoint at = window.mouseLocationOutsideOfEventStream;
    bool inside = CGRectContainsPoint(picture, at) && picture.size.width > 0;
    bool down = clicked || ((NSEvent.pressedMouseButtons & 1) && !bar_held());
    clicked = false;
    if (inside && down) gun = true;
    if (!gun) return 0;
    uint64_t x = 0, y = 255; // Pointing away from the screen sees no light.
    if (inside) {
        x = MIN(255, (at.x - picture.origin.x) * pictureWidth / picture.size.width);
        y = MIN(254, (CGRectGetMaxY(picture) - at.y) * pictureHeight / picture.size.height);
    }
    return x | y << 8 | (uint64_t)down << 16 | 1 << 17;
}

static void followPointer(void) {
    NSPoint at = window.mouseLocationOutsideOfEventStream;
    NSRect bounds = window.contentView.bounds;
    bar_pointer(at.x, at.y, bounds.size.width, NSPointInRect(at, bounds), gun, CACurrentMediaTime());
}

// Bit 0 asks the player to quit. Bit 1 reports that the window lost focus.
// Bit 2 reports that another cartridge was chosen. Bits 8 to 11 are clicks on
// the bar: pause, save state, load state and mute.
uint64_t gba_window_poll(void) {
    @autoreleasepool {
        // Pump events while waiting for the next frame. Keep very short taps.
        input_begin();
        double now = CACurrentMediaTime();
        if (now - deadline > 0.1) deadline = now;
        // The display timer and the sound hardware drift apart. Change speed by
        // at most half a percent to keep about 30 ms of sound waiting.
        int64_t waiting = sound_waiting();
        double off = waiting < 0 ? 0 : (waiting - 2048) / 2048.0;
        deadline += frameTime * (1 + 0.005 * MAX(-1, MIN(1, off)));
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:deadline - now];
        while (window.visible || window.miniaturized) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
            if (!event) break;
            bool command = event.type == NSEventTypeKeyDown && (event.modifierFlags & NSEventModifierFlagCommand);
            if (command && [NSApp.mainMenu performKeyEquivalent:event]) {
                if (chosen) break;
            } else if (event.type == NSEventTypeKeyDown || event.type == NSEventTypeKeyUp) {
                input_key(event);
            } else {
                NSPoint at = event.locationInWindow;
                if (event.type == NSEventTypeLeftMouseUp && bar_held()) {
                    followPointer();
                    bar_release();
                    [NSUserDefaults.standardUserDefaults setDouble:bar_volume() forKey:volumeSetting];
                }
                if (event.type == NSEventTypeLeftMouseDown && event.window == window && window.keyWindow &&
                    !bar_press(at.x, at.y) && CGRectContainsPoint(screenLayer.frame, at)) clicked = true;
                [NSApp sendEvent:event];
            }
            if (!window.keyWindow) input_clear();
            if (chosen) break;
            if (CACurrentMediaTime() >= deadline) break;
        }
        [NSApp updateWindows];
        if (chosen) return 4;
        if (!window.visible && !window.miniaturized) return 1;
        if (!window.keyWindow || !NSApp.active) {
            input_clear();
            bar_hide();
            return 2;
        }
        input_end();
        followPointer();
        return bar_commands();
    }
}

// Copy the chosen cartridge's path and forget it. Zero means none, or too long.
uint64_t gba_window_chosen(uint8_t *out, size_t capacity) {
    @autoreleasepool {
        NSData *path = [chosen dataUsingEncoding:NSUTF8StringEncoding];
        chosen = nil;
        if (path.length > capacity) return 0;
        [path getBytes:out length:path.length];
        return path.length;
    }
}

void gba_window_tell(const uint8_t *text, size_t length) {
    @autoreleasepool {
        startApplication();
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"This cartridge cannot be played.";
        alert.informativeText = [[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding] ?: @"";
        [alert runModal];
    }
}

// Leave part of the frame for drawing and events.
uint64_t gba_window_has_time(void) { return CACurrentMediaTime() < deadline + 0.012; }

void gba_window_title(const uint8_t *text, size_t length) {
    @autoreleasepool {
        NSString *title = [[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding];
        if (title) window.title = title;
    }
}

static void drawBar(CGFloat width) {
    BarPicture bar = bar_picture(width);
    barLayer.opacity = bar.opacity;
    if (bar.opacity == 0) return;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef copy = CGBitmapContextCreate((void *)bar.pixels, bar.width, barHeight, 8, bar.width * 4, rgb,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGImageRef image = CGBitmapContextCreateImage(copy);
    barLayer.frame = CGRectMake(0, 0, bar.width * bar.unit, barHeight * bar.unit);
    barLayer.contents = (__bridge id)image;
    CGImageRelease(image);
    CGContextRelease(copy);
    CGColorSpaceRelease(rgb);
}

void gba_window_present(const uint8_t *pixels, size_t length) {
    @autoreleasepool {
        if (length != pictureWidth * pictureHeight * 4) return;
        CGDataProviderRef data = CGDataProviderCreateWithCFData(
            (__bridge CFDataRef)[NSData dataWithBytes:pixels length:length]);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGImageRef image = CGImageCreate(pictureWidth, pictureHeight, 8, 32, pictureWidth * 4, rgb,
            (CGBitmapInfo)kCGImageAlphaNoneSkipLast, data, NULL, false, kCGRenderingIntentDefault);
        CGSize size = window.contentView.bounds.size;
        CGFloat shape = pixelWidth();
        CGFloat scale = MAX(1, floor(MIN(size.width / (pictureWidth * shape), size.height / pictureHeight)));
        CGFloat across = round(pictureWidth * shape * scale);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        screenLayer.frame = CGRectMake(floor((size.width - across) / 2),
            floor((size.height - pictureHeight * scale) / 2), across, pictureHeight * scale);
        screenLayer.contents = (__bridge id)image;
        drawBar(size.width);
        [CATransaction commit];
        CGImageRelease(image);
        CGColorSpaceRelease(rgb);
        CGDataProviderRelease(data);
    }
}

void gba_window_close(void) {
    @autoreleasepool {
        [window close];
        screenLayer = barLayer = nil;
        bar_hide();
        window = nil;
        gun = clicked = false;
        input_clear();
    }
}
