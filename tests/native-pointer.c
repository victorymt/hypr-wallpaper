#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "virtual-pointer.h"

static struct zwlr_virtual_pointer_manager_v1 *manager;

static void global(void *data, struct wl_registry *registry, uint32_t name,
                   const char *interface, uint32_t version) {
    (void)data;
    (void)version;
    if (strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name) == 0)
        manager = wl_registry_bind(registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}

static void removed(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data;
    (void)registry;
    (void)name;
}

int main(int argc, char **argv) {
    const int move_only = (argc == 6 || argc == 8) && strcmp(argv[5], "--move-only") == 0;
    const int hold_ms = move_only && argc == 8 && strcmp(argv[6], "--hold-ms") == 0 ? atoi(argv[7]) : 0;
    const int drag = argc == 8 && strcmp(argv[5], "--drag") == 0;
    if (argc != 5 && !move_only && !drag) return 2;
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 3;
    struct wl_registry *registry = wl_display_get_registry(display);
    const struct wl_registry_listener listener = {global, removed};
    wl_registry_add_listener(registry, &listener, NULL);
    wl_display_roundtrip(display);
    if (!manager) {
        fprintf(stderr, "Compositor does not provide a virtual pointer\n");
        return 4;
    }
    struct zwlr_virtual_pointer_v1 *pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, NULL);
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    uint32_t time = (uint32_t)(now.tv_sec * 1000 + now.tv_nsec / 1000000);
    zwlr_virtual_pointer_v1_motion_absolute(pointer, time, atoi(argv[1]), atoi(argv[2]), atoi(argv[3]), atoi(argv[4]));
    zwlr_virtual_pointer_v1_frame(pointer);
    wl_display_roundtrip(display);
    if (drag) {
        const int start_x = atoi(argv[1]);
        const int start_y = atoi(argv[2]);
        const int end_x = atoi(argv[6]);
        const int end_y = atoi(argv[7]);
        zwlr_virtual_pointer_v1_button(pointer, time + 1, 272, WL_POINTER_BUTTON_STATE_PRESSED);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_roundtrip(display);
        usleep(20000);
        for (int step = 1; step <= 5; ++step) {
            const int x = start_x + (end_x - start_x) * step / 5;
            const int y = start_y + (end_y - start_y) * step / 5;
            zwlr_virtual_pointer_v1_motion_absolute(pointer, time + 1 + step,
                                                     x, y, atoi(argv[3]), atoi(argv[4]));
            zwlr_virtual_pointer_v1_frame(pointer);
            wl_display_roundtrip(display);
            usleep(20000);
        }
        zwlr_virtual_pointer_v1_button(pointer, time + 8, 272, WL_POINTER_BUTTON_STATE_RELEASED);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_roundtrip(display);
    } else if (!move_only) {
        zwlr_virtual_pointer_v1_button(pointer, time + 1, 272, WL_POINTER_BUTTON_STATE_PRESSED);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_roundtrip(display);
        zwlr_virtual_pointer_v1_button(pointer, time + 2, 272, WL_POINTER_BUTTON_STATE_RELEASED);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_roundtrip(display);
    } else if (hold_ms > 0) {
        usleep((useconds_t)hold_ms * 1000);
    }
    zwlr_virtual_pointer_v1_destroy(pointer);
    zwlr_virtual_pointer_manager_v1_destroy(manager);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    return 0;
}
