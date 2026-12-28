#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include "device.h"
#include <stdio.h>

#ifdef _WIN32
#include <windows.h>
#include <psapi.h>

static double processorSeconds(void) {
    FILETIME born, died, inside, outside;
    if (!GetProcessTimes(GetCurrentProcess(), &born, &died, &inside, &outside)) return 0;
    ULARGE_INTEGER a = {{inside.dwLowDateTime, inside.dwHighDateTime}}, b = {{outside.dwLowDateTime, outside.dwHighDateTime}};
    return (double)(a.QuadPart + b.QuadPart) / 1e7;
}

static double megabytes(void) {
    PROCESS_MEMORY_COUNTERS counters;
    return K32GetProcessMemoryInfo(GetCurrentProcess(), &counters, sizeof counters) ? counters.WorkingSetSize / 1048576.0 : 0;
}
#else
#include <sys/resource.h>
#include <unistd.h>

static double processorSeconds(void) {
    struct rusage use;
    if (getrusage(RUSAGE_SELF, &use)) return 0;
    return (double)(use.ru_utime.tv_sec + use.ru_stime.tv_sec) + (double)(use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6;
}

#ifdef __APPLE__
#include <mach/mach.h>

static double megabytes(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count)) return 0;
    return (double)info.phys_footprint / 1048576; // What Activity Monitor shows.
}
#else
static double megabytes(void) {
    unsigned long all, resident = 0;
    FILE *file = fopen("/proc/self/statm", "r");
    if (!file) return 0;
    if (fscanf(file, "%lu %lu", &all, &resident) != 2) resident = 0;
    fclose(file);
    return (double)resident * (double)sysconf(_SC_PAGESIZE) / 1048576;
}
#endif
#endif

double battery_drain(double now, int battery, bool plugged) {
    static int last = -1, first;
    static double since, rate;
    if (battery < 0 || plugged || battery > last) { // Start over. The step under way is not whole.
        last = plugged ? -1 : battery;
        since = rate = 0;
        return 0;
    }
    if (battery < last) {
        last = battery;
        if (since == 0) {
            since = now;
            first = battery;
        } else if (now > since) {
            rate = (first - battery) * 3600 / (now - since);
        }
    }
    return rate;
}

void device_text(char *out, size_t size, double now, int battery, bool plugged, int heat) {
    static double lastTime, lastWork;
    double work = processorSeconds(), passed = now - lastTime;
    double cores = lastTime > 0 && passed > 0 ? (work - lastWork) / passed : 0;
    lastTime = now;
    lastWork = work;
    double drain = battery_drain(now, battery, plugged);
    int used = snprintf(out, size, "App: CPU %.1f cores   RAM %.0f MB", cores, megabytes());
    if (heat >= 0 && heat <= 3) {
        static const char *const names[] = {"normal", "warm", "hot", "critical"};
        used += snprintf(out + used, size - used, "   Heat %s", names[heat]);
    }
    if (battery < 0) return;
    used += snprintf(out + used, size - used, "   Battery %d%%", battery);
    if (plugged) snprintf(out + used, size - used, " plugged in");
    else if (drain > 0) snprintf(out + used, size - used, ", -%.0f%%/h", drain);
}
