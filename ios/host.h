#pragma once
#import <UIKit/UIKit.h>

// Input numbers match the names in src/controls.blood.
enum { keyTab = 133, padA = 192, padB, padX, padY, padL, padR, padStart = 202, padSelect,
       padUp, padDown, padLeft, padRight };

// Status bits about other devices, explained in sdl/player.c.
enum { statusPair = 1 << 12, statusStopPairing = 1 << 13, statusYes = 1 << 14, statusNo = 1 << 15, statusForget = 1 << 16 };

// Between the main thread and the one that runs the emulator. In host.m.
void host_start(NSString *path, BOOL resume);     // Begin playing. An empty path is the built-in game.
void host_play(NSString *path, BOOL resume);      // Change to another game.
void host_hold(const uint64_t *bits); // The 256 inputs the touch controls hold now.
void host_tap(unsigned code);        // Press an input for one frame.
void host_pause(BOOL paused);
void host_hide(void (^saved)(void)); // Save everything, then stop until host_show.
void host_show(void);
void host_status(uint64_t bits);     // Tell the player once: see the bits below.
void host_code(NSString *code);      // A pairing code from another device, typed or from a link.
NSString *host_game(void);           // The game being played, or an empty path.

// What the emulator asks the screen to do. Called on the main thread.
@protocol HostScreen
- (void)openWidth:(size_t)width height:(size_t)height television:(BOOL)television;
- (void)showPicture:(CGImageRef)picture;
- (void)showNotice:(NSString *)notice;
- (void)tell:(NSString *)title message:(NSString *)message;
- (void)pairing:(NSString *)code; // Show this device's code. Empty takes it away.
- (void)ask:(NSString *)question; // Go on from another device? The first line is the question.
@end

void host_screen(id<HostScreen> screen);

// Touch buttons. Each one is an input number from the list above. In controls.m.
@interface ControlPad : UIView
- (void)arrangeIn:(CGRect)area wide:(BOOL)wide shoulders:(BOOL)shoulders four:(BOOL)four;
@end

// Cartridges in the app's own folder. In library.m.
@interface Library : UITableViewController
+ (NSString *)folder;
// Copy a file in unless it is there already. Nil and a reason when it cannot be used.
+ (NSString *)import:(NSURL *)file problem:(NSString **)problem;
@property BOOL initial;
@property (copy) void (^choose)(NSString *path, BOOL resume);
@end
