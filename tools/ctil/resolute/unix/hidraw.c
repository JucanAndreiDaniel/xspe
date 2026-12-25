/* hidraw.c - the Linux hidraw input back end (XSPE_INPUT_HOST=hidraw, and with CTIL_HIDRAW_PADS_ONLY the
 * gamepad layer of x11_raw_hidraw and wayland_raw_hidraw): raw USB and Bluetooth HID report descriptors
 * (HIDIOCGRDESC) and input reports directly from /dev/hidraw* [LINUX-HIDRAW] [HID-111] [HID-UT], watched
 * by io_uring (when CTIL_WAIT_IO_URING is set, via unix/uring.h raw syscalls) or epoll (otherwise).
 * Zero libinput, zero libudev, zero SDL 3.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Devices: --input-dev (comma-separated paths), else /dev/hidraw0..63. Each opened device has its report
 * descriptor queried via HIDIOCGRDESCSIZE + HIDIOCGRDESC and vendor/product via HIDIOCGRAWINFO, then parsed
 * directly by the USB HID 1.11 item decoder below into bit offsets for buttons, sticks, triggers, hat
 * switches, and (when not CTIL_HIDRAW_PADS_ONLY) keyboard bitmaps/arrays.
 *
 * Watch: with CTIL_WAIT_IO_URING, each opened fd gets a one-shot IORING_OP_POLL_ADD (POLLIN) on a private
 * io_uring so an idle pump does zero syscalls; ready fds are drained non-blocking and re-armed. Otherwise,
 * epoll_wait(..., 0) checks all opened fds in one non-blocking call. hidraw_fd() exposes the single watch fd.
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
#include <linux/hidraw.h>

#ifdef CTIL_WAIT_IO_URING
#include <poll.h>
#include "uring.h"
#else
#include <sys/epoll.h>
#endif

#include "../hid/hid.h"
#include "../common/setting.h" /* --input-dev: the platform's store */

enum {
	HR_MAX_DEV = 32,
	HR_MAX_BTNS = 64,
	HR_MAX_KBITS = 8,
	HR_MAX_KARR = 4,
	HR_MAX_REP = 16,
	HR_GSTACK = 8,
	HR_CSTACK = 16,
	HR_LOCAL_USAGES = 64,
	HR_KIND_KBD = 1,
	HR_KIND_PAD = 2
};

struct hr_field {
	uint8_t present;
	uint8_t report_id;
	uint16_t bit_off;
	uint8_t bit_size;
	int32_t lmin;
	int32_t lmax;
	uint16_t page;
	uint16_t usage;
};

struct hr_btn {
	uint8_t report_id;
	uint16_t bit_off;
	uint8_t bit_size;
	uint32_t mask;
};

#ifndef CTIL_HIDRAW_PADS_ONLY
struct hr_kbits {
	uint8_t report_id;
	uint16_t bit_off;
	uint16_t count;
	uint16_t usage_min;
};

struct hr_karr {
	uint8_t report_id;
	uint16_t bit_off;
	uint8_t bit_size;
	uint8_t count;
};
#endif

struct hr_dev {
	uint16_t vid;
	uint16_t pid;
	uint8_t kind;
	uint8_t has_report_id;
	uint8_t pad_report_id;
	uint8_t pad_rid_set;
	struct hr_field axis[6]; /* 0=lx, 1=ly, 2=rx, 3=ry, 4=lt, 5=rt */
	struct hr_field hat;
	struct hr_btn btns[HR_MAX_BTNS];
	uint8_t nbtns;
#ifndef CTIL_HIDRAW_PADS_ONLY
	struct hr_kbits kbits[HR_MAX_KBITS];
	uint8_t nkbits;
	struct hr_karr karr[HR_MAX_KARR];
	uint8_t nkarr;
	uint8_t prev_keys[CTIL_HID_KEYS];
#endif
};

static struct {
	int n, opened;
	int fd[HR_MAX_DEV];
	int slot[HR_MAX_DEV];
	struct hr_dev dev[HR_MAX_DEV];
	int pads;
	uint32_t buttons[CTIL_HID_SLOTS];
	int16_t axis[CTIL_HID_SLOTS][6];
	uint64_t stamp[CTIL_HID_SLOTS];
#ifndef CTIL_HIDRAW_PADS_ONLY
	unsigned char down[CTIL_HID_KEYS];
	uint32_t key_q[256];
	unsigned key_at, key_n;
#endif
#ifdef CTIL_WAIT_IO_URING
	struct uring ring;
	int ring_open, ring_refused;
	uint32_t armed;
#else
	int ep;
#endif
} hr = {
#ifndef CTIL_WAIT_IO_URING
	.ep = -1
#endif
};

static uint64_t hr_clock(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000u + (uint64_t)ts.tv_nsec;
}

/* ---- USB HID 1.11 bit extraction and axis/hat/button scaling [HID-111] [HID-UT] ---- */

static uint32_t hr_bits(const uint8_t *buf, size_t len, uint32_t bit_off, uint32_t bit_size)
{
	uint32_t v = 0, i;
	if (!buf || bit_size == 0 || bit_size > 32 || bit_off + bit_size > len * 8u)
		return 0;
	for (i = 0; i < bit_size; i++) {
		uint32_t pos = bit_off + i;
		if ((buf[pos >> 3] >> (pos & 7u)) & 1u)
			v |= 1u << i;
	}
	return v;
}

static int32_t hr_sign_extend(uint32_t raw, uint8_t bit_size, int32_t lmin)
{
	if (lmin < 0 && bit_size > 0 && bit_size < 32) {
		uint32_t sign = 1u << (bit_size - 1u);
		if (raw & sign)
			raw |= ~(sign - 1u);
	}
	return (int32_t)raw;
}

static int64_t hr_effective_max(int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	if (lmin >= 0 && lmax < lmin && bit_size > 0 && bit_size <= 31)
		return (int64_t)((1u << bit_size) - 1u);
	if (lmin == 0 && lmax == -1 && bit_size == 32)
		return 0xFFFFFFFFLL;
	return (int64_t)lmax;
}

static int16_t hr_scale_axis(uint32_t raw, int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	int64_t emax = hr_effective_max(lmin, lmax, bit_size);
	int64_t span = emax - (int64_t)lmin;
	int64_t v = (lmin < 0) ? (int64_t)hr_sign_extend(raw, bit_size, lmin) : (int64_t)raw;
	int64_t scaled;
	if (span <= 0)
		return 0;
	if (v < lmin)
		v = lmin;
	if (v > emax)
		v = emax;
	scaled = ((v - (int64_t)lmin) * 65535LL + span / 2) / span - 32768LL;
	if (scaled < -32768LL)
		scaled = -32768LL;
	if (scaled > 32767LL)
		scaled = 32767LL;
	return (int16_t)scaled;
}

static int16_t hr_scale_trigger(uint32_t raw, int32_t lmin, int32_t lmax, uint8_t bit_size)
{
	int64_t emax = hr_effective_max(lmin, lmax, bit_size);
	int64_t span = emax - (int64_t)lmin;
	int64_t v = (lmin < 0) ? (int64_t)hr_sign_extend(raw, bit_size, lmin) : (int64_t)raw;
	int64_t scaled;
	if (span <= 0)
		return 0;
	if (v < lmin)
		v = lmin;
	if (v > emax)
		v = emax;
	scaled = ((v - (int64_t)lmin) * 32767LL) / span;
	if (scaled < 0)
		scaled = 0;
	if (scaled > 32767LL)
		scaled = 32767LL;
	return (int16_t)scaled;
}

static uint32_t hr_map_hat(uint32_t raw, int32_t lmin, int32_t lmax)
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
	int32_t v = (int32_t)raw;
	int32_t span = lmax - lmin;
	if (v < lmin || v > lmax)
		return 0;
	if (span == 7)
		return dir8[v - lmin];
	if (span == 3)
		return dir4[v - lmin];
	return 0;
}

static uint32_t hr_button_mask(uint16_t vid, uint16_t page, uint16_t usage)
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

/* ---- USB HID 1.11 Report Descriptor Parser [HID-111] 6.2.2 ---- */

struct hr_gstate {
	uint16_t usage_page;
	int32_t lmin;
	int32_t lmax;
	uint32_t rep_size;
	uint32_t rep_count;
	uint8_t rep_id;
};

struct hr_lstate {
	uint32_t usages[HR_LOCAL_USAGES];
	uint8_t usage_has_page[HR_LOCAL_USAGES];
	uint32_t n_usages;
	uint32_t umin, umax;
	uint8_t umin_has_page, umax_has_page;
	uint8_t has_range;
};

static uint32_t hr_item_u32(const uint8_t *p, uint32_t dlen)
{
	uint32_t v = 0, i;
	for (i = 0; i < dlen; i++)
		v |= (uint32_t)p[i] << (8u * i);
	return v;
}

static int32_t hr_item_s32(const uint8_t *p, uint32_t dlen)
{
	uint32_t v = hr_item_u32(p, dlen);
	if (dlen == 1)
		return (int32_t)(int8_t)(v & 0xFFu);
	if (dlen == 2)
		return (int32_t)(int16_t)(v & 0xFFFFu);
	return (int32_t)v;
}

static uint32_t *hr_rep_bitoff(uint8_t ids[HR_MAX_REP], uint32_t offs[HR_MAX_REP], int *nrep, uint8_t id)
{
	int i;
	for (i = 0; i < *nrep; i++)
		if (ids[i] == id)
			return &offs[i];
	if (*nrep < HR_MAX_REP) {
		i = (*nrep)++;
		ids[i] = id;
		offs[i] = 0;
		return &offs[i];
	}
	return NULL;
}

static void hr_set_field(struct hr_field *dst, uint8_t rid, uint32_t bit_off, uint32_t bit_size,
                         int32_t lmin, int32_t lmax, uint16_t page, uint16_t usage)
{
	if (dst->present || bit_off > 0xFFFFu || bit_size == 0 || bit_size > 32)
		return;
	dst->present = 1;
	dst->report_id = rid;
	dst->bit_off = (uint16_t)bit_off;
	dst->bit_size = (uint8_t)bit_size;
	dst->lmin = lmin;
	dst->lmax = lmax;
	dst->page = page;
	dst->usage = usage;
}

static void hr_parse_desc(struct hr_dev *dev, const uint8_t *desc, uint32_t len, uint16_t vid, uint16_t pid)
{
	struct hr_gstate gstack[HR_GSTACK];
	struct hr_gstate g;
	struct hr_lstate l;
	int gsp = 0, csp = 0, nrep = 0;
	uint8_t rep_ids[HR_MAX_REP];
	uint32_t rep_offs[HR_MAX_REP];
	struct hr_field ax_x = {0}, ax_y = {0}, ax_z = {0}, ax_rx = {0}, ax_ry = {0}, ax_rz = {0};
	struct hr_field ax_brake = {0}, ax_accel = {0};
	uint8_t app_kind = 0;
	uint32_t pos = 0;

	memset(dev, 0, sizeof *dev);
	dev->vid = vid;
	dev->pid = pid;
	memset(&g, 0, sizeof g);
	memset(&l, 0, sizeof l);

	while (pos < len) {
		uint8_t b0 = desc[pos++];
		uint32_t bsize, btype, btag, dlen;
		const uint8_t *dp;

		if (b0 == 0xFEu) {
			/* Long item: bDataSize, bLongItemTag, data[bDataSize] */
			if (pos + 2 > len)
				break;
			dlen = desc[pos];
			pos += 2;
			if (pos + dlen > len)
				break;
			pos += dlen;
			continue;
		}

		bsize = b0 & 0x03u;
		dlen = bsize == 3u ? 4u : bsize;
		btype = (b0 >> 2) & 0x03u;
		btag = (b0 >> 4) & 0x0Fu;
		if (pos + dlen > len)
			break;
		dp = desc + pos;
		pos += dlen;

		if (btype == 1u) {
			/* Global item */
			switch (btag) {
			case 0: g.usage_page = (uint16_t)hr_item_u32(dp, dlen); break;
			case 1: g.lmin = hr_item_s32(dp, dlen); break;
			case 2: g.lmax = hr_item_s32(dp, dlen); break;
			case 7: g.rep_size = hr_item_u32(dp, dlen); break;
			case 8:
				g.rep_id = (uint8_t)hr_item_u32(dp, dlen);
				dev->has_report_id = 1;
				break;
			case 9: g.rep_count = hr_item_u32(dp, dlen); break;
			case 10:
				if (gsp < HR_GSTACK)
					gstack[gsp++] = g;
				break;
			case 11:
				if (gsp > 0)
					g = gstack[--gsp];
				break;
			default:
				break;
			}
		} else if (btype == 2u) {
			/* Local item */
			uint32_t u = hr_item_u32(dp, dlen);
			switch (btag) {
			case 0:
				if (l.n_usages < HR_LOCAL_USAGES) {
					l.usages[l.n_usages] = u;
					l.usage_has_page[l.n_usages] = dlen == 4u;
					l.n_usages++;
				}
				break;
			case 1:
				l.umin = u;
				l.umin_has_page = dlen == 4u;
				l.has_range = 1;
				break;
			case 2:
				l.umax = u;
				l.umax_has_page = dlen == 4u;
				l.has_range = 1;
				break;
			default:
				break;
			}
		} else if (btype == 0u) {
			/* Main item */
			if (btag == 10u) {
				/* Collection */
				uint32_t ctype = hr_item_u32(dp, dlen);
				uint8_t ck = 0;
				if (ctype == 1u && csp == 0 && l.n_usages > 0) {
					uint16_t cp = l.usage_has_page[0] ? (uint16_t)(l.usages[0] >> 16) : g.usage_page;
					uint16_t cu = (uint16_t)(l.usages[0] & 0xFFFFu);
					if (cp == 0x01u && (cu == 0x04u || cu == 0x05u || cu == 0x08u))
						ck = HR_KIND_PAD;
					else if (cp == 0x01u && cu == 0x06u)
						ck = HR_KIND_KBD;
					app_kind = ck;
					dev->kind |= ck;
				}
				if (csp < HR_CSTACK)
					csp++;
			} else if (btag == 12u) {
				/* End Collection */
				if (csp > 0)
					csp--;
				if (csp == 0)
					app_kind = 0;
			} else if (btag == 8u) {
				/* Input */
				uint32_t flags = hr_item_u32(dp, dlen);
				uint32_t *poff = hr_rep_bitoff(rep_ids, rep_offs, &nrep, g.rep_id);
				uint32_t base = poff ? *poff : 0;
				uint32_t total = g.rep_size * g.rep_count;
				if (poff)
					*poff += total;

				if (!(flags & 1u) && g.rep_size > 0 && g.rep_count > 0) {
					int is_var = (flags & 2u) != 0;
					uint32_t i;

					if (app_kind == HR_KIND_PAD && is_var) {
						/* Bind the first report ID that carries pad inputs so alternate
						   extended/BT reports do not overwrite primary axis offsets. */
						if (!dev->pad_rid_set) {
							dev->pad_report_id = g.rep_id;
							dev->pad_rid_set = 1;
						}
						if (g.rep_id == dev->pad_report_id) {
							for (i = 0; i < g.rep_count; i++) {
								uint16_t page = g.usage_page;
								uint16_t usage = 0;
								uint32_t boff = base + i * g.rep_size;
								uint32_t bmask;
								if (l.has_range) {
									uint32_t u0 = l.umin_has_page ? (l.umin & 0xFFFFu) : l.umin;
									uint32_t u1 = l.umax_has_page ? (l.umax & 0xFFFFu) : l.umax;
									if (l.umin_has_page)
										page = (uint16_t)(l.umin >> 16);
									usage = (uint16_t)(u0 + i <= u1 ? u0 + i : u1);
								} else if (l.n_usages > 0) {
									uint32_t idx = i < l.n_usages ? i : l.n_usages - 1u;
									if (l.usage_has_page[idx])
										page = (uint16_t)(l.usages[idx] >> 16);
									usage = (uint16_t)(l.usages[idx] & 0xFFFFu);
								}
								bmask = hr_button_mask(vid, page, usage);
								if (bmask && dev->nbtns < HR_MAX_BTNS && boff <= 0xFFFFu && g.rep_size <= 32) {
									struct hr_btn *b = &dev->btns[dev->nbtns++];
									b->report_id = g.rep_id;
									b->bit_off = (uint16_t)boff;
									b->bit_size = (uint8_t)g.rep_size;
									b->mask = bmask;
								} else if (page == 0x01u) {
									if (usage == 0x30u)
										hr_set_field(&ax_x, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x31u)
										hr_set_field(&ax_y, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x32u)
										hr_set_field(&ax_z, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x33u)
										hr_set_field(&ax_rx, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x34u)
										hr_set_field(&ax_ry, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x35u)
										hr_set_field(&ax_rz, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0x39u)
										hr_set_field(&dev->hat, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
								} else if (page == 0x02u) {
									if (usage == 0xC5u)
										hr_set_field(&ax_brake, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
									else if (usage == 0xC4u)
										hr_set_field(&ax_accel, g.rep_id, boff, g.rep_size, g.lmin, g.lmax, page, usage);
								}
							}
						}
					}
#ifndef CTIL_HIDRAW_PADS_ONLY
					if (app_kind == HR_KIND_KBD && g.usage_page == 0x07u) {
						if (is_var && g.rep_size == 1u && dev->nkbits < HR_MAX_KBITS && base <= 0xFFFFu) {
							uint16_t umin = l.has_range ? (uint16_t)(l.umin & 0xFFFFu)
								: (l.n_usages > 0 ? (uint16_t)(l.usages[0] & 0xFFFFu) : 0u);
							struct hr_kbits *kb = &dev->kbits[dev->nkbits++];
							kb->report_id = g.rep_id;
							kb->bit_off = (uint16_t)base;
							kb->count = (uint16_t)(g.rep_count > 512u ? 512u : g.rep_count);
							kb->usage_min = umin;
						} else if (!is_var && g.rep_size <= 16u && dev->nkarr < HR_MAX_KARR && base <= 0xFFFFu) {
							struct hr_karr *ka = &dev->karr[dev->nkarr++];
							ka->report_id = g.rep_id;
							ka->bit_off = (uint16_t)base;
							ka->bit_size = (uint8_t)g.rep_size;
							ka->count = (uint8_t)(g.rep_count > 32u ? 32u : g.rep_count);
						}
					}
#endif
				}
			}
			/* Clear local state after every Main item [HID-111] 6.2.2.8 */
			memset(&l, 0, sizeof l);
		}
	}

	/* Classify axes: DualSense/DS4 (Sony 0x054C) or full 6-axis X/Y+Z/Rz+Rx/Ry uses Z/Rz right stick
	   and Rx/Ry triggers; standard Rx/Ry + Brake/Accel uses Rx/Ry right stick; classic DirectInput /
	   Switch Pro uses Z/Rz right stick and optional Simulation triggers. */
	dev->axis[0] = ax_x;
	dev->axis[1] = ax_y;
	if (vid == 0x054Cu || (ax_z.present && ax_rz.present && ax_rx.present && ax_ry.present)) {
		dev->axis[2] = ax_z;
		dev->axis[3] = ax_rz;
		dev->axis[4] = ax_rx;
		dev->axis[5] = ax_ry;
	} else if (ax_rx.present && ax_ry.present) {
		dev->axis[2] = ax_rx;
		dev->axis[3] = ax_ry;
		dev->axis[4] = ax_brake.present ? ax_brake : ax_z;
		dev->axis[5] = ax_accel.present ? ax_accel : ax_rz;
	} else {
		dev->axis[2] = ax_z;
		dev->axis[3] = ax_rz;
		dev->axis[4] = ax_brake;
		dev->axis[5] = ax_accel;
	}
}

/* Decode one raw HID input report for DEV. Returns 1 if pad state was updated, 0 otherwise. */
static int hr_decode_pad(const struct hr_dev *dev, const uint8_t *buf, size_t len,
                         uint32_t *out_digital, int16_t out_axes[6])
{
	uint8_t rid = 0;
	const uint8_t *pay = buf;
	size_t pay_len = len;
	uint32_t d = 0;
	int16_t ax[6] = { 0, 0, 0, 0, 0, 0 };
	uint8_t i;

	if (!buf || len == 0 || !(dev->kind & HR_KIND_PAD))
		return 0;
	if (dev->has_report_id) {
		rid = buf[0];
		if (rid != dev->pad_report_id)
			return 0;
		pay = buf + 1;
		pay_len = len - 1;
	}
	for (i = 0; i < dev->nbtns; i++) {
		const struct hr_btn *b = &dev->btns[i];
		if (b->report_id == rid && hr_bits(pay, pay_len, b->bit_off, b->bit_size) != 0)
			d |= b->mask;
	}
	for (i = 0; i < 6; i++) {
		const struct hr_field *f = &dev->axis[i];
		uint32_t raw;
		if (!f->present || f->report_id != rid)
			continue;
		raw = hr_bits(pay, pay_len, f->bit_off, f->bit_size);
		ax[i] = i < 4 ? hr_scale_axis(raw, f->lmin, f->lmax, f->bit_size)
		              : hr_scale_trigger(raw, f->lmin, f->lmax, f->bit_size);
	}
	if (ax[4] > 16384)
		d |= CTIL_HID_L2;
	if (ax[5] > 16384)
		d |= CTIL_HID_R2;
	if (dev->hat.present && dev->hat.report_id == rid) {
		uint32_t raw = hr_bits(pay, pay_len, dev->hat.bit_off, dev->hat.bit_size);
		d |= hr_map_hat(raw, dev->hat.lmin, dev->hat.lmax);
	}
	*out_digital = d;
	for (i = 0; i < 6; i++)
		out_axes[i] = ax[i];
	return 1;
}

#ifndef CTIL_HIDRAW_PADS_ONLY
static void hr_key_change(uint32_t u, int down, uint64_t ns)
{
	uint32_t mods = 0, m;
	if (u == 0 || u >= CTIL_HID_KEYS)
		return;
	hr.down[u] = (unsigned char)(down ? 1 : 0);
	hr.stamp[0] = ns;
	for (m = 0; m < 8; m++)
		mods |= hr.down[0xE0 + m] ? 1u << m : 0;
	if (hr.key_n < 256)
		hr.key_q[(hr.key_at + hr.key_n++) & 255] = u | (down ? 1u << 16 : 0) | mods << 24;
}

static void hr_decode_kbd(struct hr_dev *dev, const uint8_t *buf, size_t len, uint64_t ns)
{
	uint8_t rid = 0;
	const uint8_t *pay = buf;
	size_t pay_len = len;
	uint8_t cur[CTIL_HID_KEYS];
	int matched = 0;
	uint32_t i, k;

	if (!buf || len == 0 || !(dev->kind & HR_KIND_KBD))
		return;
	if (dev->has_report_id) {
		rid = buf[0];
		pay = buf + 1;
		pay_len = len - 1;
	}
	memset(cur, 0, sizeof cur);
	for (i = 0; i < dev->nkbits; i++) {
		const struct hr_kbits *kb = &dev->kbits[i];
		if (kb->report_id != rid)
			continue;
		matched = 1;
		for (k = 0; k < kb->count; k++) {
			uint32_t u = (uint32_t)kb->usage_min + k;
			if (u < CTIL_HID_KEYS && hr_bits(pay, pay_len, kb->bit_off + k, 1u))
				cur[u] = 1;
		}
	}
	for (i = 0; i < dev->nkarr; i++) {
		const struct hr_karr *ka = &dev->karr[i];
		int rollover = ka->count > 0;
		if (ka->report_id != rid)
			continue;
		matched = 1;
		for (k = 0; k < ka->count; k++) {
			uint32_t u = hr_bits(pay, pay_len, ka->bit_off + k * ka->bit_size, ka->bit_size);
			if (u != 1u)
				rollover = 0;
		}
		if (rollover)
			return; /* ErrorRollOver: keep previous key state */
		for (k = 0; k < ka->count; k++) {
			uint32_t u = hr_bits(pay, pay_len, ka->bit_off + k * ka->bit_size, ka->bit_size);
			if (u >= 4u && u < CTIL_HID_KEYS)
				cur[u] = 1;
		}
	}
	if (!matched)
		return;
	for (k = 1; k < CTIL_HID_KEYS; k++) {
		if (cur[k] != dev->prev_keys[k]) {
			dev->prev_keys[k] = cur[k];
			hr_key_change(k, cur[k], ns);
		}
	}
}
#endif

static void hr_handle_report(int i, const uint8_t *buf, size_t len, uint64_t ns)
{
	int s = hr.slot[i];
	if (s >= 0 && s < CTIL_HID_SLOTS) {
		uint32_t d = 0;
		int16_t ax[6];
		if (hr_decode_pad(&hr.dev[i], buf, len, &d, ax)) {
			int k;
			hr.buttons[s] = d;
			for (k = 0; k < 6; k++)
				hr.axis[s][k] = ax[k];
			hr.stamp[s] = ns;
		}
	}
#ifndef CTIL_HIDRAW_PADS_ONLY
	if (hr.dev[i].kind & HR_KIND_KBD)
		hr_decode_kbd(&hr.dev[i], buf, len, ns);
#endif
}

/* ---- Watch engine: io_uring (CTIL_WAIT_IO_URING) or epoll ---- */

#ifdef CTIL_WAIT_IO_URING
static void hr_watch_init(void)
{
	int r;
	if (hr.ring_open || hr.ring_refused)
		return;
	r = uring_open(&hr.ring, 64);
	if (r < 0) {
		fprintf(stderr, CTIL_NAME ": input: hidraw: io_uring_setup refused (%d, %s)\n", r, strerror(-r));
		hr.ring_refused = 1;
		return;
	}
	hr.ring_open = 1;
}

static void hr_watch_arm(int i)
{
	struct io_uring_sqe *e;
	if (!hr.ring_open || hr.fd[i] < 0 || ((hr.armed >> i) & 1u))
		return;
	e = uring_sqe(&hr.ring);
	if (!e)
		return;
	e->opcode = IORING_OP_POLL_ADD;
	e->fd = hr.fd[i];
	e->poll32_events = POLLIN;
	e->user_data = (uint64_t)i + 1u;
	hr.armed |= 1u << i;
}
#else
static void hr_watch_init(void)
{
	if (hr.ep < 0)
		hr.ep = epoll_create1(EPOLL_CLOEXEC);
}

static void hr_watch_add(int i)
{
	struct epoll_event ev;
	if (hr.ep < 0 || hr.fd[i] < 0)
		return;
	memset(&ev, 0, sizeof ev);
	ev.events = EPOLLIN;
	ev.data.u32 = (uint32_t)i;
	epoll_ctl(hr.ep, EPOLL_CTL_ADD, hr.fd[i], &ev);
}
#endif

static void hr_close_dev(int i)
{
	if (hr.fd[i] >= 0) {
		close(hr.fd[i]);
		hr.fd[i] = -1;
	}
	if (hr.slot[i] >= 0 && hr.slot[i] < CTIL_HID_SLOTS) {
		int k;
		hr.buttons[hr.slot[i]] = 0;
		for (k = 0; k < 6; k++)
			hr.axis[hr.slot[i]][k] = 0;
	}
#ifndef CTIL_HIDRAW_PADS_ONLY
	if (hr.dev[i].kind & HR_KIND_KBD) {
		uint64_t ns = hr_clock();
		uint32_t k;
		for (k = 1; k < CTIL_HID_KEYS; k++) {
			int j, still = 0;
			if (!hr.dev[i].prev_keys[k])
				continue;
			hr.dev[i].prev_keys[k] = 0;
			for (j = 0; j < hr.n; j++)
				if (j != i && hr.fd[j] >= 0 && (hr.dev[j].kind & HR_KIND_KBD) && hr.dev[j].prev_keys[k]) {
					still = 1;
					break;
				}
			if (!still && hr.down[k])
				hr_key_change(k, 0, ns);
		}
	}
#endif
}

static void hr_drain_fd(int i)
{
	uint8_t buf[512];
	if (hr.fd[i] < 0)
		return;
	for (;;) {
		ssize_t r = read(hr.fd[i], buf, sizeof buf);
		if (r > 0) {
			hr_handle_report(i, buf, (size_t)r, hr_clock());
			continue;
		}
		if (r < 0 && errno == EINTR)
			continue;
		if (r == 0 || (r < 0 && errno != EAGAIN && errno != EWOULDBLOCK))
			hr_close_dev(i);
		break;
	}
}

/* Register an already-opened fd with a parsed descriptor (also used by unit tests on pipes). */
static int hr_attach_fd(int fd, const uint8_t *desc, uint32_t desc_len, uint16_t vid, uint16_t pid)
{
	int i = hr.n;
	if (i >= HR_MAX_DEV || fd < 0)
		return -1;
	hr_parse_desc(&hr.dev[i], desc, desc_len, vid, pid);
#ifdef CTIL_HIDRAW_PADS_ONLY
	hr.dev[i].kind &= HR_KIND_PAD;
#endif
	if (!hr.dev[i].kind)
		return -1;
	hr.fd[i] = fd;
	hr.slot[i] = -1;
	if ((hr.dev[i].kind & HR_KIND_PAD) && hr.pads < CTIL_HID_SLOTS)
		hr.slot[i] = hr.pads++;
	hr.n++;
	hr_watch_init();
#ifdef CTIL_WAIT_IO_URING
	hr_watch_arm(i);
	if (hr.ring_open)
		uring_submit(&hr.ring, 0);
#else
	hr_watch_add(i);
#endif
	return i;
}

static void hidraw_add(const char *path)
{
	int fd, dsize = 0;
	struct hidraw_report_descriptor rdesc;
	struct hidraw_devinfo info;
	if (hr.n >= HR_MAX_DEV)
		return;
	fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
	if (fd < 0)
		return;
	if (ioctl(fd, HIDIOCGRDESCSIZE, &dsize) < 0 || dsize <= 0 || dsize > HID_MAX_DESCRIPTOR_SIZE) {
		close(fd);
		return;
	}
	memset(&rdesc, 0, sizeof rdesc);
	rdesc.size = (uint32_t)dsize;
	if (ioctl(fd, HIDIOCGRDESC, &rdesc) < 0) {
		close(fd);
		return;
	}
	memset(&info, 0, sizeof info);
	if (ioctl(fd, HIDIOCGRAWINFO, &info) < 0)
		memset(&info, 0, sizeof info);
	if (hr_attach_fd(fd, rdesc.value, rdesc.size, (uint16_t)info.vendor, (uint16_t)info.product) < 0)
		close(fd);
}

static void hidraw_open(void)
{
	const char *list = CTIL_N(setting)("INPUT_DEV");
	char path[256];
	int i;
	hr.opened = 1;
	hr_watch_init();
	if (list && *list) {
		while (*list) {
			size_t n = strcspn(list, ",");
			if (n && n < sizeof path) {
				memcpy(path, list, n);
				path[n] = 0;
				hidraw_add(path);
			}
			list += n + (list[n] == ',');
		}
	} else {
		for (i = 0; i < HIDRAW_MAX_DEVICES && hr.n < HR_MAX_DEV; i++) {
			snprintf(path, sizeof path, "/dev/hidraw%d", i);
			hidraw_add(path);
		}
	}
#ifdef CTIL_HIDRAW_PADS_ONLY
	if (!hr.n && list && *list)
		fprintf(stderr, CTIL_NAME ": input: no hidraw gamepad opened (%s)\n", list);
#else
	if (!hr.n)
		fprintf(stderr, CTIL_NAME ": input: no hidraw device opened (%s): the pad script alone\n",
			list && *list ? list : "/dev/hidraw*: udev permission, or the input group");
#endif
}

static void hidraw_pump_impl(void)
{
	if (!hr.opened)
		hidraw_open();
	if (!hr.n)
		return;
#ifdef CTIL_WAIT_IO_URING
	if (!hr.ring_open)
		return;
	{
		uint32_t rearm = 0;
		int i;
		URING_EACH_CQE(&hr.ring, data, res, {
			if (data >= 1u && data <= (uint64_t)hr.n) {
				i = (int)data - 1;
				hr.armed &= ~(1u << i);
				if (res >= 0)
					hr_drain_fd(i);
				else if (hr.fd[i] >= 0)
					hr_close_dev(i);
				if (hr.fd[i] >= 0)
					rearm |= 1u << i;
			}
		});
		if (rearm) {
			for (i = 0; i < hr.n; i++)
				if ((rearm >> i) & 1u)
					hr_watch_arm(i);
			uring_submit(&hr.ring, 0);
		}
	}
#else
	if (hr.ep < 0)
		return;
	{
		struct epoll_event evs[32];
		int k, n = epoll_wait(hr.ep, evs, 32, 0);
		for (k = 0; k < n; k++) {
			int i = (int)evs[k].data.u32;
			if (i >= 0 && i < hr.n)
				hr_drain_fd(i);
		}
	}
#endif
}

static int hidraw_pad_impl(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	int any = 0, k;
	for (k = 0; k < hr.n; k++)
		any |= hr.slot[k] == (int)slot && hr.fd[k] >= 0;
	for (k = 0; k < 6; k++)
		axis[k] = slot < CTIL_HID_SLOTS ? hr.axis[slot][k] : 0;
	*digital = slot < CTIL_HID_SLOTS ? hr.buttons[slot] : 0;
	return any ? 0 : -1;
}

/* Single watch fd for a multiplexed frame wait (ring.fd or epoll fd), or -1. */
int CTIL_N(hidraw_fd)(void)
{
#ifdef CTIL_WAIT_IO_URING
	return hr.ring_open ? hr.ring.fd : -1;
#else
	return hr.ep;
#endif
}

#ifdef CTIL_HIDRAW_PADS_ONLY

void CTIL_N(hidraw_pad_pump)(void)
{
	hidraw_pump_impl();
}

int CTIL_N(hidraw_pad_read)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	return hidraw_pad_impl(slot, digital, axis);
}

uint64_t CTIL_N(hidraw_pad_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? hr.stamp[slot] : 0;
}

#else

void CTIL_N(hidb_pump)(void)
{
	hidraw_pump_impl();
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *digital, int16_t axis[6])
{
	uint32_t d = 0;
	int any = hidraw_pad_impl(slot, &d, axis) == 0;
	if (slot == 0) {
		ctil_hid_keypad(hr.down, &d, axis);
		any = 1;
	}
	*digital = d;
	return any ? 0 : -1;
}

const unsigned char *CTIL_N(hidb_keys)(void)
{
	return hr.down;
}

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	if (!hr.key_n)
		CTIL_N(hidb_pump)();
	if (!hr.key_n)
		return -1;
	*event = hr.key_q[hr.key_at];
	hr.key_at = (hr.key_at + 1) & 255;
	hr.key_n--;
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
	return hr_clock();
}

uint64_t CTIL_N(hidb_stamp)(uint32_t slot)
{
	return slot < CTIL_HID_SLOTS ? hr.stamp[slot] : 0;
}

#endif
