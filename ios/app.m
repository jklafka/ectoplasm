// The iOS app: one screen with the picture, touch controls and two menus.
#import "host.h"
#include "../native/bar.h"
#include "../native/device.h"
#import <QuartzCore/QuartzCore.h>

@interface PausingButton : UIButton
@property (copy) void (^opened)(BOOL open);
@end

@implementation PausingButton
- (void)contextMenuInteraction:(UIContextMenuInteraction *)menu
    willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration
                           animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:menu willDisplayMenuForConfiguration:configuration animator:animator];
    self.opened(YES);
}
- (void)contextMenuInteraction:(UIContextMenuInteraction *)menu
       willEndForConfiguration:(UIContextMenuConfiguration *)configuration
                      animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:menu willEndForConfiguration:configuration animator:animator];
    self.opened(NO);
}
@end

@interface PlayerScreen : UIViewController <HostScreen, UIPopoverPresentationControllerDelegate>
- (void)openFile:(NSURL *)file;
- (void)enterCode:(NSString *)code;
@property (nonatomic) BOOL active;
@property (nonatomic, readonly) BOOL started;
@end

// How the two screens of a Nintendo 3DS are shown.
enum { sameSize, largeTop, oneScreen };

@implementation PlayerScreen {
    UIView *picture, *lower; // The second screen of a Nintendo 3DS.
    ControlPad *pad;
    UILabel *notice, *speed;
    UIAlertController *work; // While a game is made smaller.
    UIProgressView *done;
    UIButton *games;
    PausingButton *menu;
    UIButton *swap; // Shows the other one of two screens.
    int layout;
    BOOL lowerShown;
    UIButton *hold; // Pauses the game until it is pressed again.
    NSString *consoleLine; // The newest numbers about the console.
    CGFloat shape; // Width of the picture over its height.
    BOOL shoulders, four, two, menuOpen, alertOpen, listOpen, started;
    UIAlertController *pairing;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    shape = 1.5;
    shoulders = YES;
    picture = [UIView new];
    picture.layer.magnificationFilter = kCAFilterNearest;
    picture.isAccessibilityElement = YES;
    picture.accessibilityLabel = @"Game picture";
    lower = [UIView new];
    lower.layer.contentsRect = CGRectMake(0.1, 0.5, 0.8, 0.5);
    lower.isAccessibilityElement = YES;
    lower.accessibilityLabel = @"Lower screen";
    lower.hidden = YES;
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    if ([settings objectForKey:@"Volume"]) bar_set_volume([settings floatForKey:@"Volume"]);
    layout = (int)MAX(sameSize, MIN(oneScreen, [settings integerForKey:@"Screens"]));
    pad = [ControlPad new];
    notice = [UILabel new];
    notice.textColor = UIColor.whiteColor;
    notice.font = [UIFont systemFontOfSize:13];
    notice.textAlignment = NSTextAlignmentCenter;
    notice.numberOfLines = 2;
    notice.accessibilityIdentifier = @"Notice";
    speed = [UILabel new];
    speed.textColor = UIColor.whiteColor;
    speed.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
    speed.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    speed.numberOfLines = 2;
    speed.adjustsFontSizeToFitWidth = YES;
    speed.minimumScaleFactor = 0.5;
    speed.accessibilityIdentifier = @"Performance";
    speed.hidden = YES;
    __weak PlayerScreen *weak = self;
    games = [UIButton systemButtonWithPrimaryAction:[UIAction actionWithTitle:@"Games" image:nil identifier:nil
        handler:^(UIAction *_) { [weak showGames]; }]];
    menu = [PausingButton buttonWithType:UIButtonTypeSystem];
    [menu setTitle:@"Menu" forState:UIControlStateNormal];
    menu.menu = [self commands];
    menu.showsMenuAsPrimaryAction = YES;
    menu.opened = ^(BOOL open) { [weak menuIsOpen:open]; };
    hold = [UIButton systemButtonWithPrimaryAction:[UIAction actionWithHandler:^(UIAction *_) { host_tap('p'); }]];
    [self showPaused:NO];
    swap = [UIButton systemButtonWithPrimaryAction:[UIAction actionWithHandler:^(UIAction *_) { [weak swapScreens]; }]];
    [swap setImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"] forState:UIControlStateNormal];
    swap.accessibilityLabel = @"Swap Screens";
    swap.hidden = YES;
    games.tintColor = swap.tintColor = hold.tintColor = menu.tintColor = UIColor.whiteColor;
    for (UIView *view in @[picture, lower, pad, notice, speed, games, swap, hold, menu]) [self.view addSubview:view];
    host_screen(self);
}

// The slots with the times they were saved, looked up each time the list opens.
- (UIMenu *)slots:(NSString *)title symbol:(NSString *)symbol from:(int)first bit:(uint64_t)bit {
    UIDeferredMenuElement *list = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^show)(NSArray<UIMenuElement *> *)) {
        NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
        NSString *game = host_game();
        for (int slot = first; slot <= 10; ++slot) {
            NSString *path = [NSString stringWithFormat:@"%@.blood.state%d", game, slot];
            NSDate *date = game.length ? [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileModificationDate : nil;
            UIAction *item = [UIAction actionWithTitle:slot ? [NSString stringWithFormat:@"Slot %d", slot] : @"Automatic"
                image:nil identifier:nil handler:^(UIAction *_) { host_status(bit | (uint64_t)slot << 20); }];
            item.subtitle = date ? [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle
                timeStyle:NSDateFormatterShortStyle] : @"Empty";
            if (!date && first == 0) item.attributes = UIMenuElementAttributesDisabled;
            [items addObject:item];
        }
        show(items);
    }];
    return [UIMenu menuWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil options:0 children:@[list]];
}

// Two lines at the top of the picture, each with its own switch.
- (UIMenu *)performanceMenu {
    __weak PlayerScreen *weak = self;
    UIDeferredMenuElement *list = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^show)(NSArray<UIMenuElement *> *)) {
        NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
        for (NSString *name in @[@"Console", @"iPhone"]) {
            BOOL on = [NSUserDefaults.standardUserDefaults boolForKey:[name stringByAppendingString:@"Performance"]];
            UIAction *item = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(UIAction *_) {
                [NSUserDefaults.standardUserDefaults setBool:!on forKey:[name stringByAppendingString:@"Performance"]];
                [weak showPerformance:nil];
            }];
            item.state = on ? UIMenuElementStateOn : UIMenuElementStateOff;
            [items addObject:item];
        }
        show(items);
    }];
    return [UIMenu menuWithTitle:@"Performance" image:[UIImage systemImageNamed:@"gauge"] identifier:nil options:0 children:@[list]];
}

- (void)showPerformance:(NSString *)console {
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    BOOL phone = [settings boolForKey:@"iPhonePerformance"];
    if (console) consoleLine = console;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if ([settings boolForKey:@"ConsolePerformance"] && consoleLine.length) [lines addObject:consoleLine];
    UIDevice *device = UIDevice.currentDevice;
    if (device.batteryMonitoringEnabled != phone) device.batteryMonitoringEnabled = phone;
    if (phone) {
        char text[160];
        float level = device.batteryLevel; // Negative in the simulator.
        device_text(text, sizeof text, CACurrentMediaTime(), level < 0 ? -1 : (int)lroundf(level * 100),
            device.batteryState != UIDeviceBatteryStateUnplugged, (int)NSProcessInfo.processInfo.thermalState);
        [lines addObject:@(text)];
    }
    speed.text = [lines componentsJoinedByString:@"\n"];
    speed.hidden = !lines.count;
    [self.view setNeedsLayout];
}

// A list of ways, with a mark at the one in use. Looked up when it opens.
- (UIMenu *)choose:(NSString *)title symbol:(NSString *)symbol from:(NSArray<NSString *> *)names now:(int (^)(void))now then:(void (^)(int way))then {
    UIDeferredMenuElement *list = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^show)(NSArray<UIMenuElement *> *)) {
        NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
        for (NSUInteger i = 0; i < names.count; ++i) {
            UIAction *item = [UIAction actionWithTitle:names[i] image:nil identifier:nil handler:^(UIAction *_) { then((int)i); }];
            item.state = now() == (int)i ? UIMenuElementStateOn : UIMenuElementStateOff;
            [items addObject:item];
        }
        show(items);
    }];
    return [UIMenu menuWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil options:0 children:@[list]];
}

// Only for games, so that they fit beside music from another app. The game goes on, to hear the change.
- (void)showVolume {
    UIViewController *box = [UIViewController new];
    __block BOOL quiet = bar_muted();
    UISlider *slider = [UISlider new];
    slider.value = quiet ? 0 : bar_volume();
    slider.minimumValueImage = [UIImage systemImageNamed:@"speaker.fill"];
    slider.maximumValueImage = [UIImage systemImageNamed:@"speaker.wave.3.fill"];
    slider.accessibilityLabel = @"Game Volume";
    [slider addAction:[UIAction actionWithHandler:^(UIAction *action) {
        float value = ((UISlider *)action.sender).value;
        bar_set_volume(value);
        [NSUserDefaults.standardUserDefaults setFloat:value forKey:@"Volume"];
        if (quiet && value > 0) host_tap('m');
        if (value > 0) quiet = NO;
    }] forControlEvents:UIControlEventValueChanged];
    slider.frame = CGRectMake(16, 8, 248, 40);
    slider.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    box.view.frame = CGRectMake(0, 0, 280, 56);
    [box.view addSubview:slider];
    box.preferredContentSize = CGSizeMake(280, 56);
    box.modalPresentationStyle = UIModalPresentationPopover;
    box.popoverPresentationController.delegate = self;
    box.popoverPresentationController.sourceView = menu;
    box.popoverPresentationController.sourceRect = menu.bounds;
    [self presentViewController:box animated:YES completion:nil];
}

// Phones would fill the screen with it.
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller
                                                               traitCollection:(UITraitCollection *)traits {
    return UIModalPresentationNone;
}

- (int)layout { return layout; }

- (void)useLayout:(int)way {
    layout = way;
    [NSUserDefaults.standardUserDefaults setInteger:way forKey:@"Screens"];
    lowerShown = NO;
    [self.view setNeedsLayout];
}

- (void)swapScreens {
    lowerShown = !lowerShown;
    [self.view setNeedsLayout];
}

// These press the keys that the default controls give each command.
- (UIMenu *)commands {
    __weak PlayerScreen *weak = self;
    UIAction *(^press)(NSString *, NSString *, unsigned) = ^(NSString *title, NSString *symbol, unsigned key) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil
            handler:^(UIAction *_) { host_tap(key); }];
    };
    UIAction *(^tell)(NSString *, NSString *, uint64_t) = ^(NSString *title, NSString *symbol, uint64_t bit) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil
            handler:^(UIAction *_) { host_status(bit); }];
    };
    UIMenu *(^group)(NSArray *) = ^(NSArray *items) {
        return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:items];
    };
    UIAction *reset = press(@"Reset Game", @"arrow.counterclockwise", 'r');
    reset.attributes = UIMenuElementAttributesDestructive;
    UIMenu *states = group(@[press(@"Save State", @"square.and.arrow.down", 't'), press(@"Load State", @"square.and.arrow.up", 'g'),
                [self slots:@"Save To" symbol:@"tray.and.arrow.down" from:1 bit:1 << 18],
                [self slots:@"Load From" symbol:@"tray.and.arrow.up" from:0 bit:1 << 19],
                press(@"Undo Load", @"arrow.uturn.backward", 'b')]);
    // The player keeps this for each game.
    UIMenu *limit = [self choose:@"Frame Limit" symbol:@"square.stack.3d.forward.dottedline"
        from:@[@"Automatic", @"60 (Every Picture)", @"30", @"20"]
        now:^{ return bar_limit(); } then:^(int way) { host_status((uint64_t)(way + 1) << 24); }];
    UIAction *lock = press(@"Lock Fast Forward", @"forward", 'f');
    UIMenu *speeds = group(two ? @[lock, limit, [self performanceMenu]]
        : @[lock, press(@"Fast Forward Speed", @"speedometer", 'v'), limit, [self performanceMenu]]);
    UIAction *volume = [UIAction actionWithTitle:@"Volume" image:[UIImage systemImageNamed:@"slider.horizontal.3"] identifier:nil
        handler:^(UIAction *_) { [weak showVolume]; }];
    UIMenu *sound = group(@[press(@"Sound On or Off", @"speaker.wave.2", 'm'), volume]);
    UIMenu *others = group(@[tell(@"Pair with Other Device", @"link", statusPair), tell(@"Forget Paired Devices", @"xmark.circle", statusForget)]);
    // Nintendo 3DS games cannot go to other devices yet.
    // Their fast forward has one speed.
    UIAction *home = [UIAction actionWithTitle:@"Exit to Home" image:[UIImage systemImageNamed:@"house"] identifier:nil
        handler:^(UIAction *_) {
            host_status(statusSave);
            [weak showGamesAt:nil home:YES];
        }];
    UIMenu *screens = group(@[
        [self choose:@"Screens" symbol:@"rectangle.split.1x2" from:@[@"Same Size", @"Large Top Screen", @"One at a Time"]
            now:^{ return [weak layout]; } then:^(int way) { [weak useLayout:way]; }]]);
    return [UIMenu menuWithTitle:@"" children:two ? @[states, screens, speeds, sound, group(@[reset, home])]
        : @[states, speeds, sound, others, group(@[reset, home])]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect all = self.view.bounds, safe = UIEdgeInsetsInsetRect(all, self.view.safeAreaInsets);
    BOOL wide = all.size.width > all.size.height;
    CGFloat top = CGRectGetMinY(safe) + (wide ? 4 : 0), left = CGRectGetMinX(safe), right = CGRectGetMaxX(safe);
    CGFloat height = wide ? safe.size.height : MIN(safe.size.width / shape, safe.size.height * (two ? 0.62 : 0.5));
    CGFloat width = height * shape, middle = CGRectGetMidX(all), start = wide ? CGRectGetMinY(safe) : top + 44;
    CGRect upper = CGRectMake(round(middle - width / 2), start, width, height), under = CGRectNull;
    if (two) {
        // The screens have 400 by 240 and 320 by 240 dots.
        CGSize first = CGSizeMake(width, height / 2), second = CGSizeMake(width * 0.8, height / 2);
        if (layout == largeTop) {
            // Sideways it takes what the controls leave. Upright it has all the width already.
            first.width = wide ? MIN(safe.size.width - 300, (safe.size.height - 90) / 0.6) : width;
            first.height = first.width * 0.6;
            second.height = wide ? safe.size.height - first.height : first.height * 0.62;
            second.width = second.height / 0.75;
        } else if (layout == oneScreen) {
            CGFloat most = wide ? safe.size.height : safe.size.height * 0.5;
            first.width = MIN(safe.size.width, most / 0.6);
            first.height = first.width * 0.6;
            // Touches must not land on the buttons beside it.
            second.width = MIN(wide ? safe.size.width - 300 : safe.size.width, most / 0.75);
            second.height = second.width * 0.75;
        }
        CGFloat after = layout == oneScreen ? 0 : first.height;
        upper = layout == oneScreen && lowerShown ? CGRectNull : CGRectMake(round(middle - first.width / 2), start, first.width, first.height);
        under = layout == oneScreen && !lowerShown ? CGRectNull : CGRectMake(round(middle - second.width / 2), start + after, second.width, second.height);
    }
    CGRect both = CGRectUnion(upper, under);
    swap.hidden = !two || layout != oneScreen;
    swap.frame = CGRectMake(left + 80, top, 36, 40);
    games.frame = CGRectMake(left + 4, top, 76, 40);
    menu.frame = CGRectMake(right - 52, top, 48, 40);
    hold.frame = CGRectMake(right - 90, top, 36, 40);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    picture.hidden = CGRectIsNull(upper);
    lower.hidden = CGRectIsNull(under);
    if (!picture.hidden) picture.frame = upper;
    if (!lower.hidden) lower.frame = under;
    picture.layer.contentsRect = two ? CGRectMake(0, 0, 1, 0.5) : CGRectMake(0, 0, 1, 1);
    [CATransaction commit];
    pad.frame = all;
    speed.frame = CGRectMake(CGRectGetMinX(both), CGRectGetMinY(both), both.size.width, [speed.text containsString:@"\n"] ? 30 : 16);
    pad.circle = two;
    pad.lower = under;
    if (wide) {
        notice.frame = CGRectMake(CGRectGetMinX(both), CGRectGetMaxY(safe) - 24, both.size.width, 20);
        [pad arrangeIn:CGRectMake(left, top + 40, safe.size.width, CGRectGetMaxY(safe) - top - 40)
            wide:YES shoulders:shoulders four:four];
    } else {
        CGFloat aside = swap.hidden ? 92 : 118;
        notice.frame = CGRectMake(left + aside, top, safe.size.width - aside * 2, 40);
        CGFloat below = CGRectGetMaxY(both) + 8;
        [pad arrangeIn:CGRectMake(left, below, safe.size.width, CGRectGetMaxY(safe) - below - 4)
            wide:NO shoulders:shoulders four:four];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    listOpen = NO;
    [self settle];
    // For measuring from a computer.
    NSArray<NSString *> *words = NSProcessInfo.processInfo.arguments;
    if (words.count == 3 && [words[1] isEqual:@"--speed"] && !started) {
        started = YES;
        host_measure([Library.folder stringByAppendingPathComponent:words[2]]);
    }
    if (!started && !self.presentedViewController) [self showGames];
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
// Thumbs play near the edges. Ask for a second swipe before leaving the game.
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeAll; }

- (void)settle { host_pause(!self.active || menuOpen || alertOpen || listOpen); }

- (void)setActive:(BOOL)active {
    _active = active;
    UIApplication.sharedApplication.idleTimerDisabled = active; // Gamepads do not keep it awake.
    [self settle];
}

- (void)menuIsOpen:(BOOL)open {
    menuOpen = open;
    [self settle];
}

- (void)alertIsOpen:(BOOL)open {
    alertOpen = open;
    [self settle];
}

- (BOOL)started { return started; }

- (void)play:(NSString *)path resume:(BOOL)resume {
    if (started) host_play(path, resume);
    else {
        started = YES;
        host_start(path, resume);
    }
}

- (void)showGames { [self showGamesAt:nil home:NO]; }

- (void)showGamesAt:(NSString *)name home:(BOOL)home {
    Library *library = [[Library alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak PlayerScreen *weak = self;
    library.initial = home || !started;
    library.imported = name;
    library.choose = ^(NSString *path, BOOL resume) { [weak play:path resume:resume]; };
    UINavigationController *sheet = [[UINavigationController alloc] initWithRootViewController:library];
    sheet.modalPresentationStyle = UIModalPresentationFullScreen; // So that viewDidAppear resumes the game.
    listOpen = YES;
    [self settle];
    [self presentViewController:sheet animated:started completion:nil];
}

- (void)openFile:(NSURL *)file {
    NSString *problem = nil;
    NSString *path = [Library import:file problem:&problem];
    UINavigationController *sheet = (id)self.presentedViewController;
    if ([sheet isKindOfClass:UINavigationController.class] && [sheet.topViewController isKindOfClass:Library.class]) {
        [(Library *)sheet.topViewController showImport:path problem:problem];
    } else if (path) [self showGamesAt:path.lastPathComponent home:NO];
    else [self tell:@"This file cannot be used." message:problem];
}

- (void)enterCode:(NSString *)code {
    listOpen = NO;
    [self dismissViewControllerAnimated:NO completion:nil];
    [self settle];
    if (!started) [self play:@"" resume:NO];
    host_code(code);
}

- (void)pairing:(NSString *)code {
    if (pairing) {
        [pairing dismissViewControllerAnimated:YES completion:nil];
        pairing = nil;
        [self alertIsOpen:NO];
    }
    if (!code.length) return;
    UIAlertController *alert = pairing = [UIAlertController alertControllerWithTitle:@"Pair with Other Device"
        message:[NSString stringWithFormat:@"Scan the other device's square with the Camera app, or enter its code here.\n\nThis device's code:\n%@", code]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak PlayerScreen *weak = self;
    __weak UIAlertController *sameAlert = alert;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"XXXX-XXXX-XXXX-XXXX";
        field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) {
        host_status(statusStopPairing);
        [weak pairingEnded];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Pair" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        host_code(sameAlert.textFields.firstObject.text ?: @"");
        [weak pairingEnded];
    }]];
    [self alertIsOpen:YES];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pairingEnded {
    pairing = nil;
    [self alertIsOpen:NO];
}

- (void)ask:(NSString *)question {
    NSArray<NSString *> *parts = [question componentsSeparatedByString:@"\n"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:parts.firstObject
        message:parts.count > 1 ? parts[1] : nil preferredStyle:UIAlertControllerStyleAlert];
    __weak PlayerScreen *weak = self;
    void (^add)(NSString *, UIAlertActionStyle, uint64_t) = ^(NSString *title, UIAlertActionStyle style, uint64_t bit) {
        [alert addAction:[UIAlertAction actionWithTitle:title style:style handler:^(UIAlertAction *_) {
            host_status(bit);
            [weak alertIsOpen:NO];
        }]];
    };
    add(@"Not Now", UIAlertActionStyleCancel, statusNo);
    add(@"Continue", UIAlertActionStyleDefault, statusYes);
    [self alertIsOpen:YES];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)openWidth:(size_t)width height:(size_t)height shape:(int)kind {
    // Televisions stretched each dot of these consoles to 8:7.
    shape = (kind == television ? 8.0 / 7 : 1) * width / height;
    if (two != (kind == twoScreens)) {
        two = !two;
        menu.menu = [self commands];
    }
    shoulders = two || height == 160 || height == 224; // Game Boy Advance and Super Nintendo.
    four = two || height == 224;
    picture.layer.magnificationFilter = two ? kCAFilterLinear : kCAFilterNearest;
    lowerShown = NO;
    [self.view setNeedsLayout];
}

- (void)showPicture:(CGImageRef)image {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    picture.layer.contents = (__bridge id)image;
    lower.layer.contents = two ? (__bridge id)image : nil;
    [CATransaction commit];
}

- (void)showPaused:(BOOL)paused {
    [hold setImage:[UIImage systemImageNamed:paused ? @"play.fill" : @"pause.fill"] forState:UIControlStateNormal];
    hold.accessibilityLabel = paused ? @"Resume" : @"Pause";
}

- (void)showProgress:(NSString *)game part:(float)part {
    if (part >= 1) {
        if (!work) return;
        [work dismissViewControllerAnimated:YES completion:nil];
        work = nil;
        [self alertIsOpen:NO];
        return;
    }
    if (!work) {
        if (self.presentedViewController) return; // The library is still going away.
        work = [UIAlertController alertControllerWithTitle:@"Making this game take less space"
            message:[game stringByAppendingString:@"\n\n"] preferredStyle:UIAlertControllerStyleAlert];
        [work addAction:[UIAlertAction actionWithTitle:@"Not Now" style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) {
            host_stop_work();
        }]];
        done = [UIProgressView new];
        done.translatesAutoresizingMaskIntoConstraints = NO;
        [work.view addSubview:done];
        [NSLayoutConstraint activateConstraints:@[
            [done.leadingAnchor constraintEqualToAnchor:work.view.leadingAnchor constant:24],
            [done.trailingAnchor constraintEqualToAnchor:work.view.trailingAnchor constant:-24],
            [done.bottomAnchor constraintEqualToAnchor:work.view.bottomAnchor constant:-72]]];
        [self alertIsOpen:YES];
        [self presentViewController:work animated:YES completion:nil];
    }
    done.progress = part;
}

- (void)showNotice:(NSString *)text { notice.text = text; }

- (void)tell:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
        preferredStyle:UIAlertControllerStyleAlert];
    __weak PlayerScreen *weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *_) { [weak alertIsOpen:NO]; }]];
    [self alertIsOpen:YES];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation SceneDelegate {
    PlayerScreen *player;
    UIBackgroundTaskIdentifier saving;
}

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    saving = UIBackgroundTaskInvalid;
    player = [PlayerScreen new];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = player;
    [self.window makeKeyAndVisible];
    [self scene:scene openURLContexts:options.URLContexts];
}

- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    NSURL *link = contexts.anyObject.URL;
    if (!link) return;
    // The square that another device shows holds ectoplasm://pair/ and its code.
    if (link.fileURL) [player openFile:link];
    else if ([link.host isEqual:@"pair"]) [player enterCode:link.lastPathComponent];
}

- (void)sceneDidBecomeActive:(UIScene *)scene { player.active = YES; }
- (void)sceneWillResignActive:(UIScene *)scene { player.active = NO; }
- (void)sceneWillEnterForeground:(UIScene *)scene {
    host_show();
    [self doneSaving];
}

- (void)doneSaving {
    if (saving == UIBackgroundTaskInvalid) return;
    [UIApplication.sharedApplication endBackgroundTask:saving];
    saving = UIBackgroundTaskInvalid;
}

- (void)sceneDidEnterBackground:(UIScene *)scene {
    [self doneSaving];
    if (!player.started) return;
    saving = [UIApplication.sharedApplication beginBackgroundTaskWithExpirationHandler:^{ [self doneSaving]; }];
    host_hide(^{
        [self doneSaving];
    });
}

@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation AppDelegate
@end

int main(int count, char *arguments[]) {
    @autoreleasepool { return UIApplicationMain(count, arguments, nil, NSStringFromClass(AppDelegate.class)); }
}
