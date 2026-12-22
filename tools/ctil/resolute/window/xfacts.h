/* xfacts.h - the X server's facts a build of an X11 window back end bakes or asks (xraw.c, winx11.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * One struct, the same fields either way: with the window build model native (XSPE_WINDOW_MODEL=native,
 * KIT_MODEL_WINDOW_DYNAMIC 0) a const initialised from x11facts.h, which tools/x11probe writes at configure from the target
 * server (XSPE_X11_DISPLAY, else DISPLAY), with XRAW_BAKED_<EXT> 0 or 1 for each extension so that the code of an
 * absent one is not compiled (XRAW_CAN); dynamic (KIT_MODEL_WINDOW_DYNAMIC 1), a variable filled at run time.
 */
#ifndef CTIL_XFACTS_H
#define CTIL_XFACTS_H

#include <stdint.h>

#ifndef KIT_MODEL_WINDOW_DYNAMIC
#define KIT_MODEL_WINDOW_DYNAMIC 1
#endif

/* the extensions xraw speaks; their names as QueryExtension takes them */
enum { XE_BIGREQ, XE_SHM, XE_PRESENT, XE_RANDR, XE_XFIXES, XE_XI, XE_DRI3, XE_RENDER, XE_N };
static const char *const xr_ext_name[XE_N] = {
	"BIG-REQUESTS", "MIT-SHM", "Present", "RANDR", "XFIXES", "XInputExtension", "DRI3", "RENDER"
};
/* the version each is asked for (the newest whose requests xraw knows) */
static const uint16_t xr_ext_want[XE_N][2] = {
	{0, 0}, {1, 2}, {1, 4}, {1, 6}, {6, 0}, {2, 4}, {1, 4}, {0, 11}
};

struct xraw_ext_facts {
	uint8_t present, major, event, error;   /* QueryExtension's reply */
	uint16_t vmaj, vmin;                    /* the version the server agreed to */
};
/* the server's facts: the same fields baked (x11facts.h: XRAW_FACTS_INIT) or filled at run time */
struct xraw_facts {
	char vendor[64];
	uint32_t release;
	uint32_t root_visual;
	uint8_t root_depth, pix_bpp, pix_pad, reserved;   /* depth 24's pixmap format: bits a pixel, scanline pad */
	uint32_t refresh_mhz;                             /* RandR's first CRTC mode with a rate, 0 unknown */
	uint32_t render_format;                           /* RENDER's PICTFORMAT of the root visual, 0 none */
	uint32_t max_request;                             /* 4-byte units: BIG-REQUESTS' or the setup's */
	struct xraw_ext_facts ext[XE_N];
};

#if KIT_MODEL_WINDOW_DYNAMIC
static struct xraw_facts XF __attribute__((unused));
/* every extension's code compiled; its presence a run-time test */
#define XRAW_CAN(e) 1
#else
#include "x11facts.h"   /* XRAW_FACTS_INIT, XRAW_BAKED_<ext> (tools/x11probe, at configure) */
static const struct xraw_facts XF = XRAW_FACTS_INIT;
#define XRAW_CAN(e) XRAW_BAKED_##e
#endif
#define XRAW_HAS(e) (XRAW_CAN(e) && XF.ext[XE_##e].present)
#define XRAW_MAJOR(e) (XF.ext[XE_##e].major)
#define XRAW_VER(e, maj, min) (XF.ext[XE_##e].vmaj > (maj) || (XF.ext[XE_##e].vmaj == (maj) && XF.ext[XE_##e].vmin >= (min)))

#endif
