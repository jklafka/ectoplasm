// Adds Ectoplasm's own commands to the menu bar that SDL makes.
#import <AppKit/AppKit.h>
#include "menu.h"

static MenuCommand waiting;
static bool (*shapeOn)(void); // Null when the console has no other shape.

@interface PlayerMenu : NSObject <NSMenuItemValidation>
@end

@implementation PlayerMenu
- (void)choose:(NSMenuItem *)item { waiting = (MenuCommand)item.tag; }
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.tag != menuShape) return YES;
    item.state = shapeOn && shapeOn();
    return shapeOn != NULL;
}
@end

static PlayerMenu *menu;

static void add(NSString *title, NSString *command, NSString *key, MenuCommand tag, NSInteger place) {
    NSMenuItem *holder = [NSMenuItem new];
    holder.submenu = [[NSMenu alloc] initWithTitle:title];
    NSMenuItem *item = [holder.submenu addItemWithTitle:command action:@selector(choose:) keyEquivalent:key];
    item.target = menu;
    item.tag = tag;
    [NSApp.mainMenu insertItem:holder atIndex:MIN(place, NSApp.mainMenu.numberOfItems)];
}

void menu_open(bool (*shape)(void)) {
    shapeOn = shape;
    if (menu) return;
    menu = [PlayerMenu new];
    add(@"File", @"Open…", @"o", menuOpen, 1);
    add(@"View", @"Television Pixel Shape", @"", menuShape, 2);
}

MenuCommand menu_take(void) {
    MenuCommand command = waiting;
    waiting = menuNothing;
    return command;
}
