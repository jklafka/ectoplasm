// Pairing panel and questions about other devices, for the Mac.
#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#include "devices.h"

enum { stopPairing = 1 << 13, yes = 1 << 14, no = 1 << 15 };
static uint64_t answers;
static NSString *entered;
static NSAlert *question;

// The menu bar has no Edit menu, so the panel handles its shortcuts itself.
@interface PairPanel : NSPanel <NSWindowDelegate>
@property (strong) NSTextField *field;
@end

@implementation PairPanel
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if ((event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask) == NSEventModifierFlagCommand) {
        NSString *name = @{@"v": @"paste:", @"c": @"copy:", @"a": @"selectAll:", @"w": @"performClose:"}[event.charactersIgnoringModifiers ?: @""];
        if (name && [NSApp sendAction:NSSelectorFromString(name) to:nil from:self]) return YES;
    }
    return [super performKeyEquivalent:event];
}
- (void)enter:(id)sender { entered = [self.field.stringValue copy]; }
- (void)cancelOperation:(id)sender { [self performClose:sender]; }
- (void)windowWillClose:(NSNotification *)note { answers |= stopPairing; }
@end

static PairPanel *panel;

static NSImage *square(NSString *text) {
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [filter setValue:[text dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    CIImage *small = filter.outputImage;
    if (!small) return nil;
    // Whole dots stay sharp, and cameras need the white edge.
    CIImage *large = [[small imageBySamplingNearest] imageByApplyingTransform:CGAffineTransformMakeScale(8, 8)];
    NSCIImageRep *dots = [NSCIImageRep imageRepWithCIImage:large];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(180, 180)];
    [image addRepresentation:dots];
    return image;
}

static NSTextField *line(NSString *text, CGFloat size) {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:size];
    label.alignment = NSTextAlignmentCenter;
    label.preferredMaxLayoutWidth = 300;
    return label;
}

void devices_pairing(const char *text) {
    @autoreleasepool {
        if (panel) {
            panel.delegate = nil; // Closing it here is no answer.
            [panel close];
            panel = nil;
        }
        if (!text[0]) return;
        NSString *code = @(text);
        panel = [[PairPanel alloc] initWithContentRect:NSMakeRect(0, 0, 360, 460)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        panel.title = @"Pair with Other Device";
        panel.releasedWhenClosed = NO;
        panel.hidesOnDeactivate = NO;
        panel.delegate = panel;
        NSImageView *picture = [NSImageView imageViewWithImage:square([@"ectoplasm://pair/" stringByAppendingString:code]) ?: [NSImage new]];
        NSTextField *shown = line(code, 17);
        shown.font = [NSFont monospacedSystemFontOfSize:17 weight:NSFontWeightMedium];
        shown.selectable = YES;
        panel.field = [NSTextField textFieldWithString:@""];
        panel.field.placeholderString = @"XXXX-XXXX-XXXX-XXXX";
        panel.field.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
        panel.field.accessibilityLabel = @"Code from the other device";
        NSButton *pair = [NSButton buttonWithTitle:@"Pair" target:panel action:@selector(enter:)];
        pair.keyEquivalent = @"\r";
        NSStackView *row = [NSStackView stackViewWithViews:@[panel.field, pair]];
        [panel.field.widthAnchor constraintEqualToConstant:220].active = YES;
        NSStackView *all = [NSStackView stackViewWithViews:@[
            line(@"Scan this with your phone's camera, or enter the code on the other device.", 13), picture, shown,
            line(@"Or enter the code that the other device shows:", 13), row]];
        all.orientation = NSUserInterfaceLayoutOrientationVertical;
        all.spacing = 14;
        all.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20);
        panel.contentView = all;
        [panel setContentSize:all.fittingSize];
        [panel center];
        [panel makeKeyAndOrderFront:nil];
        [panel makeFirstResponder:panel.field];
    }
}

void devices_ask(void *window, const char *text) {
    @autoreleasepool {
        NSWindow *parent = (__bridge NSWindow *)window;
        NSArray<NSString *> *parts = [@(text) componentsSeparatedByString:@"\n"];
        NSAlert *alert = question = [NSAlert new];
        alert.messageText = parts.firstObject;
        alert.informativeText = parts.count > 1 ? parts[1] : @"";
        [alert addButtonWithTitle:@"Continue"];
        [alert addButtonWithTitle:@"Not Now"].keyEquivalent = @"\e";
        [alert beginSheetModalForWindow:parent completionHandler:^(NSModalResponse answer) {
            if (question != alert) return; // Taken away unanswered.
            question = nil;
            answers |= answer == NSAlertFirstButtonReturn ? yes : no;
        }];
    }
}

void devices_end(void *window) {
    if (!question) return;
    NSAlert *alert = question;
    question = nil;
    [(__bridge NSWindow *)window endSheet:alert.window];
}

uint64_t devices_take(void) {
    uint64_t bits = answers;
    answers = 0;
    return bits;
}

size_t devices_code(uint8_t *out, size_t capacity) {
    NSData *text = [entered dataUsingEncoding:NSUTF8StringEncoding];
    entered = nil;
    size_t length = MIN(text.length, capacity);
    if (length) memcpy(out, text.bytes, length);
    return length;
}
