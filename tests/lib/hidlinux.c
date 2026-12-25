/* hidlinux.c - unit tests for Linux hidraw (tools/ctil/resolute/unix/hidraw.c):
 * USB HID 1.11 report-descriptor parsing (DualSense/DS4, Switch Pro/DirectInput, boot keyboard,
 * malformed descriptors), bit-field extraction, axis/trigger/hat/button mapping, epoll / io_uring
 * watch delivery over pipes, and build-time composition (CTIL_HIDRAW_PADS_ONLY).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define CTIL_PREFIX t_
#define CTIL_INPUT_EXTERN 1
#include "ctilrt.h"

static const char *t_input_dev;
const char *CTIL_N(setting)(const char *name)
{
	return !strcmp(name, "INPUT_DEV") ? t_input_dev : NULL;
}

#include "hidraw.c"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); \
	printf("\n"); fflush(stdout); failed++; } } while (0)

/* Sony DualSense / DualShock 4 style USB HID report descriptor (Report ID 0x01):
 *   Byte 0: Report ID = 0x01
 *   Bytes 1..4: X, Y, Z, Rz (8-bit unsigned 0..255)
 *   Byte 5: low 4 bits = Hat Switch (0..7), high 4 bits = Buttons 1..4 (Square, Cross, Circle, Triangle)
 *   Byte 6: Buttons 5..12 (L1, R1, L2, R2, Create, Options, L3, R3)
 *   Byte 7: low 2 bits = Buttons 13..14 (PS Home, Touchpad), high 6 bits = Constant padding
 *   Bytes 8..9: Rx (L2 trigger), Ry (R2 trigger) (8-bit unsigned 0..255)
 */
static const uint8_t desc_dualsense[] = {
	0x05, 0x01,       /* Usage Page (Generic Desktop) */
	0x09, 0x05,       /* Usage (Game Pad) */
	0xA1, 0x01,       /* Collection (Application) */
	0x85, 0x01,       /*   Report ID (1) */
	0x09, 0x30,       /*   Usage (X) */
	0x09, 0x31,       /*   Usage (Y) */
	0x09, 0x32,       /*   Usage (Z) */
	0x09, 0x35,       /*   Usage (Rz) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x26, 0xFF, 0x00, /*   Logical Maximum (255) */
	0x75, 0x08,       /*   Report Size (8) */
	0x95, 0x04,       /*   Report Count (4) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x09, 0x39,       /*   Usage (Hat switch) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x07,       /*   Logical Maximum (7) */
	0x75, 0x04,       /*   Report Size (4) */
	0x95, 0x01,       /*   Report Count (1) */
	0x81, 0x42,       /*   Input (Data, Var, Abs, Null) */
	0x05, 0x09,       /*   Usage Page (Button) */
	0x19, 0x01,       /*   Usage Minimum (1) */
	0x29, 0x0E,       /*   Usage Maximum (14) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x01,       /*   Logical Maximum (1) */
	0x75, 0x01,       /*   Report Size (1) */
	0x95, 0x0E,       /*   Report Count (14) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x75, 0x06,       /*   Report Size (6) */
	0x95, 0x01,       /*   Report Count (1) */
	0x81, 0x03,       /*   Input (Const, Var, Abs) */
	0x05, 0x01,       /*   Usage Page (Generic Desktop) */
	0x09, 0x33,       /*   Usage (Rx) */
	0x09, 0x34,       /*   Usage (Ry) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x26, 0xFF, 0x00, /*   Logical Maximum (255) */
	0x75, 0x08,       /*   Report Size (8) */
	0x95, 0x02,       /*   Report Count (2) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0xC0              /* End Collection */
};

/* Generic / Switch Pro style HID descriptor (no Report ID, signed 16-bit sticks, 10-bit Simulation
 * Brake/Accelerator triggers, 4-way hat, 12 buttons, Consumer AC Home/Back, Global Push/Pop):
 *   Bytes 0..7:  X, Y, Z, Rz (16-bit signed -32768..32767)
 *   Bits 64..73: Brake (10-bit 0..1023)
 *   Bits 74..83: Accelerator (10-bit 0..1023)
 *   Bits 84..87: Hat switch (4-bit 0..3)
 *   Bits 88..99: Buttons 1..12
 *   Bit  100:    Consumer AC Home (0x0C:0x223)
 *   Bit  101:    Consumer AC Back (0x0C:0x224)
 *   Bits 102..103: 2-bit constant pad -> 13 bytes total
 */
static const uint8_t desc_generic_sim[] = {
	0x05, 0x01,       /* Usage Page (Generic Desktop) */
	0x09, 0x04,       /* Usage (Joystick) */
	0xA1, 0x01,       /* Collection (Application) */
	0xA4,             /*   Push */
	0x09, 0x30,       /*   Usage (X) */
	0x09, 0x31,       /*   Usage (Y) */
	0x09, 0x32,       /*   Usage (Z) */
	0x09, 0x35,       /*   Usage (Rz) */
	0x16, 0x00, 0x80, /*   Logical Minimum (-32768) */
	0x26, 0xFF, 0x7F, /*   Logical Maximum (32767) */
	0x75, 0x10,       /*   Report Size (16) */
	0x95, 0x04,       /*   Report Count (4) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0xB4,             /*   Pop (Usage Page = Generic Desktop) */
	0x05, 0x02,       /*   Usage Page (Simulation Controls) */
	0x09, 0xC5,       /*   Usage (Brake) */
	0x09, 0xC4,       /*   Usage (Accelerator) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x26, 0xFF, 0x03, /*   Logical Maximum (1023) */
	0x75, 0x0A,       /*   Report Size (10) */
	0x95, 0x02,       /*   Report Count (2) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x05, 0x01,       /*   Usage Page (Generic Desktop) */
	0x09, 0x39,       /*   Usage (Hat switch) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x03,       /*   Logical Maximum (3) */
	0x75, 0x04,       /*   Report Size (4) */
	0x95, 0x01,       /*   Report Count (1) */
	0x81, 0x42,       /*   Input (Data, Var, Abs, Null) */
	0x05, 0x09,       /*   Usage Page (Button) */
	0x19, 0x01,       /*   Usage Minimum (1) */
	0x29, 0x0C,       /*   Usage Maximum (12) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x01,       /*   Logical Maximum (1) */
	0x75, 0x01,       /*   Report Size (1) */
	0x95, 0x0C,       /*   Report Count (12) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x05, 0x0C,       /*   Usage Page (Consumer) */
	0x0A, 0x23, 0x02, /*   Usage (AC Home) */
	0x0A, 0x24, 0x02, /*   Usage (AC Back) */
	0x75, 0x01,       /*   Report Size (1) */
	0x95, 0x02,       /*   Report Count (2) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x75, 0x02,       /*   Report Size (2) */
	0x95, 0x01,       /*   Report Count (1) */
	0x81, 0x03,       /*   Input (Const, Var, Abs) */
	0xC0              /* End Collection */
};

/* Standard USB HID Boot Keyboard descriptor (no Report ID, 8-byte report). */
static const uint8_t desc_boot_kbd[] = {
	0x05, 0x01,       /* Usage Page (Generic Desktop) */
	0x09, 0x06,       /* Usage (Keyboard) */
	0xA1, 0x01,       /* Collection (Application) */
	0x05, 0x07,       /*   Usage Page (Keyboard/Keypad) */
	0x19, 0xE0,       /*   Usage Minimum (224 = Left Ctrl) */
	0x29, 0xE7,       /*   Usage Maximum (231 = Right GUI) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x01,       /*   Logical Maximum (1) */
	0x75, 0x01,       /*   Report Size (1) */
	0x95, 0x08,       /*   Report Count (8) */
	0x81, 0x02,       /*   Input (Data, Var, Abs) */
	0x95, 0x01,       /*   Report Count (1) */
	0x75, 0x08,       /*   Report Size (8) */
	0x81, 0x01,       /*   Input (Const, Array, Abs) */
	0x95, 0x06,       /*   Report Count (6) */
	0x75, 0x08,       /*   Report Size (8) */
	0x15, 0x00,       /*   Logical Minimum (0) */
	0x25, 0x65,       /*   Logical Maximum (101) */
	0x05, 0x07,       /*   Usage Page (Keyboard/Keypad) */
	0x19, 0x00,       /*   Usage Minimum (0) */
	0x29, 0x65,       /*   Usage Maximum (101) */
	0x81, 0x00,       /*   Input (Data, Array, Abs) */
	0xC0              /* End Collection */
};

static int make_nonblock_pipe(int fds[2])
{
	int fl;
	if (pipe(fds) != 0)
		return -1;
	fl = fcntl(fds[0], F_GETFL);
	if (fl >= 0)
		fcntl(fds[0], F_SETFL, fl | O_NONBLOCK);
	return 0;
}

static void test_descriptors(void)
{
	struct hr_dev dev;
	uint32_t d = 0;
	int16_t ax[6];

	/* 1. DualSense descriptor + report decode */
	hr_parse_desc(&dev, desc_dualsense, (uint32_t)sizeof desc_dualsense, 0x054Cu, 0x0CE6u);
	CHECK(dev.kind == HR_KIND_PAD, "DS kind=%u", dev.kind);
	CHECK(dev.has_report_id == 1 && dev.pad_report_id == 1, "DS report id %u/%u", dev.has_report_id, dev.pad_report_id);
	CHECK(dev.axis[0].present && dev.axis[0].bit_off == 0 && dev.axis[0].usage == 0x30u, "DS X axis");
	CHECK(dev.axis[1].present && dev.axis[1].bit_off == 8 && dev.axis[1].usage == 0x31u, "DS Y axis");
	CHECK(dev.axis[2].present && dev.axis[2].bit_off == 16 && dev.axis[2].usage == 0x32u, "DS Z axis");
	CHECK(dev.axis[3].present && dev.axis[3].bit_off == 24 && dev.axis[3].usage == 0x35u, "DS Rz axis");
	CHECK(dev.axis[4].present && dev.axis[4].bit_off == 56 && dev.axis[4].usage == 0x33u, "DS Rx trigger");
	CHECK(dev.axis[5].present && dev.axis[5].bit_off == 64 && dev.axis[5].usage == 0x34u, "DS Ry trigger");
	CHECK(dev.hat.present && dev.hat.bit_off == 32 && dev.hat.lmin == 0 && dev.hat.lmax == 7, "DS hat");
	CHECK(dev.nbtns == 14, "DS nbtns=%u", dev.nbtns);

	{
		/* Report ID 1: LX=0(-32768), LY=255(32767), RX=128, RY=0, hat=1(NE), btns 1(West)+2(South) + 13(Home)+14(Misc1), LT=200(>16384->L2), RT=0 */
		uint8_t rep[10] = { 0x01, 0x00, 0xFF, 0x80, 0x00, 0x31, 0x00, 0x03, 0xC8, 0x00 };
		CHECK(hr_decode_pad(&dev, rep, sizeof rep, &d, ax) == 1, "DS decode failed");
		CHECK(ax[0] == -32768 && ax[1] == 32767 && ax[3] == -32768, "DS sticks %d %d %d", ax[0], ax[1], ax[3]);
		CHECK(ax[4] > 16384 && ax[5] == 0, "DS triggers %d %d", ax[4], ax[5]);
		CHECK(d == (CTIL_HID_UP | CTIL_HID_RIGHT | CTIL_HID_WEST | CTIL_HID_SOUTH |
		            CTIL_HID_HOME | CTIL_HID_MISC1 | CTIL_HID_L2),
		      "DS buttons 0x%x", d);
	}
	{
		/* Null hat (8) and wrong Report ID (0x31) */
		uint8_t rep_null[10] = { 0x01, 0x80, 0x80, 0x80, 0x80, 0x08, 0x00, 0x00, 0x00, 0xFF };
		uint8_t rep_other[10] = { 0x31, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00 };
		CHECK(hr_decode_pad(&dev, rep_null, sizeof rep_null, &d, ax) == 1, "DS null hat decode");
		CHECK(d == CTIL_HID_R2 && ax[5] == 32767, "DS null hat d=0x%x rt=%d", d, ax[5]);
		CHECK(hr_decode_pad(&dev, rep_other, sizeof rep_other, &d, ax) == 0, "DS wrong report ID accepted");
	}

	/* 2. Generic / Switch Pro signed 16-bit + 10-bit Simulation triggers + 4-way hat + Consumer Home/Back */
	hr_parse_desc(&dev, desc_generic_sim, (uint32_t)sizeof desc_generic_sim, 0x057Eu, 0x2009u);
	CHECK(dev.kind == HR_KIND_PAD && dev.has_report_id == 0, "Sim kind=%u rid=%u", dev.kind, dev.has_report_id);
	CHECK(dev.axis[0].lmin == -32768 && dev.axis[0].lmax == 32767, "Sim s16 range");
	CHECK(dev.axis[4].present && dev.axis[4].usage == 0xC5u && dev.axis[4].bit_size == 10, "Sim brake");
	CHECK(dev.axis[5].present && dev.axis[5].usage == 0xC4u && dev.axis[5].bit_size == 10, "Sim accel");
	CHECK(dev.hat.present && dev.hat.lmax == 3, "Sim 4-way hat");

	{
		/* Bytes 0..7: LX=-32768, LY=0, RX=32767, RY=-16384
		 * Bits 64..73: Brake=1023 (0x3FF) -> byte 8=0xFF, byte 9 low 2 bits=0x03
		 * Bits 74..83: Accel=512 (0x200) -> byte 9 bit 7..2 = 0, byte 10 bit 3..0 = 0x08
		 * Bits 84..87: Hat=2 (DOWN) -> byte 10 high 4 bits = 0x20
		 * Bits 88..99: Btn 1 (SOUTH), Btn 2 (EAST), Btn 10 (START, bit 97) -> byte 11 = 0x03, byte 12 bit 1 = 0x02
		 * Bit 100 (Home) -> byte 12 bit 4 = 0x10; Bit 101 (Back/Select) -> byte 12 bit 5 = 0x20 */
		uint8_t rep[13];
		memset(rep, 0, sizeof rep);
		rep[0] = 0x00; rep[1] = 0x80; /* -32768 */
		rep[2] = 0x00; rep[3] = 0x00; /* 0 */
		rep[4] = 0xFF; rep[5] = 0x7F; /* 32767 */
		rep[6] = 0x00; rep[7] = 0xC0; /* -16384 */
		rep[8] = 0xFF;
		rep[9] = 0x03;
		rep[10] = 0x28; /* accel bit 9 = 1 (bit 83 = byte 10 bit 3), hat = 2 (bits 84..87 = byte 10 high nibble) */
		rep[11] = 0x03; /* btn 1 + btn 2 */
		rep[12] = 0x32; /* btn 10 (bit 97 = byte 12 bit 1) + AC Home (bit 100 = bit 4) + AC Back (bit 101 = bit 5) */
		CHECK(hr_decode_pad(&dev, rep, sizeof rep, &d, ax) == 1, "Sim decode failed");
		CHECK(ax[0] == -32768 && ax[1] == 0 && ax[2] == 32767, "Sim sticks %d %d %d", ax[0], ax[1], ax[2]);
		CHECK(ax[4] == 32767 && ax[5] == 16399, "Sim triggers %d %d", ax[4], ax[5]);
		CHECK(d == (CTIL_HID_SOUTH | CTIL_HID_EAST | CTIL_HID_START | CTIL_HID_HOME |
		            CTIL_HID_SELECT | CTIL_HID_DOWN | CTIL_HID_L2 | CTIL_HID_R2),
		      "Sim buttons 0x%x", d);
	}

	/* 3. Malformed and truncated descriptors: safe parse, no crash */
	{
		uint8_t bad1[] = { 0x26, 0xFF };          /* truncated 2-byte item */
		uint8_t bad2[] = { 0xFE, 0x10, 0x01 };    /* truncated long item */
		hr_parse_desc(&dev, bad1, (uint32_t)sizeof bad1, 0, 0);
		CHECK(dev.kind == 0, "truncated short item kind=%u", dev.kind);
		hr_parse_desc(&dev, bad2, (uint32_t)sizeof bad2, 0, 0);
		CHECK(dev.kind == 0, "truncated long item kind=%u", dev.kind);
		hr_parse_desc(&dev, NULL, 0, 0, 0);
		CHECK(dev.kind == 0, "empty descriptor kind=%u", dev.kind);
	}
}

static void test_watch_and_reports(void)
{
	int p_pad[2], p_kbd[2];
	uint32_t d = 0, ev = 0;
	int16_t ax[6];

	/* Mark opened so hidb_pump does not scan /dev/hidraw* on the host. */
	hr.opened = 1;
	CHECK(make_nonblock_pipe(p_pad) == 0, "pipe pad");
	CHECK(hr_attach_fd(p_pad[0], desc_dualsense, (uint32_t)sizeof desc_dualsense, 0x054Cu, 0x0CE6u) >= 0,
	      "attach pad");
	CHECK(CTIL_N(hidraw_fd)() >= 0, "hidraw watch fd invalid");

	/* Idle pump: no events yet */
#ifdef CTIL_HIDRAW_PADS_ONLY
	CTIL_N(hidraw_pad_pump)();
	CHECK(CTIL_N(hidraw_pad_read)(0, &d, ax) == 0 && d == 0, "idle pad read");
	CHECK(CTIL_N(hidraw_pad_read)(1, &d, ax) == -1, "slot 1 connected");
#else
	CTIL_N(hidb_pump)();
	CHECK(CTIL_N(hidb_pad)(0, &d, ax) == 0 && d == 0, "idle hidb_pad");
	CHECK(CTIL_N(hidb_pad)(1, &d, ax) == -1, "slot 1 connected");
#endif

	/* Send a DualSense report through the watched pipe */
	{
		uint8_t rep[10] = { 0x01, 0xFF, 0x00, 0x80, 0x80, 0x20, 0x01, 0x00, 0x00, 0x00 }; /* hat=0(UP), btn 2(Cross=SOUTH), btn 5(L1) */
		CHECK(write(p_pad[1], rep, sizeof rep) == (ssize_t)sizeof rep, "write pad report");
	}
#ifdef CTIL_HIDRAW_PADS_ONLY
	CTIL_N(hidraw_pad_pump)();
	CHECK(CTIL_N(hidraw_pad_read)(0, &d, ax) == 0, "pad read after write");
	CHECK(d == (CTIL_HID_UP | CTIL_HID_SOUTH | CTIL_HID_L1), "pad buttons 0x%x", d);
	CHECK(ax[0] == 32767 && ax[1] == -32768, "pad axes %d %d", ax[0], ax[1]);
	CHECK(CTIL_N(hidraw_pad_stamp)(0) > 0, "pad stamp 0");
	/* Verify keyboard descriptor is rejected in CTIL_HIDRAW_PADS_ONLY mode */
	CHECK(make_nonblock_pipe(p_kbd) == 0, "pipe kbd");
	CHECK(hr_attach_fd(p_kbd[0], desc_boot_kbd, (uint32_t)sizeof desc_boot_kbd, 0x1234u, 0x5678u) == -1,
	      "pads-only accepted keyboard");
	close(p_kbd[0]);
	close(p_kbd[1]);
#else
	CTIL_N(hidb_pump)();
	CHECK(CTIL_N(hidb_pad)(0, &d, ax) == 0, "hidb_pad after write");
	CHECK(d == (CTIL_HID_UP | CTIL_HID_SOUTH | CTIL_HID_L1), "pad buttons 0x%x", d);
	CHECK(ax[0] == 32767 && ax[1] == -32768, "pad axes %d %d", ax[0], ax[1]);
	CHECK(CTIL_N(hidb_stamp)(0) > 0, "pad stamp 0");

	/* Attach a boot keyboard on a second watched pipe */
	CHECK(make_nonblock_pipe(p_kbd) == 0, "pipe kbd");
	CHECK(hr_attach_fd(p_kbd[0], desc_boot_kbd, (uint32_t)sizeof desc_boot_kbd, 0x1234u, 0x5678u) >= 0,
	      "attach kbd");
	{
		/* Left Shift (bit 1 -> 0xE1) + Key A (0x04) + Right Arrow (0x4F) */
		uint8_t krep1[8] = { 0x02, 0x00, 0x04, 0x4F, 0x00, 0x00, 0x00, 0x00 };
		uint8_t kroll[8] = { 0x02, 0x00, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01 }; /* ErrorRollOver */
		uint8_t krep0[8] = { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00 };
		int saw_a_down = 0, saw_a_up = 0;

		CHECK(write(p_kbd[1], krep1, sizeof krep1) == 8, "write kbd down");
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_keys)()[0x04] == 1 && CTIL_N(hidb_keys)()[0xE1] == 1 &&
		      CTIL_N(hidb_keys)()[0x4F] == 1, "kbd down keys");
		/* Slot 0 merges keyboard-as-pad (Right Arrow -> CTIL_HID_RIGHT) over the DualSense buttons */
		CHECK(CTIL_N(hidb_pad)(0, &d, ax) == 0 && (d & CTIL_HID_RIGHT) && (d & CTIL_HID_SOUTH),
		      "slot 0 merge 0x%x", d);

		/* ErrorRollOver must preserve held keys */
		CHECK(write(p_kbd[1], kroll, sizeof kroll) == 8, "write rollover");
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_keys)()[0x04] == 1, "rollover cleared key A");

		/* Release all keys */
		CHECK(write(p_kbd[1], krep0, sizeof krep0) == 8, "write kbd up");
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_keys)()[0x04] == 0 && CTIL_N(hidb_keys)()[0xE1] == 0, "kbd release");

		while (CTIL_N(hidb_key_event)(&ev) == 0) {
			if ((ev & 0xFFFFu) == 0x04u && ((ev >> 16) & 1u))
				saw_a_down = 1;
			if ((ev & 0xFFFFu) == 0x04u && !((ev >> 16) & 1u))
				saw_a_up = 1;
		}
		CHECK(saw_a_down && saw_a_up, "kbd events down=%d up=%d", saw_a_down, saw_a_up);

		/* Unplug keyboard while keys are held: hr_close_dev must clear prev_keys, hr.down, and queue releases */
		CHECK(write(p_kbd[1], krep1, sizeof krep1) == 8, "write kbd hold before unplug");
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_keys)()[0x04] == 1 && CTIL_N(hidb_keys)()[0xE1] == 1 &&
		      CTIL_N(hidb_keys)()[0x4F] == 1, "kbd held before unplug");
		while (CTIL_N(hidb_key_event)(&ev) == 0)
			;
		close(p_kbd[1]);
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_keys)()[0x04] == 0 && CTIL_N(hidb_keys)()[0xE1] == 0 &&
		      CTIL_N(hidb_keys)()[0x4F] == 0, "kbd keys still held after unplug");
		{
			int rel_a = 0, rel_sh = 0, rel_rt = 0;
			while (CTIL_N(hidb_key_event)(&ev) == 0) {
				if (!((ev >> 16) & 1u)) {
					if ((ev & 0xFFFFu) == 0x04u) rel_a = 1;
					if ((ev & 0xFFFFu) == 0xE1u) rel_sh = 1;
					if ((ev & 0xFFFFu) == 0x4Fu) rel_rt = 1;
				}
			}
			CHECK(rel_a && rel_sh && rel_rt, "kbd unplug release events %d/%d/%d", rel_a, rel_sh, rel_rt);
		}
	}
#endif

	/* Unplug the pad pipe while buttons and axes are non-zero: pump closes fd and clears buttons + axes */
	close(p_pad[1]);
#ifdef CTIL_HIDRAW_PADS_ONLY
	CTIL_N(hidraw_pad_pump)();
	CHECK(CTIL_N(hidraw_pad_read)(0, &d, ax) == -1 && d == 0 && ax[0] == 0 && ax[1] == 0 &&
	      ax[2] == 0 && ax[3] == 0 && ax[4] == 0 && ax[5] == 0, "pad unplugged state not cleared");
#else
	CTIL_N(hidb_pump)();
	CHECK(CTIL_N(hidb_pad)(0, &d, ax) == 0 && d == 0 && ax[0] == 0 && ax[1] == 0 &&
	      ax[2] == 0 && ax[3] == 0 && ax[4] == 0 && ax[5] == 0, "slot 0 after unplug not cleared");
#endif

	/* Direct hr_close_dev test (covers the io_uring res < 0 path): clears pad buttons and axes cleanly */
	{
		int p_pad2[2], idx;
		uint8_t rep[10] = { 0x01, 0xFF, 0x00, 0xFF, 0x00, 0x20, 0x01, 0x00, 0xFF, 0xFF };
		CHECK(make_nonblock_pipe(p_pad2) == 0, "pipe pad2");
		idx = hr_attach_fd(p_pad2[0], desc_dualsense, (uint32_t)sizeof desc_dualsense, 0x054Cu, 0x0CE6u);
		CHECK(idx >= 0, "attach pad2");
		CHECK(write(p_pad2[1], rep, sizeof rep) == (ssize_t)sizeof rep, "write pad2 report");
#ifdef CTIL_HIDRAW_PADS_ONLY
		CTIL_N(hidraw_pad_pump)();
		CHECK(CTIL_N(hidraw_pad_read)(1, &d, ax) == 0 && d != 0 && ax[0] == 32767 && ax[4] == 32767,
		      "pad2 active before close");
		hr_close_dev(idx);
		CHECK(CTIL_N(hidraw_pad_read)(1, &d, ax) == -1 && d == 0 && ax[0] == 0 && ax[1] == 0 &&
		      ax[2] == 0 && ax[3] == 0 && ax[4] == 0 && ax[5] == 0, "pad2 hr_close_dev did not clear");
#else
		CTIL_N(hidb_pump)();
		CHECK(CTIL_N(hidb_pad)(1, &d, ax) == 0 && d != 0 && ax[0] == 32767 && ax[4] == 32767,
		      "pad2 active before close");
		hr_close_dev(idx);
		CHECK(CTIL_N(hidb_pad)(1, &d, ax) == -1 && d == 0 && ax[0] == 0 && ax[1] == 0 &&
		      ax[2] == 0 && ax[3] == 0 && ax[4] == 0 && ax[5] == 0, "pad2 hr_close_dev did not clear");
#endif
		close(p_pad2[1]);
	}
	(void)ev;
}

int main(void)
{
	test_descriptors();
	test_watch_and_reports();
	printf("hidlinux (%s%s): %s\n",
#ifdef CTIL_WAIT_IO_URING
	       "io_uring",
#else
	       "epoll",
#endif
#ifdef CTIL_HIDRAW_PADS_ONLY
	       ", pads-only",
#else
	       "",
#endif
	       failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
}
