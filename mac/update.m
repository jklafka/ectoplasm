// Starts update.sh from the app's own folder.
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <spawn.h>
#include "update.h"

extern char **environ;

void update_start(void) {
    NSBundle *app = NSBundle.mainBundle;
    NSString *script = [app pathForResource:@"update" ofType:@"sh"], *path = app.bundlePath;
    NSString *version = app.infoDictionary[@"CFBundleShortVersionString"], *folder = path.stringByDeletingLastPathComponent;
    // Leave copies built from source alone. Only installed ones update.
    NSArray *installed = @[@"/Applications", [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]];
    if (!script || !version || ![installed containsObject:folder]) return;
    NSUserDefaults *settings = NSUserDefaults.standardUserDefaults;
    if ([settings objectForKey:@"AutoUpdate"] && ![settings boolForKey:@"AutoUpdate"]) return;

    NSString *log = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/Ectoplasm update.log"];
    char *arguments[] = {"sh", (char *)script.fileSystemRepresentation, (char *)path.fileSystemRepresentation,
                         (char *)version.UTF8String, NULL};
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&files, 1, log.fileSystemRepresentation, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    posix_spawn_file_actions_adddup2(&files, 1, 2);
    // Its own session, so that it can finish after the app has quit.
    posix_spawnattr_t how;
    posix_spawnattr_init(&how);
    posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT);
    pid_t child;
    int problem = posix_spawn(&child, "/bin/sh", &files, &how, arguments, environ);
    if (problem) NSLog(@"No update check: %s", strerror(problem));
    posix_spawnattr_destroy(&how);
    posix_spawn_file_actions_destroy(&files);
}
