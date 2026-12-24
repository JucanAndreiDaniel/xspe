/* padhz.c - the input back end of a Switch (XSPE_INPUT_HOST=horizon_pad; docs/hid.md): its pads from hid's shared
 * memory, player K the abstract slot K, the handheld controls in slot 0 too.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The requests, the layout of the memory and the buttons' places are <build>/gen/hzsys.h, from
 * src/os/horizon/service/hid.lisp, hidlay.lisp and src/lib/hid.lisp. An entry is read while hid writes it: a state
 * whose sampling number changes under the read is read again.
 *
 * Not verified on a console: the program sends no applet resource id (it has no am session), and reads the three
 * styles it asks for (full key, handheld, joy-con pair) alone.
 */
#include <string.h>

#include "horizon.h"
#include "hzsys.h"
#include "hzstart.h"
#include "../hid/hid.h"

HZ_SVC(ConnectToNamedPort);
HZ_SVC(CloseHandle);
HZ_SVC(MapSharedMemory);
HZ_SVC(UnmapSharedMemory);
HZ_IPC(pad_sm_register, "nn::sm::detail::IUserInterface", "RegisterClient");
HZ_IPC(pad_sm_get_service, "nn::sm::detail::IUserInterface", "GetServiceHandle");
HZ_IPC(hid_applet_resource, "nn::hid::IHidServer", "CreateAppletResource");
HZ_IPC(hid_shared_memory, "nn::hid::IAppletResource", "GetSharedMemoryHandle");
HZ_IPC(hid_styles, "nn::hid::IHidServer", "SetSupportedNpadStyleSet");
HZ_IPC(hid_ids, "nn::hid::IHidServer", "SetSupportedNpadIdType");
HZ_IPC(hid_activate, "nn::hid::IHidServer", "ActivateNpad");
HZ_CONST(style-full-key);
HZ_CONST(style-handheld);
HZ_CONST(style-joy-dual);
HZ_CONST(npad-handheld);
HZ_CONST(hs-shm);
HZ_CONST(ho-npad);
HZ_CONST(hs-npad-entry);
HZ_CONST(ho-npad-style-set);
HZ_CONST(ho-npad-full-key-lifo);
HZ_CONST(ho-npad-handheld-lifo);
HZ_CONST(ho-npad-joy-dual-lifo);
HZ_CONST(ho-lifo-tail);
HZ_CONST(ho-npad-lifo-storage);
HZ_CONST(hs-npad-storage);
HZ_CONST(ho-npad-storage-sampling);
HZ_CONST(ho-npad-storage-state);
HZ_CONST(ho-common-buttons);
HZ_CONST(ho-common-stick-l);
HZ_CONST(ho-common-stick-r);
HZ_CONST(hid-lifo-entries);
HZ_PADMAP(nx-pad);


/* the entries of the shared memory: players 1 to 8, then the handheld controls */
enum { PLAYERS = 8, HANDHELD = 8, ENTRIES = 9 };

static const struct {
	uint8_t from, to;
} buttons_map[] = HZ_NX_PAD_MAP;

static struct {
	uint32_t tried, hid, resource, memory;
	const volatile uint8_t *at; /* 0: no pads */
	uint32_t there[CTIL_HID_SLOTS], buttons[CTIL_HID_SLOTS];
	int16_t axis[CTIL_HID_SLOTS][6]; /* lx ly rx ry lt rt */
	uint64_t stamp[CTIL_HID_SLOTS];
} P;

static void close_pads(void)
{
	if (P.at)
		hz_svc_UnmapSharedMemory(P.memory, (uintptr_t)P.at, HZ_HS_SHM);
	P.at = 0;
	if (P.memory)
		hz_svc_CloseHandle(P.memory);
	if (P.resource)
		hz_session_close(P.resource);
	if (P.hid)
		hz_session_close(P.hid);
	P.memory = P.resource = P.hid = 0;
}

static uint32_t hid_session(void)
{
	static const char sm_name[] = "sm:";
	static const char name[8] = "hid";
	uint32_t sm = 0;
	uint32_t rc = hz_svc_ConnectToNamedPort(&sm, (uintptr_t)sm_name);
	if (!rc)
		rc = hz_pad_sm_register(sm);
	if (!rc)
		rc = hz_pad_sm_get_service(sm, name, &P.hid);
	if (sm)
		hz_session_close(sm);
	return rc;
}

static void open_pads(void)
{
	static const uint32_t ids[] = { 0, 1, 2, 3, 4, 5, 6, 7, HZ_NPAD_HANDHELD };
	uint64_t at = 0;
	uint32_t rc = hid_session();
	hz_closer(close_pads);
	if (!rc)
		rc = hz_hid_applet_resource(P.hid, &P.resource);
	if (!rc)
		rc = hz_hid_shared_memory(P.resource, &P.memory);
	if (!rc)
		rc = hz_hid_styles(P.hid, HZ_STYLE_FULL_KEY | HZ_STYLE_HANDHELD | HZ_STYLE_JOY_DUAL);
	if (!rc)
		rc = hz_hid_ids(P.hid, ids, sizeof ids);
	if (!rc)
		rc = hz_hid_activate(P.hid);
	if (!rc && !(at = hz_place_find(HZ_HS_SHM)))
		rc = 1;
	/* (1: the program reads it) */
	if (!rc)
		rc = hz_svc_MapSharedMemory(P.memory, at, HZ_HS_SHM, 1);
	if (rc) {
		hz_say_result("Horizon gives no pads", rc);
		close_pads();
		return;
	}
	P.at = (const volatile uint8_t *)(uintptr_t)at;
}

static uint64_t load64(const volatile uint8_t *p) { return *(const volatile uint64_t *)(const volatile void *)p; }
static uint32_t load32(const volatile uint8_t *p) { return *(const volatile uint32_t *)(const volatile void *)p; }

/* a stick's value, -32767 to 32767, as the abstract one */
static int16_t stick(int32_t v)
{
	return (int16_t)(v > 32767 ? 32767 : v < -32767 ? -32767 : v);
}

/* the newest state of entry E merged into slot K */
static void read_entry(uint32_t e, uint32_t k, uint64_t now)
{
	const volatile uint8_t *entry = P.at + HZ_HO_NPAD + e * HZ_HS_NPAD_ENTRY, *lifo, *s, *state;
	uint32_t style = load32(entry + HZ_HO_NPAD_STYLE_SET), tries, i, n = 0;
	uint64_t pressed = 0, tail;
	int32_t x[4] = { 0 };
	if (style & HZ_STYLE_FULL_KEY)
		lifo = entry + HZ_HO_NPAD_FULL_KEY_LIFO;
	else if (style & HZ_STYLE_HANDHELD)
		lifo = entry + HZ_HO_NPAD_HANDHELD_LIFO;
	else if (style & HZ_STYLE_JOY_DUAL)
		lifo = entry + HZ_HO_NPAD_JOY_DUAL_LIFO;
	else
		return;
	for (tries = 0; tries < 4; tries++) {
		uint64_t before;
		tail = load64(lifo + HZ_HO_LIFO_TAIL);
		if (tail >= HZ_HID_LIFO_ENTRIES)
			return;
		s = lifo + HZ_HO_NPAD_LIFO_STORAGE + tail * HZ_HS_NPAD_STORAGE;
		state = s + HZ_HO_NPAD_STORAGE_STATE;
		before = load64(s + HZ_HO_NPAD_STORAGE_SAMPLING);
		__asm__ __volatile__("dmb ishld" : : : "memory");
		pressed = load64(state + HZ_HO_COMMON_BUTTONS);
		for (i = 0; i < 2; i++) {
			x[i] = (int32_t)load32(state + HZ_HO_COMMON_STICK_L + 4 * i);
			x[2 + i] = (int32_t)load32(state + HZ_HO_COMMON_STICK_R + 4 * i);
		}
		__asm__ __volatile__("dmb ishld" : : : "memory");
		if (load64(s + HZ_HO_NPAD_STORAGE_SAMPLING) == before)
			break;
	}
	if (tries == 4)
		return;
	P.there[k] = 1;
	for (i = 0; i < sizeof buttons_map / sizeof buttons_map[0]; i++)
		if (pressed >> buttons_map[i].from & 1)
			n |= 1u << buttons_map[i].to;
	P.buttons[k] |= n;
	/* y is up in hid's memory, down in the abstract state; the handheld's sticks win where they are off centre */
	for (i = 0; i < 4; i++) {
		int16_t v = stick((i & 1) ? -x[i] : x[i]);
		if (v)
			P.axis[k][i] = v;
	}
	P.stamp[k] = now;
}

void CTIL_N(hidb_pump)(void)
{
	uint32_t e;
	uint64_t now;
	if (!P.tried) {
		P.tried = 1;
		open_pads();
	}
	memset(P.there, 0, sizeof P.there);
	memset(P.buttons, 0, sizeof P.buttons);
	memset(P.axis, 0, sizeof P.axis);
	if (!P.at)
		return;
	now = CTIL_N(hidb_now)();
	for (e = 0; e < ENTRIES; e++)
		read_entry(e, e == HANDHELD ? 0 : e, now);
	/* (no trigger's travel: ZL and ZR are buttons) */
}

int CTIL_N(hidb_pad)(uint32_t slot, uint32_t *buttons, int16_t axis[6])
{
	uint32_t i, there = slot < PLAYERS && slot < CTIL_HID_SLOTS && P.there[slot];
	*buttons = there ? P.buttons[slot] : 0;
	for (i = 0; i < 6; i++)
		axis[i] = there ? P.axis[slot][i] : 0;
	return there ? 0 : -1;
}

uint64_t CTIL_N(hidb_now)(void) { return CTIL_N(hid_clock_ns)(); }

uint64_t CTIL_N(hidb_stamp)(uint32_t slot) { return slot < CTIL_HID_SLOTS ? P.stamp[slot] : 0; }

/* no keyboard, no touch panel */
const unsigned char *CTIL_N(hidb_keys)(void) { return 0; }

int CTIL_N(hidb_key_event)(uint32_t *event)
{
	(void)event;
	return -1;
}

int CTIL_N(hidb_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	(void)panel, (void)x, (void)y;
	return -1;
}
