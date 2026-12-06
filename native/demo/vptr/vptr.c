// vptr X Y [clicks] [wheel]: a virtual pointer (zwlr_virtual_pointer_v1) on the bench sway: move to X,Y (logical px of a 2752x1152 output), click, wheel.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-virtual-pointer-client-protocol.h"
static struct zwlr_virtual_pointer_manager_v1 *mgr; static struct wl_seat *seat;
static void g(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v) {
    if (!strcmp(i, "zwlr_virtual_pointer_manager_v1")) mgr = wl_registry_bind(r, n, &zwlr_virtual_pointer_manager_v1_interface, 1);
    else if (!strcmp(i, "wl_seat") && !seat) seat = wl_registry_bind(r, n, &wl_seat_interface, 1);
}
static void gr(void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener rl = { g, gr };
int main(int argc, char **argv) {
    int x = atoi(argv[1]), y = atoi(argv[2]), clicks = argc > 3 ? atoi(argv[3]) : 1, wheel = argc > 4 ? atoi(argv[4]) : 0;
    struct wl_display *d = wl_display_connect(NULL);
    struct wl_registry *r = wl_display_get_registry(d); wl_registry_add_listener(r, &rl, NULL); wl_display_roundtrip(d);
    if (!mgr) { fprintf(stderr, "no zwlr_virtual_pointer_manager_v1\n"); return 1; }
    struct zwlr_virtual_pointer_v1 *p = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(mgr, seat);
    wl_display_roundtrip(d); usleep(800000);   // Qt learns of the new pointer capability
    uint32_t t = 1000;
    zwlr_virtual_pointer_v1_motion_absolute(p, t, x, y, 2752, 1152); zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep(300000);
    for (int i = 0; i < clicks; i++) {
        zwlr_virtual_pointer_v1_button(p, t += 50, 0x110, 1); zwlr_virtual_pointer_v1_frame(p);
        zwlr_virtual_pointer_v1_button(p, t += 50, 0x110, 0); zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep(300000);
    }
    if (wheel) { zwlr_virtual_pointer_v1_axis_source(p, 0); zwlr_virtual_pointer_v1_axis(p, t += 50, 0, wl_fixed_from_int(wheel)); zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep(300000); }
    zwlr_virtual_pointer_v1_destroy(p); wl_display_roundtrip(d);
    return 0;
}
