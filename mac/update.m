// Starts update.sh from the app's own folder, and restarts into what it put there.
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
#include "update.h"

extern char **environ;

static NSString *running; // The version in memory.

// This app if it may update itself. Copies built from source are left alone.
static NSBundle *installed(void) {
    NSBundle *app = NSBundle.mainBundle;
    NSArray *folders = @[@"/Applications", [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]];
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    if (![folders containsObject:app.bundlePath.stringByDeletingLastPathComponent.stringByStandardizingPath]) return nil;
    if ([settings objectForKey:@"AutoUpdate"] && ![settings boolForKey:@"AutoUpdate"]) return nil;
    return app;
}

// The version in the app's folder now. NSBundle remembers the one it read first.
static NSString *onDisk(NSBundle *app) {
    NSURL *info = [app.bundleURL URLByAppendingPathComponent:@"Contents/Info.plist"];
    return [NSDictionary dictionaryWithContentsOfURL:info error:nil][@"CFBundleShortVersionString"];
}

// Run sh in its own session, so that it can finish after the app has quit.
static bool shell(char **arguments, const char *output, pid_t *child) {
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&files, 1, output, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    posix_spawn_file_actions_adddup2(&files, 1, 2);
    posix_spawnattr_t how;
    posix_spawnattr_init(&how);
    posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT);
    int problem = posix_spawn(child, "/bin/sh", &files, &how, arguments, environ);
    if (problem) NSLog(@"No update: %s", strerror(problem));
    posix_spawnattr_destroy(&how);
    posix_spawn_file_actions_destroy(&files);
    return !problem;
}

static void check(void) {
    static pid_t child;
    if (child > 0 && waitpid(child, NULL, WNOHANG) == 0) return; // The last one is still at it.
    child = 0;
    NSBundle *app = installed();
    NSString *script = [app pathForResource:@"update" ofType:@"sh"], *path = app.bundlePath;
    // What is already in place need not be fetched again.
    NSString *version = app ? onDisk(app) : nil;
    if (!script || !version) return;

    NSString *log = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/Ectoplasm update.log"];
    char *arguments[] = {"sh", (char *)script.fileSystemRepresentation, (char *)path.fileSystemRepresentation,
                         (char *)version.UTF8String, NULL};
    if (!shell(arguments, log.fileSystemRepresentation, &child)) child = 0;
}

void update_start(void) {
    static dispatch_source_t timer;
    if (timer) return;
    running = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_queue_create("update", NULL));
    // By the clock on the wall, so that time asleep counts.
    dispatch_source_set_timer(timer, dispatch_walltime(NULL, 0), 4 * 60 * 60 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ @autoreleasepool { check(); } });
    dispatch_resume(timer);
}

bool update_restart(void) {
    static NSTimeInterval next;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now < next) return false;
    bool first = !next; // Leave time for a cartridge opened from Finder to arrive.
    next = now + 1;
    if (first) return false;
    @autoreleasepool {
        NSBundle *app = installed();
        NSString *new = app ? onDisk(app) : nil;
        // A restart that did not bring this version is not tried again.
        NSString *tried = NSProcessInfo.processInfo.environment[@"ECTOPLASM_RESTARTED"];
        if (!running || !new || [new compare:running options:NSNumericSearch] != NSOrderedDescending ||
            [new isEqualToString:tried]) return false;
        // The shell waits up to ten seconds for this app to go, then opens the new one.
        char *script = "n=0; while kill -0 \"$0\" 2>/dev/null && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done\n"
                       "exec /usr/bin/open -n --env \"ECTOPLASM_RESTARTED=$2\" \"$1\"";
        NSString *pid = @(getpid()).stringValue;
        char *arguments[] = {"sh", "-c", script, (char *)pid.UTF8String, (char *)app.bundlePath.fileSystemRepresentation,
                             (char *)new.UTF8String, NULL};
        pid_t child;
        return shell(arguments, "/dev/null", &child);
    }
}
