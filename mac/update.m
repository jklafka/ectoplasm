// Starts update.sh from the app's own folder, and restarts into what it put there.
#import <AppKit/AppKit.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdatomic.h>
#include <sys/wait.h>
#include <unistd.h>
#include "update.h"

extern char **environ;

static NSString *running; // The version in memory.
static dispatch_queue_t queue;
static pid_t child; // The script, while it runs. Only the queue uses this.
static _Atomic UpdateState state;
static char coming[32]; // Written before the state that names it.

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

static bool newer(NSString *version) {
    return running && version && [version compare:running options:NSNumericSearch] == NSOrderedDescending;
}

static void tell(UpdateState now, NSString *version) {
    if (now != updateNone) strlcpy(coming, version.UTF8String, sizeof coming);
    state = now;
}

// Follow the script until it ends. It says "Updating 0.1.1 to 0.1.2" before it downloads.
static void follow(NSBundle *app, NSString *log) {
    if (waitpid(child, NULL, WNOHANG) != 0) {
        child = 0;
        NSString *version = onDisk(app);
        tell(newer(version) ? updateReady : updateNone, version);
        return;
    }
    NSString *text = [NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:nil];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *words = [line componentsSeparatedByString:@" "];
        if (words.count == 4 && [words[0] isEqual:@"Updating"] && state != updateDownloading) tell(updateDownloading, words[3]);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), queue, ^{ @autoreleasepool { follow(app, log); } });
}

UpdateState update_state(const char **version) {
    UpdateState now = state;
    *version = coming;
    return now;
}

void update_show(void *window) {
    static __weak NSWindow *last;
    static UpdateState shown;
    const char *version;
    UpdateState now = update_state(&version);
    NSWindow *here = (__bridge NSWindow *)window;
    if (here == last && now == shown) return;
    last = here;
    shown = now;
    here.subtitle = now == updateNone ? @"" : [NSString stringWithFormat:
        now == updateReady ? @"v%s opens next time" : @"Downloading v%s", version];
}

static void check(void) {
    if (child > 0) return; // The last one is still at it.
    NSBundle *app = installed();
    NSString *script = [app pathForResource:@"update" ofType:@"sh"], *path = app.bundlePath;
    // What is already in place need not be fetched again.
    NSString *version = app ? onDisk(app) : nil;
    if (!script || !version) return;

    NSString *log = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/Ectoplasm update.log"];
    char *arguments[] = {"sh", (char *)script.fileSystemRepresentation, (char *)path.fileSystemRepresentation,
                         (char *)version.UTF8String, NULL};
    if (!shell(arguments, log.fileSystemRepresentation, &child)) { child = 0; return; }
    follow(app, log);
}

void update_start(void) {
    static dispatch_source_t timer;
    if (timer) return;
    running = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    queue = dispatch_queue_create("update", NULL);
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
    // By the clock on the wall, so that time asleep counts.
    dispatch_source_set_timer(timer, dispatch_walltime(NULL, 0), 4 * 60 * 60 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ @autoreleasepool { check(); } });
    dispatch_resume(timer);
}

static NSString *restarted(void) { return NSProcessInfo.processInfo.environment[@"ECTOPLASM_RESTARTED"]; }

bool update_done(void) { return running && [running isEqualToString:restarted()]; }

// The version that a restart would bring. One that did not bring it is not tried again.
static NSString *next(NSBundle *app) {
    NSString *new = app ? onDisk(app) : nil;
    return newer(new) && ![new isEqualToString:restarted()] ? new : nil;
}

bool update_waiting(void) {
    static NSTimeInterval again;
    static bool waiting;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now < again) return waiting;
    bool first = !again; // Leave time for a cartridge opened from Finder to arrive.
    again = now + 1;
    if (first) return false;
    @autoreleasepool { waiting = next(installed()) != nil; }
    return waiting;
}

bool update_restart(void) {
    @autoreleasepool {
        NSBundle *app = installed();
        NSString *new = next(app);
        if (!new) return false;
        // The shell waits up to ten seconds for this app to go, then opens the new one.
        char *script = "n=0; while kill -0 \"$0\" 2>/dev/null && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done\n"
                       "exec /usr/bin/open -n --env \"ECTOPLASM_RESTARTED=$2\" \"$1\"";
        NSString *pid = @(getpid()).stringValue;
        char *arguments[] = {"sh", "-c", script, (char *)pid.UTF8String, (char *)app.bundlePath.fileSystemRepresentation,
                             (char *)new.UTF8String, NULL};
        pid_t opener;
        return shell(arguments, "/dev/null", &opener);
    }
}
