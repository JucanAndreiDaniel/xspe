/* wayland.c - the wayland_raw window back end (winwlraw.c), and wayland_lease (winlease.c), against a Wayland server of the test's own
 * (tests/window/wayland.cmake): never the session's compositor.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The server is a child process on one end of a socketpair; the back end gets the other end as WAYLAND_SOCKET, so
 * no socket path is looked up and WAYLAND_DISPLAY is not read. The server speaks the protocol's server side for
 * what the back end binds ([WAYLAND] wayland.xml, [XDGSHELL], [PRESTIME], [VIEWPORTER]), and checks each request
 * as a compositor would: a buffer committed before the configure is acknowledged is a protocol error, a buffer's
 * pixels are read from the pool's memfd. It answers each commit with the previous buffer's release and a
 * presentation feedback (presented, CLOCK_MONOTONIC).
 *
 * What it checks:
 *   open        OPEN, the size asked, FOCUS (activated), the display's size and refresh from wl_output's mode
 *   ping        an xdg_wm_base.ping answered by its pong
 *   picture     two pictures of 320x240 committed: the server reads the test's pattern back, XRGB8888
 *   vsync       the presented feedback's stamp and sequence in the state (UST, MSC)
 *   fit         a logical 400x300 wanted -> the window at 400x300; a picture of 320x240 scaled to it by the
 *               viewport (the server sees the destination)
 *   full screen wanted -> set_fullscreen; the server's configure of 1920x1080 with the fullscreen state -> MODE
 *               and the size; windowed -> unset_fullscreen, the size before
 *   title       the title given to set_title
 *   close       the server's xdg_toplevel.close -> CLOSE, with its stamp
 *   refusals    a server with no xdg_wm_base: no window (win_available 0, said); a dma-buf refused, said
 *   two windows (CTIL_WIN_N 2, window_wayland_raw_mux) two toplevels on the one connection: each its size,
 *               FOCUS, pictures (window 1's pattern apart), presentation stamps and title; window 1's close sets
 *               CLOSE on it alone; window 0 shown again after window 1 is gone; a dma-buf refused
 * Exit 0 when the back end's checks and the server's pass.
 */
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE 1
#endif
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <linux/dma-buf.h>
#include <linux/udmabuf.h>
#include <drm/drm.h>
#define T_LINUX 1
#else
#define T_LINUX 0
#endif

#include "window.h"
#include "hostframe.h"
#ifdef CTIL_WLRAW_INPUT
#include "hid.h"
#endif

#ifndef WL_TEST_MODE
/* 0 the run's ways; 1 a build of the floor's ways; 2 a build that baked dma-buf pictures; 3 tools/wlprobe; 4 the
   server of a program given (dispmem.lisp, lowered); 5 wayland_lease; 6 wl_seat/wl_keyboard/wl_pointer input */
#define WL_TEST_MODE 0
#endif

/* the platform's clock (unix.c's): window.c's none back end reads it */
uint64_t CTIL_N(host_real_usec)(void) { return 1; }
/* the settings a kit's platform keeps (common/setting.h): the lease cases' --wl-lease */
static const char *t_wl_lease;
const char *CTIL_N(setting)(const char *name) { return !strcmp(name, "WL_LEASE") ? t_wl_lease : NULL; }
/* the frame table's aim (framewait.h's): the test sets the vblank a commit is timed for */
static uint64_t t_aimed;
uint64_t CTIL_N(frame_aimed)(void) { return t_aimed; }

static int failed;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); \
	printf("\n"); fflush(stdout); failed++; } } while (0)

static uint64_t now_ns(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (uint64_t)t.tv_sec * 1000000000u + (uint64_t)t.tv_nsec;
}

static void sleep_ms(int ms)
{
	struct timespec t = { 0, ms * 1000000L };
	nanosleep(&t, NULL);
}

static uint32_t pattern(uint32_t x, uint32_t y, uint32_t k)
{
	/* the description's R-low pixel */
	return ((x * 7 + k * 40) & 0xFF) | ((y * 5) & 0xFF) << 8 | ((x ^ y) & 0xFF) << 16 | 0xFF000000u;
}

/* ======================================== the server ======================================== */

enum { T_NONE, T_DISPLAY, T_REGISTRY, T_CALLBACK, T_COMPOSITOR, T_SHM, T_WM, T_OUTPUT, T_PRESENTATION,
       T_VIEWPORTER, T_SURFACE, T_XSURFACE, T_TOPLEVEL, T_POOL, T_BUFFER, T_FEEDBACK, T_VIEWPORT,
       T_DMABUF, T_PARAMS, T_DFEEDBACK, T_TEARMGR, T_TEAR, T_FIFOMGR, T_FIFO, T_TIMEMGR, T_TIMER, T_SYNCMGR,
       T_SYNCSURF, T_TIMELINE, T_LEASEDEV, T_LREQ, T_LEASE, T_SEAT, T_KEYBOARD, T_POINTER };
/* the globals a case's server gives beyond the core ones, and its rules */
enum { H_DMA = 1, H_TEAR = 2, H_FIFO = 4, H_TIME = 8, H_SYNC = 16, H_PITCH256 = 32, H_LEASE = 64 };
#define XR24 0x34325258u
#define BX24 0x34325842u   /* DRM_FORMAT_BGRX8888: X R G B in memory, the PS3's X8R8G8B8 [DRMFOURCC] */
enum { OBJS = 4096 };
static uint8_t type[OBJS];
/* a pool's memory and size; a buffer's pool, offset, size, stride, format */
static void *pool_mem[OBJS];
static uint32_t pool_size[OBJS];
static uint32_t buf_pool[OBJS], buf_off[OBJS], buf_w[OBJS], buf_h[OBJS], buf_stride[OBJS], buf_fmt[OBJS];

static int sfd, s_fail, s_fds[64], s_nfds;
static int with_wm = 1;
/* the case: 0 one window's, 1 the multiplexer's (two windows), 2 the direct ways (every protocol), 3 the implicit
   latch (no syncobj), 4 a build of the floor's ways, 5 a build that baked dma-buf pictures */
static int s_case, s_mux;
static uint32_t s_bound;                /* the globals bound, a bit each (their names) */
static uint32_t s_wm_ver;               /* version client bound xdg_wm_base at */
static int s_has;                       /* the case's globals and rules (H_*) */
static int s_out_fd = -1;               /* an fd sent with the next flush (the format table) */
static int s_rfd = -1;                  /* the server's render node, for the syncobj timeline (-1 none) */
static uint64_t s_rdev;                 /* its dev_t: the feedback's main device */
/* a dma-buf's params: the fd, the plane's offset and stride, the modifier; a dma-buf buffer: its pixels mapped */
static int prm_fd[4096];
static uint32_t prm_off[4096], prm_stride[4096], prm_mod_hi[4096], prm_mod_lo[4096];
static const uint8_t *buf_base[4096];
static uint8_t buf_dma[4096];
static uint32_t s_dma_pics, s_shm_pics, s_gpu_pics, s_probe_created, s_probe_failed, s_srv_id = 0xFF000000u;
static uint32_t s_next_id = 2;          /* client new_id must arrive sequentially with no gaps (libwayland wl_map) */
static uint32_t s_hint, s_hints, s_set_barrier, s_wait_barrier, s_barrier_commits, s_stamped;
static uint64_t s_stamp_ns;
static uint32_t s_tl_handle, s_acq_set, s_latched;
/* the lease device (cases 8 to 11): its two connectors (DP-8 and DP-9, ids 81 and 92), the connector the client
   asked for, the submits, the lease fds sent, the leases destroyed, the server's objects destroyed */
#ifndef HOSTISA_WAYLAND_LEASE_DISPLAY
#define HOSTISA_WAYLAND_LEASE_DISPLAY 0   /* the build's `display' way (wayland_lease.lisp): 0 the run's */
#endif
static uint32_t s_conn[2], s_lease_conn, s_lease_submits, s_lease_fds, s_lease_destroyed, s_srv_destroys;
static uint32_t s_seat, s_keyboard, s_pointer, s_seat_rel, s_kb_rel, s_ptr_rel, s_cursor_hidden;
static uint32_t s_guest_k[4096], s_guest_pics, s_resampled;   /* display buffers of guest memory (case 7) */
static uint64_t s_acq, s_rel;
/* the windows, in the order of their surfaces: SW at most */
enum { SW = 2 };
static uint32_t s_nwin;
static uint32_t s_serial = 100, s_conf_serial[SW], s_acked[SW], s_ping = 0, s_pong;
static uint32_t s_toplevel[SW], s_xsurface[SW], s_surface[SW], s_viewport[SW], s_attached[SW], s_shown[SW];
static uint32_t s_feedback[SW], s_commits, s_pictures[SW];
static uint32_t s_dest_w[SW], s_dest_h[SW], s_fullscreen_asked, s_unfullscreen_asked;
static char s_title[SW][64];
static uint8_t s_out[65536];
static uint32_t s_out_n;

#define SFAIL(...) do { fprintf(stderr, "server: FAIL: "); fprintf(stderr, __VA_ARGS__); fprintf(stderr, "\n"); \
	s_fail++; } while (0)

static uint32_t *ev(uint32_t id, uint32_t op, uint32_t words)
{
	uint32_t *q = (uint32_t *)(void *)(s_out + s_out_n);
	q[0] = id;
	q[1] = (8 + 4 * words) << 16 | op;
	memset(q + 2, 0, 4 * words);
	s_out_n += 8 + 4 * words;
	return q + 2;
}

static uint32_t str_words(const char *s) { return 1 + (uint32_t)(strlen(s) + 1 + 3) / 4; }
static uint32_t *put_str(uint32_t *q, const char *s)
{
	uint32_t n = (uint32_t)strlen(s) + 1;
	q[0] = n;
	memcpy(q + 1, s, n);
	return q + 1 + (n + 3) / 4;
}

static void s_flush(void)
{
	uint32_t at = 0;
	while (at < s_out_n) {
		struct iovec v = { s_out + at, s_out_n - at };
		struct msghdr m;
		union {
			char b[CMSG_SPACE(sizeof(int))];
			struct cmsghdr align;
		} c;
		ssize_t r;
		memset(&m, 0, sizeof m);
		m.msg_iov = &v;
		m.msg_iovlen = 1;
		if (s_out_fd >= 0 && at == 0) {
			struct cmsghdr *h;
			memset(&c, 0, sizeof c);
			m.msg_control = c.b;
			m.msg_controllen = sizeof c.b;
			h = CMSG_FIRSTHDR(&m);
			h->cmsg_level = SOL_SOCKET;
			h->cmsg_type = SCM_RIGHTS;
			h->cmsg_len = CMSG_LEN(sizeof(int));
			memcpy(CMSG_DATA(h), &s_out_fd, sizeof(int));
		}
		r = sendmsg(sfd, &m, MSG_NOSIGNAL);
		if (r <= 0)
			break;
		if (at == 0 && s_out_fd >= 0) {
			close(s_out_fd);
			s_out_fd = -1;
		}
		at += (uint32_t)r;
	}
	s_out_n = 0;
}

/* the next fd the client sent (in order), or -1 */
static int s_take_fd(void)
{
	int fd;
	if (!s_nfds)
		return -1;
	fd = s_fds[0];
	memmove(s_fds, s_fds + 1, sizeof(int) * (size_t)--s_nfds);
	return fd;
}

/* an array argument of BYTES bytes at Q -> the words after it */
static uint32_t *put_array(uint32_t *q, const void *b, uint32_t bytes)
{
	q[0] = bytes;
	memcpy(q + 1, b, bytes);
	return q + 1 + (bytes + 3) / 4;
}

/* the window of object ID (its surface, xdg_surface, toplevel or viewport), or SW */
static uint32_t win_of(uint32_t id)
{
	uint32_t k;
	for (k = 0; k < s_nwin; k++)
		if (id && (id == s_surface[k] || id == s_xsurface[k] || id == s_toplevel[k] || id == s_viewport[k]))
			return k;
	return SW;
}

static void global(uint32_t reg, uint32_t name, const char *iface, uint32_t ver)
{
	uint32_t *q = ev(reg, 0, 1 + str_words(iface) + 1);
	q[0] = name;
	q = put_str(q + 1, iface);
	q[0] = ver;
}

/* window I's toplevel configure: W x H, the states (a bit each), then its xdg_surface's with a new serial */
static void configure(uint32_t i, uint32_t w, uint32_t h, uint32_t states)
{
	uint32_t n = 0, k, *q, st[8];
	for (k = 0; k < 32; k++)
		if (states & 1u << k)
			st[n++] = k;
	q = ev(s_toplevel[i], 0, 3 + n);
	q[0] = w;
	q[1] = h;
	q[2] = 4 * n;
	memcpy(q + 3, st, 4 * n);
	s_conf_serial[i] = ++s_serial;
	ev(s_xsurface[i], 0, 1)[0] = s_conf_serial[i];
}

static void s_new(uint32_t id, uint8_t t)
{
	if (id >= OBJS || type[id]) {
		SFAIL("new id %u not new", id);
		return;
	}
	if (id != s_next_id) {
		SFAIL("new id %u out of order (want %u)", id, s_next_id);
		if (id > s_next_id)
			s_next_id = id + 1;
	} else {
		s_next_id++;
	}
	type[id] = t;
}

/* a picture of window I: the pattern of its count, window 1's apart from window 0's (16 on) */
static void check_picture(uint32_t i, uint32_t b)
{
	uint32_t p = buf_pool[b], x, y, bad = 0;
	const uint8_t *m;
	if (buf_dma[b]) {
		/* a dma-buf: read through our own mapping of it, the client's pages (no copy of theirs) */
		if (!buf_base[b] || (buf_fmt[b] != XR24 && buf_fmt[b] != BX24)) {
			SFAIL("dma-buf %u: not mapped, or not XR24 (%08x)", b, buf_fmt[b]);
			return;
		}
		m = buf_base[b];
	} else {
		if (!pool_mem[p] || buf_off[b] + (uint64_t)buf_stride[b] * buf_h[b] > pool_size[p] || buf_fmt[b] != 1) {
			SFAIL("buffer %u: out of its pool, or not XRGB8888 (%u)", b, buf_fmt[b]);
			return;
		}
		m = (const uint8_t *)pool_mem[p] + buf_off[b];
	}
	if (buf_fmt[b] == BX24) {
		/* a display buffer of guest memory (dispmem.lisp): pixel (x, y) the bytes 0, x+K, y, x^y; K from pixel 0 */
		uint32_t k0 = m[1];
		for (y = 0; y < buf_h[b]; y++)
			for (x = 0; x < buf_w[b]; x++) {
				const uint8_t *q = m + (size_t)y * buf_stride[b] + 4 * x;
				if (q[1] != ((x + k0) & 255) || q[2] != (y & 255) || q[3] != ((x ^ y) & 255))
					bad++;
			}
		if (bad)
			SFAIL("display buffer %u: %u pixels not its pattern", b, bad);
		/* the same buffer with other pixels: the compositor's import samples the guest's pages */
		if (s_guest_k[b] && s_guest_k[b] != k0 + 1)
			s_resampled++;
		s_guest_k[b] = k0 + 1;
		s_guest_pics++;
		return;
	}
	if (buf_w[b] == 64 && buf_h[b] == 64) {
		/* the GPU's buffer of the test (64 x 64): the pattern of 99, not a picture of the window's count */
		for (y = 0; y < 64; y++)
			for (x = 0; x < 64; x++) {
				uint32_t c = pattern(x, y, 99), got;
				memcpy(&got, m + (size_t)y * buf_stride[b] + 4 * x, 4);
				if ((got & 0xFFFFFF) != ((c & 0xFF) << 16 | (c & 0xFF00) | (c >> 16 & 0xFF)))
					bad++;
			}
		if (bad)
			SFAIL("the GPU's dma-buf: %u pixels not its pattern", bad);
		s_gpu_pics++;
		return;
	}
	if (buf_dma[b])
		s_dma_pics++;
	else
		s_shm_pics++;
	for (y = 0; y < buf_h[b]; y++)
		for (x = 0; x < buf_w[b]; x++) {
			uint32_t c = pattern(x, y, s_pictures[i] + 16 * i), got;
			memcpy(&got, m + (size_t)y * buf_stride[b] + 4 * x, 4);
			/* XRGB8888 in the host's order: B G R X bytes; X ignored */
			if ((got & 0xFFFFFF) != ((c & 0xFF) << 16 | (c & 0xFF00) | (c >> 16 & 0xFF)))
				bad++;
		}
	if (bad)
		SFAIL("window %u, picture %u (%ux%u): %u pixels not the pattern", i, s_pictures[i], buf_w[b], buf_h[b],
		      bad);
	s_pictures[i]++;
}

/* the default feedback: a format table of three entries (XR24, AR24 and BX24, LINEAR) as a memfd, the main device
   (the server's render node, or 0), one tranche of all, scanout */
static void feedback(uint32_t id)
{
	uint8_t tab[48];
	uint32_t f[3] = { XR24, 0x34325241u, BX24 }, k, *q;
	uint16_t idx[3] = { 0, 1, 2 };
	uint64_t z = 0;
	int fd = -1;
	memset(tab, 0, sizeof tab);
	for (k = 0; k < 3; k++)
		memcpy(tab + 16 * k, &f[k], 4);
#if T_LINUX && defined(SYS_memfd_create)
	fd = (int)syscall(SYS_memfd_create, "fmt", 1u);
#endif
	if (fd < 0 || write(fd, tab, sizeof tab) != (ssize_t)sizeof tab) {
		SFAIL("no format table");
		return;
	}
	s_out_fd = fd;
	ev(id, 1, 1)[0] = sizeof tab;                   /* format_table: the fd out of band, its size */
	q = ev(id, 2, 3);                               /* main_device */
	put_array(q, &s_rdev, 8);
	q = ev(id, 4, 3);                               /* tranche_target_device */
	put_array(q, s_rdev ? &s_rdev : &z, 8);
	q = ev(id, 5, 3);                               /* tranche_formats: indices 0, 1 and 2 */
	put_array(q, idx, 6);
	ev(id, 6, 1)[0] = 1;                            /* tranche_flags: scanout */
	ev(id, 3, 0);                                   /* tranche_done */
	ev(id, 0, 0);                                   /* done */
}

/* a commit with syncobj points: the acquire point signalled (no wait here), the release point signalled */
static void sync_commit(void)
{
#if T_LINUX
	struct drm_syncobj_timeline_array a;
	uint64_t v = 0;
	memset(&a, 0, sizeof a);
	a.handles = (uint64_t)(uintptr_t)&s_tl_handle;
	a.points = (uint64_t)(uintptr_t)&v;
	a.count_handles = 1;
	if (ioctl(s_rfd, DRM_IOCTL_SYNCOBJ_QUERY, &a) || v < s_acq) {
		SFAIL("a commit's acquire point %llu not signalled (the timeline at %llu)", (unsigned long long)s_acq,
		      (unsigned long long)v);
		return;
	}
	s_latched++;
	a.points = (uint64_t)(uintptr_t)&s_rel;
	if (ioctl(s_rfd, DRM_IOCTL_SYNCOBJ_TIMELINE_SIGNAL, &a))
		SFAIL("the release point %llu not signalled", (unsigned long long)s_rel);
#endif
}

static void request(uint32_t id, uint32_t op, const uint32_t *p, uint32_t words)
{
	uint8_t t = id < OBJS ? type[id] : 0;
	if (id >= 0xFF000000u) {
		/* a buffer of the server's ids (params.create's): its destroy */
		if (op != 0)
			SFAIL("request %u on the server's buffer %u", op, id);
		s_srv_destroys++;
		return;
	}
	switch (t) {
	case T_DISPLAY:
		if (op == 0) {                                  /* sync */
			s_new(p[0], T_CALLBACK);
			ev(p[0], 0, 1)[0] = s_serial;
			ev(1, 1, 1)[0] = p[0];                  /* delete_id */
			type[p[0]] = 0;
		} else if (op == 1) {                           /* get_registry */
			s_new(p[0], T_REGISTRY);
			global(p[0], 1, "wl_compositor", 6);
			global(p[0], 2, "wl_shm", 2);
			if (with_wm)
				global(p[0], 3, "xdg_wm_base", 6);
			global(p[0], 4, "wl_output", 4);
			global(p[0], 5, "wp_presentation", 2);
			global(p[0], 6, "wp_viewporter", 1);
			global(p[0], 7, "wl_seat", 9);          /* not bound: no input */
			if (s_has & H_DMA)
				global(p[0], 8, "zwp_linux_dmabuf_v1", 5);
			if (s_has & H_TEAR)
				global(p[0], 9, "wp_tearing_control_manager_v1", 1);
			if (s_has & H_FIFO)
				global(p[0], 10, "wp_fifo_manager_v1", 1);
			if (s_has & H_TIME)
				global(p[0], 11, "wp_commit_timing_manager_v1", 1);
			if ((s_has & H_SYNC) && s_rfd >= 0)
				global(p[0], 12, "wp_linux_drm_syncobj_manager_v1", 1);
			if (s_has & H_LEASE)
				global(p[0], 13, "wp_drm_lease_device_v1", 1);
		}
		break;
	case T_REGISTRY: {                                      /* bind: name, interface, version, id */
		uint32_t name = p[0], n = (p[1] + 3) / 4, ver = p[2 + n], nid = p[3 + n];
		static const uint8_t of[14] = { 0, T_COMPOSITOR, T_SHM, T_WM, T_OUTPUT, T_PRESENTATION, T_VIEWPORTER, T_SEAT,
						T_DMABUF, T_TEARMGR, T_FIFOMGR, T_TIMEMGR, T_SYNCMGR, T_LEASEDEV };
		if (name < 1 || name > 13 || (name == 7 && s_case != 12) || (name == 3 && !with_wm) ||
		    (name >= 8 && name <= 12 && !(s_has & (1 << (name - 8)))) || (name == 13 && !(s_has & H_LEASE))) {
			SFAIL("bind of global %u", name);
			break;
		}
		if (name == 1 && ver < 4)
			SFAIL("wl_compositor bound at version %u, damage_buffer wants 4", ver);
		s_new(nid, of[name]);
		s_bound |= 1u << name;
		if (name == 2) {
			ev(nid, 0, 1)[0] = 0;                   /* format argb8888, xrgb8888 */
			ev(nid, 0, 1)[0] = 1;
		} else if (name == 3) {
			s_wm_ver = ver;
		} else if (name == 4) {
			uint32_t *q = ev(nid, 1, 4);            /* mode: current, 1920x1080, 60 Hz */
			q[0] = 1;
			q[1] = 1920;
			q[2] = 1080;
			q[3] = 60000;
			if (ver >= 2)
				ev(nid, 2, 0);                  /* done */
		} else if (name == 5) {
			ev(nid, 0, 1)[0] = CLOCK_MONOTONIC;     /* clock_id */
		} else if (name == 7) {
			s_seat = nid;
			ev(nid, 0, 1)[0] = 3;                   /* capabilities: pointer (1) | keyboard (2) */
			if (ver >= 2)
				put_str(ev(nid, 1, str_words("seat0")), "seat0");
		} else if (name == 8 && ver != 4) {
			SFAIL("zwp_linux_dmabuf_v1 bound at version %u, 4 wanted (the feedback)", ver);
		} else if (name == 13) {
			/* drm_fd (a non-master fd of the device: here /dev/null, which the client must only close), two
			   connectors, done [DRMLEASE] */
			static const char *const names[2] = { "DP-8", "DP-9" };
			uint32_t k;
			s_out_fd = open("/dev/null", O_RDWR | O_CLOEXEC);
			ev(nid, 0, 0);
			for (k = 0; k < 2; k++) {
				uint32_t c = s_conn[k] = s_srv_id++;
				ev(nid, 1, 1)[0] = c;                                 /* connector */
				put_str(ev(c, 0, str_words(names[k])), names[k]);     /* name */
				put_str(ev(c, 1, str_words("a test")), "a test");      /* description */
				ev(c, 2, 1)[0] = k ? 92 : 81;                          /* connector_id */
				ev(c, 3, 0);                                           /* done */
			}
			ev(nid, 2, 0);                                                 /* done */
		}
		break;
	}
	case T_LEASEDEV:
		if (op == 0)                                    /* create_lease_request */
			s_new(p[0], T_LREQ);
		else
			SFAIL("wp_drm_lease_device_v1 request %u", op);
		break;
	case T_LREQ:
		if (op == 0) {                                  /* request_connector */
			if (s_lease_conn)
				SFAIL("a second connector asked");
			s_lease_conn = p[0];
		} else if (op == 1) {                           /* submit: the request destroyed, the lease made */
			type[id] = 0;
			s_new(p[0], T_LEASE);
			s_lease_submits++;
			if (s_case == 8 && s_out_fd < 0) {
				/* the lease's fd: /dev/null again (no device here: the client's KMS must refuse it) */
				s_out_fd = open("/dev/null", O_RDWR | O_CLOEXEC);
				ev(p[0], 0, 0);
				s_lease_fds++;
			} else {
				ev(p[0], 1, 0);                 /* finished: refused */
			}
		}
		break;
	case T_LEASE:
		if (op == 0) {                                  /* destroy */
			type[id] = 0;
			s_lease_destroyed++;
		}
		break;
	case T_SEAT:
		if (op == 0) {                                  /* get_pointer */
			s_new(p[0], T_POINTER);
			s_pointer = p[0];
		} else if (op == 1) {                           /* get_keyboard */
			s_new(p[0], T_KEYBOARD);
			s_keyboard = p[0];
			/* Send a dummy keymap fd to verify the client consumes and closes SCM_RIGHTS fds. */
			if (s_out_fd < 0) {
				int kfd = open("/dev/null", O_RDONLY | O_CLOEXEC);
				if (kfd >= 0) {
					uint32_t *q = ev(p[0], 0, 2); /* keymap: format, size (+ fd out of band) */
					s_out_fd = kfd;
					q[0] = 1; /* xkb_v1 */
					q[1] = 4;
				}
			}
		} else if (op == 3) {                           /* release */
			type[id] = 0;
			s_seat_rel++;
		} else {
			SFAIL("wl_seat request %u", op);
		}
		break;
	case T_KEYBOARD:
		if (op == 0) {                                  /* release */
			type[id] = 0;
			s_kb_rel++;
		} else {
			SFAIL("wl_keyboard request %u", op);
		}
		break;
	case T_POINTER:
		if (op == 0) {                                  /* set_cursor: serial, surface, hx, hy */
			if (p[1] == 0)
				s_cursor_hidden++;
		} else if (op == 1) {                           /* release */
			type[id] = 0;
			s_ptr_rel++;
		} else {
			SFAIL("wl_pointer request %u", op);
		}
		break;
	case T_COMPOSITOR:
		if (op == 0) {
			s_new(p[0], T_SURFACE);
			if (s_nwin == SW)
				SFAIL("a surface beyond %u", SW);
			else
				s_surface[s_nwin++] = p[0];
		}
		break;
	case T_SHM:
		if (op == 0) {                                  /* create_pool: id, fd, size */
			int fd = s_nfds ? s_fds[0] : -1;
			if (s_nfds) {
				memmove(s_fds, s_fds + 1, sizeof(int) * (size_t)--s_nfds);
			}
			s_new(p[0], T_POOL);
			if (fd < 0) {
				SFAIL("create_pool with no fd");
				break;
			}
			pool_mem[p[0]] = mmap(NULL, p[1], PROT_READ, MAP_SHARED, fd, 0);
			pool_size[p[0]] = p[1];
			close(fd);
			if (pool_mem[p[0]] == MAP_FAILED) {
				pool_mem[p[0]] = NULL;
				SFAIL("the pool's fd does not map %u bytes", p[1]);
			}
		}
		break;
	case T_POOL:
		if (op == 0) {
			s_new(p[0], T_BUFFER);
			buf_pool[p[0]] = id;
			buf_off[p[0]] = p[1];
			buf_w[p[0]] = p[2];
			buf_h[p[0]] = p[3];
			buf_stride[p[0]] = p[4];
			buf_fmt[p[0]] = p[5];
		} else if (op == 1) {
			/* the memory stays the buffers' until they go [WAYLAND] wl_shm_pool.destroy */
			type[id] = 0;
		}
		break;
	case T_BUFFER:
		if (op == 0)
			type[id] = 0;
		break;
	case T_DMABUF:
		if (op == 1) {                                  /* create_params */
			s_new(p[0], T_PARAMS);
			prm_fd[p[0]] = -1;
		} else if (op == 2) {                           /* get_default_feedback */
			s_new(p[0], T_DFEEDBACK);
			feedback(p[0]);
		}
		break;
	case T_DFEEDBACK:
		if (op == 0)
			type[id] = 0;
		break;
	case T_PARAMS:
		if (op == 1) {                                  /* add: fd, plane, offset, stride, mod hi, lo */
			if (prm_fd[id] >= 0)
				SFAIL("params %u: a second plane 0", id);
			prm_fd[id] = s_take_fd();
			prm_off[id] = p[1];
			prm_stride[id] = p[2];
			prm_mod_hi[id] = p[3];
			prm_mod_lo[id] = p[4];
		} else if (op == 2 || op == 3) {                /* create: w, h, format, flags; create_immed: id first */
			uint32_t nid = op == 3 ? p[0] : 0, w = p[op == 3], h = p[1 + (op == 3)], fmt = p[2 + (op == 3)];
			int ok = prm_fd[id] >= 0 && (fmt == XR24 || fmt == BX24) && prm_mod_hi[id] == 0 && prm_mod_lo[id] == 0 &&
				 prm_stride[id] >= 4 * w && (!(s_has & H_PITCH256) || prm_stride[id] % 256 == 0);
			const uint8_t *base = NULL;
			if (ok) {
				size_t len = prm_off[id] + (size_t)prm_stride[id] * h;
				void *mm = mmap(NULL, len, PROT_READ, MAP_SHARED, prm_fd[id], 0);
				if (mm == MAP_FAILED)
					ok = 0;
				else
					base = (const uint8_t *)mm + prm_off[id];
			}
			if (op == 2) {
				if (ok) {
					ev(id, 0, 1)[0] = s_srv_id++;   /* created: a buffer of the server's ids */
					s_probe_created++;
				} else {
					ev(id, 1, 0);                   /* failed */
					s_probe_failed++;
				}
			} else if (!ok) {
				ev(id, 1, 0);
			} else {
				s_new(nid, T_BUFFER);
				buf_dma[nid] = 1;
				buf_base[nid] = base;
				buf_w[nid] = w;
				buf_h[nid] = h;
				buf_stride[nid] = prm_stride[id];
				buf_fmt[nid] = fmt;
			}
			if (prm_fd[id] >= 0)
				close(prm_fd[id]);
			prm_fd[id] = -1;
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	case T_TEARMGR:
		if (op == 1)
			s_new(p[0], T_TEAR);
		break;
	case T_TEAR:
		if (op == 0) {
			s_hint = p[0];
			s_hints++;
		} else if (op == 1) {
			type[id] = 0;
		}
		break;
	case T_FIFOMGR:
		if (op == 1)
			s_new(p[0], T_FIFO);
		break;
	case T_FIFO:
		if (op == 0)
			s_set_barrier++;
		else if (op == 1)
			s_wait_barrier++;
		else if (op == 2)
			type[id] = 0;
		break;
	case T_TIMEMGR:
		if (op == 1)
			s_new(p[0], T_TIMER);
		break;
	case T_TIMER:
		if (op == 0) {
			s_stamp_ns = ((uint64_t)p[0] << 32 | p[1]) * 1000000000u + p[2];
			s_stamped++;
		} else if (op == 1) {
			type[id] = 0;
		}
		break;
	case T_SYNCMGR:
		if (op == 1) {                                  /* get_surface: id, surface */
			s_new(p[0], T_SYNCSURF);
		} else if (op == 2) {                           /* import_timeline: id, fd */
			int fd = s_take_fd();
			s_new(p[0], T_TIMELINE);
#if T_LINUX
			{
				struct drm_syncobj_handle hd;
				memset(&hd, 0, sizeof hd);
				hd.fd = fd;
				if (fd < 0 || ioctl(s_rfd, DRM_IOCTL_SYNCOBJ_FD_TO_HANDLE, &hd))
					SFAIL("the timeline's fd is no syncobj");
				s_tl_handle = hd.handle;
			}
#endif
			if (fd >= 0)
				close(fd);
		}
		break;
	case T_SYNCSURF:
		if (op == 1 || op == 2) {                       /* set_acquire_point, set_release_point: timeline, hi, lo */
			uint64_t pt = (uint64_t)p[1] << 32 | p[2];
			if (op == 1) {
				s_acq = pt;
				s_acq_set = 1;
			} else {
				s_rel = pt;
			}
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	case T_TIMELINE:
		if (op == 0)
			type[id] = 0;
		break;
	case T_WM:
		if (op == 2) {                                  /* get_xdg_surface: id, surface */
			s_new(p[0], T_XSURFACE);
			if (win_of(p[1]) == SW)
				SFAIL("get_xdg_surface of %u, not a surface", p[1]);
			else
				s_xsurface[win_of(p[1])] = p[0];
		} else if (op == 3) {
			s_pong = p[0];
		}
		break;
	case T_XSURFACE:
		if (op == 1) {
			s_new(p[0], T_TOPLEVEL);
			s_toplevel[win_of(id)] = p[0];
		} else if (op == 4) {
			s_acked[win_of(id)] = p[0];
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	case T_TOPLEVEL: {
		uint32_t i = win_of(id);
		if (op == 2) {
			snprintf(s_title[i], sizeof s_title[i], "%s", (const char *)(p + 1));
			if (!strcmp(s_title[i], "bye"))
				ev(id, 1, 0);                   /* close */
			else if (!strcmp(s_title[i], "maximise"))
				configure(i, 1920, 1036, 1u << 1 | 1u << 4);
			else if (!strcmp(s_title[i], "tile")) {
				if (s_wm_ver < 2)
					SFAIL("xdg_wm_base bound at version %u, tiled states want >= 2", s_wm_ver);
				configure(i, 960, 1036, 1u << 5 | 1u << 4);
			} else if (!strcmp(s_title[i], "unmaximise"))
				configure(i, 0, 0, 1u << 4);
			else if (!strcmp(s_title[i], "unmaximise-same"))
				configure(i, 1920, 1036, 1u << 4);
			else if (s_case == 12 && !strcmp(s_title[i], "seat-press") && s_keyboard && s_pointer) {
				uint32_t *q, kinit = 42u; /* KEY_LEFTSHIFT */
				/* wl_keyboard.enter(serial, surface, keys=[KEY_LEFTSHIFT]) */
				q = ev(s_keyboard, 1, 4);
				q[0] = ++s_serial;
				q[1] = s_surface[i];
				put_array(q + 2, &kinit, 4);
				/* wl_keyboard.key: KEY_A(30) press, repeat (must drop), KEY_UP(103) press, KEY_A release */
				q = ev(s_keyboard, 3, 4); q[0] = ++s_serial; q[1] = 10; q[2] = 30; q[3] = 1;
				q = ev(s_keyboard, 3, 4); q[0] = ++s_serial; q[1] = 11; q[2] = 30; q[3] = 2;
				q = ev(s_keyboard, 3, 4); q[0] = ++s_serial; q[1] = 12; q[2] = 103; q[3] = 1;
				/* wl_pointer.enter(serial, surface, 160.0, 120.0) + BTN_LEFT(0x110) press */
				q = ev(s_pointer, 0, 4);
				q[0] = ++s_serial;
				q[1] = s_surface[i];
				q[2] = 160u << 8;
				q[3] = 120u << 8;
				q = ev(s_pointer, 3, 4); q[0] = ++s_serial; q[1] = 13; q[2] = 0x110u; q[3] = 1;
				/* wl_pointer.motion(80.0, 60.0) + BTN_RIGHT(0x111) press */
				q = ev(s_pointer, 2, 3); q[0] = 14; q[1] = 80u << 8; q[2] = 60u << 8;
				q = ev(s_pointer, 3, 4); q[0] = ++s_serial; q[1] = 15; q[2] = 0x111u; q[3] = 1;
			} else if (s_case == 12 && !strcmp(s_title[i], "seat-release") && s_keyboard && s_pointer) {
				uint32_t *q;
				/* KEY_A release, then keyboard leave + pointer leave (must auto-release held keys and buttons) */
				q = ev(s_keyboard, 3, 4); q[0] = ++s_serial; q[1] = 20; q[2] = 30; q[3] = 0;
				q = ev(s_keyboard, 2, 2); q[0] = ++s_serial; q[1] = s_surface[i];
				q = ev(s_pointer, 1, 2); q[0] = ++s_serial; q[1] = s_surface[i];
			}
		} else if (op == 11) {
			s_fullscreen_asked++;
			configure(i, 1920, 1080, 1u << 2 | 1u << 4);
		} else if (op == 12) {
			s_unfullscreen_asked++;
			configure(i, 0, 0, 1u << 4);
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	}
	case T_PRESENTATION:
		if (op == 1) {                                  /* feedback: surface, id */
			s_new(p[1], T_FEEDBACK);
			if (win_of(p[0]) < SW)
				s_feedback[win_of(p[0])] = p[1];
		}
		break;
	case T_VIEWPORTER:
		if (op == 1) {                                  /* get_viewport: id, surface */
			s_new(p[0], T_VIEWPORT);
			if (win_of(p[1]) < SW)
				s_viewport[win_of(p[1])] = p[0];
		}
		break;
	case T_VIEWPORT:
		if (op == 2) {
			s_dest_w[win_of(id)] = p[0];
			s_dest_h[win_of(id)] = p[1];
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	case T_SURFACE: {
		uint32_t i = win_of(id);
		if (i == SW) {
			SFAIL("surface %u of no window", id);
			break;
		}
		if (op == 1) {
			s_attached[i] = p[0];
		} else if (op == 6) {                           /* commit */
			s_commits++;
			if (!s_conf_serial[i]) {
				/* the first commit, with no buffer: the first configure; the first window's, then a ping */
				if (s_attached[i])
					SFAIL("window %u: a buffer attached before the first configure", i);
				configure(i, 0, 0, 1u << 4);
				if (i == 0)
					s_ping = ++s_serial;    /* sent after this read's requests (server) */
				break;
			}
			if (s_attached[i]) {
				if (s_acked[i] != s_conf_serial[i])
					SFAIL("window %u: a buffer committed with configure %u not acknowledged (%u)", i,
					      s_conf_serial[i], s_acked[i]);
				if (type[s_attached[i]] != T_BUFFER)
					SFAIL("attach of %u, not a buffer", s_attached[i]);
				else
					check_picture(i, s_attached[i]);
				if (s_wait_barrier && s_wait_barrier == s_set_barrier)
					s_barrier_commits = s_set_barrier;
				if (s_acq_set) {
					/* the acquire point must be signalled (the client never commits one that is not, here);
					   the release point signalled at once: the buffer is read */
					sync_commit();
					s_acq_set = 0;
				} else if (s_shown[i] && s_shown[i] != s_attached[i] && type[s_shown[i]] == T_BUFFER) {
					/* the one shown before is free now (the new one replaces it) */
					ev(s_shown[i], 0, 0);
				}
				s_shown[i] = s_attached[i];
				s_attached[i] = 0;
				if (s_feedback[i]) {
					uint64_t t = now_ns();
					uint32_t *q = ev(s_feedback[i], 1, 7);
					q[0] = (uint32_t)(t / 1000000000u >> 32);
					q[1] = (uint32_t)(t / 1000000000u);
					q[2] = (uint32_t)(t % 1000000000u);
					q[3] = 16666666;
					q[4] = 0;
					q[5] = 1000 + s_pictures[i] + s_gpu_pics + s_guest_pics;   /* each window's own sequence, as an output's */
					type[s_feedback[i]] = 0;
					ev(1, 1, 1)[0] = s_feedback[i];
					s_feedback[i] = 0;
				}
			}
		} else if (op == 0) {
			type[id] = 0;
		}
		break;
	}
	default:
		SFAIL("request %u on object %u, not one there", op, id);
	}
	(void)words;
}

/* the first render node with timeline syncobjs: its fd and *DEV, or -1 (the server's timeline home and its
   feedback's main device) */
static int timeline_node(uint64_t *dev)
{
#if T_LINUX
	int k;
	for (k = 128; k < 192; k++) {
		char path[32];
		struct drm_get_cap cap;
		struct stat st;
		int fd;
		snprintf(path, sizeof path, "/dev/dri/renderD%d", k);
		fd = open(path, O_RDWR | O_CLOEXEC);
		if (fd < 0)
			continue;
		memset(&cap, 0, sizeof cap);
		cap.capability = DRM_CAP_SYNCOBJ_TIMELINE;
		if (ioctl(fd, DRM_IOCTL_GET_CAP, &cap) == 0 && cap.value && fstat(fd, &st) == 0) {
			*dev = (uint64_t)st.st_rdev;
			return fd;
		}
		close(fd);
	}
#endif
	(void)dev;
	return -1;
}

/* the facts the test's machine has for the direct ways: /dev/udmabuf, and a render node (the server's) */
static int t_udmabuf_ok(void) { return T_LINUX && access("/dev/udmabuf", R_OK | W_OK) == 0; }

/* the checks of the cases of the ways (2 to 5) */
static void ways_check(void)
{
	uint64_t now = now_ns();
	int dma = t_udmabuf_ok(), gpu = dma && s_rfd >= 0;
	if (s_case == 2) {
		/* every protocol: pictures 0..3 by dma-buf (the 720-wide one by wl_shm: rows of 2880 bytes, the pitch rule
		   of 256), the probe's 65 x 1 failed and 64 x 1 created; FIFO's barriers, the tearing hint async, one
		   commit timed 10 s on; the GPU's buffer latched by the syncobj timeline */
		if (dma && (s_dma_pics != 4 || s_shm_pics != 1 || s_probe_created != 1 || s_probe_failed != 1))
			SFAIL("pictures by dma-buf %u, by wl_shm %u, probes created %u failed %u: 4, 1, 1, 1 wanted", s_dma_pics,
			      s_shm_pics, s_probe_created, s_probe_failed);
		if (!dma && (s_dma_pics || s_shm_pics != 5))
			SFAIL("no udmabuf: pictures by dma-buf %u, by wl_shm %u: 0 and 5 wanted", s_dma_pics, s_shm_pics);
		if (!s_barrier_commits || s_hint != 1 || s_stamped != 1 || s_stamp_ns < now + 5000000000ull ||
		    s_stamp_ns > now + 15000000000ull)
			SFAIL("barriers %u, the hint %u, commits timed %u (at %+lld ms): a barrier, async, one 10 s on wanted",
			      s_barrier_commits, s_hint, s_stamped, (long long)(s_stamp_ns - now) / 1000000);
		if (gpu && (s_gpu_pics != 1 || s_latched != 1))
			SFAIL("the GPU's dma-bufs shown %u, latched %u: 1 and 1 wanted", s_gpu_pics, s_latched);
	} else if (s_case == 3) {
		/* no syncobj: the GPU's buffer shown with its fence in the dma-buf; FIFO asked, no barrier */
		if (dma && (s_gpu_pics != 1 || s_latched || (s_bound & 1u << 12)))
			SFAIL("the GPU's dma-bufs shown %u, latched by a timeline %u: 1 and 0 wanted", s_gpu_pics, s_latched);
		if (s_set_barrier || s_wait_barrier)
			SFAIL("a barrier with no wp_fifo_manager_v1");
	} else if (s_case == 4) {
		/* a build of the floor's ways, on a compositor with every protocol: none of them used */
		if (s_dma_pics || !s_shm_pics || s_hints || s_set_barrier || s_stamped || s_latched ||
		    (s_bound & (1u << 9 | 1u << 10 | 1u << 11 | 1u << 12)))
			SFAIL("the floor's build used a way it did not choose: dma-buf pictures %u, hints %u, barriers %u, "
			      "timed %u, latched %u, bound %03x", s_dma_pics, s_hints, s_set_barrier, s_stamped, s_latched,
			      s_bound);
	} else if (s_case == 7) {
		/* display memory in place (dispmem.lisp): three shows by dma-buf, one buffer with new pixels, no wl_shm */
		if (s_guest_pics != 3 || s_resampled != 1 || s_shm_pics || s_dma_pics)
			SFAIL("display buffers by dma-buf %u, shown again with new pixels %u, pictures by wl_shm %u and dma-buf "
			      "%u: 3, 1, 0, 0 wanted", s_guest_pics, s_resampled, s_shm_pics, s_dma_pics);
	} else if (s_case == 5) {
		/* a build that baked dma-buf pictures: refused by a compositor without linux-dmabuf, taken by one with it */
		if (s_has & H_DMA ? dma && (s_dma_pics != 1 || s_shm_pics) : s_nwin != 0)
			SFAIL("the baked build: windows %u, pictures by dma-buf %u, by wl_shm %u", s_nwin, s_dma_pics,
			      s_shm_pics);
	} else if (s_case == 12) {
		/* Vulkan zero-copy dma-buf path (CTIL_WIN_OPEN_VULKAN): no picture probe, no wl_shm/dma pictures,
		   four GPU dma-buf commits cycling 3 slots with syncobj acquire/release points */
		if (s_probe_created || s_probe_failed || s_shm_pics || s_dma_pics)
			SFAIL("vk zero-copy: probes %u/%u, shm %u, dma pics %u: all 0 wanted", s_probe_created,
			      s_probe_failed, s_shm_pics, s_dma_pics);
		if (gpu && (s_gpu_pics != 4 || s_latched != 4))
			SFAIL("vk zero-copy: GPU dma-bufs shown %u, syncobj latched %u: 4 and 4 wanted", s_gpu_pics,
			      s_latched);
	} else if (s_case == 13) {
		/* CTIL_WIN_OPEN_VULKAN on a compositor without linux-dmabuf: dma-buf import refused, lazy picture
		   fallback allocates on win_pic_begin and shows 1 wl_shm picture */
		if (s_shm_pics != 1 || s_gpu_pics || s_dma_pics)
			SFAIL("vk fallback: shm %u, gpu %u, dma %u: 1, 0, 0 wanted", s_shm_pics, s_gpu_pics, s_dma_pics);
	}
}

static int server(int fd)
{
	static uint8_t in[65536];
	uint32_t n = 0;
	int pinged = 0;
	sfd = fd;
	type[1] = T_DISPLAY;
	if (s_has & H_SYNC)
		s_rfd = timeline_node(&s_rdev);
	for (;;) {
		struct iovec v = { in + n, sizeof in - n };
		union {
			char b[CMSG_SPACE(sizeof(int) * 28)];
			struct cmsghdr align;
		} c;
		struct msghdr m;
		struct cmsghdr *h;
		ssize_t r;
		uint32_t at = 0;
		memset(&m, 0, sizeof m);
		m.msg_iov = &v;
		m.msg_iovlen = 1;
		m.msg_control = c.b;
		m.msg_controllen = sizeof c.b;
		r = recvmsg(fd, &m, 0);
		if (r < 0 && errno == EINTR)
			continue;
		if (r <= 0)
			break;
		for (h = CMSG_FIRSTHDR(&m); h; h = CMSG_NXTHDR(&m, h))
			if (h->cmsg_type == SCM_RIGHTS) {
				int k, cnt = (int)((h->cmsg_len - CMSG_LEN(0)) / sizeof(int)), fds[28];
				memcpy(fds, CMSG_DATA(h), sizeof(int) * (size_t)cnt);
				for (k = 0; k < cnt && s_nfds < 64; k++)
					s_fds[s_nfds++] = fds[k];
			}
		n += (uint32_t)r;
		while (n - at >= 8) {
			const uint32_t *w = (const uint32_t *)(void *)(in + at);
			uint32_t size = w[1] >> 16;
			if (size < 8 || n - at < size)
				break;
			request(w[0], w[1] & 0xFFFF, w + 2, (size - 8) / 4);
			at += size;
		}
		memmove(in, in + at, n - at);
		n -= at;
		if (s_ping && !pinged) {
			uint32_t k, wm = 0;
			for (k = 2; k < OBJS; k++)
				if (type[k] == T_WM)
					wm = k;
			ev(wm, 0, 1)[0] = s_ping;               /* xdg_wm_base.ping */
			pinged = 1;
		}
		s_flush();
	}
	if (with_wm) {
		uint32_t k;
		if (s_nwin && (s_pong != s_ping || !s_ping))
			SFAIL("ping %u answered by pong %u", s_ping, s_pong);
		for (k = 0; k < s_nwin; k++)
			if (type[s_toplevel[k]] || type[s_xsurface[k]] || type[s_surface[k]] ||
			    (s_viewport[k] && type[s_viewport[k]]))
				SFAIL("window %u: its objects not destroyed at the close", k);
		if (s_case >= 2)
			ways_check();
		else if (!s_mux) {
			if (s_nwin != 1)
				SFAIL("%u windows, 1 wanted", s_nwin);
			if (s_pictures[0] < 3)
				SFAIL("%u pictures read, 3 or more wanted", s_pictures[0]);
			if (s_dest_w[0] != 1920 || s_dest_h[0] != 1080)
				SFAIL("the last viewport destination %ux%u, the full screen's 1920x1080 wanted", s_dest_w[0],
				      s_dest_h[0]);
			if (!s_fullscreen_asked || !s_unfullscreen_asked)
				SFAIL("set_fullscreen %u, unset_fullscreen %u", s_fullscreen_asked, s_unfullscreen_asked);
			if (strcmp(s_title[0], "bye"))
				SFAIL("the title \"%s\", \"bye\" wanted", s_title[0]);
		} else {
			/* two windows: window 0 three pictures (one after window 1 closed), window 1 two */
			if (s_nwin != 2 || s_pictures[0] != 3 || s_pictures[1] != 2)
				SFAIL("%u windows, pictures %u and %u: 2 windows, 3 and 2 wanted", s_nwin, s_pictures[0],
				      s_pictures[1]);
			if (strcmp(s_title[0], "top") || strcmp(s_title[1], "bye"))
				SFAIL("the titles \"%s\" and \"%s\", \"top\" and \"bye\" wanted", s_title[0], s_title[1]);
		}
		printf("server: %u windows, %u commits, pictures read back %u", s_nwin, s_commits, s_pictures[0]);
		for (k = 1; k < s_nwin; k++)
			printf(" + %u", s_pictures[k]);
		printf(", ping answered, %s\n", s_fail ? "FAILED" : "all as a compositor wants");
	}
	if (s_case >= 8 && s_case <= 11) {
		/* 8: DP-9 (--wl-lease) asked, its lease fd sent, then the lease and both connectors destroyed (the
		   client's KMS refused the fd); 9: none named, so the first offered (DP-8) asked, the lease refused
		   (finished), destroyed; 10: a connector not offered named, so nothing asked; 11: no lease device.
		   A build of the toplevel way (2) binds no lease device and asks nothing. After a failed lease or none, a
		   toplevel window, except in a build of the lease way (1), which refuses */
		uint32_t tried = HOSTISA_WAYLAND_LEASE_DISPLAY != 2 && s_case <= 9;
		uint32_t want_win = HOSTISA_WAYLAND_LEASE_DISPLAY != 1;
		if (s_lease_submits != tried || s_lease_fds != (tried && s_case == 8) || s_lease_destroyed != tried ||
		    (tried && (s_lease_conn != s_conn[s_case == 8] || s_srv_destroys != 2)) ||
		    ((s_case == 11 || HOSTISA_WAYLAND_LEASE_DISPLAY == 2) && (s_bound & 1u << 13)) || s_nwin != want_win)
			SFAIL("case %d: submits %u, lease fds %u, leases destroyed %u, the connector asked %08x (%s is %08x), "
			      "connectors destroyed %u, bound %04x, windows %u (%u wanted)", s_case, s_lease_submits,
			      s_lease_fds, s_lease_destroyed, s_lease_conn, s_case == 8 ? "DP-9" : "DP-8", s_conn[s_case == 8],
			      s_srv_destroys, s_bound, s_nwin, want_win);
		printf("server: lease case %d: submits %u, lease fds %u, leases destroyed %u, windows %u, %s\n", s_case,
		       s_lease_submits, s_lease_fds, s_lease_destroyed, s_nwin, s_fail ? "FAILED" : "as wanted");
	}
	if (s_case == 12) {
		if (!s_seat || !s_keyboard || !s_pointer || !s_seat_rel || !s_kb_rel || !s_ptr_rel || !s_cursor_hidden)
			SFAIL("seat case: seat=%u kb=%u ptr=%u rel=%u/%u/%u cursor_hidden=%u", s_seat, s_keyboard, s_pointer,
			      s_seat_rel, s_kb_rel, s_ptr_rel, s_cursor_hidden);
		printf("server: seat case: bound seat=%u kb=%u ptr=%u, released=%u/%u/%u, cursor_hidden=%u, %s\n",
		       s_seat, s_keyboard, s_pointer, s_seat_rel, s_kb_rel, s_ptr_rel, s_cursor_hidden,
		       s_fail ? "FAILED" : "as wanted");
	}
	fflush(stdout);   /* the child ends with _exit */
	return s_fail ? 1 : 0;
}

/* ======================================== the client ======================================== */

static pid_t start_server(int wm, int cs, int has)
{
	int sv[2];
	char v[16];
	pid_t pid;
	if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv)) {
		perror("socketpair");
		exit(1);
	}
	with_wm = wm;
	s_case = cs;
	s_mux = cs == 1;
	s_has = has;
	pid = fork();
	if (pid == 0) {
		close(sv[0]);
		_exit(server(sv[1]));
	}
	close(sv[1]);
	/* the back end's connection: this fd, no path (the session's WAYLAND_DISPLAY is never read) */
	snprintf(v, sizeof v, "%d", sv[0]);
	setenv("WAYLAND_SOCKET", v, 1);
	unsetenv("WAYLAND_DISPLAY");
	return pid;
}

static int server_status(pid_t pid)
{
	int st = 0;
	if (waitpid(pid, &st, 0) != pid)
		return -1;
	return WIFEXITED(st) ? WEXITSTATUS(st) : -1;
}

static int pump_until_of(uint32_t w, uint32_t what, uint32_t mask, uint32_t value)
{
	int k;
	for (k = 0; k < 400; k++) {
		CTIL_N(host_win_pump)();
		if ((CTIL_N(host_win_get)(w, what) & mask) == value)
			return 1;
		sleep_ms(5);
	}
	return 0;
}

#define pump_until(what, mask, value) pump_until_of(0, what, mask, value)

/* picture K of window WIN: the pattern of K, window 1's 16 on */
static void show_of(uint32_t win, uint32_t w, uint32_t h, uint32_t k)
{
	uint32_t *p = CTIL_N(win_pic_begin)(win, w, h), x, y;
	CHECK(p != NULL, "no picture of %ux%u", w, h);
	if (!p)
		return;
	for (y = 0; y < h; y++)
		for (x = 0; x < w; x++)
			p[y * w + x] = CTIL_WIN_PIC(pattern(x, y, k + 16 * win));
	CHECK(CTIL_N(win_pic_show)(win, w, h) == 0, "window %u: picture %u not shown", win, k);
}
#define show(w, h, k) show_of(0, w, h, k)

#if CTIL_WIN_N == 1 && (WL_TEST_MODE < 3 || WL_TEST_MODE == 5)
/* picture K shown, then the pump until its vsync stamp (with it the buffer before it released): the ways' cases
   show one picture a vblank, as a frame loop does */
static void shown(uint32_t w, uint32_t h, uint32_t k)
{
	uint64_t msc = CTIL_N(win).vsync_msc[0], until = now_ns() + 1000000000u;
	show(w, h, k);
	while (CTIL_N(win).vsync_msc[0] == msc && now_ns() < until) {
		CTIL_N(host_win_pump)();
		sleep_ms(1);
	}
	CHECK(CTIL_N(win).vsync_msc[0] != msc, "picture %u: no vsync stamp", k);
}
#endif

static void title_of(uint32_t win, const char *t)
{
	for (; *t; t++)
		CTIL_N(host_win_title)(win, (uint8_t)*t);
	CTIL_N(host_win_title)(win, 0);
}
#define title(t) title_of(0, t)


#if CTIL_WIN_N == 1 && WL_TEST_MODE < 3
/* ---- the GPU's stand-in: a dma-buf of ours (a udmabuf), and a signalled fence (a sync file) ---- */

#if T_LINUX
/* a dma-buf of 64 x 64 XR24, rows of 256 bytes, the pattern of 99 -> its fd, or -1 */
static int gpu_dmabuf(void)
{
	struct udmabuf_create c;
	size_t bytes = 64 * 256;
	uint32_t x, y, *m;
	int fd = (int)syscall(SYS_memfd_create, "gpu", 1u | 2u), u, d;
	if (fd < 0 || ftruncate(fd, (off_t)bytes))
		return -1;
	m = mmap(NULL, bytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (m == MAP_FAILED)
		return -1;
	for (y = 0; y < 64; y++)
		for (x = 0; x < 64; x++)
			m[y * 64 + x] = CTIL_WIN_PIC(pattern(x, y, 99));
	munmap(m, bytes);
	fcntl(fd, 1033 /* F_ADD_SEALS */, 2 /* F_SEAL_SHRINK */);
	u = open("/dev/udmabuf", O_RDWR | O_CLOEXEC);
	if (u < 0)
		return -1;
	memset(&c, 0, sizeof c);
	c.memfd = (uint32_t)fd;
	c.flags = UDMABUF_FLAGS_CLOEXEC;
	c.size = bytes;
	d = ioctl(u, UDMABUF_CREATE, &c);
	close(u);
	close(fd);
	return d;
}

/* a sync file of a fence already signalled (a syncobj made signalled, exported), from a render node -> fd, or -1 */
static int signalled_fence(void)
{
	int k, r = -1;
	for (k = 128; k < 192 && r < 0; k++) {
		char path[32];
		struct drm_syncobj_create c;
		struct drm_syncobj_handle h;
		int fd;
		snprintf(path, sizeof path, "/dev/dri/renderD%d", k);
		fd = open(path, O_RDWR | O_CLOEXEC);
		if (fd < 0)
			continue;
		memset(&c, 0, sizeof c);
		memset(&h, 0, sizeof h);
		c.flags = DRM_SYNCOBJ_CREATE_SIGNALED;
		if (ioctl(fd, DRM_IOCTL_SYNCOBJ_CREATE, &c) == 0) {
			h.handle = c.handle;
			h.flags = DRM_SYNCOBJ_HANDLE_TO_FD_FLAGS_EXPORT_SYNC_FILE;
			if (ioctl(fd, DRM_IOCTL_SYNCOBJ_HANDLE_TO_FD, &h) == 0)
				r = h.fd;
		}
		close(fd);
	}
	return r;
}
#endif

/* the GPU's dma-buf shown with a signalled fence, then free again (the release point, or wl_buffer.release after
   ANOTHER picture) -> 1 shown and freed, 0 skipped (no udmabuf or no render node), -1 failed */
static int gpu_show(int another)
{
#if T_LINUX
	int d = gpu_dmabuf(), f, ok = -1, r;
	if (d < 0)
		return 0;
	f = signalled_fence();
	if (f < 0) {
		close(d);
		return 0;
	}
	CHECK(CTIL_N(win_dmabuf_import)(0, 0, d, 64, 64, 256, 0, 0x3231564Eu /* NV12 */, 0) == -1,
	      "a format not in the feedback taken");
	if (CTIL_N(win_dmabuf_import)(0, 0, d, 64, 64, 256, 0, XR24, 0) == 0 && CTIL_N(win_dmabuf_show)(0, 0, f) == 0) {
		if (another)
			show(320, 240, (uint32_t)another);
		for (r = 0; r < 200 && !CTIL_N(win_dmabuf_idle)(0, 0); r++) {
			CTIL_N(host_win_pump)();
			sleep_ms(5);
		}
		ok = CTIL_N(win_dmabuf_idle)(0, 0) ? 1 : -1;
	}
	close(d);
	return ok;
#else
	(void)another;
	return 0;
#endif
}

/* one case of the ways: a server of case CS with globals HAS, in a child -> the child's status */
static int ways_case(int cs, int has)
{
	pid_t pid = fork();
	int st;
	if (pid == 0) {
		pid_t srv = start_server(1, cs, has);
		int g;
		failed = 0;
		if (cs == 5 && !(has & H_DMA)) {
			CHECK(CTIL_N(win_available)() == 0, "a build that baked dma-buf pictures took a compositor without it");
		} else if (cs == 14) {
			/* Vulkan zero-copy dma-buf + syncobj presentation across 3 slots and 4 frames */
			if (CTIL_N(win_available)() && CTIL_N(win_open)(0, 320, 240, CTIL_WIN_OPEN_VULKAN) == 0) {
#if T_LINUX
				int d[3] = { -1, -1, -1 }, f0 = signalled_fence(), k, r;
				int ok = f0 >= 0;
				if (f0 >= 0)
					close(f0);
				for (k = 0; k < 3 && ok; k++) {
					d[k] = gpu_dmabuf();
					ok = d[k] >= 0;
				}
				if (ok) {
					for (k = 0; k < 3; k++)
						CHECK(CTIL_N(win_dmabuf_import)(0, (uint32_t)k, d[k], 64, 64, 256, 0, XR24, 0) == 0,
						      "vk zero-copy: import slot %d failed", k);
					for (k = 0; k < 4; k++) {
						uint32_t slot = (uint32_t)(k % 3);
						uint64_t msc0 = CTIL_N(win).vsync_msc[0];
						int f = signalled_fence();
						CHECK(f >= 0, "vk zero-copy: fence %d", k);
						for (r = 0; r < 200 && !CTIL_N(win_dmabuf_idle)(0, slot); r++) {
							CTIL_N(host_win_pump)();
							sleep_ms(2);
						}
						CHECK(CTIL_N(win_dmabuf_idle)(0, slot), "vk zero-copy: slot %u not idle before frame %d", slot, k);
						CHECK(CTIL_N(win_dmabuf_show)(0, slot, f) == 0, "vk zero-copy: show frame %d failed", k);
						for (r = 0; r < 200 && (CTIL_N(win).vsync_msc[0] == msc0 || !CTIL_N(win_dmabuf_idle)(0, slot)); r++) {
							CTIL_N(host_win_pump)();
							sleep_ms(2);
						}
						CHECK(CTIL_N(win).vsync_msc[0] > msc0, "vk zero-copy: frame %d got no vsync stamp", k);
						CHECK(CTIL_N(win_dmabuf_idle)(0, slot), "vk zero-copy: slot %u not released by syncobj", slot);
					}
					printf("client: vk zero-copy: 4 frames across 3 dma-buf slots latched & released via syncobj\n");
				} else {
					printf("client: vk zero-copy: skipped (no udmabuf or render node)\n");
				}
				for (k = 0; k < 3; k++)
					if (d[k] >= 0)
						close(d[k]);
#endif
				CTIL_N(win_close)(0);
			} else {
				CHECK(0, "case 14: no window");
			}
		} else if (cs == 13) {
			/* Vulkan open on a compositor without linux-dmabuf: dma-buf import refused, lazy win_pic fallback works */
			if (CTIL_N(win_available)() && CTIL_N(win_open)(0, 320, 240, CTIL_WIN_OPEN_VULKAN) == 0) {
				CHECK(CTIL_N(win_dmabuf_import)(0, 0, -1, 64, 64, 256, 0, XR24, 0) == -1,
				      "vk fallback: dmabuf import accepted without linux-dmabuf");
				shown(320, 240, 0);
				CTIL_N(win_close)(0);
			} else {
				CHECK(0, "case 13: no window");
			}
		} else if (CTIL_N(win_available)() && CTIL_N(win_open)(0, 320, 240, 0) == 0) {
			shown(320, 240, 0);
			if (cs == 2) {
				shown(320, 240, 1);
				CTIL_N(host_win_want)(0, CTIL_WIN_WANT_PRESENT, CTIL_WIN_FIFO);
				CHECK(pump_until(CTIL_WIN_GET_PRESENT, ~0u, CTIL_WIN_FIFO), "FIFO not taken");
				shown(320, 240, 2);
				CTIL_N(host_win_want)(0, CTIL_WIN_WANT_PRESENT, CTIL_WIN_IMMEDIATE);
				CHECK(pump_until(CTIL_WIN_GET_PRESENT, ~0u, CTIL_WIN_IMMEDIATE), "IMMEDIATE not taken");
				t_aimed = now_ns() + 10000000000ull;
				shown(320, 240, 3);
				t_aimed = 0;
				shown(720, 480, 4);
				g = gpu_show(0);
				CHECK(g >= 0, "the GPU's dma-buf not shown, or not freed by its release point");
				printf("client: the GPU's dma-buf %s\n", g ? "shown and freed" : "skipped (no udmabuf or render node)");
			} else if (cs == 3) {
				CTIL_N(host_win_want)(0, CTIL_WIN_WANT_PRESENT, CTIL_WIN_FIFO);
				CHECK(pump_until(CTIL_WIN_GET_PRESENT, ~0u, CTIL_WIN_MAILBOX), "FIFO with no wp_fifo_v1: not mailbox");
				g = gpu_show(1);
				CHECK(g >= 0, "the GPU's dma-buf not shown, or not freed by wl_buffer.release");
				printf("client: the GPU's dma-buf %s\n", g ? "shown with its fence in it, and freed" : "skipped");
			} else if (cs == 4) {
				shown(320, 240, 1);
				CTIL_N(host_win_want)(0, CTIL_WIN_WANT_PRESENT, CTIL_WIN_FIFO);
				CHECK(pump_until(CTIL_WIN_GET_PRESENT, ~0u, CTIL_WIN_MAILBOX), "the floor's build took FIFO");
				t_aimed = now_ns() + 10000000000ull;
				shown(320, 240, 2);
#if T_LINUX
				{
					int d = gpu_dmabuf(), f = signalled_fence();
					if (d >= 0 && f >= 0) {
						CHECK(CTIL_N(win_dmabuf_import)(0, 0, d, 64, 64, 256, 0, XR24, 0) == 0, "no import");
						CHECK(CTIL_N(win_dmabuf_show)(0, 0, f) == -1, "the floor's build showed a fence");
					} else if (f >= 0) {
						close(f);
					}
					if (d >= 0)
						close(d);
				}
#endif
			}
			CTIL_N(win_close)(0);
		} else {
			CHECK(0, "case %d: no window", cs);
		}
		st = server_status(srv);
		CHECK(st == 0, "the server of case %d: exit %d", cs, st);
		printf("client: case %d %s\n", cs, failed ? "FAILED" : "as wanted");
		fflush(stdout);
		_exit(failed ? 1 : 0);
	}
	return server_status(pid);
}

#endif

#if WL_TEST_MODE == 3
/* tools/wlprobe (PROBE) against a server of case 6 with globals HAS, asked for the display format FC (NULL: none;
   the server's feedback has BX24 LINEAR): its facts on stdout -> 0 as wanted */
static int probe_case(const char *probe, int has, const char *fc)
{
	char out[512], want[512];
	int pfd[2], st, n = 0, r, rfd;
	uint64_t dev = 0;
	pid_t srv, pid;
	fflush(stdout);
	srv = start_server(1, 6, has);
	if (pipe(pfd))
		return -1;
	pid = fork();
	if (pid == 0) {
		dup2(pfd[1], 1);
		close(pfd[0]);
		if (fc)
			execl(probe, probe, "", fc, (char *)NULL);
		else
			execl(probe, probe, (char *)NULL);
		_exit(127);
	}
	close(pfd[1]);
	/* the probe has the socket now: ours closed, so the server ends with the probe */
	close(atoi(getenv("WAYLAND_SOCKET")));
	unsetenv("WAYLAND_SOCKET");
	while (n < (int)sizeof out - 1 && (r = (int)read(pfd[0], out + n, sizeof out - 1 - (size_t)n)) > 0)
		n += r;
	out[n] = 0;
	close(pfd[0]);
	st = server_status(pid);
	CHECK(st == 0, "wlprobe: exit %d", st);
	st = server_status(srv);
	CHECK(st == 0, "the probe's server: exit %d", st);
	/* the facts wanted: the server's globals, and this machine's kernel facts (/dev/udmabuf, a render node) */
	rfd = timeline_node(&dev);
	if (rfd >= 0)
		close(rfd);
	snprintf(want, sizeof want, "%s%s%s%s%s%s%s%s%s%s", has & H_DMA ? " :wl-dmabuf :wl-dmabuf-xr24-linear" : "",
		 (has & H_DMA) && fc && !strcmp(fc, "BX24") ? " :wl-dmabuf-display-linear" : "",
		 t_udmabuf_ok() ? " :udmabuf" : "", t_udmabuf_ok() && strstr(out, ":dmabuf-import-sync-file")
							? " :dmabuf-import-sync-file" : "",
		 (has & H_SYNC) && (has & H_DMA) && rfd >= 0 ? " :wl-syncobj" : "", has & H_FIFO ? " :wl-fifo" : "",
		 has & H_TEAR ? " :wl-tearing" : "", has & H_TIME ? " :wl-commit-timing" : "",
		 (has & H_SYNC) && (has & H_DMA) && rfd >= 0 && strstr(out, ":drm-syncobj-eventfd") ? " :drm-syncobj-eventfd"
												      : "",
		 has & H_LEASE ? " :wl-drm-lease" : "");
	{
		char w2[520];
		snprintf(w2, sizeof w2, "(%s)\n", want[0] ? want + 1 : "");
		CHECK(!strcmp(out, w2), "wlprobe said %s, not %s", out, w2);
	}
	printf("client: wlprobe: %s", out);
	return failed;
}
#endif

int main(int argc, char **argv)
{
	pid_t pid;
	uint32_t k;
	int st;
	(void)argc;
	(void)argv;
	signal(SIGPIPE, SIG_IGN);
#if WL_TEST_MODE == 4
	/* the server of the program argv[1] (display memory in place): it runs on our socket, its status its own */
	(void)k;
	if (argc < 2 || !t_udmabuf_ok()) {
		printf("skipped (%s)\n", argc < 2 ? "no program" : "no /dev/udmabuf");
		return 0;
	}
	{
		pid_t srv;
		fflush(stdout);
		srv = start_server(1, 7, H_DMA);
		pid = fork();
		if (pid == 0) {
			execv(argv[1], argv + 1);
			_exit(127);
		}
		close(atoi(getenv("WAYLAND_SOCKET")));
		st = server_status(pid);
		CHECK(st == 0, "the program: exit %d", st);
		st = server_status(srv);
		CHECK(st == 0, "its server: exit %d", st);
	}
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
#endif
#if WL_TEST_MODE == 6
	/* self-hosted wl_seat / wl_keyboard / wl_pointer input test (CTIL_WLRAW_INPUT + hidwlraw.c) */
	(void)k;
	pid = fork();
	if (pid == 0) {
		pid_t srv = start_server(1, 12, 0);
		uint32_t d = 0, px = 0, py = 0, evw = 0;
		int16_t ax[6];
		int saw_a_down = 0, saw_a_up = 0, saw_up_down = 0, saw_up_up = 0, a_down_count = 0, r;
		failed = 0;
		CHECK(CTIL_N(win_available)() == 1, "seat server not taken");
		CHECK(CTIL_N(win_open)(0, 320, 240, 0) == 0, "seat window not opened");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_FOCUS, CTIL_WIN_FOCUS), "seat FOCUS not set");

		/* Trigger seat enter + key presses + pointer enter/motion/buttons */
		title("seat-press");
		for (r = 0; r < 200; r++) {
			CTIL_N(hidb_pump)();
			if (CTIL_N(hidb_keys)()[0x04] && CTIL_N(hidb_keys)()[0x52])
				break;
			sleep_ms(5);
		}
		CHECK(CTIL_N(hidb_keys)()[0xE1] == 1, "wl_keyboard.enter Left Shift not set");
		CHECK(CTIL_N(hidb_keys)()[0x04] == 1, "wl_keyboard.key A not pressed");
		CHECK(CTIL_N(hidb_keys)()[0x52] == 1, "wl_keyboard.key Up not pressed");
		CHECK(CTIL_N(hidb_stamp)(0) > 0, "wl_seat stamp 0");
		CHECK(CTIL_N(hidb_pad)(0, &d, ax) == 0 && (d & CTIL_HID_UP), "keypad Up not mapped (0x%x)", d);
		CHECK(CTIL_N(hidb_pad)(1, &d, ax) == -1, "slot 1 unexpectedly connected");
		/* Pointer at (80, 60) in 320x240 -> ~16384 each axis, both left (panel 0) and right (panel 1) held */
		CHECK(CTIL_N(hidb_pointer)(0, &px, &py) == 0, "pointer panel 0 not active");
		CHECK(px > 15000 && px < 18000 && py > 15000 && py < 18000, "pointer panel 0 pos %u,%u", px, py);
		CHECK(CTIL_N(hidb_pointer)(1, &px, &py) == 0, "pointer panel 1 not active");

		/* Hide cursor through wl_pointer.set_cursor */
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_CURSOR, 1);
		CTIL_N(host_win_pump)();

		/* Trigger key release + keyboard/pointer leave */
		title("seat-release");
		for (r = 0; r < 200; r++) {
			CTIL_N(hidb_pump)();
			if (!CTIL_N(hidb_keys)()[0x04] && !CTIL_N(hidb_keys)()[0x52] && !CTIL_N(hidb_keys)()[0xE1])
				break;
			sleep_ms(5);
		}
		CHECK(CTIL_N(hidb_keys)()[0x04] == 0, "key A still held");
		CHECK(CTIL_N(hidb_keys)()[0x52] == 0, "key Up not released on leave");
		CHECK(CTIL_N(hidb_keys)()[0xE1] == 0, "Left Shift not released on leave");
		CHECK(CTIL_N(hidb_pointer)(0, &px, &py) == -1, "pointer panel 0 still active after leave");
		CHECK(CTIL_N(hidb_pointer)(1, &px, &py) == -1, "pointer panel 1 still active after leave");

		/* Drain key event queue: verify A down (with Left Shift mod bit 1, repeat dropped), A up, Up down/up */
		while (CTIL_N(hidb_key_event)(&evw) == 0) {
			uint32_t u = evw & 0xFFFFu;
			int down = (evw >> 16) & 1;
			uint32_t mods = evw >> 24;
			if (u == 0x04u && down) {
				saw_a_down = 1;
				a_down_count++;
				CHECK((mods & 2u) != 0, "key A down missing Left Shift mod (0x%x)", mods);
			}
			if (u == 0x04u && !down)
				saw_a_up = 1;
			if (u == 0x52u && down)
				saw_up_down = 1;
			if (u == 0x52u && !down)
				saw_up_up = 1;
		}
		CHECK(saw_a_down && a_down_count == 1 && saw_a_up && saw_up_down && saw_up_up,
		      "key events a=%d(cnt=%d)/%d up=%d/%d", saw_a_down, a_down_count, saw_a_up, saw_up_down, saw_up_up);

		CTIL_N(win_close)(0);
		st = server_status(srv);
		CHECK(st == 0, "seat server: exit %d", st);
		printf("client: seat %s\n", failed ? "FAILED" : "wl_seat, wl_keyboard, wl_pointer, keymap fd, leave, release");
		fflush(stdout);
		_exit(failed ? 1 : 0);
	}
	st = server_status(pid);
	CHECK(st == 0, "seat run: exit %d", st);
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
#endif
#if WL_TEST_MODE == 5
	/* wayland_lease (winlease.c) against servers of ours, a child each (the back end's state is a run's): no lease
	   works here (no device to drive). The run's way (0) and the toplevel's build (2) then open a toplevel window
	   and show a picture in it; the lease's build (1) refuses. The server checks what was asked of it */
	{
		static const struct { int cs, has; const char *want; } lc[4] = {
			{ 8, H_LEASE, "DP-9" }, { 9, H_LEASE, "" }, { 10, H_LEASE, "HDMI-A-1" }, { 11, 0, "" } };
		(void)k;
		for (k = 0; k < 4; k++) {
			fflush(stdout);
			pid = fork();
			if (pid == 0) {
				pid_t srv = start_server(1, lc[k].cs, lc[k].has);
				int got;
				failed = 0;
				t_wl_lease = lc[k].want;
				got = CTIL_N(win_open)(0, 320, 240, 0);
				if (HOSTISA_WAYLAND_LEASE_DISPLAY == 1) {
					CHECK(got == -1, "lease case %d: the lease's build opened a window", lc[k].cs);
				} else {
					CHECK(got == 0, "lease case %d: no toplevel after the lease failed", lc[k].cs);
					if (got == 0) {
						shown(320, 240, 0);
						CTIL_N(win_close)(0);
					}
				}
				st = server_status(srv);
				CHECK(st == 0, "lease case %d: the server: exit %d", lc[k].cs, st);
				fflush(stdout);
				_exit(failed ? 1 : 0);
			}
			st = server_status(pid);
			CHECK(st == 0, "lease case %d: exit %d", lc[k].cs, st);
		}
	}
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
#endif
#if WL_TEST_MODE == 3
	(void)k;
	(void)pid;
	(void)st;
	CHECK(argc > 1, "wayland PROBE: the probe's path");
	if (argc > 1) {
		probe_case(argv[1], H_DMA | H_TEAR | H_FIFO | H_TIME | H_SYNC, "BX24");
		probe_case(argv[1], 0, "BX24");
		probe_case(argv[1], H_FIFO, NULL);
		/* a lease device that offers two connectors: :wl-drm-lease (no lease asked) */
		probe_case(argv[1], H_FIFO | H_LEASE, NULL);
		/* a display format the compositor does not take (AB24): no fact */
		probe_case(argv[1], H_DMA, "AB24");
	}
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
#endif
#if WL_TEST_MODE == 2
	(void)k;
	(void)pid;
	st = ways_case(5, 0);
	CHECK(st == 0, "the baked build without linux-dmabuf: exit %d", st);
	if (t_udmabuf_ok()) {
		st = ways_case(5, H_DMA);
		CHECK(st == 0, "the baked build with linux-dmabuf: exit %d", st);
	}
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
#endif
	/* each case in a child of its own, with a server of its own: the back end keeps a refusal for the run */
	pid = fork();
	if (pid == 0) {
		/* a server with no xdg_wm_base: refused, said; the connection closed, so the server ends */
		pid_t srv = start_server(0, 0, 0);
		CHECK(CTIL_N(win_available)() == 0, "a server with no xdg_wm_base taken");
		CHECK(CTIL_N(win_open)(0, 320, 240, 0) == -1, "a window opened with no xdg_wm_base");
		st = server_status(srv);
		CHECK(st == 0, "the server with no xdg_wm_base: exit %d", st);
		printf("client: %s\n", failed ? "FAILED" : "refused a server with no xdg_wm_base");
		fflush(stdout);
		_exit(failed ? 1 : 0);
	}
	st = server_status(pid);
	CHECK(st == 0, "the refusal's run: exit %d", st);
	pid = fork();
	if (pid == 0) {
		pid_t srv = start_server(1, 0, 0);
		uint64_t t0;
		int r;
		failed = 0;
		CHECK(CTIL_N(win_available)() == 1, "the test's server not taken");
		CHECK(CTIL_N(win_open)(0, 320, 240, 0) == 0, "no window");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_OPEN, "OPEN not set");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (320u | 240u << 16), "size %08x, 320x240 wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_FOCUS, CTIL_WIN_FOCUS), "FOCUS not set (activated)");
		CHECK(CTIL_N(win).display == (1920u | 1080u << 16), "display %08x, 1920x1080 wanted", CTIL_N(win).display);
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_REFRESH) == 60000, "refresh %u mHz, 60000 wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_REFRESH));
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_HOST) == CTIL_WIN_HOST_WAYLAND, "host %u",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_HOST));
		CHECK(CTIL_N(win_native)(0, CTIL_WIN_NATIVE_FD) != NULL, "no fd");
		/* two pictures; the stamps of their presentation */
		t0 = now_ns();
		for (k = 0; k < 2; k++) {
			show(320, 240, k);
			CTIL_N(host_win_pump)();
		}
		for (r = 0; r < 100 && CTIL_N(win).vsync_msc[0] < 1002; r++) {
			CTIL_N(host_win_pump)();
			sleep_ms(5);
		}
		CHECK(CTIL_N(win).vsync_msc[0] == 1002, "MSC %llu, 1002 wanted",
		      (unsigned long long)CTIL_N(win).vsync_msc[0]);
		CHECK(CTIL_N(win).vsync_ns[0] >= t0 && CTIL_N(win).vsync_ns[0] <= now_ns(), "UST not on our clock");
		/* fit 400x300 */
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_FIT, 400u | 300u << 16);
		CHECK(pump_until(CTIL_WIN_GET_PIXELS, ~0u, 400u | 300u << 16), "fit: size %08x, 400x300 wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		show(320, 240, 2);
		/* full screen, and back */
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_MODE, CTIL_WIN_BORDERLESS);
		CHECK(pump_until(CTIL_WIN_GET_MODE, ~0u, CTIL_WIN_BORDERLESS), "mode %u, borderless wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_MODE));
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (1920u | 1080u << 16), "full screen size %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		show(320, 240, 3);
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_MODE, CTIL_WIN_WINDOWED);
		CHECK(pump_until(CTIL_WIN_GET_MODE, ~0u, CTIL_WIN_WINDOWED), "mode %u, windowed wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_MODE));
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (400u | 300u << 16), "windowed size %08x, 400x300",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		/* maximised and tiled: flag set, want-fit must not shrink, un-maximise restores floating 400x300 */
		title("maximise");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, CTIL_WIN_MAXIMISED), "MAXIMISED not set");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (1920u | 1036u << 16), "maximised size %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_FIT, 320u | 240u << 16);
		CTIL_N(host_win_pump)();
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (1920u | 1036u << 16), "fit shrank maximised %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		title("unmaximise");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, 0), "MAXIMISED not cleared");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (400u | 300u << 16), "restored size %08x, 400x300",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		title("tile");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, CTIL_WIN_MAXIMISED), "tiled MAXIMISED not set");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (960u | 1036u << 16), "tiled size %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_FIT, 320u | 240u << 16);
		CTIL_N(host_win_pump)();
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (960u | 1036u << 16), "fit shrank tiled %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		title("unmaximise");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, 0), "tiled MAXIMISED not cleared");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (400u | 300u << 16), "untiled size %08x, 400x300",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		/* non-zero un-maximise configure equal to current size: compositor's size must win over windowed_w/h */
		title("maximise");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, CTIL_WIN_MAXIMISED), "re-MAXIMISED not set");
		title("unmaximise-same");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, 0), "unmaximise-same MAXIMISED not cleared");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (1920u | 1036u << 16),
		      "unmaximise-same overwritten to %08x, 1920x1036 wanted",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		/* restore floating 400x300, then maximised -> fullscreen -> windowed preserves original floating 400x300 */
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_FIT, 400u | 300u << 16);
		CHECK(pump_until(CTIL_WIN_GET_PIXELS, ~0u, 400u | 300u << 16), "re-fit 400x300: got %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		title("maximise");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_MAXIMISED, CTIL_WIN_MAXIMISED), "fs-from-max not set");
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_MODE, CTIL_WIN_BORDERLESS);
		CHECK(pump_until(CTIL_WIN_GET_MODE, ~0u, CTIL_WIN_BORDERLESS), "fs-from-max mode not borderless");
		CTIL_N(host_win_want)(0, CTIL_WIN_WANT_MODE, CTIL_WIN_WINDOWED);
		CHECK(pump_until(CTIL_WIN_GET_MODE, ~0u, CTIL_WIN_WINDOWED), "fs-from-max return not windowed");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (400u | 300u << 16),
		      "fs-from-max lost floating 400x300: got %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS));
		/* a dma-buf: refused, said */
		CHECK(CTIL_N(win_dmabuf_import)(0, 0, -1, 64, 64, 256, 0, 0x34325258u, 0) == -1, "a dma-buf taken");
		/* the title, then the server's close */
		title("bye");
		CHECK(pump_until(CTIL_WIN_GET_FLAGS, CTIL_WIN_CLOSE, CTIL_WIN_CLOSE), "CLOSE not set");
		CHECK(CTIL_N(host_win_stamp)(0, CTIL_WIN_STAMP_CLOSE) != 0, "no close stamp");
		CTIL_N(win_close)(0);
		st = server_status(srv);
		CHECK(st == 0, "the server: exit %d", st);
		printf("client: %s\n", failed ? "FAILED" : "open, ping, pictures, vsync, fit, full screen, title, close");
		fflush(stdout);
		_exit(failed ? 1 : 0);
	}
	st = server_status(pid);
	CHECK(st == 0, "the window's run: exit %d", st);
#if CTIL_WIN_N > 1
	pid = fork();
	if (pid == 0) {
		/* the multiplexer: two windows on the one connection, each its own surface, pictures, stamps and
		   events; window 1's close is its own (the run's to end: window-events), window 0 goes on */
		pid_t srv = start_server(1, 1, 0);
		int r;
		failed = 0;
		CHECK(CTIL_N(win_open)(0, 320, 240, 0) == 0, "no window 0");
		CHECK(CTIL_N(win_open)(1, 256, 192, 0) == 0, "no window 1");
		CHECK(CTIL_N(host_win_get)(1, CTIL_WIN_GET_FLAGS) & CTIL_WIN_OPEN, "window 1: OPEN not set");
		CHECK(CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS) == (320u | 240u << 16) &&
		      CTIL_N(host_win_get)(1, CTIL_WIN_GET_PIXELS) == (256u | 192u << 16), "sizes %08x %08x",
		      CTIL_N(host_win_get)(0, CTIL_WIN_GET_PIXELS), CTIL_N(host_win_get)(1, CTIL_WIN_GET_PIXELS));
		CHECK(pump_until_of(1, CTIL_WIN_GET_FLAGS, CTIL_WIN_FOCUS, CTIL_WIN_FOCUS), "window 1: FOCUS not set");
		for (r = 0; r < 2; r++) {
			show_of(0, 320, 240, (uint32_t)r);
			show_of(1, 256, 192, (uint32_t)r);
			CTIL_N(host_win_pump)();
		}
		for (r = 0; r < 100 && (CTIL_N(win).vsync_msc[0] < 1002 || CTIL_N(win).vsync_msc[1] < 1002); r++) {
			CTIL_N(host_win_pump)();
			sleep_ms(5);
		}
		CHECK(CTIL_N(win).vsync_msc[0] == 1002 && CTIL_N(win).vsync_msc[1] == 1002, "MSC %llu and %llu, 1002 each",
		      (unsigned long long)CTIL_N(win).vsync_msc[0], (unsigned long long)CTIL_N(win).vsync_msc[1]);
		title_of(0, "top");
		title_of(1, "bye");
		CHECK(pump_until_of(1, CTIL_WIN_GET_FLAGS, CTIL_WIN_CLOSE, CTIL_WIN_CLOSE), "window 1: CLOSE not set");
		CHECK(!(CTIL_N(host_win_get)(0, CTIL_WIN_GET_FLAGS) & CTIL_WIN_CLOSE), "window 0 closed by window 1's");
		CTIL_N(win_close)(1);
		/* window 0 alone: still shown, on the same connection */
		show_of(0, 320, 240, 2);
		CTIL_N(host_win_pump)();
		for (r = 0; r < 100 && CTIL_N(win).vsync_msc[0] < 1003; r++) {
			CTIL_N(host_win_pump)();
			sleep_ms(5);
		}
		CHECK(CTIL_N(win).vsync_msc[0] == 1003, "window 0 after window 1's close: MSC %llu, 1003 wanted",
		      (unsigned long long)CTIL_N(win).vsync_msc[0]);
		/* the direct paths: not for a multiplexer's windows yet, said */
		CHECK(CTIL_N(win_dmabuf_import)(0, 0, -1, 64, 64, 256, 0, 0x34325258u, 0) == -1, "a dma-buf taken");
		CTIL_N(win_close)(0);
		st = server_status(srv);
		CHECK(st == 0, "the server: exit %d", st);
		printf("client: %s\n", failed ? "FAILED" : "two windows: open, pictures, vsync each, titles, one closed");
		fflush(stdout);
		_exit(failed ? 1 : 0);
	}
	st = server_status(pid);
	CHECK(st == 0, "the multiplexer's run: exit %d", st);
#endif
#if WL_TEST_MODE == 0 && CTIL_WIN_N == 1
	st = ways_case(2, H_DMA | H_TEAR | H_FIFO | H_TIME | H_SYNC | H_PITCH256);
	CHECK(st == 0, "the direct ways: exit %d", st);
	st = ways_case(3, H_DMA);
	CHECK(st == 0, "the implicit latch: exit %d", st);
	st = ways_case(14, H_DMA | H_TEAR | H_FIFO | H_TIME | H_SYNC);
	CHECK(st == 0, "vk zero-copy dma-buf + syncobj: exit %d", st);
	st = ways_case(13, 0);
	CHECK(st == 0, "vk lazy picture fallback: exit %d", st);
#elif WL_TEST_MODE == 1
	st = ways_case(4, H_DMA | H_TEAR | H_FIFO | H_TIME | H_SYNC);
	CHECK(st == 0, "the floor's build: exit %d", st);
#endif
	printf("%s\n", failed ? "FAILED" : "PASS");
	return failed ? 1 : 0;
}
