/* linuxkms.c - self-hosted atomic KMS test for XSPE_WINDOW_HOST=linux_kms (winkms.c + kmsat.c), without a desktop
 * compositor or real DRM display device.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Intercepts open/access/ioctl/mmap/munmap in this TU to simulate a Linux atomic KMS driver backed by a POSIX pipe
 * for DRM flip and vblank sequence events. Exercises:
 *   - build-time host identity (CTIL_WIN_HOST_KMS, CTIL_WIN_PIC_BGRX, XR24)
 *   - refusal on missing DRM device
 *   - win_open with CTIL_WIN_OPEN_VULKAN (mode discovery, native DRM fd, zero dumb buffers allocated up front)
 *   - win_vk_surface refusal (no WSI)
 *   - win_dmabuf_import (PRIME_FD_TO_HANDLE + ADDFB2 with DRM_MODE_FB_MODIFIERS) and bad-argument refusal
 *   - win_dmabuf_show (DRM_IOCTL_MODE_ATOMIC with IN_FENCE_FD, ALLOW_MODESET on first commit, acquire fence closed)
 *   - flip completion events on the DRM fd -> win_pump updates win_vsync (UST, MSC) and win_dmabuf_idle
 *   - lazy dumb buffer creation on win_pic_begin / win_pic_show and win_scanout_get / win_scanout_show
 *   - win_close cleanup (RMFB, GEM_CLOSE, DESTROY_DUMB, DESTROYPROPBLOB)
 */
#define _GNU_SOURCE
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#include "window.h"

uint64_t CTIL_N(host_real_usec)(void) { return 1; }
static const char *t_drm_dev;
const char *CTIL_N(setting)(const char *name) { return !strcmp(name, "DRM_DEV") ? t_drm_dev : NULL; }

/* ---- simulated Linux atomic KMS device ---- */

enum {
	OBJ_CONN = 10,
	OBJ_ENC = 20,
	OBJ_CRTC = 30,
	OBJ_PLANE = 40,
	PROP_TYPE = 100,
	PROP_FB_ID = 101,
	PROP_CRTC_ID = 102,
	PROP_IN_FENCE = 103,
	PROP_SRC_X = 104,
	PROP_SRC_Y = 105,
	PROP_SRC_W = 106,
	PROP_SRC_H = 107,
	PROP_CRTC_X = 108,
	PROP_CRTC_Y = 109,
	PROP_CRTC_W = 110,
	PROP_CRTC_H = 111,
	PROP_MODE_ID = 120,
	PROP_ACTIVE = 121,
	PROP_OUT_FENCE = 122,
	PROP_K_CRTC_ID = 130
};

static struct {
	int pipe_rd, pipe_wr;
	uint32_t next_handle, next_fb, next_blob;
	uint32_t dumb_created, dumb_destroyed, prime_imports, prime_exports;
	uint32_t addfb_calls, addfb_modifiers, rmfb_calls, gem_closes, blob_created, blob_destroyed;
	uint32_t commits, last_flags, last_fb;
	int last_in_fence, commit_ebusy_once;
	uint32_t seq_queued;
	void *dumb_backing[8];
	size_t dumb_size[8];
} mock;

static int mock_access(const char *path, int mode)
{
	(void)mode;
	if (!strcmp(path, "/dev/dri/mock-card0"))
		return 0;
	errno = ENOENT;
	return -1;
}

static int mock_open(const char *path, int flags)
{
	int p[2];
	(void)flags;
	if (strcmp(path, "/dev/dri/mock-card0") != 0) {
		errno = ENOENT;
		return -1;
	}
	if (pipe(p) != 0)
		return -1;
	mock.pipe_rd = p[0];
	mock.pipe_wr = p[1];
	mock.next_handle = 1;
	mock.next_fb = 500;
	mock.next_blob = 900;
	return mock.pipe_rd;
}

static void *mock_mmap(void *addr, size_t len, int prot, int flags, int fd, off_t off)
{
	uint32_t k;
	(void)addr;
	(void)prot;
	(void)flags;
	(void)fd;
	k = (uint32_t)((uint64_t)off >> 24);
	if (k >= 8)
		return MAP_FAILED;
	mock.dumb_backing[k] = calloc(1, len);
	mock.dumb_size[k] = len;
	return mock.dumb_backing[k] ? mock.dumb_backing[k] : MAP_FAILED;
}

static int mock_munmap(void *addr, size_t len)
{
	uint32_t k;
	(void)len;
	for (k = 0; k < 8; k++)
		if (mock.dumb_backing[k] == addr) {
			free(addr);
			mock.dumb_backing[k] = NULL;
			return 0;
		}
	return 0;
}

static void mock_push_flip(uint32_t sec, uint32_t usec, uint32_t seq)
{
	struct drm_event_vblank ev;
	memset(&ev, 0, sizeof ev);
	ev.base.type = DRM_EVENT_FLIP_COMPLETE;
	ev.base.length = sizeof ev;
	ev.tv_sec = sec;
	ev.tv_usec = usec;
	ev.sequence = seq;
	if (write(mock.pipe_wr, &ev, sizeof ev) != (ssize_t)sizeof ev)
		abort();
}

static int mock_ioctl(int fd, unsigned long req, void *arg)
{
	if (fd != mock.pipe_rd) {
		errno = EBADF;
		return -1;
	}
	switch (req) {
	case DRM_IOCTL_SET_CLIENT_CAP:
		return 0;
	case DRM_IOCTL_GET_CAP: {
		struct drm_get_cap *c = arg;
		c->value = c->capability == DRM_CAP_ADDFB2_MODIFIERS ? 1 : 0;
		return 0;
	}
	case DRM_IOCTL_MODE_GETRESOURCES: {
		struct drm_mode_card_res *r = arg;
		if (r->count_connectors >= 1)
			((uint32_t *)(uintptr_t)r->connector_id_ptr)[0] = OBJ_CONN;
		if (r->count_crtcs >= 1)
			((uint32_t *)(uintptr_t)r->crtc_id_ptr)[0] = OBJ_CRTC;
		if (r->count_encoders >= 1)
			((uint32_t *)(uintptr_t)r->encoder_id_ptr)[0] = OBJ_ENC;
		r->count_connectors = r->count_crtcs = r->count_encoders = 1;
		return 0;
	}
	case DRM_IOCTL_MODE_GETCONNECTOR: {
		struct drm_mode_get_connector *c = arg;
		struct drm_mode_modeinfo *m = (struct drm_mode_modeinfo *)(uintptr_t)c->modes_ptr;
		if (c->connector_id != OBJ_CONN) {
			errno = ENOENT;
			return -1;
		}
		c->connection = 1;
		c->count_modes = 1;
		memset(m, 0, sizeof *m);
		m->hdisplay = 1920;
		m->vdisplay = 1080;
		m->htotal = 2200;
		m->vtotal = 1125;
		m->clock = 148500; /* 148.5 MHz / (2200 * 1125) = 60.000 Hz */
		m->type = DRM_MODE_TYPE_PREFERRED;
		c->count_encoders = 1;
		((uint32_t *)(uintptr_t)c->encoders_ptr)[0] = OBJ_ENC;
		return 0;
	}
	case DRM_IOCTL_MODE_GETENCODER: {
		struct drm_mode_get_encoder *e = arg;
		e->possible_crtcs = 1;
		return 0;
	}
	case DRM_IOCTL_MODE_GETPLANERESOURCES: {
		struct drm_mode_get_plane_res *pr = arg;
		pr->count_planes = 1;
		((uint32_t *)(uintptr_t)pr->plane_id_ptr)[0] = OBJ_PLANE;
		return 0;
	}
	case DRM_IOCTL_MODE_GETPLANE: {
		struct drm_mode_get_plane *gp = arg;
		gp->possible_crtcs = 1;
		return 0;
	}
	case DRM_IOCTL_MODE_OBJ_GETPROPERTIES: {
		struct drm_mode_obj_get_properties *gp = arg;
		uint32_t *ids = (uint32_t *)(uintptr_t)gp->props_ptr;
		uint64_t *vals = (uint64_t *)(uintptr_t)gp->prop_values_ptr;
		if (gp->obj_id == OBJ_PLANE) {
			static const uint32_t pids[] = {
				PROP_TYPE, PROP_FB_ID, PROP_CRTC_ID, PROP_IN_FENCE,
				PROP_SRC_X, PROP_SRC_Y, PROP_SRC_W, PROP_SRC_H,
				PROP_CRTC_X, PROP_CRTC_Y, PROP_CRTC_W, PROP_CRTC_H
			};
			uint32_t i, n = sizeof pids / sizeof pids[0];
			gp->count_props = n;
			for (i = 0; i < n; i++) {
				ids[i] = pids[i];
				vals[i] = pids[i] == PROP_TYPE ? 1 /* primary */ : 0;
			}
		} else if (gp->obj_id == OBJ_CRTC) {
			ids[0] = PROP_MODE_ID;
			ids[1] = PROP_ACTIVE;
			ids[2] = PROP_OUT_FENCE;
			vals[0] = vals[1] = vals[2] = 0;
			gp->count_props = 3;
		} else if (gp->obj_id == OBJ_CONN) {
			ids[0] = PROP_K_CRTC_ID;
			vals[0] = 0;
			gp->count_props = 1;
		} else {
			gp->count_props = 0;
		}
		return 0;
	}
	case DRM_IOCTL_MODE_GETPROPERTY: {
		struct drm_mode_get_property *p = arg;
		const char *nm = NULL;
		switch (p->prop_id) {
		case PROP_TYPE: nm = "type"; break;
		case PROP_FB_ID: nm = "FB_ID"; break;
		case PROP_CRTC_ID: nm = "CRTC_ID"; break;
		case PROP_IN_FENCE: nm = "IN_FENCE_FD"; break;
		case PROP_SRC_X: nm = "SRC_X"; break;
		case PROP_SRC_Y: nm = "SRC_Y"; break;
		case PROP_SRC_W: nm = "SRC_W"; break;
		case PROP_SRC_H: nm = "SRC_H"; break;
		case PROP_CRTC_X: nm = "CRTC_X"; break;
		case PROP_CRTC_Y: nm = "CRTC_Y"; break;
		case PROP_CRTC_W: nm = "CRTC_W"; break;
		case PROP_CRTC_H: nm = "CRTC_H"; break;
		case PROP_MODE_ID: nm = "MODE_ID"; break;
		case PROP_ACTIVE: nm = "ACTIVE"; break;
		case PROP_OUT_FENCE: nm = "OUT_FENCE_PTR"; break;
		case PROP_K_CRTC_ID: nm = "CRTC_ID"; break;
		default: errno = ENOENT; return -1;
		}
		strncpy(p->name, nm, sizeof p->name - 1);
		return 0;
	}
	case DRM_IOCTL_MODE_CREATEPROPBLOB: {
		struct drm_mode_create_blob *b = arg;
		b->blob_id = mock.next_blob++;
		mock.blob_created++;
		return 0;
	}
	case DRM_IOCTL_MODE_DESTROYPROPBLOB:
		mock.blob_destroyed++;
		return 0;
	case DRM_IOCTL_MODE_CREATE_DUMB: {
		struct drm_mode_create_dumb *cd = arg;
		cd->handle = mock.next_handle++;
		cd->pitch = cd->width * 4;
		cd->size = (uint64_t)cd->pitch * cd->height;
		mock.dumb_created++;
		return 0;
	}
	case DRM_IOCTL_MODE_MAP_DUMB: {
		struct drm_mode_map_dumb *md = arg;
		md->offset = (uint64_t)(md->handle % 8) << 24;
		return 0;
	}
	case DRM_IOCTL_MODE_DESTROY_DUMB:
		mock.dumb_destroyed++;
		return 0;
	case DRM_IOCTL_PRIME_FD_TO_HANDLE: {
		struct drm_prime_handle *ph = arg;
		if (ph->fd < 0) {
			errno = EBADF;
			return -1;
		}
		ph->handle = mock.next_handle++;
		mock.prime_imports++;
		return 0;
	}
	case DRM_IOCTL_PRIME_HANDLE_TO_FD: {
		struct drm_prime_handle *ph = arg;
		int p[2];
		if (pipe(p) != 0)
			return -1;
		close(p[1]);
		ph->fd = p[0];
		mock.prime_exports++;
		return 0;
	}
	case DRM_IOCTL_MODE_ADDFB2: {
		struct drm_mode_fb_cmd2 *fc = arg;
		fc->fb_id = mock.next_fb++;
		mock.addfb_calls++;
		if (fc->flags & DRM_MODE_FB_MODIFIERS)
			mock.addfb_modifiers++;
		return 0;
	}
	case DRM_IOCTL_MODE_RMFB:
		mock.rmfb_calls++;
		return 0;
	case DRM_IOCTL_GEM_CLOSE:
		mock.gem_closes++;
		return 0;
	case DRM_IOCTL_CRTC_QUEUE_SEQUENCE:
		mock.seq_queued++;
		return 0;
	case DRM_IOCTL_MODE_ATOMIC: {
		struct drm_mode_atomic *a = arg;
		uint32_t *props = (uint32_t *)(uintptr_t)a->props_ptr;
		uint64_t *vals = (uint64_t *)(uintptr_t)a->prop_values_ptr;
		uint32_t *counts = (uint32_t *)(uintptr_t)a->count_props_ptr;
		uint32_t total = 0, i;
		if (mock.commit_ebusy_once) {
			mock.commit_ebusy_once = 0;
			mock_push_flip(100, 33333, 2);
			errno = EBUSY;
			return -1;
		}
		mock.last_flags = a->flags;
		mock.last_fb = 0;
		mock.last_in_fence = -1;
		for (i = 0; i < a->count_objs; i++)
			total += counts[i];
		for (i = 0; i < total; i++) {
			if (props[i] == PROP_FB_ID)
				mock.last_fb = (uint32_t)vals[i];
			else if (props[i] == PROP_IN_FENCE)
				mock.last_in_fence = (int)vals[i];
			else if (props[i] == PROP_OUT_FENCE && vals[i]) {
				int p[2];
				if (pipe(p) == 0) {
					close(p[1]);
					*(int64_t *)(uintptr_t)vals[i] = p[0];
				}
			}
		}
		mock.commits++;
		return 0;
	}
	default:
		errno = ENOTTY;
		return -1;
	}
}

#define KMS_IOCTL mock_ioctl
#define KMS_OPEN mock_open
#define KMS_ACCESS mock_access
#define KMS_MMAP mock_mmap
#define KMS_MUNMAP mock_munmap
#include "winkms.c"

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fprintf(stderr, "FAIL %s:%d: ", __FILE__, __LINE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); fails++; } } while (0)

int main(void)
{
	int dmabuf_pipe[2], fence_pipe[2], scan_fd = -1, rel_fd = -1;
	uint32_t stride = 0, offset = 0, *pic;
	uint64_t mod = 0, sz = 0;
#ifndef CTIL_WINDOW_NO_VULKAN
	VkSurfaceKHR surf = VK_NULL_HANDLE;
	uint32_t ext_n = 99;
#endif

	/* 1. Build-time constants */
	CHECK(CTIL_WIN_HOST == CTIL_WIN_HOST_KMS, "CTIL_WIN_HOST=%d, want %d", CTIL_WIN_HOST, CTIL_WIN_HOST_KMS);
	CHECK(CTIL_WIN_SYSTEM == 1, "CTIL_WIN_SYSTEM=%d", CTIL_WIN_SYSTEM);
	CHECK(CTIL_WIN_PIC_BGRX == 1, "CTIL_WIN_PIC_BGRX=%d", CTIL_WIN_PIC_BGRX);
	CHECK(KMS_FOURCC == 0x34325258u, "KMS_FOURCC=%08x, want XR24", KMS_FOURCC);

	/* 2. Refusal on missing DRM device */
	t_drm_dev = "/dev/dri/no-such-card";
	CHECK(CTIL_N(win_available)() == 0, "missing card reported available");
	CHECK(CTIL_N(win_open)(0, 1280, 720, CTIL_WIN_OPEN_VULKAN) == -1, "missing card opened");

	/* 3. Open for Vulkan: zero dumb buffers allocated up front, display state populated */
	t_drm_dev = "/dev/dri/mock-card0";
	CHECK(CTIL_N(win_available)() == 1, "mock card not available");
	CHECK(CTIL_N(win_open)(0, 1280, 720, CTIL_WIN_OPEN_VULKAN) == 0, "win_open(VULKAN) failed");
	CHECK(mock.dumb_created == 0, "dumb buffers allocated on CTIL_WIN_OPEN_VULKAN (%u)", mock.dumb_created);
	CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_HOST) == CTIL_WIN_HOST_KMS, "host kind");
	CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_OPEN, "OPEN flag");
	CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (1920u | 1080u << 16), "pixels %08x",
	      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
	CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_REFRESH) == 60000, "refresh %u",
	      CTIL_N(host_win_get)(0, CTIL_WIN_GET_REFRESH));
	CHECK(CTIL_N(win_display_now)() == (1920u | 1080u << 16), "display %08x", CTIL_N(win_display_now)());
	CHECK(CTIL_N(win_native)(0, CTIL_WIN_NATIVE_FD) == (void *)(intptr_t)(mock.pipe_rd + 1), "native fd");

#ifndef CTIL_WINDOW_NO_VULKAN
	/* 4. No WSI surface */
	CHECK(CTIL_N(win_vk_extensions)(&ext_n) == NULL && ext_n == 0, "win_vk_extensions");
	CHECK(CTIL_N(win_vk_surface)(0, VK_NULL_HANDLE, &surf) == -1, "win_vk_surface not refused");
#endif

	/* 5. Zero-copy dma-buf import (PRIME_FD_TO_HANDLE + ADDFB2 with modifiers) */
	CHECK(pipe(dmabuf_pipe) == 0, "dmabuf pipe");
	CHECK(CTIL_N(win_dmabuf_import)(0, 0, dmabuf_pipe[0], 1920, 1080, 100, 0, KMS_FOURCC, 0) == -1,
	      "short stride accepted");
	CHECK(CTIL_N(win_dmabuf_import)(0, 0, dmabuf_pipe[0], 1920, 1080, 1920 * 4, 0, KMS_FOURCC, 0) == 0,
	      "import slot 0");
	CHECK(CTIL_N(win_dmabuf_import)(0, 1, dmabuf_pipe[0], 1920, 1080, 1920 * 4, 0, KMS_FOURCC, 0) == 0,
	      "import slot 1");
	CHECK(mock.prime_imports == 2 && mock.addfb_calls == 2 && mock.addfb_modifiers == 2,
	      "imports=%u addfb=%u mods=%u", mock.prime_imports, mock.addfb_calls, mock.addfb_modifiers);
	CHECK(CTIL_N(win_dmabuf_idle)(0, 0) == 1 && CTIL_N(win_dmabuf_idle)(0, 1) == 1, "imported slots idle");

	/* 6. First show: modeset + IN_FENCE_FD latched + fence fd closed */
	CHECK(pipe(fence_pipe) == 0, "fence pipe 0");
	CHECK(CTIL_N(win_dmabuf_show)(0, 0, fence_pipe[0]) == 0, "show slot 0");
	CHECK(mock.commits == 1, "commits=%u", mock.commits);
	CHECK((mock.last_flags & DRM_MODE_ATOMIC_ALLOW_MODESET) != 0, "first commit missing ALLOW_MODESET");
	CHECK((mock.last_flags & (DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT)) ==
	      (DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT), "missing NONBLOCK|PAGE_FLIP_EVENT");
	CHECK(mock.last_in_fence == fence_pipe[0], "IN_FENCE_FD=%d, want %d", mock.last_in_fence, fence_pipe[0]);
	CHECK(fcntl(fence_pipe[0], F_GETFD) == -1 && errno == EBADF, "acquire fence fd was not closed");
	close(fence_pipe[1]);
	CHECK(CTIL_N(win_dmabuf_idle)(0, 0) == 0, "slot 0 should be busy");

	/* Flip complete event advances vsync stamp & keeps slot 0 as currently shown */
	mock_push_flip(100, 16667, 1);
	CTIL_N(host_win_pump)();
	CHECK(CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_MSC) == 1, "MSC=%llu",
	      (unsigned long long)CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_MSC));
	CHECK(CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_VSYNC) == 100016667000ull, "UST=%llu",
	      (unsigned long long)CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_VSYNC));
	CHECK(CTIL_N(win_dmabuf_idle)(0, 0) == 0, "slot 0 still on screen until replaced");

	/* 7. Second show on slot 1 with simulated EBUSY -> drains flip & succeeds without ALLOW_MODESET */
	mock.commit_ebusy_once = 1;
	wk.km.pending = 1;
	CHECK(CTIL_N(win_dmabuf_show)(0, 1, -1) == 0, "show slot 1");
	CHECK((mock.last_flags & DRM_MODE_ATOMIC_ALLOW_MODESET) == 0, "second commit had ALLOW_MODESET");
	mock_push_flip(100, 50000, 3);
	CTIL_N(host_win_pump)();
	CHECK(CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_MSC) == 3, "MSC=%llu",
	      (unsigned long long)CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_MSC));
	CHECK(CTIL_N(win_dmabuf_idle)(0, 0) == 1, "slot 0 not freed after slot 1 flipped");
	CHECK(CTIL_N(win_dmabuf_idle)(0, 1) == 0, "slot 1 should now be on screen");

	/* 8. Lazy dumb buffers on win_pic_begin / win_pic_show and win_scanout_get / win_scanout_show */
	pic = CTIL_N(win_pic_begin)(0, 1920, 1080);
	CHECK(pic != NULL && mock.dumb_created == 3, "lazy dumb buffers: pic=%p created=%u", (void *)pic,
	      mock.dumb_created);
	CHECK(CTIL_N(win_pic_show)(0, 1920, 1080) == 0, "win_pic_show");
	mock_push_flip(100, 66667, 4);
	CTIL_N(host_win_pump)();
	CHECK(CTIL_N(win_dmabuf_idle)(0, 1) == 1, "slot 1 not freed after dumb pic flipped");

	CHECK(CTIL_N(win_scanout_get)(0, 0, 1920, 1080, KMS_FOURCC, &scan_fd, &stride, &offset, &mod, &sz) == 0,
	      "win_scanout_get");
	CHECK(scan_fd >= 0 && stride == 1920 * 4 && sz == (uint64_t)1920 * 1080 * 4 && mod == 0,
	      "scanout fd=%d stride=%u sz=%llu mod=%llu", scan_fd, stride, (unsigned long long)sz,
	      (unsigned long long)mod);
	rel_fd = CTIL_N(win_scanout_show)(0, 0, -1);
	CHECK(rel_fd >= 0, "win_scanout_show release fence=%d", rel_fd);
	if (rel_fd >= 0)
		close(rel_fd);

	/* 9. Close frees imported FBs, GEM handles, dumb buffers and mode blob */
	CTIL_N(win_close)(0);
	close(mock.pipe_wr);
	close(dmabuf_pipe[0]);
	close(dmabuf_pipe[1]);
	CHECK(mock.rmfb_calls == 5, "rmfb=%u (2 imported + 3 dumb)", mock.rmfb_calls);
	CHECK(mock.gem_closes == 2, "gem_closes=%u", mock.gem_closes);
	CHECK(mock.dumb_destroyed == 3, "dumb_destroyed=%u", mock.dumb_destroyed);
	CHECK(mock.blob_destroyed == mock.blob_created && mock.blob_created == 1, "blobs %u/%u",
	      mock.blob_destroyed, mock.blob_created);

	printf("linux_kms: %s\n", fails ? "FAILED" : "PASS");
	return fails != 0;
}
