/* hidxraw.c - the x11_raw input back ends (XSPE_INPUT_HOST=x11_raw, x11_raw_xi2, x11_raw_core): the abstract HID
 * state (hid.h) from the device events of the x11_raw window's connection (winxraw.c: one connection, one pump).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with CTIL_XRAW_INPUT (cmake/kit.cmake); with CTIL_XRAW_XI2 the window selects XI2's raw events on the
 * root (x11_raw, x11_raw_xi2), and with CTIL_XRAW_XI2_ONLY too the core key and button events are left out
 * (x11_raw_xi2); without CTIL_XRAW_XI2 the core events alone (x11_raw_core). x11_raw takes XI2's where the server
 * has XI 2.0 or later, the core ones otherwise [XI2PROTO] [XPROTO].
 *
 * The events are parsed in place, in the window's receive buffer, at the guest's sample (hidb_pump: the window's
 * non-blocking pump): no queue but the key events', no copy.
 *   core      KeyPress/KeyRelease detail: the keycode; ButtonPress/Release detail: the button; event-x, event-y
 *             (and MotionNotify's) the pointer's place in the window
 *   XI2 raw   RawKeyPress/Release detail: the keycode (XIKeyRepeat's repeats dropped); RawButtonPress/Release
 *             detail: the button; RawMotion: valuators 0 and 1, summed (the device's relative motion)
 */
#include <stdint.h>
#include <string.h>

#include "hid.h"
#include "../window/window.h"

static void x11_input_pump(void)
{
	CTIL_N(host_win_pump)();
}

#include "hidx11.c"

int CTIL_N(xraw_xi2);   /* winxraw.c: XI2's raw events selected on this connection */

static inline uint16_t rd16(const uint8_t *p) { uint16_t x; memcpy(&x, p, 2); return x; }
static inline uint32_t rd32(const uint8_t *p) { uint32_t x; memcpy(&x, p, 4); return x; }

void CTIL_N(xraw_input)(const uint8_t *p, uint32_t len, int w, uint64_t ns)
{
	uint8_t t = p[0] & 0x7F;
	if (t == 35) {
		/* an XI2 raw event (winxraw.c sends only XI's GenericEvents here) */
		uint16_t ev = rd16(p + 8);
		uint32_t detail = rd32(p + 16), flags = rd32(p + 24), mlen = rd16(p + 22);
		if (!x11_focused())
			return;
		switch (ev) {
		case 13:                                    /* XI_RawKeyPress */
			if (!(flags & (1u << 16)))          /* XIKeyRepeat */
				x11_key(detail, 1, ns);
			return;
		case 14:                                    /* XI_RawKeyRelease */
			x11_key(detail, 0, ns);
			return;
		case 15:                                    /* XI_RawButtonPress */
		case 16:                                    /* XI_RawButtonRelease */
			x11_button(detail, ev == 15, ns);
			return;
		case 17: {                                  /* XI_RawMotion: the mask, then FP3232 a set valuator */
			const uint8_t *m = p + 32, *v = p + 32 + 4 * mlen;
			uint32_t bits = mlen ? rd32(m) : 0;
			if (32 + 4 * mlen + 8u * (uint32_t)((bits & 1) + (bits >> 1 & 1)) > len)
				return;
			if (bits & 1) {
				x11_rel_x += (int32_t)rd32(v);
				v += 8;
			}
			if (bits & 2)
				x11_rel_y += (int32_t)rd32(v);
			x11_stamp = ns;
			return;
		}
		default:
			return;
		}
	}
	/* a core event: the window's (it has the focus, or the pointer) */
	if (t == 6 || t == 4 || t == 5) {
		x11_px = (int16_t)rd16(p + 24);
		x11_py = (int16_t)rd16(p + 26);
		if (w >= 0 && w < CTIL_WIN_N)
			x11_pw = (uint32_t)w;
	}
#ifndef CTIL_XRAW_XI2_ONLY
	if (CTIL_N(xraw_xi2))
		return;   /* XI2's raw events have the keys and the buttons */
	if (t == 2 || t == 3)
		x11_key(p[1], t == 2, ns);
	else if (t == 4 || t == 5)
		x11_button(p[1], t == 4, ns);
#endif
}
