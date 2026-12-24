/* disphz.c - the horizon resolute's display: a layer of vi's, with the binder of its buffer queue, and frames of the
 * program's memory through that queue (nvdrv's nvmap gives them their ids). SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Every request and layout is <build>/gen/hzsys.h's, from src/os/horizon/service. The layer is a stray one
 * of vi:u, which needs no applet session. Whether a console shows a stray layer of a program that the homebrew loader
 * started is not verified (libnx makes a managed layer through am there, from memory).
 *
 * Not verified, and by memory not enough on a console: the buffers are pitch linear, and libnx shows block linear
 * ones; their graphic buffer has the declared fields alone; their memory stays cached and is flushed before each
 * queue; the producer's binder is not reference-counted.
 */
#include "horizon.h"
#include "hzsys.h"
#include "hzstart.h"

HZ_SVC(ConnectToNamedPort);
HZ_IPC(sm_register, "nn::sm::detail::IUserInterface", "RegisterClient");
HZ_IPC(sm_get_service, "nn::sm::detail::IUserInterface", "GetServiceHandle");
HZ_IPC(vi_display_service, "nn::visrv::sf::IApplicationRootService", "GetDisplayService");
HZ_IPC(vi_relay_service, "nn::visrv::sf::IApplicationDisplayService", "GetRelayService");
HZ_IPC(vi_open_display, "nn::visrv::sf::IApplicationDisplayService", "OpenDisplay");
HZ_IPC(vi_close_display, "nn::visrv::sf::IApplicationDisplayService", "CloseDisplay");
HZ_IPC(vi_create_layer, "nn::visrv::sf::IApplicationDisplayService", "CreateStrayLayer");
HZ_IPC(vi_destroy_layer, "nn::visrv::sf::IApplicationDisplayService", "DestroyStrayLayer");
HZ_SVC(CreateTransferMemory);
HZ_IPC(binder_transact, "nns::hosbinder::IHOSBinderDriver", "TransactParcel");
HZ_IPC(nv_initialize, "nns::nvdrv::INvDrvServices", "Initialize");
HZ_IPC(nv_open, "nns::nvdrv::INvDrvServices", "Open");
HZ_IPC(nv_ioctl, "nns::nvdrv::INvDrvServices", "Ioctl");
HZ_IPC(nv_close, "nns::nvdrv::INvDrvServices", "Close");
HZ_CONST(+pseudo-process+);
HZ_CONST(nv-ioc-nr-at);
HZ_CONST(nv-ioc-group-at);
HZ_CONST(nv-ioc-size-at);
HZ_CONST(nv-ioc-dir-at);
HZ_CONST(nvmap-ioc-group);
HZ_CONST(nvmap-ioc-create);
HZ_CONST(nvmap-ioc-alloc);
HZ_CONST(nvmap-ioc-get-id);
HZ_CONST(bq-connect);
HZ_CONST(bq-dequeue-buffer);
HZ_CONST(bq-queue-buffer);
HZ_CONST(bq-set-preallocated-buffer);
HZ_CONST(bq-ok);
HZ_CONST(bq-needs-realloc);
HZ_CONST(parcel-strict-mode);
HZ_CONST(nv-gbuf-rgba8888);
HZ_CONST(nv-gbuf-pitch-linear);
HZ_STRING(bq-interface);
HZ_LAYOUT(parcel-head);
HZ_LAYOUT(bq-qbi-head);
HZ_LAYOUT(nv-gbuf);
HZ_LAYOUT(nvmap-create-args);
HZ_LAYOUT(nvmap-alloc-args);
HZ_LAYOUT(nvmap-id-args);
HZ_CONST(vi-window-bytes);
HZ_CONST(vi-window-binder-at);

static uint32_t root_open(uint32_t *root)
{
	static const char sm_name[] = "sm:";
	/* a service's name is its 8 bytes */
	static const char vi_name[8] = "vi:u";
	uint32_t sm = 0;
	uint32_t rc = hz_svc_ConnectToNamedPort(&sm, (uintptr_t)sm_name);
	if (!rc)
		rc = hz_sm_register(sm);
	if (!rc)
		rc = hz_sm_get_service(sm, vi_name, root);
	if (sm)
		hz_session_close(sm);
	return rc;
}

uint32_t hz_layer_open(struct hz_layer *l)
{
	static const char display_name[0x40] = "Default";
	uint8_t window[HZ_VI_WINDOW_BYTES];
	int64_t size = 0;
	uint32_t rc;
	memset(l, 0, sizeof *l);
	rc = root_open(&l->root);
	if (!rc)
		rc = hz_vi_display_service(l->root, 0, &l->display_service);
	if (!rc)
		rc = hz_vi_relay_service(l->display_service, &l->relay);
	if (!rc)
		rc = hz_vi_open_display(l->display_service, display_name, &l->display);
	if (!rc)
		rc = hz_vi_create_layer(l->display_service, 0, l->display, window, sizeof window, &l->layer, &size);
	if (!rc && size < HZ_VI_WINDOW_BINDER_AT + 8)
		rc = HZ_RC_BAD_REPLY;
	if (!rc)
		memcpy(&l->binder, window + HZ_VI_WINDOW_BINDER_AT, 8);
	if (rc)
		hz_layer_close(l);
	return rc;
}

void hz_layer_close(struct hz_layer *l)
{
	if (l->binder)
		hz_vi_destroy_layer(l->display_service, l->layer);
	if (l->display_service && l->display)
		hz_vi_close_display(l->display_service, l->display);
	if (l->relay)
		hz_session_close(l->relay);
	if (l->display_service)
		hz_session_close(l->display_service);
	if (l->root)
		hz_session_close(l->root);
	memset(l, 0, sizeof *l);
}

/* ---- nvdrv ---- */

/* the memory that nvdrv is lent. (libnx lends more for a GPU's work, from memory, unverified) */
#define NV_TRANSFER_BYTES 0x100000u
static _Alignas(4096) uint8_t nv_transfer[NV_TRANSFER_BYTES];

static uint32_t nv_session(uint32_t *nvdrv)
{
	static const char sm_name[] = "sm:";
	static const char name[8] = "nvdrv:a";
	uint32_t sm = 0;
	uint32_t rc = hz_svc_ConnectToNamedPort(&sm, (uintptr_t)sm_name);
	if (!rc)
		rc = hz_sm_register(sm);
	if (!rc)
		rc = hz_sm_get_service(sm, name, nvdrv);
	if (sm)
		hz_session_close(sm);
	return rc;
}

/* a result for nvdrv's own error VALUE: the kit's, libnx's module [SWITCHBREW] */
#define HZ_RC_NVDRV(value) HZ_RC(345, 1000u + (value))

/* the ioctl NR of GROUP on FD, its N bytes at ARGS read and written */
static uint32_t nv_call(uint32_t nvdrv, uint32_t fd, uint32_t group, uint32_t nr, void *args, uint32_t n)
{
	uint32_t error = 0;
	/* (3: both ways) */
	uint32_t request = 3u << HZ_NV_IOC_DIR_AT | n << HZ_NV_IOC_SIZE_AT | group << HZ_NV_IOC_GROUP_AT |
			   nr << HZ_NV_IOC_NR_AT;
	uint32_t rc = hz_nv_ioctl(nvdrv, fd, request, args, n, args, n, &error);
	return rc ? rc : error ? HZ_RC_NVDRV(error) : 0;
}

static void put32(uint8_t *p, uint32_t at, uint32_t v) { memcpy(p + at, &v, 4); }
static void put64(uint8_t *p, uint32_t at, uint64_t v) { memcpy(p + at, &v, 8); }

static uint32_t get32(const uint8_t *p, uint32_t at)
{
	uint32_t v;
	memcpy(&v, p + at, 4);
	return v;
}

/* the SIZE bytes at MEM as an nvmap buffer -> its id in ID */
static uint32_t nvmap_buffer(struct hz_frames *f, void *mem, uint32_t size, uint32_t *id)
{
	uint8_t create[HZ_NVMAP_CREATE_ARGS_BYTES] = { 0 }, alloc[HZ_NVMAP_ALLOC_ARGS_BYTES] = { 0 };
	uint8_t get[HZ_NVMAP_ID_ARGS_BYTES] = { 0 };
	uint32_t handle, rc;
	put32(create, HZ_NVMAP_CREATE_ARGS_SIZE_AT, size);
	rc = nv_call(f->nvdrv, f->nvmap_fd, HZ_NVMAP_IOC_GROUP, HZ_NVMAP_IOC_CREATE, create, sizeof create);
	if (rc)
		return rc;
	handle = get32(create, HZ_NVMAP_CREATE_ARGS_HANDLE_AT);
	put32(alloc, HZ_NVMAP_ALLOC_ARGS_HANDLE_AT, handle);
	put32(alloc, HZ_NVMAP_ALLOC_ARGS_ALIGN_AT, 0x1000);
	put64(alloc, HZ_NVMAP_ALLOC_ARGS_ADDR_AT, (uintptr_t)mem);
	rc = nv_call(f->nvdrv, f->nvmap_fd, HZ_NVMAP_IOC_GROUP, HZ_NVMAP_IOC_ALLOC, alloc, sizeof alloc);
	if (rc)
		return rc;
	put32(get, HZ_NVMAP_ID_ARGS_HANDLE_AT, handle);
	rc = nv_call(f->nvdrv, f->nvmap_fd, HZ_NVMAP_IOC_GROUP, HZ_NVMAP_IOC_GET_ID, get, sizeof get);
	*id = get32(get, HZ_NVMAP_ID_ARGS_ID_AT);
	return rc;
}

/* ---- the buffer queue ---- */

#define PARCEL_BYTES 0x200u

struct parcel {
	uint32_t n; /* the bytes written, the header's included */
	_Alignas(8) uint8_t b[PARCEL_BYTES];
};

static void word(struct parcel *p, uint32_t v)
{
	put32(p->b, p->n, v);
	p->n += 4;
}

/* a request's parcel, its interface's token written */
static void parcel_begin(struct parcel *p)
{
	static const char name[] = HZ_BQ_INTERFACE;
	uint32_t i;
	memset(p, 0, sizeof *p);
	p->n = HZ_PARCEL_HEAD_BYTES;
	word(p, HZ_PARCEL_STRICT_MODE);
	word(p, sizeof name - 1);
	/* UTF-16 and its 0, then to a multiple of 4 */
	for (i = 0; i < sizeof name - 1; i++)
		p->b[p->n + 2 * i] = (uint8_t)name[i];
	p->n += (2 * (uint32_t)sizeof name + 3u) & ~3u;
}

/* the transaction CODE with the request P -> the reply's data in R, or the result: the queue's status, its last word,
 * is one that the kit expects (0, or for a dequeue needs-realloc) */
static uint32_t transact(struct hz_layer *l, uint32_t code, struct parcel *p, struct parcel *r)
{
	uint32_t rc, at, n, status;
	put32(p->b, HZ_PARCEL_HEAD_DATA_BYTES_AT, p->n - HZ_PARCEL_HEAD_BYTES);
	put32(p->b, HZ_PARCEL_HEAD_DATA_AT_AT, HZ_PARCEL_HEAD_BYTES);
	put32(p->b, HZ_PARCEL_HEAD_OBJECT_AT_AT, p->n);
	memset(r, 0, sizeof *r);
	rc = hz_binder_transact(l->relay, (int32_t)l->binder, code, 0, p->b, p->n, r->b, sizeof r->b);
	if (rc)
		return rc;
	n = get32(r->b, HZ_PARCEL_HEAD_DATA_BYTES_AT);
	at = get32(r->b, HZ_PARCEL_HEAD_DATA_AT_AT);
	if (n < 4 || at > PARCEL_BYTES || n > PARCEL_BYTES - at)
		return HZ_RC_BAD_REPLY;
	status = get32(r->b, at + n - 4);
	r->n = at;
	return status == HZ_BQ_OK || (code == HZ_BQ_DEQUEUE_BUFFER && status == HZ_BQ_NEEDS_REALLOC)
		       ? 0 : HZ_RC(345, 2000u + (status & 0xFFu));
}

static uint32_t frame_stride(uint32_t width) { return (width + 63u) & ~63u; }

static uint32_t frame_size(uint32_t width, uint32_t height)
{
	return (frame_stride(width) * height * 4u + 0xFFFu) & ~0xFFFu;
}

uint64_t hz_frames_bytes(uint32_t width, uint32_t height) { return (uint64_t)HZ_FRAMES * frame_size(width, height); }

uint32_t hz_frames_open(struct hz_frames *f, struct hz_layer *l, uint32_t width, uint32_t height, void *mem)
{
	static const char nvmap_name[] = "/dev/nvmap";
	struct parcel p, r;
	uint32_t i, rc, error = 0, size = frame_size(width, height), id;
	memset(f, 0, sizeof *f);
	f->width = width;
	f->height = height;
	f->stride = frame_stride(width);
	rc = nv_session(&f->nvdrv);
	if (!rc)
		rc = hz_svc_CreateTransferMemory(&f->transfer, (uintptr_t)nv_transfer, NV_TRANSFER_BYTES, 0);
	if (!rc)
		rc = hz_nv_initialize(f->nvdrv, NV_TRANSFER_BYTES, HZ_PSEUDO_PROCESS, f->transfer, &error);
	if (!rc && !error)
		rc = hz_nv_open(f->nvdrv, nvmap_name, sizeof nvmap_name, &f->nvmap_fd, &error);
	if (!rc && error)
		rc = HZ_RC_NVDRV(error);
	if (!rc) {
		parcel_begin(&p);
		word(&p, 0); /* no listener */
		word(&p, 2); /* the CPU's frames (NATIVE_WINDOW_API_CPU) */
		word(&p, 0);
		rc = transact(l, HZ_BQ_CONNECT, &p, &r);
	}
	for (i = 0; !rc && i < HZ_FRAMES; i++) {
		uint8_t *g;
		f->pixels[i] = (uint8_t *)mem + (uint64_t)i * size;
		rc = nvmap_buffer(f, f->pixels[i], size, &id);
		if (rc)
			break;
		parcel_begin(&p);
		word(&p, i);
		word(&p, 1); /* the buffer follows: its bytes, no file descriptors */
		word(&p, HZ_NV_GBUF_BYTES);
		word(&p, 0);
		g = p.b + p.n;
		put32(g, HZ_NV_GBUF_WIDTH_AT, width);
		put32(g, HZ_NV_GBUF_HEIGHT_AT, height);
		put32(g, HZ_NV_GBUF_STRIDE_AT, f->stride);
		put32(g, HZ_NV_GBUF_FORMAT_AT, HZ_NV_GBUF_RGBA8888);
		put32(g, HZ_NV_GBUF_NVMAP_ID_AT, id);
		put32(g, HZ_NV_GBUF_LAYOUT_AT, HZ_NV_GBUF_PITCH_LINEAR);
		put32(g, HZ_NV_GBUF_PITCH_AT, f->stride * 4u);
		p.n += HZ_NV_GBUF_BYTES;
		rc = transact(l, HZ_BQ_SET_PREALLOCATED_BUFFER, &p, &r);
	}
	if (rc)
		hz_frames_close(f, l);
	return rc;
}

uint32_t hz_frame_begin(struct hz_frames *f, struct hz_layer *l, uint32_t **pixels)
{
	struct parcel p, r;
	uint32_t rc;
	parcel_begin(&p);
	word(&p, 0); /* not async */
	word(&p, f->width);
	word(&p, f->height);
	word(&p, HZ_NV_GBUF_RGBA8888);
	word(&p, 0); /* usage */
	rc = transact(l, HZ_BQ_DEQUEUE_BUFFER, &p, &r);
	if (rc)
		return rc;
	f->slot = get32(r.b, r.n);
	if (f->slot >= HZ_FRAMES)
		return HZ_RC_BAD_REPLY;
	*pixels = (uint32_t *)(void *)f->pixels[f->slot];
	return 0;
}

uint32_t hz_frame_end(struct hz_frames *f, struct hz_layer *l)
{
	struct parcel p, r;
	uint64_t a;
	const uint8_t *at = f->pixels[f->slot];
	/* the display reads memory, not the CPU's cache (64 bytes: at most a line of this CPU) */
	for (a = (uintptr_t)at; a < (uintptr_t)at + frame_size(f->width, f->height); a += 64)
		__asm__ __volatile__("dc civac, %0" : : "r"(a) : "memory");
	__asm__ __volatile__("dsb sy" : : : "memory");
	parcel_begin(&p);
	word(&p, f->slot);
	word(&p, HZ_BQ_QBI_HEAD_BYTES);
	word(&p, 0);
	/* the whole picture, no transform, one vsync each, no fence */
	put32(p.b + p.n, HZ_BQ_QBI_HEAD_CROP_AT + 8, f->width);
	put32(p.b + p.n, HZ_BQ_QBI_HEAD_CROP_AT + 12, f->height);
	put32(p.b + p.n, HZ_BQ_QBI_HEAD_SWAP_AT, 1);
	p.n += HZ_BQ_QBI_HEAD_BYTES;
	return transact(l, HZ_BQ_QUEUE_BUFFER, &p, &r);
}

void hz_frames_close(struct hz_frames *f, struct hz_layer *l)
{
	uint32_t error = 0;
	(void)l;
	if (f->nvmap_fd)
		hz_nv_close(f->nvdrv, f->nvmap_fd, &error);
	if (f->nvdrv)
		hz_session_close(f->nvdrv);
	if (f->transfer)
		hz_svc_CloseHandle(f->transfer);
	memset(f, 0, sizeof *f);
}
