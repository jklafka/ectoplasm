// Adds Ectoplasm's own commands to the menu bar that SDL makes.
#import <AppKit/AppKit.h>
#include "menu.h"
#include "../native/bar.h"

enum { lastSlot = 10 }; // As in src/slots.blood.

static MenuCommand waiting;
static bool (*shapeOn)(void); // Null when the console has no other shape.
static NSString *games, *cartridge = @"";
static NSMenu *control, *states, *saveTo, *loadFrom;
static NSSlider *volume;
static int lines; // Of the performance bar.
static bool behind; // Games go on in the background.
static void (*playGame)(const char *path);

@interface PlayerMenu : NSObject <NSMenuItemValidation, NSMenuDelegate>
@end

static PlayerMenu *menu;

// When the state in a slot was saved, or nil if there is none.
static NSDate *stateDate(NSInteger slot) {
    if (!cartridge.length) return nil;
    NSString *path = [NSString stringWithFormat:@"%@.blood.state%d", cartridge, (int)slot];
    return [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileModificationDate;
}

static void add(NSMenu *list, NSString *command, NSString *key, NSInteger tag) {
    NSMenuItem *item = [list addItemWithTitle:command action:@selector(choose:) keyEquivalent:key];
    item.target = menu;
    item.tag = tag;
}

@implementation PlayerMenu
- (void)choose:(NSMenuItem *)item { waiting = (MenuCommand)item.tag; }
- (void)play:(NSMenuItem *)item { playGame([item.representedObject UTF8String]); }
- (void)showFolder:(NSMenuItem *)item {
    [NSFileManager.defaultManager createDirectoryAtPath:games withIntermediateDirectories:YES attributes:nil error:nil];
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:games isDirectory:YES]];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action != @selector(choose:)) return YES;
    if (item.tag == menuShape) {
        item.state = shapeOn && shapeOn();
        return shapeOn != NULL;
    }
    if (item.tag == menuPause) item.title = bar_paused() ? @"Resume" : @"Pause";
    if (item.tag == menuConsoleLine) item.state = lines & 1;
    if (item.tag == menuDeviceLine) item.state = lines >> 1 & 1;
    if (item.tag == menuBehind) item.state = behind;
    if (item.tag == menuMute) item.state = bar_muted();
    if (item.tag == menuUndo) return cartridge.length > 0;
    if (item.tag >= menuLimit) item.state = item.tag - menuLimit == bar_limit();
    else if (item.tag >= menuLoad) return stateDate(item.tag - menuLoad) != nil;
    else if (item.tag == menuSave) return NO; // The automatic slot is not for saving.
    else if (item.tag >= menuSave) return cartridge.length > 0;
    return YES;
}

- (void)slide:(NSSlider *)slider {
    bar_set_volume(slider.doubleValue);
    waiting = menuVolume;
}

- (void)list:(NSMenu *)list from:(int)first command:(MenuCommand)command {
    [list removeAllItems];
    NSDateFormatter *form = [NSDateFormatter new];
    form.dateStyle = NSDateFormatterMediumStyle;
    form.timeStyle = NSDateFormatterShortStyle;
    form.doesRelativeDateFormatting = YES; // Today and Yesterday.
    for (int slot = first; slot <= lastSlot; ++slot) {
        NSDate *date = stateDate(slot);
        NSString *name = slot ? [NSString stringWithFormat:@"Slot %d", slot] : @"Automatic";
        add(list, [NSString stringWithFormat:@"%@  –  %@", name, date ? [form stringFromDate:date] : @"Empty"], @"", command + slot);
        list.itemArray.lastObject.state = slot == bar_slot();
    }
}

// The first two commands use the slot that the keys use.
- (void)nameSlot {
    int slot = bar_slot();
    states.itemArray[0].title = slot ? [NSString stringWithFormat:@"Save State to Slot %d", slot] : @"Save State";
    states.itemArray[1].title = slot ? [NSString stringWithFormat:@"Load State from Slot %d", slot] : @"Load Automatic State";
    states.itemArray[0].tag = menuSave + slot;
    states.itemArray[1].tag = menuLoad + slot;
}

- (void)add:(NSString *)title path:(NSString *)path to:(NSMenu *)list {
    NSMenuItem *item = [list addItemWithTitle:title action:@selector(play:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = path;
}

// Read the folder each time the menu opens, since games can come from Finder too.
- (void)menuNeedsUpdate:(NSMenu *)list {
    if (list == saveTo) return [self list:list from:1 command:menuSave];
    if (list == loadFrom) return [self list:list from:0 command:menuLoad];
    if (list == control) {
        volume.doubleValue = bar_volume();
        return;
    }
    if (list == states) return [self nameSlot];
    [list removeAllItems];
    if (cartridge.length) add(list, @"Exit to Home", @"", menuHome);
    add(list, @"Library…", @"g", menuLibrary);
    NSArray *files = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:games error:nil]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *name in files) {
        if ([name.lowercaseString isEqual:@"home.wav"] || [name hasPrefix:@"."] || [name containsString:@".blood."]) continue; // Not saves.
        [self add:name.stringByDeletingPathExtension path:[games stringByAppendingPathComponent:name] to:list];
    }
    [list addItem:NSMenuItem.separatorItem];
    [list addItemWithTitle:@"Show Games in Finder" action:@selector(showFolder:) keyEquivalent:@""].target = self;
}
@end


static NSMenu *addMenu(NSString *title, NSInteger place) {
    NSMenuItem *holder = [NSMenuItem new];
    holder.submenu = [[NSMenu alloc] initWithTitle:title];
    [NSApp.mainMenu insertItem:holder atIndex:MIN(place, NSApp.mainMenu.numberOfItems)];
    return holder.submenu;
}

static NSMenu *addList(NSMenu *to, NSString *title) {
    NSMenu *list = [[NSMenu alloc] initWithTitle:title];
    list.delegate = menu;
    [to addItemWithTitle:title action:nil keyEquivalent:@""].submenu = list;
    return list;
}

static NSView *volumeRow(void) {
    NSView *row = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 220, 28)];
    NSTextField *label = [NSTextField labelWithString:@"Volume"];
    label.font = [NSFont menuFontOfSize:0];
    label.frame = NSMakeRect(24, 5, 56, 18);
    volume = [NSSlider sliderWithValue:bar_volume() minValue:0 maxValue:1 target:menu action:@selector(slide:)];
    volume.frame = NSMakeRect(84, 3, 120, 22);
    volume.accessibilityLabel = @"Volume";
    [row addSubview:label];
    [row addSubview:volume];
    return row;
}

void menu_open(bool (*shape)(void), const char *folder, void (*play)(const char *path)) {
    shapeOn = shape;
    if (menu) return;
    menu = [PlayerMenu new];
    games = @(folder ?: "");
    playGame = play;
    add(addMenu(@"File", 1), @"Import Cartridge…", @"o", menuOpen);
    add(NSApp.mainMenu.itemArray.firstObject.submenu, @"Settings…", @",", menuSettings);
    addMenu(@"Games", 2).delegate = menu;
    control = addMenu(@"Control", 3);
    control.delegate = menu;
    add(control, @"Pause", @"p", menuPause);
    add(control, @"Keep Playing in Background", @"", menuBehind);
    [control addItem:NSMenuItem.separatorItem];
    add(control, @"Mute", @"", menuMute);
    [control addItemWithTitle:@"Volume" action:nil keyEquivalent:@""].view = volumeRow();
    states = addMenu(@"States", 4);
    states.delegate = menu;
    add(states, @"Save State", @"s", menuSave);
    add(states, @"Load State", @"l", menuLoad);
    add(states, @"Undo Load", @"z", menuUndo);
    [states addItem:NSMenuItem.separatorItem];
    saveTo = addList(states, @"Save To");
    loadFrom = addList(states, @"Load From");
    [menu nameSlot];
    NSMenu *view = addMenu(@"View", 5);
    add(view, @"Television Pixel Shape", @"", menuShape);
    NSMenu *limits = [[NSMenu alloc] initWithTitle:@"Frame Limit"];
    [view addItemWithTitle:limits.title action:nil keyEquivalent:@""].submenu = limits;
    NSArray *names = @[@"Automatic", @"60 (Every Picture)", @"30", @"20"];
    for (NSUInteger i = 0; i < names.count; ++i) add(limits, names[i], @"", menuLimit + i);
    [view addItem:NSMenuItem.separatorItem];
    add(view, @"Console Performance", @"1", menuConsoleLine);
    add(view, @"Mac Performance", @"2", menuDeviceLine);
    NSMenu *devices = addMenu(@"Devices", 6);
    add(devices, @"Pair with Other Device…", @"", menuPair);
    add(devices, @"Forget Paired Devices", @"", menuForget);
}

bool menu_reduce_motion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

void menu_lines(int shown) { lines = shown; }

void menu_behind(bool on) { behind = on; }

void menu_awake(bool on) {
    static id<NSObject> activity;
    if (on == (activity != nil)) return;
    if (activity) {
        [NSProcessInfo.processInfo endActivity:activity];
        activity = nil;
    } else {
        activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep
                                                                reason:@"A game goes on in the background"];
    }
}

bool menu_in_front(void) { return NSApp.active; }

int menu_heat(void) { return (int)NSProcessInfo.processInfo.thermalState; }

void menu_game(const char *path) { cartridge = @(path); }

MenuCommand menu_take(void) {
    MenuCommand command = waiting;
    waiting = menuNothing;
    return command;
}
