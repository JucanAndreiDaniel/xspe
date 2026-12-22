/* hidx11.c - what the X11 input back ends share (hidxraw.c: x11_raw, x11_raw_xi2, x11_raw_core; hidxcb.c: x11_xinput,
 * x11_core): the keys by usage, the key events, the pointer as a touch panel, and hid.h's back end functions on them.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Included by those files after they define x11_input_pump(), the window back end's pump that hands them the
 * device events (host_win_pump: one non-blocking drain of the connection, every event in place).
 *
 * Keys: an X keycode is the Linux evdev code + 8 on every server that uses the evdev keycodes (xkeyboard-config's
 * keycodes/evdev, Xorg with libinput or evdev, Xvfb, Xwayland [XKB-EVDEV]); the table below takes the evdev code
 * to its USB HID usage, page 07h ([EVDEV-CODES] [HID-UT], the pairs as [KEYCODEMAPDB] lists them). The keys down
 * are an array by usage, CTIL_HID_KEYS bytes, read in place by the state (hidb_keys), as sdl3's.
 * Focus: keys are taken only while a window of ours has the focus (XI2's raw events come whichever window has it),
 * and every key is let go when the focus leaves, as the server sends no release to a window without it.
 */
#include "hid.h"
#include "../window/window.h"

/* the evdev code -> its usage (0: none) [EVDEV-CODES] [HID-UT] [KEYCODEMAPDB] */
static const uint8_t x11_usage_of_evdev[256] = {
	[1] = 0x29, [2] = 0x1E, [3] = 0x1F, [4] = 0x20, [5] = 0x21, [6] = 0x22, [7] = 0x23, [8] = 0x24, [9] = 0x25,
	[10] = 0x26, [11] = 0x27, [12] = 0x2D, [13] = 0x2E, [14] = 0x2A, [15] = 0x2B, [16] = 0x14, [17] = 0x1A,
	[18] = 0x08, [19] = 0x15, [20] = 0x17, [21] = 0x1C, [22] = 0x18, [23] = 0x0C, [24] = 0x12, [25] = 0x13,
	[26] = 0x2F, [27] = 0x30, [28] = 0x28, [29] = 0xE0, [30] = 0x04, [31] = 0x16, [32] = 0x07, [33] = 0x09,
	[34] = 0x0A, [35] = 0x0B, [36] = 0x0D, [37] = 0x0E, [38] = 0x0F, [39] = 0x33, [40] = 0x34, [41] = 0x35,
	[42] = 0xE1, [43] = 0x31, [44] = 0x1D, [45] = 0x1B, [46] = 0x06, [47] = 0x19, [48] = 0x05, [49] = 0x11,
	[50] = 0x10, [51] = 0x36, [52] = 0x37, [53] = 0x38, [54] = 0xE5, [55] = 0x55, [56] = 0xE2, [57] = 0x2C,
	[58] = 0x39, [59] = 0x3A, [60] = 0x3B, [61] = 0x3C, [62] = 0x3D, [63] = 0x3E, [64] = 0x3F, [65] = 0x40,
	[66] = 0x41, [67] = 0x42, [68] = 0x43, [69] = 0x53, [70] = 0x47, [71] = 0x5F, [72] = 0x60, [73] = 0x61,
	[74] = 0x56, [75] = 0x5C, [76] = 0x5D, [77] = 0x5E, [78] = 0x57, [79] = 0x59, [80] = 0x5A, [81] = 0x5B,
	[82] = 0x62, [83] = 0x63, [85] = 0x94, [86] = 0x64, [87] = 0x44, [88] = 0x45, [89] = 0x87, [90] = 0x92,
	[91] = 0x93, [92] = 0x8A, [93] = 0x88, [94] = 0x8B, [95] = 0x8C, [96] = 0x58, [97] = 0xE4, [98] = 0x54,
	[99] = 0x46, [100] = 0xE6, [102] = 0x4A, [103] = 0x52, [104] = 0x4B, [105] = 0x50, [106] = 0x4F,
	[107] = 0x4D, [108] = 0x51, [109] = 0x4E, [110] = 0x49, [111] = 0x4C, [113] = 0x7F, [114] = 0x81,
	[115] = 0x80, [116] = 0x66, [117] = 0x67, [118] = 0xD7, [119] = 0x48, [121] = 0x85, [122] = 0x90,
	[123] = 0x91, [124] = 0x89, [125] = 0xE3, [126] = 0xE7, [127] = 0x65, [128] = 0x78, [129] = 0x79,
	[130] = 0x76, [131] = 0x7A, [132] = 0x77, [133] = 0x7C, [134] = 0x74, [135] = 0x7D, [136] = 0x7E,
	[137] = 0x7B, [138] = 0x75, [179] = 0xB6, [180] = 0xB7, [183] = 0x68, [184] = 0x69, [185] = 0x6A,
	[186] = 0x6B, [187] = 0x6C, [188] = 0x6D, [189] = 0x6E, [190] = 0x6F, [191] = 0x70, [192] = 0x71,
	[193] = 0x72, [194] = 0x73,
};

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
	uint32_t u = kc >= 8 && kc < 264 ? x11_usage_of_evdev[kc - 8] : 0;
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
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *buttons, int16_t axis[6])
{
	uint32_t d = 0;
	int i;
	for (i = 0; i < 6; i++)
		axis[i] = 0;
	if (slot == 0)
		ctil_hid_keypad(x11_keys, &d, axis);
	*buttons = d;
	return slot == 0 ? 0 : -1;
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
	return slot == 0 ? x11_stamp : 0;
}
