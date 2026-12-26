// Touch controls. A thumb can slide between buttons, and one that started on
// the direction pad keeps steering when it drifts off.
#import "host.h"

@interface PadButton : UILabel
@property unsigned code;
@end
@implementation PadButton
@end

static PadButton *button(NSString *title, NSString *spoken, unsigned code) {
    PadButton *b = [PadButton new];
    b.code = code;
    b.text = title;
    b.textAlignment = NSTextAlignmentCenter;
    b.textColor = UIColor.whiteColor;
    b.font = [UIFont systemFontOfSize:title.length > 1 ? 14 : 24 weight:UIFontWeightSemibold];
    b.backgroundColor = [UIColor colorWithWhite:0.45 alpha:0.45];
    b.clipsToBounds = YES;
    b.isAccessibilityElement = YES;
    b.accessibilityLabel = spoken;
    b.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitAllowsDirectInteraction;
    return b;
}

@implementation ControlPad {
    NSArray<PadButton *> *buttons, *arrows; // Up, down, left and right.
    NSMutableSet<UITouch *> *touches, *steering;
    CGRect cross;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.multipleTouchEnabled = YES;
    touches = [NSMutableSet set];
    steering = [NSMutableSet set];
    arrows = @[button(@"▲", @"Up", padUp), button(@"▼", @"Down", padDown),
               button(@"◀", @"Left", padLeft), button(@"▶", @"Right", padRight)];
    buttons = @[button(@"A", @"A", padA), button(@"B", @"B", padB), button(@"X", @"X", padX), button(@"Y", @"Y", padY),
                button(@"L", @"L", padL), button(@"R", @"R", padR),
                button(@"Select", @"Select", padSelect), button(@"Start", @"Start", padStart),
                button(@"◀◀", @"Rewind", '`'), button(@"▶▶", @"Fast forward", keyTab)];
    for (PadButton *b in [arrows arrayByAddingObjectsFromArray:buttons]) [self addSubview:b];
    return self;
}

static void place(PadButton *b, CGFloat x, CGFloat y, CGFloat width, CGFloat height) {
    b.frame = CGRectMake(x - width / 2, y - height / 2, width, height);
    b.layer.cornerRadius = MIN(width, height) / 2;
}

- (void)arrangeIn:(CGRect)area wide:(BOOL)wide shoulders:(BOOL)shoulders four:(BOOL)four {
    CGFloat left = CGRectGetMinX(area), right = CGRectGetMaxX(area);
    CGFloat top = CGRectGetMinY(area), bottom = CGRectGetMaxY(area);
    CGFloat size = wide ? MIN(156, area.size.height * 0.42) : MIN(MIN(170, area.size.width * 0.42), area.size.height - 116);
    CGFloat middle = (top + 48 + bottom - 52) / 2;
    CGFloat edge = wide ? 4 : 14;

    cross = CGRectMake(left + edge, middle - size / 2, size, size);
    CGFloat x = CGRectGetMidX(cross), arm = size / 3;
    place(arrows[0], x, middle - arm, arm, arm);
    place(arrows[1], x, middle + arm, arm, arm);
    place(arrows[2], x - arm, middle, arm, arm);
    place(arrows[3], x + arm, middle, arm, arm);
    for (PadButton *b in arrows) b.layer.cornerRadius = 8;

    x = right - edge - size / 2;
    if (four) { // A diamond with A on the right and B at the bottom.
        CGFloat d = size * 0.36, away = size * 0.32;
        place(buttons[0], x + away, middle, d, d);
        place(buttons[1], x, middle + away, d, d);
        place(buttons[2], x, middle - away, d, d);
        place(buttons[3], x - away, middle, d, d);
    } else {
        CGFloat d = size * 0.45;
        place(buttons[0], x + size * 0.26, middle - size * 0.16, d, d);
        place(buttons[1], x - size * 0.26, middle + size * 0.16, d, d);
    }
    buttons[2].hidden = buttons[3].hidden = !four;
    place(buttons[4], left + edge + 42, top + 22, 84, 40);
    place(buttons[5], right - edge - 42, top + 22, 84, 40);
    buttons[4].hidden = buttons[5].hidden = !shoulders;

    CGFloat row = bottom - 22;
    CGFloat step = wide ? 70 : area.size.width / 4;
    place(buttons[8], left + step / 2, row, 60, 36);
    place(buttons[6], left + step * 1.5, row, 64, 36);
    place(buttons[7], right - step * 1.5, row, 64, 36);
    place(buttons[9], right - step / 2, row, 60, 36);
}

// The nearest button within a comfortable distance.
- (PadButton *)buttonAt:(CGPoint)p {
    PadButton *best = nil;
    CGFloat least = CGFLOAT_MAX;
    for (PadButton *b in buttons) {
        if (b.hidden || !CGRectContainsPoint(CGRectInset(b.frame, -12, -12), p)) continue;
        CGFloat away = hypot(p.x - b.center.x, p.y - b.center.y);
        if (away < least) {
            least = away;
            best = b;
        }
    }
    return best;
}

- (void)update {
    uint64_t bits[4] = {0};
    for (UITouch *touch in touches) {
        CGPoint p = [touch locationInView:self];
        if ([steering containsObject:touch]) {
            // Eight directions, each an eighth of the circle.
            CGFloat x = p.x - CGRectGetMidX(cross), y = p.y - CGRectGetMidY(cross);
            if (hypot(x, y) < cross.size.width * 0.12) continue;
            if (fabs(x) > fabs(y) * 0.414) bits[3] |= 1ULL << ((x < 0 ? padLeft : padRight) % 64);
            if (fabs(y) > fabs(x) * 0.414) bits[3] |= 1ULL << ((y < 0 ? padUp : padDown) % 64);
        } else {
            unsigned code = [self buttonAt:p].code;
            if (code) bits[code / 64] |= 1ULL << (code % 64);
        }
    }
    for (PadButton *b in [arrows arrayByAddingObjectsFromArray:buttons]) {
        BOOL down = bits[b.code / 64] >> (b.code % 64) & 1;
        b.backgroundColor = [UIColor colorWithWhite:down ? 0.85 : 0.45 alpha:down ? 0.6 : 0.45];
    }
    host_hold(bits);
}

- (void)touchesBegan:(NSSet<UITouch *> *)began withEvent:(UIEvent *)event {
    for (UITouch *touch in began) {
        [touches addObject:touch];
        if (CGRectContainsPoint(CGRectInset(cross, -16, -16), [touch locationInView:self])) [steering addObject:touch];
    }
    [self update];
}

- (void)touchesMoved:(NSSet<UITouch *> *)moved withEvent:(UIEvent *)event { [self update]; }

- (void)touchesEnded:(NSSet<UITouch *> *)ended withEvent:(UIEvent *)event {
    [touches minusSet:ended];
    [steering minusSet:ended];
    [self update];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)ended withEvent:(UIEvent *)event { [self touchesEnded:ended withEvent:event]; }

@end
