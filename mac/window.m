// Main-thread AppKit bridge. No cartridge or emulated hardware state lives here.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import "input.h"

static NSWindow *window;
static CALayer *screenLayer;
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

// Bit 0 asks the player to quit. Bit 1 reports that the window lost focus.
uint64_t gba_window_poll(void) {
    @autoreleasepool {
        // Pump events while waiting for the next frame. Keep very short taps.
        input_begin();
        double now = CACurrentMediaTime();
        if (now - deadline > 0.1) deadline = now;
        deadline += 280896.0 / 16777216.0;
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:deadline - now];
        while (window.visible || window.miniaturized) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
            if (!event) break;
            if (event.type == NSEventTypeKeyDown || event.type == NSEventTypeKeyUp) {
                if (input_key(event)) return 1;
            } else {
                [NSApp sendEvent:event];
            }
            if (!window.keyWindow) input_clear();
            if (CACurrentMediaTime() >= deadline) break;
        }
        [NSApp updateWindows];
        if (!window.visible && !window.miniaturized) return 1;
        if (!window.keyWindow || !NSApp.active) {
            input_clear();
            return 2;
        }
        input_end();
        return 0;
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

void gba_window_present(const uint8_t *pixels, size_t length) {
    @autoreleasepool {
        if (length != 240 * 160 * 4) return;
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
        input_clear();
    }
}
