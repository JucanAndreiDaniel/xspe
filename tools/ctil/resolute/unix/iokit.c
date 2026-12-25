/* iokit.c - native macOS IOKit HID input back end (XSPE_INPUT_HOST=iokit, and with CTIL_IOKIT_PADS_ONLY
 * the USB/Bluetooth gamepad layer of cocoa_iokit) [IOKITHID] [HID-111] [HID-UT].
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Uses raw IOKit HID (IOHIDManagerCreate, IOHIDManagerSetDeviceMatchingMultiple, IOHIDValueGetIntegerValue)
 * scheduled on a private CFRunLoop mode so pumping never blocks and never interferes with AppKit's event
 * loop. Gamepad buttons, hat switches, sticks, and triggers feed the shared mapper in ../hid/hidpad.h.
 * Zero SDL dependency.
 */
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hid/IOHIDManager.h>
#include <IOKit/hid/IOHIDUsageTables.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "../hid/hid.h"
#include "../hid/hidpad.h"

enum { IOK_MAX_DEV = 32, IOK_KIND_KBD = 1, IOK_KIND_PAD = 2 };

struct iok_dev {
	IOHIDDeviceRef ref;
	int slot;                       /* 0 .. CTIL_HID_SLOTS-1 for gamepads, -1 otherwise */
	uint16_t vid, pid;
	uint8_t kind;
	uint8_t sony_layout;            /* 1: Z/Rz right stick + Rx/Ry triggers; 0: Rx/Ry right stick + Brake/Accel */
	uint8_t has_rx, has_ry, has_z, has_rz;
	uint32_t btn_bits;              /* non-hat, non-trigger button mask */
	uint32_t hat_bits;              /* current hat switch d-pad mask */
	int16_t axis[6];
};

static struct {
	int init;
	IOHIDManagerRef mgr;
	CFStringRef mode;
	struct iok_dev dev[IOK_MAX_DEV];
	int n;
	uint8_t slot_used[CTIL_HID_SLOTS];
	uint32_t buttons[CTIL_HID_SLOTS];
	int16_t axis[CTIL_HID_SLOTS][6];
	uint64_t stamp[CTIL_HID_SLOTS];
#ifndef CTIL_IOKIT_PADS_ONLY
	unsigned char down[CTIL_HID_KEYS];
	uint32_t key_q[256];
	unsigned key_at, key_n;
#endif
} iok;

static uint64_t iok_clock_ns(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
}

static uint32_t iok_prop_u32(IOHIDDeviceRef dev, CFStringRef key)
{
	CFTypeRef v = IOHIDDeviceGetProperty(dev, key);
	int32_t n = 0;
	if (v && CFGetTypeID(v) == CFNumberGetTypeID() && CFNumberGetValue((CFNumberRef)v, kCFNumberSInt32Type, &n))
		return (uint32_t)n;
	return 0u;
}

static CFDictionaryRef iok_match_dict(uint32_t page, uint32_t usage)
{
	CFStringRef keys[2] = { CFSTR(kIOHIDDeviceUsagePageKey), CFSTR(kIOHIDDeviceUsageKey) };
	CFNumberRef vals[2];
	CFDictionaryRef dict = NULL;
	int32_t p = (int32_t)page, u = (int32_t)usage;
	vals[0] = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &p);
	vals[1] = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &u);
	if (vals[0] && vals[1])
		dict = CFDictionaryCreate(kCFAllocatorDefault, (const void **)keys, (const void **)vals, 2,
					  &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	if (vals[0]) CFRelease(vals[0]);
	if (vals[1]) CFRelease(vals[1]);
	return dict;
}

static int iok_find_dev(IOHIDDeviceRef ref)
{
	int i;
	for (i = 0; i < iok.n; i++)
		if (iok.dev[i].ref == ref)
			return i;
	return -1;
}

static int iok_alloc_slot(void)
{
	int s;
	for (s = 0; s < CTIL_HID_SLOTS; s++)
		if (!iok.slot_used[s]) {
			iok.slot_used[s] = 1;
			return s;
		}
	return -1;
}

static void iok_inspect_axes(struct iok_dev *d, IOHIDDeviceRef dev)
{
	CFArrayRef elems = IOHIDDeviceCopyMatchingElements(dev, NULL, kIOHIDOptionsTypeNone);
	CFIndex i, n;
	if (!elems)
		return;
	n = CFArrayGetCount(elems);
	for (i = 0; i < n; i++) {
		IOHIDElementRef el = (IOHIDElementRef)CFArrayGetValueAtIndex(elems, i);
		IOHIDElementType type = IOHIDElementGetType(el);
		uint32_t page, usage;
		if (type != kIOHIDElementTypeInput_Misc && type != kIOHIDElementTypeInput_Axis)
			continue;
		page = IOHIDElementGetUsagePage(el);
		usage = IOHIDElementGetUsage(el);
		if (page == 0x01u) {
			if (usage == 0x32u) d->has_z = 1;
			else if (usage == 0x33u) d->has_rx = 1;
			else if (usage == 0x34u) d->has_ry = 1;
			else if (usage == 0x35u) d->has_rz = 1;
		}
	}
	CFRelease(elems);
	d->sony_layout = (d->vid == 0x054Cu || (d->has_z && d->has_rz && d->has_rx && d->has_ry)) ? 1u : 0u;
}

#ifndef CTIL_IOKIT_PADS_ONLY
static void iok_key_change(uint32_t u, int down, uint64_t ns);
#endif

static void iok_on_match(void *ctx, IOReturn result, void *sender, IOHIDDeviceRef dev)
{
	int idx;
	struct iok_dev *d;
	(void)ctx;
	(void)result;
	(void)sender;
	if (!dev || iok_find_dev(dev) >= 0)
		return;
	for (idx = 0; idx < iok.n; idx++)
		if (!iok.dev[idx].ref)
			break;
	if (idx == iok.n) {
		if (iok.n >= IOK_MAX_DEV)
			return;
		iok.n++;
	}
	d = &iok.dev[idx];
	memset(d, 0, sizeof *d);
	d->ref = dev;
	d->slot = -1;
	d->vid = (uint16_t)iok_prop_u32(dev, CFSTR(kIOHIDVendorIDKey));
	d->pid = (uint16_t)iok_prop_u32(dev, CFSTR(kIOHIDProductIDKey));
	if (IOHIDDeviceConformsTo(dev, kHIDPage_GenericDesktop, kHIDUsage_GD_Joystick) ||
	    IOHIDDeviceConformsTo(dev, kHIDPage_GenericDesktop, kHIDUsage_GD_GamePad) ||
	    IOHIDDeviceConformsTo(dev, kHIDPage_GenericDesktop, kHIDUsage_GD_MultiAxisController)) {
		d->kind |= IOK_KIND_PAD;
		d->slot = iok_alloc_slot();
		iok_inspect_axes(d, dev);
	}
#ifndef CTIL_IOKIT_PADS_ONLY
	if (IOHIDDeviceConformsTo(dev, kHIDPage_GenericDesktop, kHIDUsage_GD_Keyboard))
		d->kind |= IOK_KIND_KBD;
#endif
	if (d->kind == 0)
		d->ref = NULL;
}

static void iok_on_remove(void *ctx, IOReturn result, void *sender, IOHIDDeviceRef dev)
{
	int idx = iok_find_dev(dev);
	struct iok_dev *d;
	(void)ctx;
	(void)result;
	(void)sender;
	if (idx < 0)
		return;
	d = &iok.dev[idx];
	if (d->slot >= 0 && d->slot < CTIL_HID_SLOTS) {
		int k;
		iok.slot_used[d->slot] = 0;
		iok.buttons[d->slot] = 0;
		for (k = 0; k < 6; k++)
			iok.axis[d->slot][k] = 0;
	}
#ifndef CTIL_IOKIT_PADS_ONLY
	if (d->kind & IOK_KIND_KBD) {
		uint64_t ns = iok_clock_ns();
		uint32_t u;
		for (u = 4u; u < CTIL_HID_KEYS; u++)
			if (iok.down[u])
				iok_key_change(u, 0, ns);
	}
#endif
	memset(d, 0, sizeof *d);
	d->slot = -1;
}

#ifndef CTIL_IOKIT_PADS_ONLY
static void iok_key_change(uint32_t u, int down, uint64_t ns)
{
	uint32_t mods = 0, m;
	if (u < 4u || u >= CTIL_HID_KEYS)
		return;
	if (iok.down[u] == (down ? 1 : 0))
		return;
	iok.down[u] = (unsigned char)(down ? 1 : 0);
	iok.stamp[0] = ns;
	for (m = 0; m < 8; m++)
		mods |= iok.down[0xE0 + m] ? 1u << m : 0u;
	if (iok.key_n < 256u)
		iok.key_q[(iok.key_at + iok.key_n++) & 255u] = u | (down ? 1u << 16 : 0u) | mods << 24;
}
#endif

static void iok_publish_pad(struct iok_dev *d, uint64_t ns)
{
	uint32_t b = d->btn_bits | d->hat_bits;
	int k;
	if (d->axis[4] > 16384)
		b |= CTIL_HID_L2;
	if (d->axis[5] > 16384)
		b |= CTIL_HID_R2;
	iok.buttons[d->slot] = b;
	for (k = 0; k < 6; k++)
		iok.axis[d->slot][k] = d->axis[k];
	iok.stamp[d->slot] = ns;
}

static void iok_on_value(void *ctx, IOReturn result, void *sender, IOHIDValueRef val)
{
	IOHIDElementRef el;
	IOHIDDeviceRef dev;
	int idx;
	struct iok_dev *d;
	uint32_t page, usage;
	CFIndex iv, lmin, lmax;
	uint64_t ns;
	(void)ctx;
	(void)result;
	(void)sender;
	if (!val)
		return;
	el = IOHIDValueGetElement(val);
	if (!el)
		return;
	dev = IOHIDElementGetDevice(el);
	idx = iok_find_dev(dev);
	if (idx < 0)
		return;
	d = &iok.dev[idx];
	page = IOHIDElementGetUsagePage(el);
	if (page != 0x01u && page != 0x02u && page != 0x07u && page != 0x09u && page != 0x0Cu)
		return;
	if (IOHIDValueGetLength(val) > (CFIndex)sizeof(CFIndex))
		return;
	usage = IOHIDElementGetUsage(el);
	iv = IOHIDValueGetIntegerValue(val);
	ns = iok_clock_ns();

#ifndef CTIL_IOKIT_PADS_ONLY
	if ((d->kind & IOK_KIND_KBD) && page == 0x07u) {
		if (usage >= 4u && usage < CTIL_HID_KEYS)
			iok_key_change(usage, iv != 0, ns);
	}
#endif

	if (!(d->kind & IOK_KIND_PAD) || d->slot < 0 || d->slot >= CTIL_HID_SLOTS)
		return;

	lmin = IOHIDElementGetLogicalMin(el);
	lmax = IOHIDElementGetLogicalMax(el);
	{
		uint32_t bmask = ctil_hid_button_mask(d->vid, (uint16_t)page, (uint16_t)usage);
		if (bmask) {
			if (iv != 0)
				d->btn_bits |= bmask;
			else
				d->btn_bits &= ~bmask;
			iok_publish_pad(d, ns);
			return;
		}
	}
	if (page == 0x01u) {
		switch (usage) {
		case 0x30u: /* X -> LX */
			d->axis[0] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x31u: /* Y -> LY */
			d->axis[1] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x32u: /* Z -> RX (Sony/6-axis or no Rx/Ry) else LT */
			if (d->sony_layout || !(d->has_rx && d->has_ry))
				d->axis[2] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			else
				d->axis[4] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x33u: /* Rx -> LT (Sony/6-axis) else RX */
			if (d->sony_layout)
				d->axis[4] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			else
				d->axis[2] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x34u: /* Ry -> RT (Sony/6-axis) else RY */
			if (d->sony_layout)
				d->axis[5] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			else
				d->axis[3] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x35u: /* Rz -> RY (Sony/6-axis or no Rx/Ry) else RT */
			if (d->sony_layout || !(d->has_rx && d->has_ry))
				d->axis[3] = ctil_hid_scale_axis_i64(iv, lmin, lmax);
			else
				d->axis[5] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
			return;
		case 0x39u: /* Hat switch */
			d->hat_bits = ctil_hid_map_hat((int32_t)iv, (int32_t)lmin, (int32_t)lmax);
			iok_publish_pad(d, ns);
			return;
		default:
			break;
		}
	} else if (page == 0x02u) {
		if (usage == 0xC5u) { /* Brake -> LT */
			d->axis[4] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
		} else if (usage == 0xC4u) { /* Accelerator -> RT */
			d->axis[5] = ctil_hid_scale_trigger_i64(iv, lmin, lmax);
			iok_publish_pad(d, ns);
		}
	}
}

static void iok_open(void)
{
	CFDictionaryRef match[4];
	CFIndex nmatch = 0;
	CFArrayRef arr;
	if (iok.init)
		return;
	iok.init = 1;
	iok.mgr = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
	if (!iok.mgr)
		return;
	iok.mode = CFSTR("xspe.iokit.hid");
	{
		static const uint32_t usages[4] = {
			kHIDUsage_GD_Joystick, kHIDUsage_GD_GamePad,
			kHIDUsage_GD_MultiAxisController, kHIDUsage_GD_Keyboard
		};
		CFIndex want =
#ifdef CTIL_IOKIT_PADS_ONLY
			3;
#else
			4;
#endif
		CFIndex j;
		for (j = 0; j < want; j++) {
			CFDictionaryRef m = iok_match_dict(kHIDPage_GenericDesktop, usages[j]);
			if (m)
				match[nmatch++] = m;
		}
	}
	arr = nmatch > 0 ? CFArrayCreate(kCFAllocatorDefault, (const void **)match, nmatch, &kCFTypeArrayCallBacks) : NULL;
	while (nmatch-- > 0)
		CFRelease(match[nmatch]);
	if (!arr) {
		CFRelease(iok.mgr);
		iok.mgr = NULL;
		return;
	}
	IOHIDManagerSetDeviceMatchingMultiple(iok.mgr, arr);
	CFRelease(arr);

	IOHIDManagerRegisterDeviceMatchingCallback(iok.mgr, iok_on_match, NULL);
	IOHIDManagerRegisterDeviceRemovalCallback(iok.mgr, iok_on_remove, NULL);
	IOHIDManagerRegisterInputValueCallback(iok.mgr, iok_on_value, NULL);
	IOHIDManagerScheduleWithRunLoop(iok.mgr, CFRunLoopGetCurrent(), iok.mode);
	if (IOHIDManagerOpen(iok.mgr, kIOHIDOptionsTypeNone) != kIOReturnSuccess) {
		IOHIDManagerUnscheduleFromRunLoop(iok.mgr, CFRunLoopGetCurrent(), iok.mode);
		CFRelease(iok.mgr);
		iok.mgr = NULL;
	}
}

static void iok_pump_internal(void)
{
	int budget = 64;
	iok_open();
	if (!iok.mgr)
		return;
	/* Drain queued HID reports without blocking or starving the frame loop. */
	while (budget-- > 0 && CFRunLoopRunInMode(iok.mode, 0.0, true) == kCFRunLoopRunHandledSource)
		;
}

#ifdef CTIL_IOKIT_PADS_ONLY
void CTIL_N(iokit_pad_pump)(void)
{
	iok_pump_internal();
}

int CTIL_N(iokit_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	int k;
	if (slot >= CTIL_HID_SLOTS || !iok.slot_used[slot])
		return -1;
	*digital = iok.buttons[slot];
	for (k = 0; k < 6; k++)
		axis[k] = iok.axis[slot][k];
	return 0;
}

uint64_t CTIL_N(iokit_pad_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? iok.stamp[slot] : 0u;
}
#else
void CTIL_N(hidb_pump)(void)
{
	iok_pump_internal();
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *buttons, int16_t axis[6])
{
	uint32_t d = 0;
	int k, on = (slot == 0);
	for (k = 0; k < 6; k++)
		axis[k] = 0;
	if (slot < CTIL_HID_SLOTS && iok.slot_used[slot]) {
		d = iok.buttons[slot];
		for (k = 0; k < 6; k++)
			axis[k] = iok.axis[slot][k];
		on = 1;
	}
	if (slot == 0)
		ctil_hid_keypad(iok.down, &d, axis);
	*buttons = d;
	return on ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return iok.down;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!iok.key_n)
		iok_pump_internal();
	if (!iok.key_n)
		return -1;
	*event = iok.key_q[iok.key_at];
	iok.key_at = (iok.key_at + 1u) & 255u;
	iok.key_n--;
	return 0;
}

int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	(void)panel;
	(void)x;
	(void)y;
	return -1;
}

uint64_t CTIL_N(hidb_now)(void)
{
	return iok_clock_ns();
}

uint64_t CTIL_N(hidb_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? iok.stamp[slot] : 0u;
}
#endif
#endif
