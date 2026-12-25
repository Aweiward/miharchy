// LD_PRELOAD for core and its host: every byte written to a file under $WRITES_ROOT, one line per call in $WRITES_LOG:
// ms since the epoch, bytes, path. A temporary file that is gone by the end of a run still has its lines.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <sys/uio.h>
#include <time.h>
#include <unistd.h>

static void record(int fd, ssize_t n) {
    const char *root = getenv("WRITES_ROOT"), *log = getenv("WRITES_LOG");
    if (n <= 0 || !root || !log) return;
    char link[64], path[4096], line[4200];
    snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
    ssize_t len = readlink(link, path, sizeof path - 1);
    if (len <= 0) return;
    path[len] = 0;
    if (strncmp(path, root, strlen(root)) != 0) return;
    struct timespec t;
    clock_gettime(CLOCK_REALTIME, &t);
    int m = snprintf(line, sizeof line, "%lld\t%zd\t%s\n", (long long)t.tv_sec * 1000 + t.tv_nsec / 1000000, n, path);
    int out = open(log, O_WRONLY | O_APPEND | O_CREAT, 0600);
    if (out < 0) return;
    syscall(SYS_write, out, line, (size_t)m);
    close(out);
}

#define WRAP(name, params, args) \
    ssize_t name params { static ssize_t (*real) params; if (!real) real = dlsym(RTLD_NEXT, #name); ssize_t n = real args; record(fd, n); return n; }

WRAP(write, (int fd, const void *b, size_t c), (fd, b, c))
WRAP(pwrite, (int fd, const void *b, size_t c, off_t o), (fd, b, c, o))
WRAP(pwrite64, (int fd, const void *b, size_t c, off64_t o), (fd, b, c, o))
WRAP(writev, (int fd, const struct iovec *v, int c), (fd, v, c))
WRAP(pwritev, (int fd, const struct iovec *v, int c, off_t o), (fd, v, c, o))
WRAP(sendfile, (int fd, int in, off_t *o, size_t c), (fd, in, o, c))
WRAP(sendfile64, (int fd, int in, off64_t *o, size_t c), (fd, in, o, c))
WRAP(copy_file_range, (int in, off64_t *io, int fd, off64_t *oo, size_t c, unsigned f), (in, io, fd, oo, c, f))
