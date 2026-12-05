/* sdl3.h - the sdl3 resolute: the window the presenter shows frames in, and audio out.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * No description code calls SDL directly: the vulkan resolute's device
 * layer (tools/ctil/resolute/vulkan/present.c, built with CTIL_HAVE_SDL3)
 * opens the window, takes the instance extensions and the surface from
 * here, and polls the window's events (host-vkp-poll). The description
 * sees the window only as a mode of host-vkp-open.
 */
#ifndef CTIL_SDL3_H
#define CTIL_SDL3_H

#include <stdint.h>

#include "ctilrt.h"

/* Audio (built with CTIL_HAVE_SDL3, the unix resolute's mixer calls these):
 * the guest's output as 48 kHz stereo signed 16-bit little-endian, to SDL's
 * default playback device. */
/* open the device stream -> 0, or -1 (no audio device: frames are dropped) */
int CTIL_N(sdl3_audio_open)(void);
/* queue N bytes of frames; dropped while more than MAX_MS are queued */
void CTIL_N(sdl3_audio_push)(const void *frames, uint32_t n, uint32_t max_ms);
void CTIL_N(sdl3_audio_close)(void);

/* Input (CTIL_HAVE_SDL3: the unix resolute's pads ask here, unless
 * <PREFIX>_INPUT=none): pad 0 is the first gamepad and, with a window, the
 * keyboard (docs/run.md). DIGITAL gets CellPadData's digital1 | digital2
 * << 8, AXES right x, right y, left x, left y from the top byte -> 0, or
 * -1 for no input on PORT */
int CTIL_N(sdl3_pad)(uint32_t port, uint32_t *digital, uint32_t *axes);
/* the window's mouse as touch panel PANEL: its left button (PANEL 0) or its
 * right button (1) held over the window -> 0 with X and Y its place, 0..65535
 * across the window from the top left; -1 when not held, or no window */
int CTIL_N(sdl3_pointer)(uint32_t panel, uint32_t *x, uint32_t *y);

#ifdef VK_VERSION_1_0
/* 1 when a display can be opened (a window makes sense) */
int CTIL_N(sdl3_available)(void);
/* open a window of WIDTH x HEIGHT -> 0, or -1 */
int CTIL_N(sdl3_open)(uint32_t width, uint32_t height);
/* the window's title is TEXT from now on; a failure is said */
void CTIL_N(sdl3_title)(const char *text);
/* the instance extensions a surface of the window needs */
const char *const *CTIL_N(sdl3_instance_extensions)(uint32_t *count);
/* the window's surface -> 0, or -1 */
int CTIL_N(sdl3_surface)(VkInstance instance, VkSurfaceKHR *surface);
/* handle the window's events -> 1 once it was asked to close */
int CTIL_N(sdl3_poll)(void);
void CTIL_N(sdl3_close)(void);
#endif

#endif
