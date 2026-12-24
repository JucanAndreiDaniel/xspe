/* horizon.h - the horizon resolute: the host interfaces on the Switch's Horizon, called with no SDK.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The interface is the one every resolute gives, the declarations of ../unix/unix.h, so a machine needs no change.
 * Guest memory is a window (CTIL_MEM_WINDOW) from the heap. The kernel's calls and the services' messages are
 * <build>/gen/hzsys.h, which tools/horizon/hzgen.lisp makes from src/os/horizon.
 */
#ifndef CTIL_HORIZON_H
#define CTIL_HORIZON_H

#include <stdint.h>

/* the software table of 4 KiB pages (unix.h) is off: a guest's aliased pages are refused by name */
#if defined(CTIL_FORCE_SOFT_ALIAS) && CTIL_FORCE_SOFT_ALIAS
#error "the horizon resolute has no software page table: CTIL_FORCE_SOFT_ALIAS is not for it"
#endif
#undef CTIL_SOFT_ALIAS
#define CTIL_SOFT_ALIAS 0

/* the sound's frames are stored in the output's own buffers (unix.h has the stubs of a build that has none) */
#ifdef CTIL_AUDIO_HORIZON_AUDOUT
#define CTIL_AUDIO_STORE 1
#include "audhz.h"
#endif

#include "unix.h"

#include "../window/window.h"

/* 0, or the result a program ends with whose loader's CONFIG has a mandatory entry that it does not know */
uint32_t hz_config_refused(const void *config);

/* placehz.c: a free range of BYTES of addresses that a mapping may go to -> its address, 0 none */
uint64_t hz_place_find(uint64_t bytes);

/* horizon.c: CLOSE runs before the program returns to its loader, for a file that holds handles */
void hz_closer(void (*close)(void));

/* disphz.c: a layer of the display, which vi gives. BINDER is its buffer queue's id */
struct hz_layer {
	uint32_t root, display_service, relay; /* sessions, 0: not open */
	uint64_t display, layer, binder;       /* BINDER 0: no layer */
};
/* the display "Default" opened and a stray layer on it -> 0, or the result of what failed */
uint32_t hz_layer_open(struct hz_layer *l);
void hz_layer_close(struct hz_layer *l);

/* the layer's frames: buffers of the program's own memory, given to the queue */
#define HZ_FRAMES 2u
struct hz_frames {
	uint32_t nvdrv, nvmap_fd, transfer; /* the session, /dev/nvmap, the transfer memory's handle */
	uint32_t width, height, stride;     /* stride in pixels */
	uint8_t *pixels[HZ_FRAMES];
	uint32_t slot;                      /* of the frame that hz_frame_begin gave */
};
/* the bytes of MEM for frames of WIDTH x HEIGHT */
uint64_t hz_frames_bytes(uint32_t width, uint32_t height);
/* HZ_FRAMES buffers of RGBA8888, pitch linear, in MEM (aligned to 4 KiB, hz_frames_bytes of it) -> 0, or the result
 * of what failed */
uint32_t hz_frames_open(struct hz_frames *f, struct hz_layer *l, uint32_t width, uint32_t height, void *mem);
/* a free buffer in PIXELS, then shown -> 0, or the result */
uint32_t hz_frame_begin(struct hz_frames *f, struct hz_layer *l, uint32_t **pixels);
uint32_t hz_frame_end(struct hz_frames *f, struct hz_layer *l);
void hz_frames_close(struct hz_frames *f, struct hz_layer *l);

/* the kit's machine, which hz_main (horizon.c) runs */
void CTIL_N(main)(void);

#endif
