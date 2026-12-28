// The list of cartridges. They live in the app's Documents folder, which the
// Files app shows, together with their saves.
#import "host.h"
#import <AVFAudio/AVFAudio.h>
#import "gamepad.h"
#include "../native/valley.h"
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface Library () <UIDocumentPickerDelegate>
@end

@implementation Library {
    NSArray<NSArray<NSString *> *> *sections;
    NSArray<NSString *> *titles;
    AVAudioPlayer *music;
    UIImageView *banner;
    NSTimer *breeze;
    CGContextRef canvas;
    Valley *landscape;
}

+ (NSString *)folder {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

// Nintendo 3DS cartridges are too large to read whole.
static BOOL isLarge(NSString *name) {
    return [@[@"3ds", @"cci", @"cxi"] containsObject:name.pathExtension.lowercaseString];
}

static BOOL isCartridge(NSString *name) {
    return [@[@"gba", @"gb", @"gbc", @"nes", @"sfc", @"smc", @"3ds", @"cci", @"cxi"] containsObject:name.pathExtension.lowercaseString];
}

// The first bytes of a cartridge hold checksums of the rest.
static BOOL sameStart(NSString *path, NSData *data) {
    NSData *own = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedAlways error:nil];
    NSRange start = NSMakeRange(0, MIN(data.length, 32768));
    return own.length == data.length && [[own subdataWithRange:start] isEqual:[data subdataWithRange:start]];
}

+ (NSString *)import:(NSURL *)file problem:(NSString **)problem {
    NSFileManager *files = NSFileManager.defaultManager;
    if (!isCartridge(file.lastPathComponent)) {
        *problem = @"Choose a .gba, .gb, .gbc, .nes, .sfc, .smc, .3ds, .cci or .cxi file. Zipped games must be unpacked first.";
        return nil;
    }
    // Files that are already here open in place.
    NSString *folder = self.folder.stringByResolvingSymlinksInPath;
    if ([file.path.stringByResolvingSymlinksInPath.stringByDeletingLastPathComponent isEqual:folder])
        return [self.folder stringByAppendingPathComponent:file.lastPathComponent];
    BOOL scoped = [file startAccessingSecurityScopedResource];
    NSError *error = nil;
    NSNumber *size = nil;
    [file getResourceValue:&size forKey:NSURLFileSizeKey error:&error];
    BOOL large = isLarge(file.lastPathComponent);
    NSData *data = size.unsignedLongLongValue > (large ? 5ull << 30 : 33 << 20) ? nil
        : [NSData dataWithContentsOfURL:file options:large ? NSDataReadingMappedAlways : 0 error:&error];
    if (!data) {
        if (scoped) [file stopAccessingSecurityScopedResource];
        *problem = error.localizedDescription ?: @"The file is larger than any cartridge.";
        return nil;
    }
    // Saves belong to the name, so another game must not take it over.
    NSString *name = file.lastPathComponent, *path = nil;
    for (int i = 1;; ++i) {
        NSString *own = i == 1 ? name : [NSString stringWithFormat:@"%@ %d.%@", name.stringByDeletingPathExtension, i, name.pathExtension];
        path = [self.folder stringByAppendingPathComponent:own];
        if (![files fileExistsAtPath:path]) break;
        if (large ? sameStart(path, data) : [[NSData dataWithContentsOfFile:path] isEqual:data]) {
            if (scoped) [file stopAccessingSecurityScopedResource];
            return path;
        }
    }
    // The system copies a large file, often without taking more space.
    BOOL copied = large ? [files copyItemAtURL:file toURL:[NSURL fileURLWithPath:path] error:&error]
        : [data writeToFile:path options:NSDataWritingAtomic error:&error];
    if (scoped) [file stopAccessingSecurityScopedResource];
    if (!copied) {
        *problem = error.localizedDescription;
        return nil;
    }
    return path;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Library";
    banner = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"valley.bmp"]];
    banner.contentMode = UIViewContentModeScaleAspectFit;
    banner.accessibilityLabel = @"Ectoplasm";
    banner.isAccessibilityElement = YES;
    self.tableView.tableHeaderView = banner;
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"game"];
    if (!self.initial) self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
        target:self action:@selector(close)];
    UIBarButtonItem *pick = [[UIBarButtonItem alloc] initWithTitle:@"Import"
        style:UIBarButtonItemStylePlain target:self action:@selector(pick)];
    UIBarButtonItem *settings = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"gearshape"]
        menu:[self settings]];
    settings.accessibilityLabel = @"Settings";
    self.navigationItem.rightBarButtonItems = @[pick, settings];
}

- (void)drawBanner {
    if (!banner.window || banner.frame.size.height < self.tableView.contentOffset.y) return;
    unsigned tick = (unsigned)fmod(CACurrentMediaTime() * 1000 / valleyFrameMS, valleyFrames);
    valleyFrame(CGBitmapContextGetData(canvas), *landscape, tick);
    CGImageRef image = CGBitmapContextCreateImage(canvas);
    banner.image = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
}

- (void)updateMusic {
    [music stop];
    music = nil;
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"HomeMusicOff"]) return;
    NSString *path = [Library.folder stringByAppendingPathComponent:@"home.wav"];
    NSURL *url = [NSFileManager.defaultManager fileExistsAtPath:path] ? [NSURL fileURLWithPath:path]
        : [NSBundle.mainBundle URLForResource:@"home" withExtension:@"wav"];
    if (!url) return;
    music = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:nil];
    music.numberOfLoops = -1;
    music.volume = 0.25;
    [music play];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self updateMusic];
    UIImage *still = [UIImage imageNamed:@"valley.bmp"];
    banner.image = still;
    if (UIAccessibilityIsReduceMotionEnabled() || CGImageGetWidth(still.CGImage) != valleyWidth ||
        CGImageGetHeight(still.CGImage) != valleyHeight) return;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    canvas = CGBitmapContextCreate(NULL, valleyWidth, valleyHeight, 8, valleyWidth * 4, rgb,
        kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(rgb);
    if (!canvas) return;
    landscape = malloc(sizeof(Valley));
    if (!landscape) return;
    CGContextDrawImage(canvas, CGRectMake(0, 0, valleyWidth, valleyHeight), still.CGImage);
    memcpy(landscape, CGBitmapContextGetData(canvas), sizeof(Valley));
    __weak Library *weak = self;
    breeze = [NSTimer scheduledTimerWithTimeInterval:valleyFrameMS / 1000.0 repeats:YES
        block:^(NSTimer *_) { [weak drawBanner]; }];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [music stop];
    music = nil;
    [breeze invalidate];
    breeze = nil;
    if (canvas) CGContextRelease(canvas);
    canvas = NULL;
    free(landscape);
    landscape = NULL;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.tableView.bounds.size.width;
    CGFloat height = floor(width / 3);
    if (banner.frame.size.height != height) {
        banner.frame = CGRectMake(0, 0, width, height);
        self.tableView.tableHeaderView = banner;
    }
}

- (UIMenu *)settings {
    __weak Library *weak = self;
    UIDeferredMenuElement *profiles = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^show)(NSArray<UIMenuElement *> *)) {
        NSMutableArray *systems = [NSMutableArray array];
        for (int system = 0; system < SystemCount; ++system) {
            Layout layout = gamepad_layout(system);
            NSMutableArray *buttons = [NSMutableArray array];
            for (int i = 0; i < 16; ++i) {
                NSMutableArray *choices = [NSMutableArray array];
                for (int j = 0; j < 16; ++j) {
                    UIAction *assign = [UIAction actionWithTitle:@(buttonNames[j]) image:nil identifier:nil handler:^(UIAction *_) {
                        Layout next = gamepad_layout(system);
                        assignButton(&next, i, j);
                        gamepad_save(system, next);
                    }];
                    if (layout.input[i] == j) assign.state = UIMenuElementStateOn;
                    [choices addObject:assign];
                }
                NSString *label = [NSString stringWithFormat:@"%s → %s", buttonNames[i], buttonNames[layout.input[i]]];
                [buttons addObject:[UIMenu menuWithTitle:label children:choices]];
            }
            [buttons addObject:[UIAction actionWithTitle:@"Restore Defaults" image:nil identifier:nil
                handler:^(UIAction *_) { gamepad_save(system, standardLayout); }]];
            [systems addObject:[UIMenu menuWithTitle:@(systemNames[system]) children:buttons]];
        }
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        BOOL off = [defaults boolForKey:@"HomeMusicOff"];
        UIAction *toggle = [UIAction actionWithTitle:@"Home Music" image:[UIImage systemImageNamed:@"music.note"]
            identifier:nil handler:^(UIAction *_) {
                [defaults setBool:!off forKey:@"HomeMusicOff"];
                [weak updateMusic];
            }];
        toggle.state = off ? UIMenuElementStateOff : UIMenuElementStateOn;
        [systems insertObject:toggle atIndex:0];
        show(systems);
    }];
    return [UIMenu menuWithTitle:@"Settings" children:@[profiles]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadGames];
}

- (void)reloadGames {
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:Library.folder error:nil];
    NSMutableArray *groups = [NSMutableArray array], *labels = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSDate *> *dates = [NSMutableDictionary dictionary];
    for (int system = 0; system < SystemCount; ++system) {
        NSMutableArray *group = [NSMutableArray array];
        for (NSString *name in all) {
            if ([name hasPrefix:@"."] || cartridgeSystem(name.UTF8String) != system) continue;
            NSString *path = [Library.folder stringByAppendingPathComponent:name];
            BOOL directory;
            if (![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&directory] || directory) continue;
            [group addObject:name];
            NSString *state = [path stringByAppendingString:@".blood.state0"];
            NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:state error:nil];
            if (attributes.fileSize) dates[name] = attributes.fileModificationDate;
        }
        if (group.count) {
            [groups addObject:[group sortedArrayUsingSelector:@selector(localizedStandardCompare:)]];
            [labels addObject:@(systemNames[system])];
        }
    }
    if (dates.count) {
        [groups insertObject:[dates keysSortedByValueUsingComparator:^NSComparisonResult(NSDate *a, NSDate *b) {
            return [b compare:a];
        }] atIndex:0];
        [labels insertObject:@"Recently Played" atIndex:0];
    }
    sections = groups;
    titles = labels;
    [self.tableView reloadData];
    if (!self.imported) return;
    for (NSUInteger section = dates.count ? 1 : 0; section < groups.count; ++section) {
        NSUInteger row = [groups[section] indexOfObject:self.imported];
        if (row == NSNotFound) continue;
        NSIndexPath *at = [NSIndexPath indexPathForRow:row inSection:section];
        [self.tableView selectRowAtIndexPath:at animated:NO scrollPosition:UITableViewScrollPositionMiddle];
        break;
    }
    self.imported = nil;
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)pick {
    // Cartridges have no registered type, so show every file and check the name.
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeData] asCopy:YES];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSString *problem = nil;
    NSString *path = [Library import:urls.firstObject problem:&problem];
    [self showImport:path problem:problem];
}

- (void)launch:(NSString *)path resume:(BOOL)resume {
    [music stop];
    self.choose(path, resume);
    [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)showImport:(NSString *)path problem:(NSString *)problem {
    if (!path) {
        UIAlertController *error = [UIAlertController alertControllerWithTitle:@"This file cannot be used."
            message:problem preferredStyle:UIAlertControllerStyleAlert];
        [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:error animated:YES completion:nil];
        return;
    }
    self.imported = path.lastPathComponent;
    [self reloadGames];
}

- (void)selectGame:(NSString *)path {
    NSString *state = [path stringByAppendingString:@".blood.state0"];
    if (![NSFileManager.defaultManager attributesOfItemAtPath:state error:nil].fileSize) {
        [self launch:path resume:YES];
        return;
    }
    UIAlertController *ask = [UIAlertController alertControllerWithTitle:path.lastPathComponent
        message:@"Continue where you left off or power on with your battery save?" preferredStyle:UIAlertControllerStyleAlert];
    [ask addAction:[UIAlertAction actionWithTitle:@"Continue" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *_) { [self launch:path resume:YES]; }]];
    [ask addAction:[UIAlertAction actionWithTitle:@"Power On" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *_) { [self launch:path resume:NO]; }]];
    [ask addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ask animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return sections.count; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return sections[section].count; }
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section { return titles[section]; }

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (section + 1 != sections.count) return nil;
    return @"Import a cartridge, or put it in the Ectoplasm folder with the Files app.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)at {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"game" forIndexPath:at];
    UIListContentConfiguration *content = cell.defaultContentConfiguration;
    NSString *name = sections[at.section][at.row];
    content.text = name.stringByDeletingPathExtension;
    content.secondaryText = name.pathExtension.uppercaseString;
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)at {
    [table deselectRowAtIndexPath:at animated:YES];
    NSString *name = sections[at.section][at.row];
    [self selectGame:[Library.folder stringByAppendingPathComponent:name]];
}
@end
