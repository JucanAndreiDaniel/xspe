/* input.c - an X11 input back end against Xvfb (tests/window/input.cmake): keys and buttons made by XTEST, read
 * through the abstract HID state at once, the time from the fake input's flush to the state measured.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Built as a kit builds the pair: the window back end (winxraw.c, winx11.c, winsdl.c) and the input back end
 * (hidxraw.c, hidxcb.c, hidsdl.c) with hid.c. The test's own XCB connection gives the window the focus
 * (SetInputFocus) and fakes the input (XTEST FakeInput) [XTEST].
 *   keys     A (evdev 30, X keycode 38) pressed and released ROUNDS times: host_hid_key(04h) 1 then 0, each read
 *            in a loop of host_hid_sample (the guest's poll) with no sleep; host_key_event's events in order
 *   keypad   the Up arrow: slot 0's d-pad up (the keyboard as a pad)
 *   pointer  button 1 at (40, 30) of the 320x240 window: touch panel 0 at its place; with two windows (CTIL_WIN_N 2,
 *            a machine of two screens) also in the second one, which is the lower screen
 *   focus    the focus taken away: the keys let go, a key pressed then not taken
 * Prints the latency: min, median, p99, max from the fake input's request (the clock read before it is encoded)
 * to the HID state that has it, microseconds: the server's handling, its event's write, our read and parse.
 */
#define _XOPEN_SOURCE 700 /* struct timespec and nanosleep under -std=c99, as tests/audio/oss.c */
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <xcb/xcb.h>
#include <xcb/xtest.h>

#include "window.h"
#include "hid.h"
#ifdef CTIL_WINDOW_SDL
#include <SDL3/SDL.h>
#include "sdl3.h"
#endif

uint64_t CTIL_N(host_real_usec)(void) { return 1; }
/* the settings a kit's platform keeps (common/setting.h): none given here */
const char *CTIL_N(setting)(const char *name) { (void)name; return NULL; }
uint64_t CTIL_N(hid_clock_ns)(void) { return CTIL_N(win_now_ns)(); }
#if defined(CTIL_WINDOW_X11_XCB) || defined(CTIL_WINDOW_X11_XLIB)
/* the frame's table, which winx11.c tells the display's kind and its shows' vblanks: none here */
#include "framenone.h"
#endif

static int failed;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); \
	printf("\n"); failed++; } } while (0)

enum { ROUNDS = 300, KC_A = 38, KC_UP = 111, KC_B = 56 };

static xcb_connection_t *tc;
static xcb_window_t root;

static void fake(uint8_t type, uint8_t detail, int16_t x, int16_t y)
{
	xcb_test_fake_input(tc, type, detail, XCB_CURRENT_TIME, type == XCB_MOTION_NOTIFY ? root : XCB_NONE, x, y, 0);
	xcb_flush(tc);
}

static void sync_tc(void)
{
	free(xcb_get_input_focus_reply(tc, xcb_get_input_focus(tc), NULL));
}

static uint64_t now_ns(void) { return CTIL_N(win_now_ns)(); }

/* host_hid_sample until key USAGE is DOWN, 2 s at most -> the ns it took, or 0 */
static uint64_t until_key(uint32_t usage, int down, uint64_t t0)
{
	uint64_t t;
	do {
		CTIL_N(host_hid_sample)(0);
		t = now_ns();
		if (CTIL_N(host_hid_key)(usage) == (uint8_t)down)
			return t - t0 ? t - t0 : 1;
	} while (t - t0 < 2000000000ull);
	return 0;
}

static int cmp(const void *a, const void *b)
{
	uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
	return x < y ? -1 : x > y;
}

#if CTIL_WIN_N > 1
/* the second window, of the lower screen, beside the first: button 1 at its (96, 72) is the lower screen's 64,48 */
static void second_window(void)
{
	uint32_t at[2] = { 400, 0 }, x = 0, y = 0, wx = 64u * 65535u / 256u, wy = (192u + 48u) * 65535u / 384u;
	uint64_t t0;
	xcb_window_t win;
	CHECK(CTIL_N(win_open)(1, 320, 240, CTIL_WIN_OPEN_PICTURE) == 0, "open, the second window");
	win = (xcb_window_t)(uintptr_t)CTIL_N(win_native)(1, CTIL_WIN_NATIVE_XCB_WINDOW);
	xcb_configure_window(tc, win, XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y, at);
	sync_tc();
	/* until the server shows it there and the back end has its size */
	t0 = now_ns();
	do
		CTIL_N(host_hid_sample)(0);
	while (now_ns() - t0 < 200000000ull);
	fake(XCB_MOTION_NOTIFY, 0, 400 + 96, 72);
	fake(XCB_BUTTON_PRESS, 1, 0, 0);
	t0 = now_ns();
	do
		CTIL_N(host_hid_sample)(0);
	while ((CTIL_N(hidb_pointer)(0, &x, &y) || x != wx || y != wy) && now_ns() - t0 < 2000000000ull);
	CHECK(CTIL_N(hidb_pointer)(0, &x, &y) == 0, "button 1 not a touch in the second window");
	CHECK(x == wx && y == wy, "touch at %u,%u in the second window, not %u,%u", x, y, wx, wy);
	fake(XCB_BUTTON_RELEASE, 1, 0, 0);
	sync_tc();
	CTIL_N(win_close)(1);
}
#endif

int main(int argc, char **argv)
{
	/* --trace: the first rounds' latencies said */
	int trace = argc > 1 && !strcmp(argv[1], "--trace");
	static uint64_t lat[2 * ROUNDS];
	uint32_t e, n = 0, k, events = 0, x, y;
	uint64_t t0, d, sum = 0;
	xcb_window_t win;
	setvbuf(stdout, NULL, _IONBF, 0);
	if (!CTIL_N(win_available)()) {
		printf("skipped: the %s back end has no display here\n", CTIL_WINDOW_HOST);
		return 77;
	}
	tc = xcb_connect(NULL, NULL);
	root = xcb_setup_roots_iterator(xcb_get_setup(tc)).data->root;
	CHECK(CTIL_N(win_open)(0, 320, 240, CTIL_WIN_OPEN_PICTURE) == 0, "open");
#ifdef CTIL_WINDOW_SDL
	win = (xcb_window_t)SDL_GetNumberProperty(SDL_GetWindowProperties(CTIL_N(sdl3_window)()),
						  SDL_PROP_WINDOW_X11_WINDOW_NUMBER, 0);
#else
	win = (xcb_window_t)(uintptr_t)CTIL_N(win_native)(0, CTIL_WIN_NATIVE_XCB_WINDOW);
#endif
	/* mapped, then the focus given to it */
	for (k = 0; k < 400 && !(CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_FOCUS); k++) {
		struct timespec t = { 0, 5000000 };
		CTIL_N(host_win_pump)();
		if (win)
			xcb_set_input_focus(tc, XCB_INPUT_FOCUS_POINTER_ROOT, win, XCB_CURRENT_TIME);
		xcb_flush(tc);
		nanosleep(&t, NULL);
	}
	CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_FOCUS, "no focus");
	fake(XCB_MOTION_NOTIFY, 0, 40, 30);
	/* the keys */
	for (k = 0; k < ROUNDS; k++) {
		/* the clock read before the request: the server may run within the flush's write (a wake-up on this
		   CPU), so the time from the flush's return would leave its part out */
		t0 = now_ns();
		fake(XCB_KEY_PRESS, KC_A, 0, 0);
		d = until_key(0x04, 1, t0);
		CHECK(d, "round %u: A not down", k);
		lat[n++] = d;
		if (trace && k < 5)
			printf("press %u: %" PRIu64 " ns\n", k, d);
		t0 = now_ns();
		fake(XCB_KEY_RELEASE, KC_A, 0, 0);
		d = until_key(0x04, 0, t0);
		CHECK(d, "round %u: A not up", k);
		lat[n++] = d;
		if (trace && k < 5)
			printf("release %u: %" PRIu64 " ns\n", k, d);
		while (CTIL_N(host_key_event)() != 0)
			events++;
		if (failed)
			break;
	}
	while (CTIL_N(host_key_event)() != 0)
		events++;
	printf("%u key events taken\n", events);
#ifndef CTIL_WINDOW_SDL
	/* (sdl3's key events and pointer are its own back end's, not checked here: the latency is what is compared) */
	CHECK(events >= 2 * k - 2, "%u key events for %u presses and releases", events, 2 * k);
#endif
	/* the keyboard as a pad: Up */
	fake(XCB_KEY_PRESS, KC_UP, 0, 0);
	CHECK(until_key(0x52, 1, now_ns()), "Up not down");
	CHECK(CTIL_N(host_hid_sample)(0) & CTIL_HID_UP, "slot 0: no d-pad up with the Up key");
	fake(XCB_KEY_RELEASE, KC_UP, 0, 0);
	CHECK(until_key(0x52, 0, now_ns()), "Up not up");
	/* the pointer: button 1 at (40, 30) */
	fake(XCB_BUTTON_PRESS, 1, 0, 0);
	t0 = now_ns();
	do
		CTIL_N(host_hid_sample)(0);
	while (CTIL_N(hidb_pointer)(0, &x, &y) && now_ns() - t0 < 2000000000ull);
#ifndef CTIL_WINDOW_SDL
	CHECK(CTIL_N(hidb_pointer)(0, &x, &y) == 0, "button 1 not a touch");
#if CTIL_WIN_N > 1
	/* the upper screen, 256x192, is centred in the window: 40,30 is its 8,6, in a picture of 256x384 */
	CHECK(x == 8u * 65535u / 256u && y == 6u * 65535u / 384u, "touch at %u,%u, not 8,6 of the upper screen", x, y);
#else
	CHECK(x == 40u * 65535u / 319u && y == 30u * 65535u / 239u, "touch at %u,%u, not 40,30 of 320x240", x, y);
#endif
#endif
	fake(XCB_BUTTON_RELEASE, 1, 0, 0);
#if CTIL_WIN_N > 1
	second_window();
#endif
	/* the focus gone: a key down is let go, and a press then is not taken */
	fake(XCB_KEY_PRESS, KC_B, 0, 0);
	CHECK(until_key(0x05, 1, now_ns()), "B not down");
	xcb_set_input_focus(tc, XCB_INPUT_FOCUS_POINTER_ROOT, root, XCB_CURRENT_TIME);
	sync_tc();
	t0 = now_ns();
	while (CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_FOCUS && now_ns() - t0 < 2000000000ull)
		CTIL_N(host_hid_sample)(0);
	CHECK(until_key(0x05, 0, now_ns()), "B still down with the focus gone");
	fake(XCB_KEY_RELEASE, KC_B, 0, 0);
	fake(XCB_KEY_PRESS, KC_A, 0, 0);
	sync_tc();
	t0 = now_ns();
	while (now_ns() - t0 < 50000000ull)
		CTIL_N(host_hid_sample)(0);
	CHECK(!CTIL_N(host_hid_key)(0x04), "A taken with the focus elsewhere");
	fake(XCB_KEY_RELEASE, KC_A, 0, 0);
	CTIL_N(win_close)(0);
	/* the latency */
	if (n) {
		qsort(lat, n, sizeof lat[0], cmp);
		for (k = 0; k < n; k++)
			sum += lat[k];
		printf("%s / %s: XTEST request -> HID state, %u changes: min %.1f us, median %.1f, p99 %.1f, max %.1f, "
		       "mean %.1f\n", CTIL_WINDOW_HOST, CTIL_INPUT_NAME, n, lat[0] / 1e3, lat[n / 2] / 1e3,
		       lat[n * 99 / 100] / 1e3, lat[n - 1] / 1e3, (double)sum / n / 1e3);
	}
	e = 0;
	printf("%s / %s: %s\n", CTIL_WINDOW_HOST, CTIL_INPUT_NAME, failed ? "FAILED" : "ok");
	return failed != 0 || e;
}

/* the abstract state's sample and the none-less hid.c (CTIL_INPUT_EXTERN: the back end's functions are its file's) */
#include <string.h>
#include "hid.c"
