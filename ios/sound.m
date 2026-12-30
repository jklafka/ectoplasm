// One producer on the emulation thread and one Core Audio consumer.
// Queued samples never point into Blood-owned memory.
#import <AVFAudio/AVFAudio.h>
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>
#include "../native/bar.h"

enum { capacity = 16384, chunk = 1024 };
static AudioQueueRef queue;
static int16_t ring[capacity];
static _Atomic uint64_t produced, consumed;
static bool started;
static double retryAt; // A call or another app can hold the sound for a while.
static _Atomic int rest = 2048; // Samples that should wait, besides those in Core Audio.
static bool dry;                // Silent until enough samples wait again. Only for fill.

// A longer rest covers pictures that take long, and makes the sound later.
void sound_rest(int samples) { atomic_store(&rest, samples); }

// Samples waiting beyond those already handed to Core Audio, or -1 while quiet.
int64_t sound_waiting(void) {
    return started ? (int64_t)(atomic_load(&produced) - atomic_load(&consumed)) : -1;
}

static void fill(void *ctx, AudioQueueRef q, AudioQueueBufferRef buffer) {
    (void)ctx;
    int16_t *out = buffer->mAudioData;
    uint64_t read = atomic_load(&consumed);
    uint64_t available = atomic_load(&produced) - read;
    uint64_t enough = atomic_load(&rest);
    // Sound that piles up while the device starts would stay late for good.
    if (available > enough + 3 * chunk) {
        read += (available - enough - chunk) & ~1ULL;
        available = atomic_load(&produced) - read;
    }
    // Once nothing is left, one short silence sounds better than a break in
    // every buffer until the reserve has slowly grown back.
    bool rising = dry && available >= enough, falling = !dry && available < chunk;
    if (rising) dry = false;
    size_t count = dry ? 0 : available < chunk ? available : chunk;
    for (size_t i = 0; i < count; ++i) {
        int32_t sample = ring[(read + i) % capacity];
        // Fade out and in, because a sudden step is a click.
        if (rising) sample = sample * (int32_t)i / chunk;
        if (falling) sample = sample * (int32_t)(count - i) / (int32_t)count;
        out[i] = (int16_t)sample;
    }
    if (falling) dry = true;
    memset(out + count, 0, (chunk - count) * sizeof(*out));
    atomic_store(&consumed, read + count);
    buffer->mAudioDataByteSize = chunk * sizeof(*out);
    AudioQueueEnqueueBuffer(q, buffer, 0, NULL);
}

void gba_window_stop_audio(void) {
    if (queue) AudioQueueDispose(queue, true);
    queue = NULL;
    started = dry = false;
    atomic_store(&consumed, 0);
    atomic_store(&produced, 0);
}

uint64_t gba_window_audio(const int16_t *samples, size_t count) {
    if (!queue) {
        if (CACurrentMediaTime() < retryAt) return 1;
        // Without this category the phone's silent mode would silence games.
        // Mixing lets music or a book from another app go on.
        @autoreleasepool {
            AVAudioSession *session = AVAudioSession.sharedInstance;
            NSError *error = nil;
            if (![session setCategory:AVAudioSessionCategoryPlayback
                         withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&error] || ![session setActive:YES error:&error])
                NSLog(@"The sound is not available: %@", error);
        }
        AudioStreamBasicDescription format = {
            .mSampleRate = 32768, .mFormatID = kAudioFormatLinearPCM,
            .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            .mBytesPerPacket = 4, .mFramesPerPacket = 1, .mBytesPerFrame = 4,
            .mChannelsPerFrame = 2, .mBitsPerChannel = 16
        };
        if (AudioQueueNewOutput(&format, fill, NULL, NULL, NULL, 0, &queue)) goto fail;
    }
    AudioQueueSetParameter(queue, kAudioQueueParam_Volume, bar_gain());
    uint64_t write = atomic_load(&produced);
    uint64_t freeCount = capacity - (write - atomic_load(&consumed));
    if (count > freeCount) count = freeCount;
    for (size_t i = 0; i < count; ++i) ring[(write + i) % capacity] = samples[i];
    atomic_store(&produced, write + count);
    if (!started && write + count >= 3 * chunk + (uint64_t)atomic_load(&rest)) {
        for (int i = 0; i < 3; ++i) {
            AudioQueueBufferRef buffer;
            if (AudioQueueAllocateBuffer(queue, chunk * sizeof(int16_t), &buffer)) goto fail;
            fill(NULL, queue, buffer);
        }
        if (AudioQueueStart(queue, NULL)) goto fail;
        started = true;
    }
    return 1;
fail:
    // Zero would keep the game silent for good.
    NSLog(@"The sound did not start. Trying again in a second.");
    gba_window_stop_audio();
    retryAt = CACurrentMediaTime() + 1;
    return 1;
}
