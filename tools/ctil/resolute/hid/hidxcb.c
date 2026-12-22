/* hidxcb.c - the XCB input back ends (XSPE_INPUT_HOST=x11_xinput, x11_core): the abstract HID state (hid.h) from
 * the device events of the x11_xcb (or x11_xlib) window's XCB connection (winx11.c: its pump hands them here).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with CTIL_XCB_INPUT (cmake/kit.cmake); with CTIL_XCB_XI2 (x11_xinput) the window selects XI2's raw
 * events on the root through xcb-xinput and the keys and buttons are theirs; x11_core takes the core events
 * [XI2PROTO] [XPROTO] [XCB]. Each event is read where XCB put it (xcb_poll_for_event's buffer, freed by the pump).
 */
#include <stdint.h>
#include <string.h>

#include <xcb/xcb.h>

#include "hid.h"
#include "../window/window.h"

static void x11_input_pump(void)
{
	CTIL_N(host_win_pump)();
}

#include "hidx11.c"

uint8_t CTIL_N(xcb_xi_opcode);   /* winx11.c: XI's major opcode when XI2's raw events are selected */

void CTIL_N(xcb_input_event)(const xcb_generic_event_t *e, uint64_t ns)
{
	const uint8_t *p = (const uint8_t *)e;
	uint8_t t = e->response_type & 0x7F;
	uint16_t ev;
	uint32_t detail, flags;
	if (t == XCB_GE_GENERIC) {
		/* xcb_input_raw_key_press_event_t and the others: the same head as the wire's [XI2PROTO] */
		if (!CTIL_N(xcb_xi_opcode) || p[1] != CTIL_N(xcb_xi_opcode) || !x11_focused())
			return;
		memcpy(&ev, p + 8, 2);
		memcpy(&detail, p + 16, 4);
		memcpy(&flags, p + 24, 4);
		if (ev == 13 && !(flags & (1u << 16)))
			x11_key(detail, 1, ns);
		else if (ev == 14)
			x11_key(detail, 0, ns);
		else if (ev == 15 || ev == 16)
			x11_button(detail, ev == 15, ns);
		return;
	}
	if (t == XCB_MOTION_NOTIFY || t == XCB_BUTTON_PRESS || t == XCB_BUTTON_RELEASE) {
		const xcb_motion_notify_event_t *m = (const xcb_motion_notify_event_t *)e;
		uint32_t k;
		x11_px = m->event_x;
		x11_py = m->event_y;
		for (k = 0; k < CTIL_WIN_N; k++)
			if ((xcb_window_t)(uintptr_t)CTIL_N(win_native)(k, CTIL_WIN_NATIVE_XCB_WINDOW) == m->event) {
				x11_pw = k;
				break;
			}
	}
	if (CTIL_N(xcb_xi_opcode))
		return;   /* XI2's raw events have the keys and the buttons */
	if (t == XCB_KEY_PRESS || t == XCB_KEY_RELEASE)
		x11_key(((const xcb_key_press_event_t *)e)->detail, t == XCB_KEY_PRESS, ns);
	else if (t == XCB_BUTTON_PRESS || t == XCB_BUTTON_RELEASE)
		x11_button(((const xcb_button_press_event_t *)e)->detail, t == XCB_BUTTON_PRESS, ns);
}
