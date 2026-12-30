// LD_PRELOAD: moves the wall clock by SHOT_CLOCK_OFFSET seconds, so a shot's dates never depend on the day it is
// taken. The monotonic clock stays real, so timers and waits do too.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

static long offset(void) {
  static long value;
  static int known;
  if (!known) {
    const char *text = getenv("SHOT_CLOCK_OFFSET");
    value = text ? atol(text) : 0;
    known = 1;
  }
  return value;
}

int clock_gettime(clockid_t id, struct timespec *t) {
  static int (*real)(clockid_t, struct timespec *);
  if (!real) real = (int (*)(clockid_t, struct timespec *))dlsym(RTLD_NEXT, "clock_gettime");
  int r = real(id, t);
  if (r == 0 && (id == CLOCK_REALTIME || id == CLOCK_REALTIME_COARSE)) t->tv_sec += offset();
  return r;
}

int gettimeofday(struct timeval *restrict t, void *restrict zone) {
  (void)zone;
  struct timespec now;
  int r = clock_gettime(CLOCK_REALTIME, &now);
  if (r == 0 && t) {
    t->tv_sec = now.tv_sec;
    t->tv_usec = now.tv_nsec / 1000;
  }
  return r;
}

time_t time(time_t *out) {
  struct timespec now;
  clock_gettime(CLOCK_REALTIME, &now);
  if (out) *out = now.tv_sec;
  return now.tv_sec;
}
