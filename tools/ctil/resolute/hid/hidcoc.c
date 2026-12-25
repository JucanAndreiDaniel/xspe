/* hidcoc.c - the Cocoa window input back ends (XSPE_INPUT_HOST=cocoa, cocoa_iokit): the abstract HID state
 * (hid.h) from AppKit NSEvent keyboard and mouse events forwarded by wincocoa.m (one run loop, one pump),
 * optionally composed at build time with raw IOKit HID USB/Bluetooth gamepads (unix/iokit.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with CTIL_COCOA_INPUT (cmake/kit.cmake). NSEvent.keyCode carries Carbon virtual keycodes
 * [COCOA]; hidmac.h translates them to USB HID page 07h usages [HID-UT] [KEYCODEMAPDB]. Modifier key
 * transitions arrive via NSEventTypeFlagsChanged and are tracked per-side where macOS distinguishes them.
 * On windowDidResignKey, every held key is released so no key sticks after focus leaves.
 */
#include <stdint.h>

#include "hid.h"
#include "hidmac.h"
#include "../window/window.h"

#ifdef CTIL_IOKIT_PADS_ONLY
void CTIL_N(iokit_pad_pump)(void);
int CTIL_N(iokit_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6]);
uint64_t CTIL_N(iokit_pad_stamp)(uint32_t slot);
#endif

static unsigned char coc_keys[CTIL_HID_KEYS];
static uint32_t coc_queue[256];
static unsigned coc_q_at, coc_q_n;
static uint64_t coc_stamp;
static int coc_held;
static int32_t coc_px, coc_py;
static uint32_t coc_pw;
static uint32_t coc_buttons;

static void coc_usage(uint32_t u, int down, uint64_t ns)
{
	uint32_t mods = 0, k;
	if (u == 0 || u >= CTIL_HID_KEYS)
		return;
	coc_stamp = ns;
	if (coc_keys[u] == (down ? 1 : 0))
		return;
	coc_keys[u] = (unsigned char)(down ? 1 : 0);
	coc_held |= down;
	for (k = 0; k < 8; k++)
		mods |= (uint32_t)coc_keys[0xE0 + k] << k;
	if (coc_q_n < 256)
		coc_queue[(coc_q_at + coc_q_n++) & 255] = u | (down ? 1u << 16 : 0) | mods << 24;
}

void CTIL_N(cocoa_input_key)(uint16_t keycode, int down, uint64_t ns)
{
	uint32_t u = keycode < 128u ? ctil_usage_of_mackey[keycode] : 0u;
	if (u)
		coc_usage(u, down, ns);
}

/* NSEventModifierFlag constants (AppKit NSEvent.h [COCOA]) and IOKit per-side device-dependent masks
 * in the low 16 bits (IOKit/hidsystem/IOLLEvent.h):
 *   Aggregate: CapsLock 1<<16, Shift 1<<17, Control 1<<18, Option 1<<19, Command 1<<20.
 *   Per-side:  LCtrl 0x0001, LShift 0x0002, RShift 0x0004, LCmd 0x0008, RCmd 0x0010,
 *              LAlt 0x0020, RAlt 0x0040, RCtrl 0x2000. */
void CTIL_N(cocoa_input_flags)(uint64_t flags, uint16_t keycode, uint64_t ns)
{
	uint32_t u = keycode < 128u ? ctil_usage_of_mackey[keycode] : 0u;
	uint64_t agg_mask = 0, side_mask = 0, pair_mask = 0;
	int down;
	switch (u) {
	case 0x39u: coc_usage(u, (flags & (1ull << 16)) != 0, ns); return; /* CapsLock */
	case 0xE1u: agg_mask = 1ull << 17; side_mask = 0x0002u; pair_mask = 0x0006u; break; /* LShift */
	case 0xE5u: agg_mask = 1ull << 17; side_mask = 0x0004u; pair_mask = 0x0006u; break; /* RShift */
	case 0xE0u: agg_mask = 1ull << 18; side_mask = 0x0001u; pair_mask = 0x2001u; break; /* LCtrl */
	case 0xE4u: agg_mask = 1ull << 18; side_mask = 0x2000u; pair_mask = 0x2001u; break; /* RCtrl */
	case 0xE2u: agg_mask = 1ull << 19; side_mask = 0x0020u; pair_mask = 0x0060u; break; /* LAlt */
	case 0xE6u: agg_mask = 1ull << 19; side_mask = 0x0040u; pair_mask = 0x0060u; break; /* RAlt */
	case 0xE3u: agg_mask = 1ull << 20; side_mask = 0x0008u; pair_mask = 0x0018u; break; /* LGUI */
	case 0xE7u: agg_mask = 1ull << 20; side_mask = 0x0010u; pair_mask = 0x0018u; break; /* RGUI */
	default: return;
	}
	if ((flags & pair_mask) != 0) {
		down = (flags & side_mask) != 0;
	} else {
		down = (flags & agg_mask) != 0;
		/* Synthetic events without per-side device bits: if one side releases while the other holds agg_mask,
		 * toggle that side off; otherwise match the aggregate flag. */
		if (down && coc_keys[u])
			down = 0;
	}
	coc_usage(u, down, ns);
}

void CTIL_N(cocoa_input_focus_lost)(uint64_t ns)
{
	uint32_t u;
	coc_buttons = 0;
	if (!coc_held)
		return;
	for (u = 0; u < CTIL_HID_KEYS; u++)
		if (coc_keys[u])
			coc_usage(u, 0, ns);
	coc_held = 0;
}

void CTIL_N(cocoa_input_ptr_motion)(uint32_t w, int32_t x, int32_t y, uint64_t ns)
{
	if (w < CTIL_WIN_N)
		coc_pw = w;
	coc_px = x;
	coc_py = y;
	coc_stamp = ns;
}

/* button 0: left (panel 0), 1: right (panel 1), 2: middle */
void CTIL_N(cocoa_input_ptr_button)(uint32_t button, int down, uint64_t ns)
{
	uint32_t bit = button == 0u ? 1u : button == 1u ? 4u : button == 2u ? 2u : 0u;
	if (!bit)
		return;
	coc_stamp = ns;
	coc_buttons = down ? coc_buttons | bit : coc_buttons & ~bit;
}

void CTIL_N(hidb_pump)(void)
{
	CTIL_N(host_win_pump)();
#ifdef CTIL_IOKIT_PADS_ONLY
	CTIL_N(iokit_pad_pump)();
#endif
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *buttons, int16_t axis[6])
{
	uint32_t d = 0;
	int i, on = slot == 0;
	for (i = 0; i < 6; i++)
		axis[i] = 0;
#ifdef CTIL_IOKIT_PADS_ONLY
	if (CTIL_N(iokit_pad_read)(slot, &d, axis) == 0)
		on = 1;
#endif
	if (slot == 0)
		ctil_hid_keypad(coc_keys, &d, axis);
	*buttons = d;
	return on ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return coc_keys;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!coc_q_n)
		CTIL_N(hidb_pump)();
	if (!coc_q_n)
		return -1;
	*event = coc_queue[coc_q_at];
	coc_q_at = (coc_q_at + 1u) & 255u;
	coc_q_n--;
	return 0;
}

int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	uint32_t k = coc_pw < CTIL_WIN_N ? coc_pw : 0u;
	uint32_t p = CTIL_N(win).pixels[k], w = p & 0xFFFFu, h = p >> 16;
	int32_t px = coc_px, py = coc_py;
	if (panel > 1u || !(coc_buttons & (panel ? 4u : 1u)) || !w || !h)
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
	uint64_t k = slot == 0 ? coc_stamp : 0u;
	uint64_t p = 0u;
#ifdef CTIL_IOKIT_PADS_ONLY
	p = CTIL_N(iokit_pad_stamp)(slot);
#endif
	return k > p ? k : p;
}
