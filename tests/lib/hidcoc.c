/* hidcoc.c - pure-C99 unit tests for the macOS Cocoa input back end (hid/hidcoc.c),
 * Carbon-to-USB HID keycode table (hid/hidmac.h), and shared HID gamepad mapper (hid/hidpad.h).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Runs on Linux, BSD, Windows, and macOS with zero AppKit or IOKit dependency (linking only
 * hidcoc.c against lightweight window and optional IOKit-pad stubs).
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "hid.h"
#include "hidmac.h"
#include "hidpad.h"
#include "window.h"

/* Minimal window resolute stubs for hidcoc.c */
struct ctil_window_state CTIL_N(win);
static uint32_t stub_win_pumps;
static uint64_t stub_now_ns = 1000000ull;

uint32_t CTIL_N(host_win_pump)(void)
{
	stub_win_pumps++;
	return 0;
}

uint64_t CTIL_N(win_now_ns)(void)
{
	return stub_now_ns;
}

int CTIL_N(win_point)(uint32_t w, uint32_t x, uint32_t y, uint32_t ww, uint32_t wh, uint32_t *nx, uint32_t *ny)
{
	(void)w;
	if (!ww || !wh)
		return -1;
	*nx = (uint32_t)(((uint64_t)x * 65535ull) / (ww > 1u ? ww - 1u : 1u));
	*ny = (uint32_t)(((uint64_t)y * 65535ull) / (wh > 1u ? wh - 1u : 1u));
	return 0;
}

#ifdef CTIL_IOKIT_PADS_ONLY
static uint32_t stub_iokit_pumps;
static uint32_t stub_pad_btn[CTIL_HID_SLOTS];
static int16_t stub_pad_axis[CTIL_HID_SLOTS][6];
static uint8_t stub_pad_on[CTIL_HID_SLOTS];
static uint64_t stub_pad_stamp[CTIL_HID_SLOTS];

void CTIL_N(iokit_pad_pump)(void)
{
	stub_iokit_pumps++;
}

int CTIL_N(iokit_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	int k;
	if (slot >= CTIL_HID_SLOTS || !stub_pad_on[slot])
		return -1;
	*digital = stub_pad_btn[slot];
	for (k = 0; k < 6; k++)
		axis[k] = stub_pad_axis[slot][k];
	return 0;
}

uint64_t CTIL_N(iokit_pad_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? stub_pad_stamp[slot] : 0u;
}
#endif

/* Declarations of hidcoc.c entry points (forwarded by wincocoa.m on macOS) */
void CTIL_N(cocoa_input_key)(uint16_t keycode, int down, uint64_t ns);
void CTIL_N(cocoa_input_flags)(uint64_t flags, uint16_t keycode, uint64_t ns);
void CTIL_N(cocoa_input_focus_lost)(uint64_t ns);
void CTIL_N(cocoa_input_ptr_motion)(uint32_t w, int32_t x, int32_t y, uint64_t ns);
void CTIL_N(cocoa_input_ptr_button)(uint32_t button, int down, uint64_t ns);

static int fails;

#define CHECK(cond, msg)                                                           \
	do {                                                                       \
		if (!(cond)) {                                                     \
			fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg));    \
			fails++;                                                   \
		}                                                                  \
	} while (0)

static void test_hidmac_table(void)
{
	CHECK(ctil_usage_of_mackey[0x00] == 0x04u, "kVK_ANSI_A -> 0x04");
	CHECK(ctil_usage_of_mackey[0x0D] == 0x1Au, "kVK_ANSI_W -> 0x1A");
	CHECK(ctil_usage_of_mackey[0x24] == 0x28u, "kVK_Return -> 0x28");
	CHECK(ctil_usage_of_mackey[0x33] == 0x2Au, "kVK_Delete -> 0x2A");
	CHECK(ctil_usage_of_mackey[0x35] == 0x29u, "kVK_Escape -> 0x29");
	CHECK(ctil_usage_of_mackey[0x38] == 0xE1u, "kVK_Shift -> LShift 0xE1");
	CHECK(ctil_usage_of_mackey[0x3C] == 0xE5u, "kVK_RightShift -> RShift 0xE5");
	CHECK(ctil_usage_of_mackey[0x3B] == 0xE0u, "kVK_Control -> LCtrl 0xE0");
	CHECK(ctil_usage_of_mackey[0x3E] == 0xE4u, "kVK_RightControl -> RCtrl 0xE4");
	CHECK(ctil_usage_of_mackey[0x3A] == 0xE2u, "kVK_Option -> LAlt 0xE2");
	CHECK(ctil_usage_of_mackey[0x3D] == 0xE6u, "kVK_RightOption -> RAlt 0xE6");
	CHECK(ctil_usage_of_mackey[0x37] == 0xE3u, "kVK_Command -> LGUI 0xE3");
	CHECK(ctil_usage_of_mackey[0x36] == 0xE7u, "kVK_RightCommand -> RGUI 0xE7");
	CHECK(ctil_usage_of_mackey[0x7B] == 0x50u, "kVK_LeftArrow -> 0x50");
	CHECK(ctil_usage_of_mackey[0x7C] == 0x4Fu, "kVK_RightArrow -> 0x4F");
	CHECK(ctil_usage_of_mackey[0x7D] == 0x51u, "kVK_DownArrow -> 0x51");
	CHECK(ctil_usage_of_mackey[0x7E] == 0x52u, "kVK_UpArrow -> 0x52");
	CHECK(ctil_usage_of_mackey[0x7A] == 0x3Au, "kVK_F1 -> 0x3A");
	CHECK(ctil_usage_of_mackey[0x6F] == 0x45u, "kVK_F12 -> 0x45");
	CHECK(ctil_usage_of_mackey[0x5D] == 0x89u, "kVK_JIS_Yen -> 0x89");
}

static void test_hidpad_helpers(void)
{
	/* Sign extension & effective max */
	CHECK(ctil_hid_sign_extend(0x80u, 8, -128) == -128, "sign_extend 8-bit min");
	CHECK(ctil_hid_sign_extend(0x7Fu, 8, -128) == 127, "sign_extend 8-bit max");
	CHECK(ctil_hid_effective_max(0, -1, 8) == 255, "effective_max signed 8-bit wrap");
	CHECK(ctil_hid_effective_max(0, -1, 32) == 0xFFFFFFFFLL, "effective_max 32-bit wrap");

	/* Axis & trigger scaling */
	CHECK(ctil_hid_scale_axis(0u, 0, 255, 8) == -32768, "axis min");
	CHECK(ctil_hid_scale_axis(255u, 0, 255, 8) == 32767, "axis max");
	CHECK(ctil_hid_scale_axis(128u, 0, 255, 8) >= -256 && ctil_hid_scale_axis(128u, 0, 255, 8) <= 256,
	      "axis center");
	CHECK(ctil_hid_scale_axis(0u, 10, 10, 8) == 0, "axis zero span");
	CHECK(ctil_hid_scale_trigger(0u, 0, 255, 8) == 0, "trigger min");
	CHECK(ctil_hid_scale_trigger(255u, 0, 255, 8) == 32767, "trigger max");

	/* Hat switch 8-way, 4-way, and neutral/OOB */
	CHECK(ctil_hid_map_hat(0, 0, 7) == CTIL_HID_UP, "hat8 N");
	CHECK(ctil_hid_map_hat(1, 0, 7) == (CTIL_HID_UP | CTIL_HID_RIGHT), "hat8 NE");
	CHECK(ctil_hid_map_hat(4, 0, 7) == CTIL_HID_DOWN, "hat8 S");
	CHECK(ctil_hid_map_hat(7, 0, 7) == (CTIL_HID_UP | CTIL_HID_LEFT), "hat8 NW");
	CHECK(ctil_hid_map_hat(8, 0, 7) == 0u, "hat8 neutral");
	CHECK(ctil_hid_map_hat(1, 1, 4) == CTIL_HID_UP, "hat4 N");
	CHECK(ctil_hid_map_hat(3, 1, 4) == CTIL_HID_DOWN, "hat4 S");
	CHECK(ctil_hid_map_hat(0, 1, 4) == 0u, "hat4 OOB low");

	/* Button mask: generic vs Sony (VID 0x054C), D-pad usages, Consumer page */
	CHECK(ctil_hid_button_mask(0x045Eu, 0x09u, 1u) == CTIL_HID_SOUTH, "generic btn1 -> SOUTH");
	CHECK(ctil_hid_button_mask(0x045Eu, 0x09u, 2u) == CTIL_HID_EAST, "generic btn2 -> EAST");
	CHECK(ctil_hid_button_mask(0x054Cu, 0x09u, 1u) == CTIL_HID_WEST, "sony btn1 -> WEST");
	CHECK(ctil_hid_button_mask(0x054Cu, 0x09u, 2u) == CTIL_HID_SOUTH, "sony btn2 -> SOUTH");
	CHECK(ctil_hid_button_mask(0x054Cu, 0x09u, 3u) == CTIL_HID_EAST, "sony btn3 -> EAST");
	CHECK(ctil_hid_button_mask(0x0000u, 0x01u, 0x90u) == CTIL_HID_UP, "GD dpad up");
	CHECK(ctil_hid_button_mask(0x0000u, 0x01u, 0x93u) == CTIL_HID_LEFT, "GD dpad left");
	CHECK(ctil_hid_button_mask(0x0000u, 0x0Cu, 0x223u) == CTIL_HID_HOME, "Consumer AC Home");
	CHECK(ctil_hid_button_mask(0x0000u, 0x0Cu, 0x224u) == CTIL_HID_SELECT, "Consumer AC Back");
	CHECK(ctil_hid_button_mask(0x0000u, 0x09u, 15u) == 0u, "btn15 unmapped");
}

static void test_hidcoc_keys_and_modifiers(void)
{
	const unsigned char *keys = CTIL_N(hidb_keys)();
	uint32_t ev = 0, btn = 0;
	int16_t axis[6];

	/* Press A (kVK_ANSI_A = 0x00 -> 0x04), ignore duplicate press & OOB keycode */
	stub_win_pumps = 0;
	CTIL_N(hidb_pump)();
	CHECK(stub_win_pumps == 1u, "hidb_pump invokes host_win_pump");
	CTIL_N(cocoa_input_key)(0x00u, 1, 100ull);
	CTIL_N(cocoa_input_key)(0x00u, 1, 101ull);
	CTIL_N(cocoa_input_key)(200u, 1, 102ull);
	CHECK(keys[0x04] == 1, "A held");
	CHECK(CTIL_N(hidb_stamp)(0) == 101ull, "stamp tracks key update");
	CHECK(CTIL_N(hidb_key_event)(&ev) == 0, "dequeued A down");
	CHECK((ev & 0xFFFFu) == 0x04u && ((ev >> 16) & 1u) == 1u && (ev >> 24) == 0u, "A down event");
	CHECK(CTIL_N(hidb_key_event)(&ev) == -1, "duplicate press suppressed");

	/* Per-side device modifier bits (LShift 0x0002, RShift 0x0004, Shift aggregate 1<<17) */
	CTIL_N(cocoa_input_flags)((1ull << 17) | 0x0002u, 0x38u, 200ull); /* LShift down */
	CHECK(keys[0xE1] == 1 && keys[0xE5] == 0, "LShift down via device bit");
	/* Repeated FlagsChanged while LShift still down must NOT toggle LShift off */
	CTIL_N(cocoa_input_flags)((1ull << 17) | 0x0002u, 0x38u, 205ull);
	CHECK(keys[0xE1] == 1, "repeated LShift FlagsChanged keeps LShift down");
	/* Press RShift while LShift held */
	CTIL_N(cocoa_input_flags)((1ull << 17) | 0x0006u, 0x3Cu, 210ull);
	CHECK(keys[0xE1] == 1 && keys[0xE5] == 1, "both shifts held");
	/* Release LShift while RShift stays held */
	CTIL_N(cocoa_input_flags)((1ull << 17) | 0x0004u, 0x38u, 220ull);
	CHECK(keys[0xE1] == 0 && keys[0xE5] == 1, "LShift released while RShift stays held");
	/* Release RShift */
	CTIL_N(cocoa_input_flags)(0ull, 0x3Cu, 230ull);
	CHECK(keys[0xE1] == 0 && keys[0xE5] == 0, "both shifts released");

	/* Synthetic aggregate-only modifier fallback (no low 16-bit device mask) */
	CTIL_N(cocoa_input_flags)(1ull << 18, 0x3Bu, 240ull); /* LCtrl down */
	CHECK(keys[0xE0] == 1, "LCtrl down via aggregate fallback");
	CTIL_N(cocoa_input_flags)(1ull << 18, 0x3Bu, 245ull); /* toggle off while aggregate still set */
	CHECK(keys[0xE0] == 0, "LCtrl toggled off on aggregate fallback");

	/* CapsLock */
	CTIL_N(cocoa_input_flags)(1ull << 16, 0x39u, 250ull);
	CHECK(keys[0x39] == 1, "CapsLock on");
	CTIL_N(cocoa_input_flags)(0ull, 0x39u, 255ull);
	CHECK(keys[0x39] == 0, "CapsLock off");

	/* Drain queued events */
	while (CTIL_N(hidb_key_event)(&ev) == 0)
		;

	/* Keyboard-as-pad on slot 0: Up arrow (kVK_UpArrow 0x7E -> usage 0x52) sets CTIL_HID_UP */
	CTIL_N(cocoa_input_key)(0x7Eu, 1, 300ull);
	CHECK(CTIL_N(hidb_pad)(0, &btn, axis) == 0 && (btn & CTIL_HID_UP) != 0u, "slot 0 keyboard pad UP");

	/* Focus loss releases all held keys & buttons cleanly */
	CTIL_N(cocoa_input_ptr_button)(0u, 1, 310ull);
	CTIL_N(cocoa_input_focus_lost)(320ull);
	CHECK(keys[0x04] == 0 && keys[0x52] == 0, "focus_lost released held keys");
	CHECK(CTIL_N(hidb_pad)(0, &btn, axis) == 0 && btn == 0u, "slot 0 pad cleared after focus_lost");
}

static void test_hidcoc_pointer(void)
{
	uint32_t nx = 0, ny = 0;
	memset(&CTIL_N(win), 0, sizeof CTIL_N(win));
	CTIL_N(win).pixels[0] = 640u | (480u << 16);

	/* Motion + left click -> panel 0 */
	CTIL_N(cocoa_input_ptr_motion)(0u, 320, 240, 400ull);
	CHECK(CTIL_N(hidb_pointer)(0u, &nx, &ny) == -1, "pointer inactive before press");
	CTIL_N(cocoa_input_ptr_button)(0u, 1, 410ull);
	CHECK(CTIL_N(hidb_pointer)(0u, &nx, &ny) == 0, "panel 0 active on left button");
	CHECK(nx > 32000u && nx < 33500u && ny > 32000u && ny < 33500u, "panel 0 center coordinates");
	CHECK(CTIL_N(hidb_pointer)(1u, &nx, &ny) == -1, "panel 1 inactive on left button");

	/* Right click -> panel 1, with coordinate clamping */
	CTIL_N(cocoa_input_ptr_motion)(0u, -20, 999, 420ull);
	CTIL_N(cocoa_input_ptr_button)(1u, 1, 425ull);
	CHECK(CTIL_N(hidb_pointer)(1u, &nx, &ny) == 0 && nx == 0u && ny == 65535u, "panel 1 clamped coordinates");

	/* Release left & right; middle button (2) and unknown button (3) must not activate panel 0/1 */
	CTIL_N(cocoa_input_ptr_button)(0u, 0, 430ull);
	CTIL_N(cocoa_input_ptr_button)(1u, 0, 431ull);
	CTIL_N(cocoa_input_ptr_button)(2u, 1, 432ull);
	CTIL_N(cocoa_input_ptr_button)(3u, 1, 433ull);
	CHECK(CTIL_N(hidb_pointer)(0u, &nx, &ny) == -1 && CTIL_N(hidb_pointer)(1u, &nx, &ny) == -1,
	      "middle/extra buttons do not trigger touch panels");
	CTIL_N(cocoa_input_ptr_button)(2u, 0, 434ull);
}

#ifdef CTIL_IOKIT_PADS_ONLY
static void test_hidcoc_iokit_composition(void)
{
	uint32_t btn = 0;
	int16_t axis[6];
	stub_win_pumps = 0;
	stub_iokit_pumps = 0;
	CTIL_N(hidb_pump)();
	CHECK(stub_win_pumps == 1u && stub_iokit_pumps == 1u, "cocoa_iokit pumps window + iokit pads");

	stub_pad_on[0] = 1;
	stub_pad_btn[0] = CTIL_HID_SOUTH;
	stub_pad_axis[0][0] = 12345;
	stub_pad_stamp[0] = 9000ull;

	stub_pad_on[1] = 1;
	stub_pad_btn[1] = CTIL_HID_START;
	stub_pad_axis[1][1] = -20000;
	stub_pad_stamp[1] = 9500ull;

	CTIL_N(cocoa_input_key)(0x7Eu, 1, 500ull); /* Up arrow on slot 0 */
	CHECK(CTIL_N(hidb_pad)(0, &btn, axis) == 0, "slot 0 composed pad connected");
	CHECK((btn & (CTIL_HID_SOUTH | CTIL_HID_UP)) == (CTIL_HID_SOUTH | CTIL_HID_UP),
	      "slot 0 merges iokit pad + cocoa keyboard");
	CHECK(axis[0] == 12345, "slot 0 keeps iokit stick axis");
	CHECK(CTIL_N(hidb_stamp)(0) == 9000ull, "slot 0 stamp takes max(cocoa, iokit)");

	CHECK(CTIL_N(hidb_pad)(1, &btn, axis) == 0 && btn == CTIL_HID_START && axis[1] == -20000,
	      "slot 1 reads iokit pad");
	CHECK(CTIL_N(hidb_stamp)(1) == 9500ull, "slot 1 stamp reads iokit");
	CHECK(CTIL_N(hidb_pad)(2, &btn, axis) == -1, "slot 2 disconnected");
	CTIL_N(cocoa_input_focus_lost)(9600ull);
}
#endif

int main(void)
{
	test_hidmac_table();
	test_hidpad_helpers();
	test_hidcoc_keys_and_modifiers();
	test_hidcoc_pointer();
#ifdef CTIL_IOKIT_PADS_ONLY
	test_hidcoc_iokit_composition();
#endif
	if (fails) {
		fprintf(stderr, "hidcoc: %d failures\n", fails);
		return 1;
	}
	printf("hidcoc: OK\n");
	return 0;
}
