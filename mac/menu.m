// Adds Ectoplasm's own commands to the menu bar that SDL makes.
#import <AppKit/AppKit.h>
#include "menu.h"

static MenuCommand waiting;
static bool (*shapeOn)(void); // Null when the console has no other shape.
static NSString *games;
static void (*playGame)(const char *path);

@interface PlayerMenu : NSObject <NSMenuItemValidation, NSMenuDelegate>
@end

@implementation PlayerMenu
- (void)choose:(NSMenuItem *)item { waiting = (MenuCommand)item.tag; }
- (void)play:(NSMenuItem *)item { playGame([item.representedObject UTF8String]); }
- (void)showFolder:(NSMenuItem *)item {
    [NSFileManager.defaultManager createDirectoryAtPath:games withIntermediateDirectories:YES attributes:nil error:nil];
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:games isDirectory:YES]];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action != @selector(choose:) || item.tag != menuShape) return YES;
    item.state = shapeOn && shapeOn();
    return shapeOn != NULL;
}

- (void)add:(NSString *)title path:(NSString *)path to:(NSMenu *)list {
    NSMenuItem *item = [list addItemWithTitle:title action:@selector(play:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = path;
}

// Read the folder each time the menu opens, since games can come from Finder too.
- (void)menuNeedsUpdate:(NSMenu *)list {
    [list removeAllItems];
    NSArray *files = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:games error:nil]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *name in files) {
        if ([name hasPrefix:@"."] || [name containsString:@".blood."]) continue; // Not saves.
        [self add:name.stringByDeletingPathExtension path:[games stringByAppendingPathComponent:name] to:list];
    }
    if (list.numberOfItems) [list addItem:NSMenuItem.separatorItem];
    [self add:@"Built-in Paddle Game" path:@"" to:list];
    [list addItem:NSMenuItem.separatorItem];
    [list addItemWithTitle:@"Show Games in Finder" action:@selector(showFolder:) keyEquivalent:@""].target = self;
}
@end

static PlayerMenu *menu;

static NSMenu *addMenu(NSString *title, NSInteger place) {
    NSMenuItem *holder = [NSMenuItem new];
    holder.submenu = [[NSMenu alloc] initWithTitle:title];
    [NSApp.mainMenu insertItem:holder atIndex:MIN(place, NSApp.mainMenu.numberOfItems)];
    return holder.submenu;
}

static void add(NSMenu *list, NSString *command, NSString *key, MenuCommand tag) {
    NSMenuItem *item = [list addItemWithTitle:command action:@selector(choose:) keyEquivalent:key];
    item.target = menu;
    item.tag = tag;
}

void menu_open(bool (*shape)(void), const char *folder, void (*play)(const char *path)) {
    shapeOn = shape;
    if (menu) return;
    menu = [PlayerMenu new];
    games = @(folder ?: "");
    playGame = play;
    add(addMenu(@"File", 1), @"Open…", @"o", menuOpen);
    addMenu(@"Games", 2).delegate = menu;
    add(addMenu(@"View", 3), @"Television Pixel Shape", @"", menuShape);
    NSMenu *devices = addMenu(@"Devices", 4);
    add(devices, @"Pair with Other Device…", @"", menuPair);
    add(devices, @"Forget Paired Devices", @"", menuForget);
}

MenuCommand menu_take(void) {
    MenuCommand command = waiting;
    waiting = menuNothing;
    return command;
}
