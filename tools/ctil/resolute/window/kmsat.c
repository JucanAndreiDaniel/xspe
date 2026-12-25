/* kmsat.c - atomic KMS on one DRM fd, no libdrm [LINUX-KMS]: the shared core of the back ends that drive a display
 * themselves (winkms.c: linux_kms and android_kms, the device itself; winlease.c: wayland_lease, a connector leased
 * from the compositor). The back end includes it after window.h and the DRM headers.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * One connector (the one asked by id, else the first connected one), its preferred mode, a CRTC its encoders can
 * drive, that CRTC's primary plane, the properties by name. Dumb buffers in the pictures' order (window.h's
 * CTIL_WIN_PIC_BGRX: XR24, B G R X bytes; else XB24, R G B X), each a framebuffer; and up to KMS_GBUFS imported
 * PRIME dma-bufs (DRM_IOCTL_PRIME_FD_TO_HANDLE + DRM_IOCTL_MODE_ADDFB2) for zero-copy Vulkan / raw-GPU scanout
 * without WSI. A show is one atomic commit of the plane's FB_ID, DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT,
 * the first with the mode set, latching the GPU's acquire fence via the plane's IN_FENCE_FD with zero CPU wait.
 * The vblank's stamps: the flip event's time (tv_sec, tv_usec) and sequence, and the CRTC's sequence event
 * (DRM_IOCTL_CRTC_QUEUE_SEQUENCE: time_ns, sequence), both CLOCK_MONOTONIC, the kernel's default for DRM events
 * *(unverified: from memory of drm_vblank.c)*.
 *
 * A lessee's fd sees only its leased objects: GETRESOURCES there lists the leased connector, CRTC and planes alone,
 * and the kernel refuses an ioctl on any other object. So the same core drives a lease without touching the
 * compositor's outputs.
 */
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#ifndef KMS_IOCTL
#define KMS_IOCTL ioctl
#endif
#ifndef KMS_MMAP
#define KMS_MMAP mmap
#endif
#ifndef KMS_MUNMAP
#define KMS_MUNMAP munmap
#endif

enum { KMS_BUFS = 3, KMS_GBUFS = 8 };

struct kmsat {
	int fd;
	const char *who;                     /* the back end's name, for the messages */
	uint32_t conn, crtc, crtc_index, plane, mode_blob;
	struct drm_mode_modeinfo mode;
	uint32_t width, height, refresh_mhz, pitch, nbufs;
	uint32_t handle[KMS_BUFS], fb[KMS_BUFS];
	uint8_t *map[KMS_BUFS];
	size_t size[KMS_BUFS];
	int prime[KMS_BUFS];
	/* imported GPU dma-bufs (win_dmabuf_import / _show / _idle): PRIME handle + DRM framebuffer */
	uint32_t g_handle[KMS_GBUFS], g_fb[KMS_GBUFS], g_w[KMS_GBUFS], g_h[KMS_GBUFS], g_busy[KMS_GBUFS];
	int g_shown, g_pending;              /* slot currently on screen (-1 none) and slot in pending flip (-1 none) */
	uint32_t cap_modifiers, said_nofence;
	uint64_t n_dmabuf_shown, n_dmabuf_refused, n_pic_shown;
	uint32_t p_fb, p_crtc_id, p_in_fence, p_src[4], p_dst[4], c_mode, c_active, c_out_fence, k_crtc_id;
	int pending, modeset, seq_queued;
	uint64_t stamp_ns, stamp_seq;        /* the last vblank's stamp and count (0: none yet) */
	uint32_t flips;
};

/* the pictures' fourcc: XR24 or XB24 [LINUX-KMS] drm_fourcc.h */
#if CTIL_WIN_PIC_BGRX
#define KMS_FOURCC 0x34325258u
#else
#define KMS_FOURCC 0x34324258u
#endif

static int kms_io(struct kmsat *k, unsigned long req, void *arg)
{
	int r;
	do
		r = KMS_IOCTL(k->fd, req, arg);
	while (r < 0 && (errno == EINTR || errno == EAGAIN));
	return r;
}

static int kms_fail(struct kmsat *k, const char *what)
{
	fprintf(stderr, "window: %s: %s: %s\n", k->who, what, strerror(errno));
	return -1;
}

static uint32_t kms_prop(struct kmsat *k, uint32_t obj, uint32_t type, const char *name, uint64_t *value)
{
	struct drm_mode_obj_get_properties gp;
	uint32_t ids[64], i;
	uint64_t vals[64];
	memset(&gp, 0, sizeof gp);
	gp.obj_id = obj;
	gp.obj_type = type;
	gp.props_ptr = (uint64_t)(uintptr_t)ids;
	gp.prop_values_ptr = (uint64_t)(uintptr_t)vals;
	gp.count_props = 64;
	if (kms_io(k, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &gp) != 0)
		return 0;
	for (i = 0; i < gp.count_props && i < 64; i++) {
		struct drm_mode_get_property p;
		memset(&p, 0, sizeof p);
		p.prop_id = ids[i];
		if (kms_io(k, DRM_IOCTL_MODE_GETPROPERTY, &p) == 0 && !strcmp(p.name, name)) {
			if (value)
				*value = vals[i];
			return ids[i];
		}
	}
	return 0;
}

/* connector CONN (0: the first connected one), its mode, its CRTC, the CRTC's primary plane -> 0, or -1 said */
static int kms_find(struct kmsat *k, uint32_t conn)
{
	struct drm_mode_card_res res;
	uint32_t conns[32], crtcs[32], encs[32], planes[32], i, c;
	struct drm_mode_get_plane_res pr;
	struct drm_set_client_cap cap = { DRM_CLIENT_CAP_UNIVERSAL_PLANES, 1 };
	struct drm_get_cap gcap;
	int crtc_index = -1;
	k->g_shown = k->g_pending = -1;
	if (kms_io(k, DRM_IOCTL_SET_CLIENT_CAP, &cap) != 0)
		return kms_fail(k, "universal planes");
	cap.capability = DRM_CLIENT_CAP_ATOMIC;
	if (kms_io(k, DRM_IOCTL_SET_CLIENT_CAP, &cap) != 0)
		return kms_fail(k, "atomic KMS (the kernel has it from 4.2)");
	memset(&gcap, 0, sizeof gcap);
	gcap.capability = DRM_CAP_ADDFB2_MODIFIERS;
	if (kms_io(k, DRM_IOCTL_GET_CAP, &gcap) == 0 && gcap.value)
		k->cap_modifiers = 1;
	memset(&res, 0, sizeof res);
	res.connector_id_ptr = (uint64_t)(uintptr_t)conns;
	res.crtc_id_ptr = (uint64_t)(uintptr_t)crtcs;
	res.encoder_id_ptr = (uint64_t)(uintptr_t)encs;
	res.count_connectors = res.count_crtcs = res.count_encoders = 32;
	if (kms_io(k, DRM_IOCTL_MODE_GETRESOURCES, &res) != 0)
		return kms_fail(k, "GETRESOURCES");
	k->conn = 0;
	for (i = 0; i < res.count_connectors && i < 32 && !k->conn; i++) {
		struct drm_mode_get_connector gc;
		struct drm_mode_modeinfo modes[32];
		uint32_t cenc[8];
		if (conn && conns[i] != conn)
			continue;
		memset(&gc, 0, sizeof gc);
		gc.connector_id = conns[i];
		gc.modes_ptr = (uint64_t)(uintptr_t)modes;
		gc.count_modes = 32;
		gc.encoders_ptr = (uint64_t)(uintptr_t)cenc;
		gc.count_encoders = 8;
		if (kms_io(k, DRM_IOCTL_MODE_GETCONNECTOR, &gc) != 0 || gc.connection != 1 || !gc.count_modes)
			continue;
		k->mode = modes[0];
		for (c = 0; c < gc.count_modes && c < 32; c++)
			if (modes[c].type & DRM_MODE_TYPE_PREFERRED) {
				k->mode = modes[c];
				break;
			}
		/* a CRTC the connector's encoders can drive */
		for (c = 0; c < gc.count_encoders && c < 8 && crtc_index < 0; c++) {
			struct drm_mode_get_encoder ge;
			uint32_t j;
			memset(&ge, 0, sizeof ge);
			ge.encoder_id = cenc[c];
			if (kms_io(k, DRM_IOCTL_MODE_GETENCODER, &ge) != 0)
				continue;
			for (j = 0; j < res.count_crtcs && j < 32; j++)
				if (ge.possible_crtcs & 1u << j) {
					crtc_index = (int)j;
					break;
				}
		}
		if (crtc_index >= 0)
			k->conn = conns[i];
	}
	if (!k->conn) {
		if (conn)
			fprintf(stderr, "window: %s: connector %u is not connected, or has no CRTC\n", k->who, conn);
		else
			fprintf(stderr, "window: %s: no connected connector with a CRTC\n", k->who);
		return -1;
	}
	k->crtc = crtcs[crtc_index];
	k->crtc_index = (uint32_t)crtc_index;
	memset(&pr, 0, sizeof pr);
	pr.plane_id_ptr = (uint64_t)(uintptr_t)planes;
	pr.count_planes = 32;
	if (kms_io(k, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr) != 0)
		return kms_fail(k, "GETPLANERESOURCES");
	k->plane = 0;
	for (i = 0; i < pr.count_planes && i < 32 && !k->plane; i++) {
		struct drm_mode_get_plane gp;
		uint64_t type = 0;
		memset(&gp, 0, sizeof gp);
		gp.plane_id = planes[i];
		if (kms_io(k, DRM_IOCTL_MODE_GETPLANE, &gp) == 0 && (gp.possible_crtcs & 1u << crtc_index) &&
		    kms_prop(k, planes[i], DRM_MODE_OBJECT_PLANE, "type", &type) && type == 1 /* primary */)
			k->plane = planes[i];
	}
	if (!k->plane) {
		fprintf(stderr, "window: %s: the CRTC has no primary plane\n", k->who);
		return -1;
	}
	k->p_fb = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "FB_ID", NULL);
	k->p_crtc_id = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "CRTC_ID", NULL);
	k->p_in_fence = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "IN_FENCE_FD", NULL);
	k->p_src[0] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "SRC_X", NULL);
	k->p_src[1] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "SRC_Y", NULL);
	k->p_src[2] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "SRC_W", NULL);
	k->p_src[3] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "SRC_H", NULL);
	k->p_dst[0] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "CRTC_X", NULL);
	k->p_dst[1] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "CRTC_Y", NULL);
	k->p_dst[2] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "CRTC_W", NULL);
	k->p_dst[3] = kms_prop(k, k->plane, DRM_MODE_OBJECT_PLANE, "CRTC_H", NULL);
	k->c_mode = kms_prop(k, k->crtc, DRM_MODE_OBJECT_CRTC, "MODE_ID", NULL);
	k->c_active = kms_prop(k, k->crtc, DRM_MODE_OBJECT_CRTC, "ACTIVE", NULL);
	k->c_out_fence = kms_prop(k, k->crtc, DRM_MODE_OBJECT_CRTC, "OUT_FENCE_PTR", NULL);
	k->k_crtc_id = kms_prop(k, k->conn, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID", NULL);
	{
		struct drm_mode_create_blob b = { (uint64_t)(uintptr_t)&k->mode, sizeof k->mode, 0 };
		if (kms_io(k, DRM_IOCTL_MODE_CREATEPROPBLOB, &b) != 0)
			return kms_fail(k, "the mode's blob");
		k->mode_blob = b.blob_id;
	}
	k->width = k->mode.hdisplay;
	k->height = k->mode.vdisplay;
	k->refresh_mhz = k->mode.htotal && k->mode.vtotal ?
		(uint32_t)((uint64_t)k->mode.clock * 1000000u / ((uint64_t)k->mode.htotal * k->mode.vtotal)) : 60000;
	k->modeset = 1;
	return 0;
}

/* N dumb buffers of the mode's size, each a framebuffer, mapped -> 0, or -1 said */
static int kms_buffers(struct kmsat *k, uint32_t n)
{
	uint32_t i;
	for (i = 0; i < n && i < KMS_BUFS; i++)
		k->prime[i] = -1;
	for (i = 0; i < n && i < KMS_BUFS; i++) {
		struct drm_mode_create_dumb cd = { k->height, k->width, 32, 0, 0, 0, 0 };
		struct drm_mode_fb_cmd2 fc;
		struct drm_mode_map_dumb md;
		if (kms_io(k, DRM_IOCTL_MODE_CREATE_DUMB, &cd) != 0)
			return kms_fail(k, "CREATE_DUMB");
		k->handle[i] = cd.handle;
		k->pitch = cd.pitch;
		k->size[i] = (size_t)cd.size;
		memset(&fc, 0, sizeof fc);
		fc.width = k->width;
		fc.height = k->height;
		fc.pixel_format = KMS_FOURCC;
		fc.handles[0] = cd.handle;
		fc.pitches[0] = cd.pitch;
		if (kms_io(k, DRM_IOCTL_MODE_ADDFB2, &fc) != 0)
			return kms_fail(k, "ADDFB2");
		k->fb[i] = fc.fb_id;
		memset(&md, 0, sizeof md);
		md.handle = cd.handle;
		if (kms_io(k, DRM_IOCTL_MODE_MAP_DUMB, &md) != 0)
			return kms_fail(k, "MAP_DUMB");
		k->map[i] = KMS_MMAP(NULL, k->size[i], PROT_READ | PROT_WRITE, MAP_SHARED, k->fd, (off_t)md.offset);
		if (k->map[i] == MAP_FAILED) {
			k->map[i] = NULL;
			return kms_fail(k, "the dumb buffer's map");
		}
		k->nbufs = i + 1;
	}
	return 0;
}

static void kms_dmabuf_free_slot(struct kmsat *k, uint32_t i)
{
	if (i >= KMS_GBUFS)
		return;
	if (k->g_fb[i]) {
		KMS_IOCTL(k->fd, DRM_IOCTL_MODE_RMFB, &k->g_fb[i]);
		k->g_fb[i] = 0;
	}
	if (k->g_handle[i]) {
		struct drm_gem_close gc = { k->g_handle[i], 0 };
		KMS_IOCTL(k->fd, DRM_IOCTL_GEM_CLOSE, &gc);
		k->g_handle[i] = 0;
	}
	k->g_w[i] = k->g_h[i] = k->g_busy[i] = 0;
	if (k->g_shown == (int)i)
		k->g_shown = -1;
	if (k->g_pending == (int)i)
		k->g_pending = -1;
}

/* the buffers, the blob and the fd let go (the fd closed) */
static void kms_free(struct kmsat *k)
{
	uint32_t i;
	if (k->n_dmabuf_shown + k->n_dmabuf_refused + k->n_pic_shown)
		fprintf(stderr, "window: %s: dma-bufs scanned out %llu (zero copy), refused %llu; dumb pictures %llu\n",
			k->who ? k->who : "kms", (unsigned long long)k->n_dmabuf_shown,
			(unsigned long long)k->n_dmabuf_refused, (unsigned long long)k->n_pic_shown);
	for (i = 0; i < KMS_GBUFS; i++)
		kms_dmabuf_free_slot(k, i);
	for (i = 0; i < KMS_BUFS; i++) {
		struct drm_mode_destroy_dumb dd = { k->handle[i] };
		if (k->map[i])
			KMS_MUNMAP(k->map[i], k->size[i]);
		if (k->prime[i] >= 0 && i < k->nbufs)
			close(k->prime[i]);
		if (k->fb[i])
			KMS_IOCTL(k->fd, DRM_IOCTL_MODE_RMFB, &k->fb[i]);
		if (k->handle[i])
			KMS_IOCTL(k->fd, DRM_IOCTL_MODE_DESTROY_DUMB, &dd);
	}
	if (k->mode_blob) {
		struct drm_mode_destroy_blob b = { k->mode_blob };
		KMS_IOCTL(k->fd, DRM_IOCTL_MODE_DESTROYPROPBLOB, &b);
	}
	if (k->fd >= 0)
		close(k->fd);
	memset(k, 0, sizeof *k);
	k->fd = -1;
	k->g_shown = k->g_pending = -1;
}

/* the next vblank's sequence event asked (one at a time): the stamps when no flip comes (a front buffer) */
static void kms_queue_vblank(struct kmsat *k)
{
	struct drm_crtc_queue_sequence q;
	if (k->seq_queued)
		return;
	memset(&q, 0, sizeof q);
	q.crtc_id = k->crtc;
	q.flags = DRM_CRTC_SEQUENCE_RELATIVE;
	q.sequence = 1;
	if (kms_io(k, DRM_IOCTL_CRTC_QUEUE_SEQUENCE, &q) == 0)
		k->seq_queued = 1;
}

/* the DRM events read, without a wait unless WAIT_MS -> the events read; each flip and sequence event a stamp */
static int kms_events(struct kmsat *k, int wait_ms)
{
	char buf[1024];
	struct pollfd p = { k->fd, POLLIN, 0 };
	ssize_t n, at;
	int got = 0;
	if (poll(&p, 1, wait_ms) <= 0)
		return 0;
	n = read(k->fd, buf, sizeof buf);
	for (at = 0; n > 0 && at + (ssize_t)sizeof(struct drm_event) <= n;) {
		struct drm_event *e = (struct drm_event *)(void *)(buf + at);
		if (e->length < sizeof *e)
			break;
		if (e->type == DRM_EVENT_FLIP_COMPLETE && e->length >= sizeof(struct drm_event_vblank)) {
			struct drm_event_vblank *v = (struct drm_event_vblank *)(void *)e;
			k->pending = 0;
			if (k->g_pending >= 0) {
				if (k->g_shown >= 0 && k->g_shown != k->g_pending)
					k->g_busy[k->g_shown] = 0;
				k->g_shown = k->g_pending;
				k->g_pending = -1;
			} else if (k->g_shown >= 0) {
				k->g_busy[k->g_shown] = 0;
				k->g_shown = -1;
			}
			k->stamp_ns = (uint64_t)v->tv_sec * 1000000000u + (uint64_t)v->tv_usec * 1000u;
			k->stamp_seq = v->sequence;
			k->flips++;
			got++;
		} else if (e->type == DRM_EVENT_CRTC_SEQUENCE && e->length >= sizeof(struct drm_event_crtc_sequence)) {
			struct drm_event_crtc_sequence *s = (struct drm_event_crtc_sequence *)(void *)e;
			k->seq_queued = 0;
			k->stamp_ns = (uint64_t)s->time_ns;
			k->stamp_seq = s->sequence;
			got++;
		}
		at += e->length;
	}
	return got;
}

/* one atomic commit showing framebuffer FB_ID of SRC_W x SRC_H scaled to the CRTC's mode, with acquire fence IN
   (-1 none; closed here) -> 0 with *OUT the release fence (or -1), or -1 said. A flip still pending: its event
   waited for (a frame at most), then the commit again */
static int kms_commit_fb(struct kmsat *k, uint32_t fb_id, uint32_t src_w, uint32_t src_h, int in, int *out)
{
	uint32_t objs[3], counts[3], props[20], n = 0, no = 0;
	uint64_t vals[20];
	int64_t fence = -1;
	struct drm_mode_atomic a;
	if (in >= 0 && !k->p_in_fence) {
		/* plane has no IN_FENCE_FD property: wait on the sync file before commit so scanout sees finished pixels */
		struct pollfd pf = { in, POLLIN, 0 };
		if (!k->said_nofence) {
			k->said_nofence = 1;
			fprintf(stderr, "window: %s: primary plane has no IN_FENCE_FD; waiting on acquire sync file before "
				"atomic commit\n", k->who);
		}
		poll(&pf, 1, 1000);
		close(in);
		in = -1;
	}
#define KMS_SET(p, v) do { if (p) { props[n] = (p); vals[n] = (uint64_t)(v); n++; counts[no - 1]++; } } while (0)
	objs[no] = k->plane, counts[no++] = 0;
	KMS_SET(k->p_fb, fb_id);
	KMS_SET(k->p_crtc_id, k->crtc);
	if (in >= 0)
		KMS_SET(k->p_in_fence, in);
	KMS_SET(k->p_src[0], 0);
	KMS_SET(k->p_src[1], 0);
	KMS_SET(k->p_src[2], (uint64_t)src_w << 16);
	KMS_SET(k->p_src[3], (uint64_t)src_h << 16);
	KMS_SET(k->p_dst[0], 0);
	KMS_SET(k->p_dst[1], 0);
	KMS_SET(k->p_dst[2], k->width);
	KMS_SET(k->p_dst[3], k->height);
	objs[no] = k->crtc, counts[no++] = 0;
	if (k->modeset) {
		KMS_SET(k->c_mode, k->mode_blob);
		KMS_SET(k->c_active, 1);
	}
	if (out)
		KMS_SET(k->c_out_fence, (uintptr_t)&fence);
	if (k->modeset) {
		objs[no] = k->conn, counts[no++] = 0;
		KMS_SET(k->k_crtc_id, k->crtc);
	}
#undef KMS_SET
	memset(&a, 0, sizeof a);
	a.flags = DRM_MODE_PAGE_FLIP_EVENT | DRM_MODE_ATOMIC_NONBLOCK | (k->modeset ? DRM_MODE_ATOMIC_ALLOW_MODESET : 0);
	a.count_objs = no;
	a.objs_ptr = (uint64_t)(uintptr_t)objs;
	a.count_props_ptr = (uint64_t)(uintptr_t)counts;
	a.props_ptr = (uint64_t)(uintptr_t)props;
	a.prop_values_ptr = (uint64_t)(uintptr_t)vals;
	while (KMS_IOCTL(k->fd, DRM_IOCTL_MODE_ATOMIC, &a) != 0) {
		if (errno != EBUSY || !k->pending || !kms_events(k, 50)) {
			if (in >= 0)
				close(in);
			return kms_fail(k, "the atomic commit");
		}
	}
	if (in >= 0)
		close(in);
	k->pending = 1;
	k->modeset = 0;
	if (out)
		*out = (int)fence;
	return 0;
}

/* one atomic commit showing dumb buffer B -> 0, or -1 said */
static int kms_commit(struct kmsat *k, uint32_t b, int in, int *out)
{
	return kms_commit_fb(k, k->fb[b], k->width, k->height, in, out);
}

/* a GPU host's dma-buf imported as framebuffer slot I (PRIME_FD_TO_HANDLE + ADDFB2) -> 0, or -1 said */
static int kms_dmabuf_import(struct kmsat *k, uint32_t i, int fd, uint32_t width, uint32_t height, uint32_t stride,
			     uint32_t offset, uint32_t fourcc, uint64_t modifier)
{
	struct drm_prime_handle ph;
	struct drm_mode_fb_cmd2 fc;
	if (k->fd < 0 || i >= KMS_GBUFS || fd < 0 || !width || !height || stride < width * 4) {
		fprintf(stderr, "window: %s: bad dma-buf import (slot %u, %ux%u, stride %u)\n",
			k->who ? k->who : "kms", i, width, height, stride);
		return -1;
	}
	if (modifier != 0 && !k->cap_modifiers) {
		fprintf(stderr, "window: %s: driver lacks DRM_CAP_ADDFB2_MODIFIERS for modifier %016llx\n",
			k->who, (unsigned long long)modifier);
		return -1;
	}
	kms_dmabuf_free_slot(k, i);
	memset(&ph, 0, sizeof ph);
	ph.fd = fd;
	if (kms_io(k, DRM_IOCTL_PRIME_FD_TO_HANDLE, &ph) != 0)
		return kms_fail(k, "PRIME_FD_TO_HANDLE");
	memset(&fc, 0, sizeof fc);
	fc.width = width;
	fc.height = height;
	fc.pixel_format = fourcc;
	fc.handles[0] = ph.handle;
	fc.pitches[0] = stride;
	fc.offsets[0] = offset;
	if (k->cap_modifiers) {
		fc.flags = DRM_MODE_FB_MODIFIERS;
		fc.modifier[0] = modifier;
	}
	if (kms_io(k, DRM_IOCTL_MODE_ADDFB2, &fc) != 0) {
		struct drm_gem_close gc = { ph.handle, 0 };
		KMS_IOCTL(k->fd, DRM_IOCTL_GEM_CLOSE, &gc);
		return kms_fail(k, "ADDFB2 (dma-buf)");
	}
	k->g_handle[i] = ph.handle;
	k->g_fb[i] = fc.fb_id;
	k->g_w[i] = width;
	k->g_h[i] = height;
	k->g_busy[i] = 0;
	return 0;
}

/* show imported dma-buf slot I with acquire fence IN (-1 none; closed here) -> 0, or -1 said */
static int kms_dmabuf_show(struct kmsat *k, uint32_t i, int in)
{
	if (k->fd < 0 || i >= KMS_GBUFS || !k->g_fb[i]) {
		if (in >= 0)
			close(in);
		k->n_dmabuf_refused++;
		return -1;
	}
	kms_events(k, 0);
	if (kms_commit_fb(k, k->g_fb[i], k->g_w[i], k->g_h[i], in, NULL) != 0) {
		k->n_dmabuf_refused++;
		return -1;
	}
	k->g_busy[i] = 1;
	k->g_pending = (int)i;
	k->n_dmabuf_shown++;
	return 0;
}

/* 1 when imported dma-buf slot I is free to write again, 0 when on screen or in a pending flip */
static int kms_dmabuf_idle(struct kmsat *k, uint32_t i)
{
	if (i >= KMS_GBUFS)
		return 1;
	if (k->g_busy[i])
		kms_events(k, 0);
	return !k->g_busy[i];
}
