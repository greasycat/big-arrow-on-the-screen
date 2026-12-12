#define _GNU_SOURCE
#include <sys/mman.h>
#include <unistd.h>
#include "CWayland.h"

const struct wl_interface *cwayland_interface(enum cwayland_global global) {
    switch (global) {
    case CWAYLAND_COMPOSITOR: return &wl_compositor_interface;
    case CWAYLAND_SHM: return &wl_shm_interface;
    case CWAYLAND_OUTPUT: return &wl_output_interface;
    case CWAYLAND_LAYER_SHELL: return &zwlr_layer_shell_v1_interface;
    case CWAYLAND_VIEWPORTER: return &wp_viewporter_interface;
    case CWAYLAND_SEAT: return &wl_seat_interface;
    }
    return NULL;
}

int cwayland_anonymous_file(size_t size) {
    int fd = memfd_create("bigarrow", MFD_CLOEXEC);
    if (fd < 0) return -1;
    if (ftruncate(fd, (off_t)size) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}
