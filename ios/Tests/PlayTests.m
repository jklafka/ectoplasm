// Plays in the simulator. smoke.sh puts paddle.gba in the app's folder first.
// The paddle stays still until a button reaches the game.
#import <XCTest/XCTest.h>

@interface PlayTests : XCTestCase
@end

@implementation PlayTests {
    XCUIApplication *app;
}

- (void)setUp {
    self.continueAfterFailure = NO;
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    app = [XCUIApplication new];
    [app launch];
    XCTAssert([app.navigationBars[@"Library"] waitForExistenceWithTimeout:20]);
    [self keep:@"library"];
    XCTAssertFalse(app.staticTexts[@"Built-in paddle game"].exists);
    [app.staticTexts[@"paddle"].firstMatch tap];
    if ([app.buttons[@"Power On"] waitForExistenceWithTimeout:1]) [app.buttons[@"Power On"] tap];
    XCTAssert([[self picture] waitForExistenceWithTimeout:20]);
    sleep(2);
}

- (XCUIElement *)picture { return app.otherElements[@"Game picture"]; }
- (XCUIElement *)control:(NSString *)name {
    return [[app descendantsMatchingType:XCUIElementTypeAny] matchingIdentifier:name].firstMatch;
}

- (void)keep:(NSString *)name {
    XCTAttachment *shot = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    shot.name = name;
    shot.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:shot];
}

// The game picture as small gray dots.
- (NSData *)look {
    CGImageRef image = [self picture].screenshot.image.CGImage;
    NSMutableData *dots = [NSMutableData dataWithLength:120 * 80];
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGContextRef small = CGBitmapContextCreate(dots.mutableBytes, 120, 80, 8, 120, gray, (CGBitmapInfo)kCGImageAlphaNone);
    CGContextDrawImage(small, CGRectMake(0, 0, 120, 80), image);
    CGContextRelease(small);
    CGColorSpaceRelease(gray);
    return dots;
}

static int differing(NSData *a, NSData *b) {
    const uint8_t *x = a.bytes, *y = b.bytes;
    int count = 0;
    for (NSUInteger i = 0; i < a.length; ++i) count += abs(x[i] - y[i]) > 24;
    return count;
}

// Every control is on the screen, big enough to press and clear of the others.
- (void)checkLayout:(NSString *)when {
    CGRect screen = app.windows.firstMatch.frame;
    NSArray *names = @[@"Up", @"Down", @"Left", @"Right", @"A", @"B", @"L", @"R", @"Select", @"Start",
                       @"Rewind", @"Fast forward", @"Games", @"Pause", @"Menu"];
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    for (NSString *name in names) {
        CGRect frame = [self control:name].frame;
        NSLog(@"%@: %@ at %@", when, name, NSStringFromCGRect(frame));
        XCTAssert(CGRectContainsRect(screen, frame), @"%@: %@ is off the screen", when, name);
        XCTAssert(frame.size.width >= 36 && frame.size.height >= 36, @"%@: %@ is too small", when, name);
        for (NSUInteger i = 0; i < frames.count; ++i)
            XCTAssertFalse(CGRectIntersectsRect(CGRectInset(frame, 1, 1), frames[i].CGRectValue),
                @"%@: %@ covers %@", when, name, names[i]);
        // In portrait the picture has its own space.
        if (screen.size.height > screen.size.width)
            XCTAssertFalse(CGRectIntersectsRect(CGRectInset(frame, 1, 1), [self picture].frame), @"%@ covers the picture", name);
        [frames addObject:[NSValue valueWithCGRect:frame]];
    }
    CGRect picture = [self picture].frame;
    NSLog(@"%@: picture at %@", when, NSStringFromCGRect(picture));
    XCTAssert(CGRectContainsRect(screen, picture), @"%@: the picture is cut off", when);
    XCTAssertEqualWithAccuracy(picture.size.width / picture.size.height, 1.5, 0.02);
}

- (void)testTouchMovesThePaddle {
    [self checkLayout:@"Portrait"];
    NSData *before = [self look];
    [self keep:@"portrait"];
    const uint8_t *dots = before.bytes;
    int bright = 0, dark = 0;
    for (NSUInteger i = 0; i < before.length; ++i) dots[i] > 100 ? ++bright : ++dark;
    XCTAssert(bright > 20 && dark > 20, @"The picture is blank: %d bright, %d dark", bright, dark);
    sleep(1);
    XCTAssertLessThan(differing(before, [self look]), 5, @"The picture moved without input");
    [[self control:@"Right"] pressForDuration:0.7];
    XCTAssertGreaterThan(differing(before, [self look]), 10, @"The paddle ignored the touch");
    [self keep:@"moved"];

    [app.buttons[@"Pause"] tap];
    XCTAssert([app.buttons[@"Resume"] waitForExistenceWithTimeout:5], @"The button does not show the pause");
    [self keep:@"paused"];
    NSData *paused = [self look];
    [[self control:@"Left"] pressForDuration:0.7];
    XCTAssertLessThan(differing(paused, [self look]), 5, @"The game went on while paused");
    [app.buttons[@"Resume"] tap];
    XCTAssert([app.buttons[@"Pause"] waitForExistenceWithTimeout:5], @"The game did not resume");

    // Thumbs can press at the edge of the direction pad as well.
    NSData *moved = [self look];
    [[[self control:@"Left"] coordinateWithNormalizedOffset:CGVectorMake(-0.1, 0.5)] pressForDuration:0.4];
    XCTAssertGreaterThan(differing(moved, [self look]), 10, @"The paddle ignored the edge");

    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationLandscapeLeft;
    sleep(2);
    [self keep:@"landscape"];
    [self checkLayout:@"Landscape"];
    XCTAssertGreaterThan([self control:@"Left"].frame.size.width, 52, @"The direction pad is small in landscape");
    NSData *wide = [self look];
    [[self control:@"Right"] pressForDuration:0.7];
    XCTAssertGreaterThan(differing(wide, [self look]), 10, @"The paddle ignored the touch in landscape");
}

// After a tap XCTest waits for the app to idle. Check short-lived messages
// immediately, before waitForExistence takes its first sample.
- (BOOL)notice:(NSString *)text within:(NSTimeInterval)timeout {
    XCUIElement *message = app.staticTexts[text];
    return message.exists || [message waitForExistenceWithTimeout:timeout];
}

// The phone remembers the switches, so look first.
- (void)showPerformance:(BOOL)on {
    NSDictionary *lines = @{@"Console": @"Speed", @"iPhone": @"App"};
    for (NSString *line in lines) {
        XCUIElement *shown = app.staticTexts[@"Performance"];
        if ((shown.exists && [shown.label containsString:lines[line]]) == on) continue;
        [app.buttons[@"Menu"] tap];
        XCTAssert([app.buttons[@"Performance"] waitForExistenceWithTimeout:5]);
        [app.buttons[@"Performance"] tap];
        XCTAssert([app.buttons[line] waitForExistenceWithTimeout:5]);
        [app.buttons[line] tap];
        sleep(2);
    }
}

- (XCUIElement *)openVolume {
    [app.buttons[@"Menu"] tap];
    XCTAssert([app.buttons[@"Volume"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"Volume"] tap];
    XCUIElement *slider = app.sliders[@"Game Volume"];
    XCTAssert([slider waitForExistenceWithTimeout:5], @"There is no volume slider");
    return slider;
}

- (void)testVolumeIsRemembered {
    [[self openVolume] adjustToNormalizedSliderPosition:0.3];
    [self keep:@"volume"];
    double chosen = [self openedVolume];
    XCTAssert(chosen > 0.1 && chosen < 0.5, @"The slider shows %f", chosen);
    [app terminate];
    [app launch];
    XCTAssert([app.staticTexts[@"paddle"].firstMatch waitForExistenceWithTimeout:10]);
    [app.staticTexts[@"paddle"].firstMatch tap];
    if ([app.buttons[@"Power On"] waitForExistenceWithTimeout:1]) [app.buttons[@"Power On"] tap];
    XCTAssert([[self picture] waitForExistenceWithTimeout:20]);
    sleep(2);
    XCUIElement *slider = [self openVolume];
    XCTAssertEqualWithAccuracy([self openedVolume], chosen, 0.02, @"The volume was forgotten");
    [slider adjustToNormalizedSliderPosition:1];
}

// The slider gives its value as a text such as 30%.
- (double)openedVolume { return [[app.sliders[@"Game Volume"].value description] doubleValue] / 100; }

- (void)testMenusAndContinuing {
    [app.buttons[@"Menu"] tap];
    [app.buttons[@"Exit to Home"] tap];
    XCTAssert([app.navigationBars[@"Library"] waitForExistenceWithTimeout:5]);
    XCTAssert([app.staticTexts[@"paddle"].firstMatch waitForExistenceWithTimeout:5], @"The cartridge is not listed");
    [self keep:@"games"];
    [app.staticTexts[@"paddle"].firstMatch tap];
    if ([app.buttons[@"Power On"] waitForExistenceWithTimeout:1]) [app.buttons[@"Power On"] tap];
    sleep(2);
    NSData *start = [self look];
    [[self control:@"Right"] pressForDuration:0.7];

    [app.buttons[@"Menu"] tap];
    XCTAssert([app.buttons[@"Save State"] waitForExistenceWithTimeout:5]);
    sleep(1);
    [self keep:@"menu"];
    [app.buttons[@"Save State"] tap];
    XCTAssert([self notice:@"Saved slot 1" within:5], @"The menu did not reach the player");
    NSData *left = [self look];
    XCTAssertGreaterThan(differing(start, left), 10);

    [app.buttons[@"Menu"] tap];
    XCTAssert([app.buttons[@"Frame Limit"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"Frame Limit"] tap];
    XCTAssert([app.buttons[@"30"] waitForExistenceWithTimeout:5]);
    [self keep:@"limits"];
    [app.buttons[@"30"] tap];
    XCTAssert([self notice:@"Frame limit: 30 a second" within:5], @"The limit did not reach the player");

    [self showPerformance:YES];
    XCTAssert([app.staticTexts[@"Performance"].label containsString:@"Speed"]);
    XCTAssert([app.staticTexts[@"Performance"].label containsString:@"RAM"]);
    [self keep:@"performance"];
    [self showPerformance:NO]; // The numbers would change the pictures compared below.

    // Leave, let the system end the app, and come back to the same moment.
    [XCUIDevice.sharedDevice pressButton:XCUIDeviceButtonHome];
    sleep(3);
    [app terminate];
    [app launch];
    XCTAssert([app.staticTexts[@"paddle"].firstMatch waitForExistenceWithTimeout:10]);
    [app.staticTexts[@"paddle"].firstMatch tap];
    XCTAssert([app.buttons[@"Continue"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"Continue"] tap];
    XCTAssert([self notice:@"Continued where you left off" within:10]);
    sleep(1);
    [self keep:@"continued"];
    XCTAssertLessThan(differing(left, [self look]), 5, @"The game did not continue where it was left");

    // Coming back without a restart goes on as well.
    [XCUIDevice.sharedDevice pressButton:XCUIDeviceButtonHome];
    sleep(2);
    [app activate];
    sleep(2);
    [[self control:@"Left"] pressForDuration:0.7];
    XCTAssertGreaterThan(differing(left, [self look]), 10, @"The game stayed paused");
}

@end
