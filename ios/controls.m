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
    CGRect cross, round; // The direction pad and the stick.
    UIView *base, *knob;
    UITouch *thumb, *pen; // On the stick and on the lower screen.
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.multipleTouchEnabled = YES;
    touches = [NSMutableSet set];
    steering = [NSMutableSet set];
    base = [UIView new];
    base.backgroundColor = [UIColor colorWithWhite:0.45 alpha:0.3];
    base.isAccessibilityElement = YES;
    base.accessibilityLabel = @"Circle pad";
    base.accessibilityTraits = UIAccessibilityTraitAllowsDirectInteraction;
    knob = [UIView new];
    knob.backgroundColor = [UIColor colorWithWhite:0.7 alpha:0.6];
    knob.userInteractionEnabled = base.userInteractionEnabled = NO;
    [self addSubview:base];
    [self addSubview:knob];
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

    base.hidden = knob.hidden = !self.circle;
    // Sideways it may cover part of the picture, which shows through.
    CGFloat arrow = wide ? MIN(190, area.size.height * 0.5) : size;
    cross = CGRectMake(left + edge, middle - arrow / 2, arrow, arrow);
    round = CGRectNull;
    if (self.circle) {
        // The stick takes the place of the direction pad, which is less used.
        size = wide ? MIN(140, area.size.height * 0.36) : MIN(MIN(140, area.size.width * 0.34), area.size.height - 100);
        // Sideways the direction pad gets all the height between the stick and the bottom row.
        CGFloat small = wide ? MIN(146, area.size.height - 48 - size - 10 - 44) : MIN(size * 0.8, area.size.width - 2 * size - 2 * edge - 20);
        CGFloat upper = wide ? top + 48 + size / 2 : middle;
        round = CGRectMake(left + edge, upper - size / 2, size, size);
        cross = wide ? CGRectMake(left + edge + MAX(0, (size - small) / 2), CGRectGetMaxY(round) + 10, small, small)
            : CGRectMake(CGRectGetMidX(area) - small / 2, middle - small / 2, small, small);
        if (wide) middle = upper;
        base.frame = round;
        base.layer.cornerRadius = size / 2;
        knob.bounds = CGRectMake(0, 0, size * 0.45, size * 0.45);
        knob.layer.cornerRadius = size * 0.225;
        [self moveKnob];
    }
    CGFloat x = CGRectGetMidX(cross), y = CGRectGetMidY(cross), arm = cross.size.width / 3;
    place(arrows[0], x, y - arm, arm, arm);
    place(arrows[1], x, y + arm, arm, arm);
    place(arrows[2], x - arm, y, arm, arm);
    place(arrows[3], x + arm, y, arm, arm);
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

// Follow the thumb, but no farther than the edge.
- (void)moveKnob {
    CGPoint middle = CGPointMake(CGRectGetMidX(round), CGRectGetMidY(round));
    double x = 0, y = 0;
    if (thumb) {
        CGPoint p = [thumb locationInView:self];
        double reach = round.size.width * 0.4, far = hypot(p.x - middle.x, p.y - middle.y);
        double scale = far > reach ? 1 / far : 1 / reach;
        x = (p.x - middle.x) * scale;
        y = (p.y - middle.y) * scale;
    }
    knob.center = CGPointMake(middle.x + x * round.size.width * 0.32, middle.y + y * round.size.width * 0.32);
    host_stick(x, -y);
}

- (void)movePen {
    if (!pen) {
        host_touch(-1, 0);
        return;
    }
    CGPoint p = [pen locationInView:self];
    double x = (p.x - CGRectGetMinX(self.lower)) * 320 / self.lower.size.width;
    double y = (p.y - CGRectGetMinY(self.lower)) * 240 / self.lower.size.height;
    host_touch((int)MAX(0, MIN(319, x)), (int)MAX(0, MIN(239, y)));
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
        CGPoint p = [touch locationInView:self];
        if (CGRectContainsPoint(self.lower, p)) { // A second finger there does nothing, as on the console.
            if (!pen) pen = touch;
            [self movePen];
            continue;
        }
        if (self.circle && !thumb && !CGRectContainsPoint(cross, p) && CGRectContainsPoint(CGRectInset(round, -14, -14), p)) {
            thumb = touch;
            [self moveKnob];
            continue;
        }
        [touches addObject:touch];
        CGFloat reach = self.circle ? -6 : -16; // The stick and the buttons are close.
        if (CGRectContainsPoint(CGRectInset(cross, reach, reach), p)) [steering addObject:touch];
    }
    [self update];
}

- (void)touchesMoved:(NSSet<UITouch *> *)moved withEvent:(UIEvent *)event {
    if ([moved containsObject:thumb]) [self moveKnob];
    if ([moved containsObject:pen]) [self movePen];
    [self update];
}

- (void)touchesEnded:(NSSet<UITouch *> *)ended withEvent:(UIEvent *)event {
    if (thumb && [ended containsObject:thumb]) {
        thumb = nil;
        [self moveKnob];
    }
    if (pen && [ended containsObject:pen]) {
        pen = nil;
        [self movePen];
    }
    [touches minusSet:ended];
    [steering minusSet:ended];
    [self update];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)ended withEvent:(UIEvent *)event { [self touchesEnded:ended withEvent:event]; }

@end
