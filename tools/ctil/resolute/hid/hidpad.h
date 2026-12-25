/* hidpad.h - shared USB HID 1.11 gamepad axis, trigger, hat, and button mapping helpers [HID-111] [HID-UT].
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Shared by raw HID input back ends across operating systems (Linux unix/hidraw.c and macOS unix/iokit.c)
 * so vendor button layouts, hat switch decoding, and signed/unsigned axis scaling live in one place.
 */
#ifndef CTIL_HIDPAD_H
#define CTIL_HIDPAD_H

#include <stdint.h>

#include "hid.h"

static inline int32_t ctil_hid_sign_extend(uint32_t raw, uint8_t bit_size, int32_t lmin)
{
	if (lmin < 0 && bit_size > 0 && bit_size < 32) {
		uint32_t sign = 1u << (bit_size - 1u);
		if (raw & sign)
			raw |= ~(sign - 1u);
	}
	return (int32_t)raw;
}

static inline int64_t ctil_hid_effective_max(int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	if (lmin >= 0 && lmax < lmin && bit_size > 0 && bit_size <= 31)
		return (int64_t)((1u << bit_size) - 1u);
	if (lmin == 0 && lmax == -1 && bit_size == 32)
		return 0xFFFFFFFFLL;
	return (int64_t)lmax;
}

static inline int16_t ctil_hid_scale_axis_i64(int64_t v, int64_t lmin, int64_t lmax)
{
	int64_t span = lmax - lmin;
	int64_t scaled;
	if (span <= 0)
		return 0;
	if (v < lmin)
		v = lmin;
	if (v > lmax)
		v = lmax;
	scaled = ((v - lmin) * 65535LL + span / 2) / span - 32768LL;
	if (scaled < -32768LL)
		scaled = -32768LL;
	if (scaled > 32767LL)
		scaled = 32767LL;
	return (int16_t)scaled;
}

static inline int16_t ctil_hid_scale_trigger_i64(int64_t v, int64_t lmin, int64_t lmax)
{
	int64_t span = lmax - lmin;
	int64_t scaled;
	if (span <= 0)
		return 0;
	if (v < lmin)
		v = lmin;
	if (v > lmax)
		v = lmax;
	scaled = ((v - lmin) * 32767LL) / span;
	if (scaled < 0)
		scaled = 0;
	if (scaled > 32767LL)
		scaled = 32767LL;
	return (int16_t)scaled;
}

static inline int16_t ctil_hid_scale_axis(uint32_t raw, int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	int64_t emax = ctil_hid_effective_max(lmin, lmax, bit_size);
	int64_t v = (lmin < 0) ? (int64_t)ctil_hid_sign_extend(raw, bit_size, lmin) : (int64_t)raw;
	return ctil_hid_scale_axis_i64(v, (int64_t)lmin, emax);
}

static inline int16_t ctil_hid_scale_trigger(uint32_t raw, int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	int64_t emax = ctil_hid_effective_max(lmin, lmax, bit_size);
	int64_t v = (lmin < 0) ? (int64_t)ctil_hid_sign_extend(raw, bit_size, lmin) : (int64_t)raw;
	return ctil_hid_scale_trigger_i64(v, (int64_t)lmin, emax);
}

static inline uint32_t ctil_hid_map_hat(int32_t v, int32_t lmin, int32_t lmax)
{
	static const uint32_t dir8[8] = {
		CTIL_HID_UP,
		CTIL_HID_UP | CTIL_HID_RIGHT,
		CTIL_HID_RIGHT,
		CTIL_HID_DOWN | CTIL_HID_RIGHT,
		CTIL_HID_DOWN,
		CTIL_HID_DOWN | CTIL_HID_LEFT,
		CTIL_HID_LEFT,
		CTIL_HID_UP | CTIL_HID_LEFT,
	};
	static const uint32_t dir4[4] = {
		CTIL_HID_UP, CTIL_HID_RIGHT, CTIL_HID_DOWN, CTIL_HID_LEFT,
	};
	int32_t span = lmax - lmin;
	if (v < lmin || v > lmax)
		return 0;
	if (span == 7)
		return dir8[v - lmin];
	if (span == 3)
		return dir4[v - lmin];
	return 0;
}

static inline uint32_t ctil_hid_button_mask(uint16_t vid, uint16_t page, uint16_t usage)
{
	static const uint32_t map_generic[14] = {
		CTIL_HID_SOUTH, CTIL_HID_EAST, CTIL_HID_WEST, CTIL_HID_NORTH,
		CTIL_HID_L1, CTIL_HID_R1, CTIL_HID_L2, CTIL_HID_R2,
		CTIL_HID_SELECT, CTIL_HID_START, CTIL_HID_L3, CTIL_HID_R3,
		CTIL_HID_HOME, CTIL_HID_MISC1,
	};
	static const uint32_t map_sony[14] = {
		CTIL_HID_WEST, CTIL_HID_SOUTH, CTIL_HID_EAST, CTIL_HID_NORTH,
		CTIL_HID_L1, CTIL_HID_R1, CTIL_HID_L2, CTIL_HID_R2,
		CTIL_HID_SELECT, CTIL_HID_START, CTIL_HID_L3, CTIL_HID_R3,
		CTIL_HID_HOME, CTIL_HID_MISC1,
	};
	if (page == 0x09u && usage >= 1u && usage <= 14u)
		return (vid == 0x054Cu ? map_sony : map_generic)[usage - 1u];
	if (page == 0x01u) {
		if (usage == 0x90u) return CTIL_HID_UP;
		if (usage == 0x91u) return CTIL_HID_DOWN;
		if (usage == 0x92u) return CTIL_HID_RIGHT;
		if (usage == 0x93u) return CTIL_HID_LEFT;
	}
	if (page == 0x0Cu) {
		if (usage == 0x223u) return CTIL_HID_HOME;
		if (usage == 0x224u) return CTIL_HID_SELECT;
	}
	return 0;
}

#endif
