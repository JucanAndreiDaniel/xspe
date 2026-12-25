/* hidx11.c - what the X11 input back ends share (hidxraw.c: x11_raw, x11_raw_xi2, x11_raw_core, x11_raw_evdev,
 * x11_raw_hidraw; hidxcb.c: x11_xinput, x11_core): the keys by usage, the key events, the pointer as a touch panel,
 * optional build-time composed kernel gamepads (evdev or hidraw), and hid.h's back end functions on them.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Included by those files after they define x11_input_pump(), the window back end's pump that hands them the
 * device events (host_win_pump: one non-blocking drain of the connection, every event in place).
 *
 * Keys: an X keycode is the Linux evdev code + 8 on every server that uses the evdev keycodes (xkeyboard-config's
 * keycodes/evdev, Xorg with libinput or evdev, Xvfb, Xwayland [XKB-EVDEV]); hidevdev.h takes the evdev code
 * to its USB HID usage, page 07h ([EVDEV-CODES] [HID-UT], the pairs as [KEYCODEMAPDB] lists them). The keys down
 * are an array by usage, CTIL_HID_KEYS bytes, read in place by the state (hidb_keys), as sdl3's.
 * Focus: keys are taken only while a window of ours has the focus (XI2's raw events come whichever window has it),
 * and every key is let go when the focus leaves, as the server sends no release to a window without it.
 */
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

static void x11_input_pump(void);

static unsigned char x11_keys[CTIL_HID_KEYS];
static uint32_t x11_queue[256];
static unsigned x11_q_at, x11_q_n;
static uint64_t x11_stamp;
static int x11_held;                     /* a key is down in x11_keys */
/* the pointer: its place (pixels) in the window it is over, that window, the buttons held (bit 0 left, bit 2 right) */
static int32_t x11_px, x11_py;
static uint32_t x11_pw;
static uint32_t x11_buttons;
/* XI2's raw motion, summed (the device's own units, for a captured cursor) */
static int64_t x11_rel_x __attribute__((unused)), x11_rel_y __attribute__((unused));

static int x11_focused(void)
{
	uint32_t i;
	for (i = 0; i < CTIL_WIN_N; i++)
		if (CTIL_N(win).flags[i] & CTIL_WIN_FOCUS)
			return 1;
	return 0;
}

/* X keycode KC down or up at NS: the key's usage set, a key event queued (the modifiers after it, the boot
   report's byte) */
static void x11_usage(uint32_t u, int down, uint64_t ns)
{
	uint32_t mods = 0, k;
	x11_stamp = ns;
	if (x11_keys[u] == (down ? 1 : 0))
		return;   /* a repeat, or a release already taken */
	x11_keys[u] = (unsigned char)(down ? 1 : 0);
	x11_held |= down;
	for (k = 0; k < 8; k++)
		mods |= (uint32_t)x11_keys[0xE0 + k] << k;
	if (x11_q_n < 256)
		x11_queue[(x11_q_at + x11_q_n++) & 255] = u | (down ? 1u << 16 : 0) | mods << 24;
}

static void x11_key(uint32_t kc, int down, uint64_t ns)
{
	uint32_t u = kc >= 8 && kc < 264 ? ctil_usage_of_evdev[kc - 8] : 0;
	if (u)
		x11_usage(u, down, ns);
}

/* pointer button B (1 left, 3 right) down or up at NS */
static void x11_button(uint32_t b, int down, uint64_t ns)
{
	if (b < 1 || b > 3)
		return;
	x11_stamp = ns;
	x11_buttons = down ? x11_buttons | 1u << (b - 1) : x11_buttons & ~(1u << (b - 1));
}

void CTIL_N(hidb_pump)(void)
{
	x11_input_pump();
	if (x11_held && !x11_focused()) {
		/* the focus gone: every key let go (no release comes to a window without it) */
		uint32_t u;
		uint64_t ns = CTIL_N(win_now_ns)();
		for (u = 0; u < CTIL_HID_KEYS; u++)
			if (x11_keys[u])
				x11_usage(u, 0, ns);
		x11_held = 0;
		x11_buttons = 0;
	}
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
		ctil_hid_keypad(x11_keys, &d, axis);
	*buttons = d;
	return on ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return x11_keys;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!x11_q_n)
		CTIL_N(hidb_pump)();
	if (!x11_q_n)
		return -1;
	*event = x11_queue[x11_q_at];
	x11_q_at = (x11_q_at + 1) & 255;
	x11_q_n--;
	return 0;
}

/* the pointer as touch panel PANEL: its left button (0) or right (1) held over a window -> 0 with X and Y its
   place in the machine's picture, 0..65535 across it from the top left (window.c win_point: the screen under the
   pointer, in whichever window the multiplexer or the layout put it) */
int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	uint32_t k = x11_pw < CTIL_WIN_N ? x11_pw : 0;
	uint32_t p = CTIL_N(win).pixels[k], w = p & 0xFFFF, h = p >> 16;
	int32_t px = x11_px, py = x11_py;
	if (panel > 1 || !(x11_buttons & (panel ? 4u : 1u)) || !w || !h)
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
	uint64_t k = slot == 0 ? x11_stamp : 0;
	uint64_t p = 0;
#ifdef CTIL_EVDEV_PADS_ONLY
	p = CTIL_N(evdev_pad_stamp)(slot);
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
	p = CTIL_N(hidraw_pad_stamp)(slot);
#endif
	return k > p ? k : p;
}
