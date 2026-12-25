/* evdev.c - the evdev input back end (XSPE_INPUT_HOST=evdev: rooted Android, bare Linux, FreeBSD's evdev(4);
 * also compiled with CTIL_EVDEV_PADS_ONLY as the gamepad layer of x11_raw_evdev and wayland_raw_evdev): the
 * abstract HID state (tools/ctil/resolute/hid) from the kernel's input devices, /dev/input/event* [LINUX-INPUT]
 * [LINUX-GAMEPAD] (docs/hid.md, "Back ends"; docs/android.md, "Input").
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The devices: --input-dev (paths, comma separated), else every /dev/input/event0 to event31 that opens. Each is
 * opened read-only and non-blocking; its kind is asked once (EVIOCGBIT): a keyboard (it has KEY_A), a gamepad
 * (BTN_SOUTH), a touch panel (ABS_MT_POSITION_X, or ABS_X with BTN_TOUCH), or, where the device does not answer
 * (a pipe in a test), all of them. --input-grab 1 takes each one alone (EVIOCGRAB: no other reader, the console
 * and SurfaceFlinger's InputReader included). Its stamps are asked on CLOCK_MONOTONIC (EVIOCSCLOCKID), the clock of
 * hidb_now, so that an event's age is a subtraction.
 *
 * The pump (one call, never a wait): each device read until EAGAIN, in batches of 64 events. The poll that a
 * multiplexed wait would want is each device's descriptor (evdev_fds), named for the command ISA (docs/hostisa.md).
 *
 * In place: the keyboard's state is the array down[] by HID usage, written by each key event and read by the state as
 * its keys (hidb_keys); a key's usage comes from its Linux code by the table below [HID-UT]. A gamepad's buttons and
 * axes are kept by slot as the events leave them, and read at the guest's sample. The slots: slot 0 is the first
 * gamepad and the keyboard as a pad (hidsdl.c's keys); slot k the (k+1)th gamepad, in the order the devices opened.
 *
 * Built only with XSPE_INPUT_HOST=evdev (CTIL_INPUT_EVDEV).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#if defined(__FreeBSD__) || defined(__DragonFly__)
#include <dev/evdev/input.h>
#else
#include <linux/input.h>
#endif

#include "../hid/hid.h"
#include "../common/setting.h" /* --input-dev, --input-grab: the platform's store */

#ifndef BTN_SOUTH
#define BTN_SOUTH 0x130
#define BTN_EAST 0x131
#define BTN_NORTH 0x133
#define BTN_WEST 0x134
#endif
/* what a kernel's headers before 2.6.30 (multitouch) and 3.4 (EVIOCSCLOCKID) do not have [LINUX-INPUT]: an old
   NDK's (r10e's android-3) */
#ifndef ABS_MT_POSITION_X
#define ABS_MT_POSITION_X 0x35
#define ABS_MT_POSITION_Y 0x36
#endif
#ifndef EVIOCSCLOCKID
#define EVIOCSCLOCKID _IOW('E', 0xa0, int)
#endif
#ifndef BTN_DPAD_UP
#define BTN_DPAD_UP 0x220
#define BTN_DPAD_DOWN 0x221
#define BTN_DPAD_LEFT 0x222
#define BTN_DPAD_RIGHT 0x223
#endif

enum { EVDEV_MAX = 32, EVDEV_KEYBOARD = 1, EVDEV_PAD = 2, EVDEV_TOUCH = 4 };

#ifndef CTIL_EVDEV_PADS_ONLY
/* the Linux key codes 0 to 255 (by name, input-event-codes.h) as USB HID usages, page 07h [HID-UT] [LINUX-INPUT] (0: no key of the page) */
static const uint8_t evdev_usage[256] = {
	[KEY_ESC] = 0x29, [KEY_1] = 0x1E, [KEY_2] = 0x1F, [KEY_3] = 0x20, [KEY_4] = 0x21, [KEY_5] = 0x22, [KEY_6] = 0x23,
	[KEY_7] = 0x24, [KEY_8] = 0x25, [KEY_9] = 0x26, [KEY_0] = 0x27, [KEY_MINUS] = 0x2D, [KEY_EQUAL] = 0x2E,
	[KEY_BACKSPACE] = 0x2A, [KEY_TAB] = 0x2B, [KEY_Q] = 0x14, [KEY_W] = 0x1A, [KEY_E] = 0x08, [KEY_R] = 0x15,
	[KEY_T] = 0x17, [KEY_Y] = 0x1C, [KEY_U] = 0x18, [KEY_I] = 0x0C, [KEY_O] = 0x12, [KEY_P] = 0x13,
	[KEY_LEFTBRACE] = 0x2F, [KEY_RIGHTBRACE] = 0x30, [KEY_ENTER] = 0x28, [KEY_LEFTCTRL] = 0xE0, [KEY_A] = 0x04,
	[KEY_S] = 0x16, [KEY_D] = 0x07, [KEY_F] = 0x09, [KEY_G] = 0x0A, [KEY_H] = 0x0B, [KEY_J] = 0x0D, [KEY_K] = 0x0E,
	[KEY_L] = 0x0F, [KEY_SEMICOLON] = 0x33, [KEY_APOSTROPHE] = 0x34, [KEY_GRAVE] = 0x35, [KEY_LEFTSHIFT] = 0xE1,
	[KEY_BACKSLASH] = 0x31, [KEY_Z] = 0x1D, [KEY_X] = 0x1B, [KEY_C] = 0x06, [KEY_V] = 0x19, [KEY_B] = 0x05,
	[KEY_N] = 0x11, [KEY_M] = 0x10, [KEY_COMMA] = 0x36, [KEY_DOT] = 0x37, [KEY_SLASH] = 0x38, [KEY_RIGHTSHIFT] = 0xE5,
	[KEY_KPASTERISK] = 0x55, [KEY_LEFTALT] = 0xE2, [KEY_SPACE] = 0x2C, [KEY_CAPSLOCK] = 0x39, [KEY_F1] = 0x3A,
	[KEY_F2] = 0x3B, [KEY_F3] = 0x3C, [KEY_F4] = 0x3D, [KEY_F5] = 0x3E, [KEY_F6] = 0x3F, [KEY_F7] = 0x40,
	[KEY_F8] = 0x41, [KEY_F9] = 0x42, [KEY_F10] = 0x43, [KEY_NUMLOCK] = 0x53, [KEY_SCROLLLOCK] = 0x47, [KEY_KP7] = 0x5F,
	[KEY_KP8] = 0x60, [KEY_KP9] = 0x61, [KEY_KPMINUS] = 0x56, [KEY_KP4] = 0x5C, [KEY_KP5] = 0x5D, [KEY_KP6] = 0x5E,
	[KEY_KPPLUS] = 0x57, [KEY_KP1] = 0x59, [KEY_KP2] = 0x5A, [KEY_KP3] = 0x5B, [KEY_KP0] = 0x62, [KEY_KPDOT] = 0x63,
	[KEY_ZENKAKUHANKAKU] = 0x94, [KEY_102ND] = 0x64, [KEY_F11] = 0x44, [KEY_F12] = 0x45, [KEY_RO] = 0x87,
	[KEY_KATAKANA] = 0x92, [KEY_HIRAGANA] = 0x93, [KEY_HENKAN] = 0x8A, [KEY_KATAKANAHIRAGANA] = 0x88,
	[KEY_MUHENKAN] = 0x8B, [KEY_KPJPCOMMA] = 0x8C, [KEY_KPENTER] = 0x58, [KEY_RIGHTCTRL] = 0xE4, [KEY_KPSLASH] = 0x54,
	[KEY_SYSRQ] = 0x46, [KEY_RIGHTALT] = 0xE6, [KEY_HOME] = 0x4A, [KEY_UP] = 0x52, [KEY_PAGEUP] = 0x4B,
	[KEY_LEFT] = 0x50, [KEY_RIGHT] = 0x4F, [KEY_END] = 0x4D, [KEY_DOWN] = 0x51, [KEY_PAGEDOWN] = 0x4E,
	[KEY_INSERT] = 0x49, [KEY_DELETE] = 0x4C, [KEY_MUTE] = 0x7F, [KEY_VOLUMEDOWN] = 0x81, [KEY_VOLUMEUP] = 0x80,
	[KEY_POWER] = 0x66, [KEY_KPEQUAL] = 0x67, [KEY_PAUSE] = 0x48, [KEY_KPCOMMA] = 0x85, [KEY_HANGEUL] = 0x90,
	[KEY_HANJA] = 0x91, [KEY_YEN] = 0x89, [KEY_LEFTMETA] = 0xE3, [KEY_RIGHTMETA] = 0xE7, [KEY_COMPOSE] = 0x65,
	[KEY_F13] = 0x68, [KEY_F14] = 0x69, [KEY_F15] = 0x6A, [KEY_F16] = 0x6B, [KEY_F17] = 0x6C, [KEY_F18] = 0x6D,
	[KEY_F19] = 0x6E, [KEY_F20] = 0x6F, [KEY_F21] = 0x70, [KEY_F22] = 0x71, [KEY_F23] = 0x72, [KEY_F24] = 0x73,
};
#endif

/* the abstract buttons (src/lib/hid.lisp *HID-CONTROLS*), as hidsdl.c's */
enum { SELECT = 0x01, L3 = 0x02, R3 = 0x04, START = 0x08, UP = 0x10, RIGHT = 0x20, DOWN = 0x40, LEFT = 0x80,
       L2 = 0x100, R2 = 0x200, L1 = 0x400, R1 = 0x800, TRIANGLE = 0x1000, CIRCLE = 0x2000, CROSS = 0x4000,
       SQUARE = 0x8000, HOME = 0x10000 };

/* the Linux gamepad's buttons by place [LINUX-GAMEPAD] */
static const struct { uint16_t code; uint32_t bit; } evdev_buttons[] = {
	{BTN_SOUTH, CROSS}, {BTN_EAST, CIRCLE}, {BTN_WEST, SQUARE}, {BTN_NORTH, TRIANGLE}, {BTN_TL, L1}, {BTN_TR, R1},
	{BTN_TL2, L2}, {BTN_TR2, R2}, {BTN_SELECT, SELECT}, {BTN_START, START}, {BTN_MODE, HOME}, {BTN_THUMBL, L3},
	{BTN_THUMBR, R3}, {BTN_DPAD_UP, UP}, {BTN_DPAD_DOWN, DOWN}, {BTN_DPAD_LEFT, LEFT}, {BTN_DPAD_RIGHT, RIGHT},
};

#ifndef CTIL_EVDEV_PADS_ONLY
/* the keyboard as slot 0's pad, as hidsdl.c's (usages) */
static const struct { uint8_t usage; uint32_t bit; } evdev_keypad[] = {
	{0x52, UP}, {0x51, DOWN}, {0x50, LEFT}, {0x4F, RIGHT}, {0x1B, CROSS}, {0x06, CIRCLE}, {0x1D, SQUARE},
	{0x19, TRIANGLE}, {0x14, L1}, {0x08, R1}, {0x1E, L2}, {0x20, R2}, {0x09, L3}, {0x0B, R3}, {0x28, START},
	{0x2A, SELECT},
};
#endif

static struct {
	int n, opened;
	int fd[EVDEV_MAX], kind[EVDEV_MAX], slot[EVDEV_MAX];
	int32_t lo[EVDEV_MAX][64], hi[EVDEV_MAX][64];
	int pads;
	uint32_t buttons[CTIL_HID_SLOTS];
	int16_t axis[CTIL_HID_SLOTS][6];
	uint64_t stamp[CTIL_HID_SLOTS];
#ifndef CTIL_EVDEV_PADS_ONLY
	unsigned char down[CTIL_HID_KEYS];
	uint32_t key_q[256];
	unsigned key_at, key_n;
	int touching;
	int32_t tx, ty;
	int touch_dev;
#endif
} ev;

#ifndef CTIL_EVDEV_PADS_ONLY
static uint64_t evdev_clock(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000u + (uint64_t)ts.tv_nsec;
}
#endif

static int bit_of(const unsigned long *bits, unsigned n)
{
	return (int)(bits[n / (8 * sizeof(long))] >> (n % (8 * sizeof(long))) & 1);
}

/* the device's kind, and its axes' ranges */
static int evdev_kind(int i)
{
	unsigned long evb[(EV_MAX + 8 * sizeof(long)) / (8 * sizeof(long))] = { 0 };
	unsigned long keyb[(KEY_MAX + 8 * sizeof(long)) / (8 * sizeof(long))] = { 0 };
	unsigned long absb[(ABS_MAX + 8 * sizeof(long)) / (8 * sizeof(long))] = { 0 };
	int fd = ev.fd[i], k = 0, a;
	for (a = 0; a < 64; a++) {
		ev.lo[i][a] = -32768;
		ev.hi[i][a] = 32767;
	}
	if (ioctl(fd, EVIOCGBIT(0, sizeof evb), evb) < 0)
		return EVDEV_KEYBOARD | EVDEV_PAD | EVDEV_TOUCH;  /* it does not say (a pipe): all */
	if (bit_of(evb, EV_KEY))
		ioctl(fd, EVIOCGBIT(EV_KEY, sizeof keyb), keyb);
	if (bit_of(evb, EV_ABS))
		ioctl(fd, EVIOCGBIT(EV_ABS, sizeof absb), absb);
	if (bit_of(keyb, KEY_A))
		k |= EVDEV_KEYBOARD;
	if (bit_of(keyb, BTN_SOUTH))
		k |= EVDEV_PAD;
	if (bit_of(absb, ABS_MT_POSITION_X) || (bit_of(absb, ABS_X) && bit_of(keyb, BTN_TOUCH)))
		k |= EVDEV_TOUCH;
	for (a = 0; a < 64 && a <= ABS_MAX; a++) {
		struct input_absinfo ai;
		if (bit_of(absb, (unsigned)a) && ioctl(fd, EVIOCGABS(a), &ai) == 0 && ai.maximum > ai.minimum) {
			ev.lo[i][a] = ai.minimum;
			ev.hi[i][a] = ai.maximum;
		}
	}
	return k;
}

static void evdev_add(const char *path)
{
	int fd, i = ev.n, clk = CLOCK_MONOTONIC;
	const char *grab = CTIL_N(setting)("INPUT_GRAB");
	if (ev.n == EVDEV_MAX || (fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)) < 0)
		return;
	ev.fd[i] = fd;
	ioctl(fd, EVIOCSCLOCKID, &clk);
	ev.kind[i] = evdev_kind(i);
#ifdef CTIL_EVDEV_PADS_ONLY
	ev.kind[i] &= EVDEV_PAD;
#endif
	if (!ev.kind[i]) {
		close(fd);
		return;
	}
	if (grab && !strcmp(grab, "1") && ioctl(fd, EVIOCGRAB, 1) < 0)
		fprintf(stderr, CTIL_NAME ": input: %s: EVIOCGRAB: %s (read beside its other readers)\n", path,
			strerror(errno));
	ev.slot[i] = -1;
	if ((ev.kind[i] & EVDEV_PAD) && ev.pads < CTIL_HID_SLOTS)
		ev.slot[i] = ev.pads++;
	ev.n++;
}

static void evdev_open(void)
{
	const char *list = CTIL_N(setting)("INPUT_DEV");
	char path[256];
	int i;
	ev.opened = 1;
#ifndef CTIL_EVDEV_PADS_ONLY
	ev.touch_dev = -1;
#endif
	if (list && *list) {
		while (*list) {
			size_t n = strcspn(list, ",");
			if (n && n < sizeof path) {
				memcpy(path, list, n);
				path[n] = 0;
				evdev_add(path);
			}
			list += n + (list[n] == ',');
		}
	} else
		for (i = 0; i < EVDEV_MAX; i++) {
			snprintf(path, sizeof path, "/dev/input/event%d", i);
			evdev_add(path);
		}
#ifdef CTIL_EVDEV_PADS_ONLY
	if (!ev.n && list && *list)
		fprintf(stderr, CTIL_NAME ": input: no evdev gamepad opened (%s)\n", list);
#else
	if (!ev.n)
		fprintf(stderr, CTIL_NAME ": input: no evdev device opened (%s): the pad script alone\n",
			list && *list ? list : "/dev/input/event*: root, or the input group");
#endif
}

/* an axis's value as the state's: sticks -32768..32767, triggers 0..32767 */
static int16_t evdev_scale(int i, int a, int32_t v, int trigger)
{
	int64_t lo = ev.lo[i][a], hi = ev.hi[i][a], s;
	if (v < lo)
		v = (int32_t)lo;
	if (v > hi)
		v = (int32_t)hi;
	if (trigger)
		return (int16_t)((v - lo) * 32767 / (hi - lo));
	s = (int64_t)(v - lo) * 65535 / (hi - lo) - 32768;
	return (int16_t)s;
}

static void evdev_key(int i, unsigned code, int value, uint64_t ns)
{
	int s = ev.slot[i];
	size_t b;
#ifndef CTIL_EVDEV_PADS_ONLY
	if ((ev.kind[i] & EVDEV_KEYBOARD) && code < 256 && evdev_usage[code] && value != 2) {
		uint8_t u = evdev_usage[code];
		ev.down[u] = value != 0;
		ev.stamp[0] = ns;
		if (ev.key_n < 256) {
			uint32_t mods = 0;
			unsigned m;
			for (m = 0; m < 8; m++)
				mods |= ev.down[0xE0 + m] ? 1u << m : 0;
			ev.key_q[(ev.key_at + ev.key_n++) & 255] = u | (value ? 1u << 16 : 0) | mods << 24;
		}
	}
	if (code == BTN_TOUCH && (ev.kind[i] & EVDEV_TOUCH)) {
		ev.touching = value != 0;
		ev.touch_dev = i;
	}
#endif
	if (s < 0)
		return;
	for (b = 0; b < sizeof evdev_buttons / sizeof evdev_buttons[0]; b++)
		if (evdev_buttons[b].code == code) {
			if (value)
				ev.buttons[s] |= evdev_buttons[b].bit;
			else
				ev.buttons[s] &= ~evdev_buttons[b].bit;
			ev.stamp[s] = ns;
		}
}

static void evdev_abs(int i, unsigned code, int32_t value, uint64_t ns)
{
	int s = ev.slot[i];
#ifndef CTIL_EVDEV_PADS_ONLY
	if ((ev.kind[i] & EVDEV_TOUCH) && (code == ABS_MT_POSITION_X || code == ABS_X) && s < 0) {
		ev.tx = (int32_t)((int64_t)(value - ev.lo[i][code]) * 65535 / (ev.hi[i][code] - ev.lo[i][code]));
		ev.touch_dev = i;
		return;
	}
	if ((ev.kind[i] & EVDEV_TOUCH) && (code == ABS_MT_POSITION_Y || code == ABS_Y) && s < 0) {
		ev.ty = (int32_t)((int64_t)(value - ev.lo[i][code]) * 65535 / (ev.hi[i][code] - ev.lo[i][code]));
		return;
	}
#endif
	if (s < 0 || code >= 64)
		return;
	ev.stamp[s] = ns;
	switch (code) {
	case ABS_X: ev.axis[s][0] = evdev_scale(i, ABS_X, value, 0); break;
	case ABS_Y: ev.axis[s][1] = evdev_scale(i, ABS_Y, value, 0); break;
	case ABS_RX: ev.axis[s][2] = evdev_scale(i, ABS_RX, value, 0); break;
	case ABS_RY: ev.axis[s][3] = evdev_scale(i, ABS_RY, value, 0); break;
	case ABS_Z: case ABS_BRAKE: ev.axis[s][4] = evdev_scale(i, (int)code, value, 1); break;
	case ABS_RZ: case ABS_GAS: ev.axis[s][5] = evdev_scale(i, (int)code, value, 1); break;
	case ABS_HAT0X:
		ev.buttons[s] = (ev.buttons[s] & ~(uint32_t)(LEFT | RIGHT)) | (value < 0 ? LEFT : value > 0 ? RIGHT : 0);
		break;
	case ABS_HAT0Y:
		ev.buttons[s] = (ev.buttons[s] & ~(uint32_t)(UP | DOWN)) | (value < 0 ? UP : value > 0 ? DOWN : 0);
		break;
	default: break;
	}
}

static void evdev_pump_impl(void)
{
	struct input_event e[64];
	int i;
	if (!ev.opened)
		evdev_open();
	for (i = 0; i < ev.n; i++) {
		ssize_t r;
		if (ev.fd[i] < 0)
			continue;
		while ((r = read(ev.fd[i], e, sizeof e)) > 0) {
			size_t k, n = (size_t)r / sizeof e[0];
			for (k = 0; k < n; k++) {
				uint64_t ns = (uint64_t)e[k].time.tv_sec * 1000000000u + (uint64_t)e[k].time.tv_usec * 1000u;
				if (e[k].type == EV_KEY)
					evdev_key(i, e[k].code, e[k].value, ns);
				else if (e[k].type == EV_ABS)
					evdev_abs(i, e[k].code, e[k].value, ns);
			}
		}
		if (r == 0 || (r < 0 && errno != EAGAIN && errno != EINTR)) {
			/* the device went away (unplugged; a pipe's writer closed) */
			close(ev.fd[i]);
			ev.fd[i] = -1;
			if (ev.slot[i] >= 0)
				ev.buttons[ev.slot[i]] = 0;
		}
	}
}

static int evdev_pad_impl(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	uint32_t d = 0;
	size_t i;
	int any = 0, k;
	for (k = 0; k < ev.n; k++)
		any |= ev.slot[k] == (int)slot && ev.fd[k] >= 0;
	for (i = 0; i < 6; i++)
		axis[i] = slot < CTIL_HID_SLOTS ? ev.axis[slot][i] : 0;
	if (slot < CTIL_HID_SLOTS)
		d = ev.buttons[slot];
	if (slot < CTIL_HID_SLOTS && axis[4] > 16384)
		d |= L2;
	if (slot < CTIL_HID_SLOTS && axis[5] > 16384)
		d |= R2;
	*digital = d;
	return any ? 0 : -1;
}

#ifdef CTIL_EVDEV_PADS_ONLY

void CTIL_N(evdev_pad_pump)(void)
{
	evdev_pump_impl();
}

int CTIL_N(evdev_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	return evdev_pad_impl(slot, digital, axis);
}

uint64_t CTIL_N(evdev_pad_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? ev.stamp[slot] : 0;
}

#else

void CTIL_N(hidb_pump)(void)
{
	evdev_pump_impl();
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	uint32_t d = 0;
	size_t i;
	int any = evdev_pad_impl(slot, &d, axis) == 0;
	if (slot == 0) {
		for (i = 0; i < sizeof evdev_keypad / sizeof evdev_keypad[0]; i++)
			if (ev.down[evdev_keypad[i].usage])
				d |= evdev_keypad[i].bit;
		any = 1;
	}
	*digital = d;
	return any ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return ev.down;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!ev.key_n)
		CTIL_N(hidb_pump)();
	if (!ev.key_n)
		return -1;
	*event = ev.key_q[ev.key_at];
	ev.key_at = (ev.key_at + 1) & 255;
	ev.key_n--;
	return 0;
}

int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	if (panel != 0 || !ev.touching)
		return -1;
	*x = (uint32_t)(ev.tx < 0 ? 0 : ev.tx > 65535 ? 65535 : ev.tx);
	*y = (uint32_t)(ev.ty < 0 ? 0 : ev.ty > 65535 ? 65535 : ev.ty);
	return 0;
}

uint64_t CTIL_N(hidb_now)(void)
{
	return evdev_clock();
}

uint64_t CTIL_N(hidb_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? ev.stamp[slot] : 0;
}

#endif

/* the devices' descriptors, for a wait that multiplexes them (the command ISA's poll, docs/hostisa.md) -> how many */
int CTIL_N(evdev_fds)(int *fds, int max)
{
	int i, n = 0;
	for (i = 0; i < ev.n && n < max; i++)
		if (ev.fd[i] >= 0)
			fds[n++] = ev.fd[i];
	return n;
}
