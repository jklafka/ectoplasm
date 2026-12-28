#pragma once
#import <UIKit/UIKit.h>

// Input numbers match the names in src/controls.blood.
enum { keyTab = 133, padA = 192, padB, padX, padY, padL, padR, padStart = 202, padSelect,
       padUp, padDown, padLeft, padRight };

// Status bits about other devices, explained in sdl/player.c.
enum { statusSave = 8, statusPair = 1 << 12, statusStopPairing = 1 << 13, statusYes = 1 << 14, statusNo = 1 << 15, statusForget = 1 << 16 };

// Between the main thread and the one that runs the emulator. In host.m.
void host_start(NSString *path, BOOL resume);     // Begin playing. An empty path is the built-in game.
void host_play(NSString *path, BOOL resume);      // Change to another game.
void host_hold(const uint64_t *bits); // The 256 inputs the touch controls hold now.
void host_tap(unsigned code);        // Press an input for one frame.
void host_stick(double x, double y); // The circle pad, from -1 to 1. Right and up are positive.
void host_touch(int x, int y);       // A dot of the lower screen, or -1 for no touch.
void host_measure(NSString *path);   // Print how fast a Nintendo 3DS cartridge runs, then end the app.
void host_pause(BOOL paused);
void host_hide(void (^saved)(void)); // Save everything, then stop until host_show.
void host_show(void);
void host_status(uint64_t bits);     // Tell the player once: see the bits below.
void host_stop_work(void);           // Leave the game as large as it is.
void host_code(NSString *code);      // A pairing code from another device, typed or from a link.
NSString *host_game(void);           // The game being played, or an empty path.

// Shapes of the picture, as in src/player.blood.
enum { plain, television, twoScreens };

// What the emulator asks the screen to do. Called on the main thread.
@protocol HostScreen
- (void)openWidth:(size_t)width height:(size_t)height shape:(int)shape;
- (void)showPicture:(CGImageRef)picture;
- (void)showNotice:(NSString *)notice;
- (void)showPerformance:(NSString *)console; // Numbers about the emulated console, once a second.
- (void)showPaused:(BOOL)paused; // By the player, with the pause button or a gamepad.
- (void)showProgress:(NSString *)game part:(float)part; // A game is made smaller. 1 ends it.
- (void)tell:(NSString *)title message:(NSString *)message;
- (void)pairing:(NSString *)code; // Show this device's code. Empty takes it away.
- (void)ask:(NSString *)question; // Go on from another device? The first line is the question.
@end

void host_screen(id<HostScreen> screen);

// Touch buttons. Each one is an input number from the list above. In controls.m.
@interface ControlPad : UIView
@property BOOL circle;    // A stick on the left, with the direction pad beside or below it.
@property CGRect lower;   // A screen that feels touches, 320 by 240 dots, or empty.
- (void)arrangeIn:(CGRect)area wide:(BOOL)wide shoulders:(BOOL)shoulders four:(BOOL)four;
@end

// Cartridges in the app's own folder. In library.m.
@interface Library : UITableViewController
+ (NSString *)folder;
// Copy a file in unless it is there already. Nil and a reason when it cannot be used.
+ (NSString *)import:(NSURL *)file problem:(NSString **)problem;
@property BOOL initial;
@property (copy) NSString *imported;
- (void)showImport:(NSString *)path problem:(NSString *)problem;
@property (copy) void (^choose)(NSString *path, BOOL resume);
@end
