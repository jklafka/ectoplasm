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

- (void)testTouchMovesThePaddle {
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

    // Thumbs can press at the edge of the direction pad as well.
    NSData *moved = [self look];
    [[[self control:@"Left"] coordinateWithNormalizedOffset:CGVectorMake(-0.1, 0.5)] pressForDuration:0.4];
    XCTAssertGreaterThan(differing(moved, [self look]), 10, @"The paddle ignored the edge");

    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationLandscapeLeft;
    sleep(2);
    [self keep:@"landscape"];
    NSData *wide = [self look];
    [[self control:@"Right"] pressForDuration:0.7];
    XCTAssertGreaterThan(differing(wide, [self look]), 10, @"The paddle ignored the touch in landscape");
}

- (void)testMenusAndContinuing {
    [app.buttons[@"Games"] tap];
    XCTAssert([app.staticTexts[@"paddle"] waitForExistenceWithTimeout:5], @"The cartridge is not listed");
    [self keep:@"games"];
    [app.staticTexts[@"paddle"] tap];
    sleep(2);
    NSData *start = [self look];
    [[self control:@"Right"] pressForDuration:0.7];

    [app.buttons[@"Menu"] tap];
    XCTAssert([app.buttons[@"Save State"] waitForExistenceWithTimeout:5]);
    sleep(1);
    [self keep:@"menu"];
    [app.buttons[@"Save State"] tap];
    XCTAssert([app.staticTexts[@"Saved slot 1"] waitForExistenceWithTimeout:5], @"The menu did not reach the player");
    NSData *left = [self look];
    XCTAssertGreaterThan(differing(start, left), 10);

    // Leave, let the system end the app, and come back to the same moment.
    [XCUIDevice.sharedDevice pressButton:XCUIDeviceButtonHome];
    sleep(3);
    [app terminate];
    [app launch];
    XCTAssert([app.staticTexts[@"Continued where you left off"] waitForExistenceWithTimeout:10]);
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
