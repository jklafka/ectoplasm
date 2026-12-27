// The list of cartridges. They live in the app's Documents folder, which the
// Files app shows, together with their saves.
#import "host.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface Library () <UIDocumentPickerDelegate>
@end

@implementation Library {
    NSArray<NSString *> *names;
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
    self.title = @"Games";
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"game"];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
        target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Import"
        style:UIBarButtonItemStylePlain target:self action:@selector(pick)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:Library.folder error:nil];
    names = [[all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *name, id _) { return isCartridge(name); }]]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    [self.tableView reloadData];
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
    [self finish:path problem:problem];
}

- (void)finish:(NSString *)path problem:(NSString *)problem {
    [self.presentingViewController dismissViewControllerAnimated:YES completion:^{
        if (path) self.choose(path);
        else self.tell(problem);
    }];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return names.count + 1; }

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return @"Import a cartridge, or put it in the Ectoplasm folder with the Files app. Games continue where you left them.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)at {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"game" forIndexPath:at];
    UIListContentConfiguration *content = cell.defaultContentConfiguration;
    content.text = at.row ? names[at.row - 1].stringByDeletingPathExtension : @"Built-in paddle game";
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)at {
    [self finish:at.row ? [Library.folder stringByAppendingPathComponent:names[at.row - 1]] : @"" problem:nil];
}

@end
