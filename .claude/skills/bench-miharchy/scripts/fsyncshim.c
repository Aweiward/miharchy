// LD_PRELOAD shim for core: logs every fsync and fdatasync, and can make the ones on matching files slow.
//   FSYNC_LOG=<file>          one line per call: start (epoch ms, 3 decimals), duration (ms, 3 decimals), call, path
//   FSYNC_DELAY_MS=<ms>       sleep this long before each matching call
//   FSYNC_DELAY_MATCH=<text>  only paths holding this text (default: every path)
//   FSYNC_DELAY_ON=<file>     only while this file exists, so a step can turn the slow save on and off
// Build: cc -shared -fPIC -O2 -o fsyncshim.so fsyncshim.c -ldl
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static double now(clockid_t c) { struct timespec t; clock_gettime(c, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }

static void path_of(int fd, char *out, size_t n) {
    char link[64];
    snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
    ssize_t k = readlink(link, out, n - 1);
    out[k > 0 ? k : 0] = 0;
}

static void maybe_delay(const char *path) {
    const char *ms = getenv("FSYNC_DELAY_MS"), *match = getenv("FSYNC_DELAY_MATCH"), *on = getenv("FSYNC_DELAY_ON");
    if (!ms || atoi(ms) <= 0) return;
    if (match && *match && !strstr(path, match)) return;
    if (on && *on && access(on, F_OK) != 0) return;
    struct timespec t = { atoi(ms) / 1000, (atoi(ms) % 1000) * 1000000L };
    nanosleep(&t, NULL);
}

static void record(const char *call, double wall, double took, const char *path) {
    const char *log = getenv("FSYNC_LOG");
    if (!log || !*log) return;
    char line[4352];
    int n = snprintf(line, sizeof line, "%.3f\t%.3f\t%s\t%s\n", wall, took, call, path);
    int fd = open(log, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    if (fd < 0) return;
    if (write(fd, line, n) < 0) {}
    close(fd);
}

#define WRAP(name)                                                         \
    int name(int fd) {                                                     \
        static int (*real)(int);                                           \
        if (!real) real = (int (*)(int))dlsym(RTLD_NEXT, #name);           \
        char path[4096];                                                   \
        path_of(fd, path, sizeof path);                                    \
        double wall = now(CLOCK_REALTIME), t0 = now(CLOCK_MONOTONIC);      \
        maybe_delay(path);                                                 \
        int r = real(fd);                                                  \
        record(#name, wall, now(CLOCK_MONOTONIC) - t0, path);              \
        return r;                                                          \
    }

WRAP(fsync)
WRAP(fdatasync)
