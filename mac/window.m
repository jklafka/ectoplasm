// Main-thread AppKit bridge. No cartridge or emulated hardware state lives here.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

static NSWindow *window;
static CALayer *screenLayer;
static uint64_t held;
static double deadline;

uint64_t gba_window_open(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 960, 640)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                      NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        if (!window) return 0;
        window.releasedWhenClosed = NO;
        window.contentMinSize = NSMakeSize(240, 160);
        window.contentView.wantsLayer = YES;
        window.contentView.layer.backgroundColor = NSColor.darkGrayColor.CGColor;
        screenLayer = [CALayer layer];
        screenLayer.magnificationFilter = kCAFilterNearest;
        screenLayer.minificationFilter = kCAFilterNearest;
        [window.contentView.layer addSublayer:screenLayer];
        [window center];
        [window makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        deadline = CACurrentMediaTime();
        return 1;
    }
}

static uint64_t keyBit(NSEvent *event) {
    NSString *text = event.charactersIgnoringModifiers.lowercaseString;
    if (text.length != 1) return 0;
    unichar c = [text characterAtIndex:0];
    if (c == '\r') return 1ULL << 26;
    if (c == 27) return 1ULL << 28;
    return c >= 'a' && c <= 'z' ? 1ULL << (c - 'a') : 0;
}

uint64_t gba_window_poll(void) {
    @autoreleasepool {
        // Pump events while waiting for the next frame. Keep very short taps.
        uint64_t taps = 0;
        double now = CACurrentMediaTime();
        if (now - deadline > 0.1) deadline = now;
        deadline += 280896.0 / 16777216.0;
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:deadline - now];
        while (window.visible || window.miniaturized) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
            if (!event) break;
            if (event.type == NSEventTypeKeyDown || event.type == NSEventTypeKeyUp) {
                uint64_t bit = keyBit(event);
                if (event.modifierFlags & NSEventModifierFlagCommand) {
                    if (bit & ((1ULL << ('q'-'a')) | (1ULL << ('w'-'a'))))
                        return 1ULL << 28;
                }
                if (event.type == NSEventTypeKeyDown) {
                    if (!event.isARepeat) taps |= bit;
                    held |= bit;
                } else held &= ~bit;
            } else {
                [NSApp sendEvent:event];
            }
            if (!window.keyWindow) held = taps = 0;
            if (CACurrentMediaTime() >= deadline) break;
        }
        [NSApp updateWindows];
        if (!window.visible && !window.miniaturized) return 1ULL << 28;
        if (!window.keyWindow || !NSApp.active) {
            held = 0;
            return 1ULL << 29;
        }
        uint64_t shift = (NSEvent.modifierFlags & NSEventModifierFlagShift) ? 1ULL << 27 : 0;
        return held | taps | shift;
    }
}

void gba_window_present(const uint8_t *pixels, size_t length, uint64_t paused) {
    @autoreleasepool {
        if (length != 240 * 160 * 4) return;
        window.title = paused ? @"Ectoplasm  •  Paused    |    P resume    N step    R reset" :
            @"Ectoplasm    |    WASD    J K    U I    M mute    P pause    R reset    Esc quit";
        CGDataProviderRef data = CGDataProviderCreateWithCFData(
            (__bridge CFDataRef)[NSData dataWithBytes:pixels length:length]);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGImageRef image = CGImageCreate(240, 160, 8, 32, 960, rgb,
            (CGBitmapInfo)kCGImageAlphaNoneSkipLast, data, NULL, false, kCGRenderingIntentDefault);
        CGSize size = window.contentView.bounds.size;
        CGFloat scale = MAX(1, floor(MIN(size.width / 240, size.height / 160)));
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        screenLayer.frame = CGRectMake(floor((size.width - 240 * scale) / 2),
            floor((size.height - 160 * scale) / 2), 240 * scale, 160 * scale);
        screenLayer.contents = (__bridge id)image;
        [CATransaction commit];
        CGImageRelease(image);
        CGColorSpaceRelease(rgb);
        CGDataProviderRelease(data);
    }
}

void gba_window_close(void) {
    @autoreleasepool {
        [window close];
        screenLayer = nil;
        window = nil;
        held = 0;
    }
}
