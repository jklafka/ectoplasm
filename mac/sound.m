// One producer on the emulation thread and one Core Audio consumer.
// Queued samples never point into Blood-owned memory.
#import <AudioToolbox/AudioToolbox.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>
#include "../native/bar.h"

enum { capacity = 8192, chunk = 1024, most = 5120 };
static AudioQueueRef queue;
static int16_t ring[capacity];
static _Atomic uint64_t produced, consumed;
static bool started;

// Samples waiting beyond those already handed to Core Audio, or -1 while quiet.
int64_t sound_waiting(void) {
    return started ? (int64_t)(atomic_load(&produced) - atomic_load(&consumed)) : -1;
}

static void fill(void *ctx, AudioQueueRef q, AudioQueueBufferRef buffer) {
    (void)ctx;
    int16_t *out = buffer->mAudioData;
    uint64_t read = atomic_load(&consumed);
    uint64_t available = atomic_load(&produced) - read;
    // Sound that piles up while the device starts would stay late for good.
    if (available > most) {
        read += (available - most / 2) & ~1ULL;
        available = atomic_load(&produced) - read;
    }
    size_t count = available < chunk ? available : chunk;
    for (size_t i = 0; i < count; ++i) out[i] = ring[(read + i) % capacity];
    memset(out + count, 0, (chunk - count) * sizeof(*out));
    atomic_store(&consumed, read + count);
    buffer->mAudioDataByteSize = chunk * sizeof(*out);
    AudioQueueEnqueueBuffer(q, buffer, 0, NULL);
}

void gba_window_stop_audio(void) {
    if (queue) AudioQueueDispose(queue, true);
    queue = NULL;
    started = false;
    atomic_store(&consumed, 0);
    atomic_store(&produced, 0);
}

uint64_t gba_window_audio(const int16_t *samples, size_t count) {
    if (!queue) {
        AudioStreamBasicDescription format = {
            .mSampleRate = 32768, .mFormatID = kAudioFormatLinearPCM,
            .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            .mBytesPerPacket = 4, .mFramesPerPacket = 1, .mBytesPerFrame = 4,
            .mChannelsPerFrame = 2, .mBitsPerChannel = 16
        };
        if (AudioQueueNewOutput(&format, fill, NULL, NULL, NULL, 0, &queue)) return 0;
    }
    AudioQueueSetParameter(queue, kAudioQueueParam_Volume, bar_gain());
    uint64_t write = atomic_load(&produced);
    uint64_t freeCount = capacity - (write - atomic_load(&consumed));
    if (count > freeCount) count = freeCount;
    for (size_t i = 0; i < count; ++i) ring[(write + i) % capacity] = samples[i];
    atomic_store(&produced, write + count);
    if (!started && write + count >= 3 * chunk) {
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
    gba_window_stop_audio();
    return 0;
}
