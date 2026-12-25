/* hidwlraw.c - the wayland_raw input back ends (XSPE_INPUT_HOST=wayland_raw, wayland_raw_evdev,
 * wayland_raw_hidraw): the abstract HID state (hid.h) from the raw Wayland wl_seat / wl_keyboard / wl_pointer
 * events delivered on winwlraw.c's wire socket (zero libwayland-client, zero libxkbcommon, zero libinput),
 * optionally composed at build time with kernel evdev or Linux hidraw gamepads.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with CTIL_WLRAW_INPUT (cmake/kit.cmake). wl_keyboard.key carries Linux evdev keycodes directly
 * [WAYLAND]; hidevdev.h translates them to USB HID page 07h usages [EVDEV-CODES] [HID-UT] [KEYCODEMAPDB].
 * wl_pointer.button carries Linux evdev button codes (0x110 BTN_LEFT -> panel 0, 0x111 BTN_RIGHT -> panel 1).
 * On wl_keyboard.leave, every held key is released so no key sticks after focus leaves.
 */
#include <stdint.h>

#include "hid.h"
#include "hidevdev.h"
#include "../window/window.h"

#ifdef CTIL_EVDEV_PADS_ONLY
void CTIL_N(evdev_pad_pump)(void);
int CTIL_N(evdev_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6]);
uint64_t CTIL_N(evdev_pad_stamp)(uint32_t slot);
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
void CTIL_N(hidraw_pad_pump)(void);
int CTIL_N(hidraw_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6]);
uint64_t CTIL_N(hidraw_pad_stamp)(uint32_t slot);
#endif

static unsigned char wl_keys[CTIL_HID_KEYS];
static uint32_t wl_queue[256];
static unsigned wl_q_at, wl_q_n;
static uint64_t wl_stamp;
static int wl_held;
static int32_t wl_px, wl_py;
static uint32_t wl_pw;
static uint32_t wl_buttons;

static void wl_usage(uint32_t u, int down, uint64_t ns)
{
	uint32_t mods = 0, k;
	wl_stamp = ns;
	if (wl_keys[u] == (down ? 1 : 0))
		return;
	wl_keys[u] = (unsigned char)(down ? 1 : 0);
	wl_held |= down;
	for (k = 0; k < 8; k++)
		mods |= (uint32_t)wl_keys[0xE0 + k] << k;
	if (wl_q_n < 256)
		wl_queue[(wl_q_at + wl_q_n++) & 255] = u | (down ? 1u << 16 : 0) | mods << 24;
}

void CTIL_N(wlraw_input_kb_enter)(uint32_t w, const uint32_t *keys, uint32_t nkeys, uint64_t ns)
{
	uint32_t i;
	(void)w;
	wl_stamp = ns;
	for (i = 0; i < nkeys; i++) {
		uint32_t kc = keys[i];
		uint32_t u = kc < 256 ? ctil_usage_of_evdev[kc] : 0;
		if (u) {
			wl_keys[u] = 1;
			wl_held = 1;
		}
	}
}

void CTIL_N(wlraw_input_kb_leave)(uint64_t ns)
{
	uint32_t u;
	if (!wl_held)
		return;
	for (u = 0; u < CTIL_HID_KEYS; u++)
		if (wl_keys[u])
			wl_usage(u, 0, ns);
	wl_held = 0;
}

void CTIL_N(wlraw_input_key)(uint32_t evcode, int down, uint64_t ns)
{
	uint32_t u = evcode < 256 ? ctil_usage_of_evdev[evcode] : 0;
	if (u)
		wl_usage(u, down, ns);
}

void CTIL_N(wlraw_input_ptr_enter)(uint32_t w, int32_t x, int32_t y, uint64_t ns)
{
	if (w < CTIL_WIN_N)
		wl_pw = w;
	wl_px = x;
	wl_py = y;
	wl_stamp = ns;
}

void CTIL_N(wlraw_input_ptr_leave)(uint64_t ns)
{
	wl_buttons = 0;
	wl_stamp = ns;
}

void CTIL_N(wlraw_input_ptr_motion)(int32_t x, int32_t y, uint64_t ns)
{
	wl_px = x;
	wl_py = y;
	wl_stamp = ns;
}

/* Linux evdev mouse buttons [EVDEV-CODES]: BTN_LEFT 0x110 -> bit 0 (panel 0), BTN_MIDDLE 0x112 -> bit 1,
   BTN_RIGHT 0x111 -> bit 2 (panel 1) */
void CTIL_N(wlraw_input_ptr_button)(uint32_t button, int down, uint64_t ns)
{
	uint32_t bit = button == 0x110u ? 1u : button == 0x111u ? 4u : button == 0x112u ? 2u : 0u;
	if (!bit)
		return;
	wl_stamp = ns;
	wl_buttons = down ? wl_buttons | bit : wl_buttons & ~bit;
}

void CTIL_N(hidb_pump)(void)
{
	CTIL_N(host_win_pump)();
#ifdef CTIL_EVDEV_PADS_ONLY
	CTIL_N(evdev_pad_pump)();
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
	CTIL_N(hidraw_pad_pump)();
#endif
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *buttons, int16_t axis[6])
{
	uint32_t d = 0;
	int i, on = slot == 0;
	for (i = 0; i < 6; i++)
		axis[i] = 0;
#ifdef CTIL_EVDEV_PADS_ONLY
	if (CTIL_N(evdev_pad_read)(slot, &d, axis) == 0)
		on = 1;
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
	if (CTIL_N(hidraw_pad_read)(slot, &d, axis) == 0)
		on = 1;
#endif
	if (slot == 0)
		ctil_hid_keypad(wl_keys, &d, axis);
	*buttons = d;
	return on ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return wl_keys;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!wl_q_n)
		CTIL_N(hidb_pump)();
	if (!wl_q_n)
		return -1;
	*event = wl_queue[wl_q_at];
	wl_q_at = (wl_q_at + 1) & 255;
	wl_q_n--;
	return 0;
}

int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	uint32_t k = wl_pw < CTIL_WIN_N ? wl_pw : 0;
	uint32_t p = CTIL_N(win).pixels[k], w = p & 0xFFFF, h = p >> 16;
	int32_t px = wl_px, py = wl_py;
	if (panel > 1 || !(wl_buttons & (panel ? 4u : 1u)) || !w || !h)
		return -1;
	px = px < 0 ? 0 : px >= (int32_t)w ? (int32_t)w - 1 : px;
	py = py < 0 ? 0 : py >= (int32_t)h ? (int32_t)h - 1 : py;
	return CTIL_N(win_point)(k, (uint32_t)px, (uint32_t)py, w, h, x, y);
}

uint64_t CTIL_N(hidb_now)(void)
{
	return CTIL_N(win_now_ns)();
}

uint64_t CTIL_N(hidb_stamp)(uint32_t slot)
{
	uint64_t k = slot == 0 ? wl_stamp : 0;
	uint64_t p = 0;
#ifdef CTIL_EVDEV_PADS_ONLY
	p = CTIL_N(evdev_pad_stamp)(slot);
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
	p = CTIL_N(hidraw_pad_stamp)(slot);
#endif
	return k > p ? k : p;
}
