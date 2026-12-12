#ifndef CWAYLAND_H
#define CWAYLAND_H

#include <stddef.h>
#include <wayland-client.h>
#include "wlr-layer-shell-unstable-v1-client-protocol.h"
#include "viewporter-client-protocol.h"

/// The globals bigarrow binds. Swift cannot take the address of an imported `extern const`, and
/// libwayland compares interface pointers, so the interfaces are handed over from C.
enum cwayland_global {
    CWAYLAND_COMPOSITOR,
    CWAYLAND_SHM,
    CWAYLAND_OUTPUT,
    CWAYLAND_LAYER_SHELL,
    CWAYLAND_VIEWPORTER,
    CWAYLAND_SEAT,
};

const struct wl_interface *cwayland_interface(enum cwayland_global global);

/// An anonymous, already sized shared-memory file for wl_shm, or -1 with errno set.
int cwayland_anonymous_file(size_t size);

#endif
