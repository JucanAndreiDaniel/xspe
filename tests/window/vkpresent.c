/* vkpresent.c - self-hosted Vulkan non-WSI dma-buf presentation test for wayland_raw, wayland_raw_iouring and
 * linux_kms (tests/window/vkpresent.cmake), without a desktop compositor or real display.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Links the real Vulkan device layer (vulkan/present.c + vulkan/vulkan.c), unix resolute (unix/unix.c) and the
 * chosen window back end (winwlraw.c or winkms.c) with zero libwayland-client and zero SDL 3 dependencies.
 * On wayland_raw / wayland_raw_iouring: forks a self-hosted Wayland compositor on a socketpair (WAYLAND_SOCKET)
 * advertising wl_compositor, wl_shm, xdg_wm_base, zwp_linux_dmabuf_v1 (v4) and wp_linux_drm_syncobj_v1 (when a DRM
 * render node is present), opens a Vulkan window (host_vkp_open), presents four frames across the three dma-buf slots
 * (or the counted picture fallback on a device without dma-buf export), and closes cleanly.
 * On linux_kms: verifies clean compilation, zero WSI/SDL3/libwayland links, and clean refusal on a missing card.
 */
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE 1
#endif
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __linux__
#include <linux/types.h>
#include <drm/drm.h>
#endif

#include "window.h"
#include "vulkan.h"
#include "setting.h"

/* Minimal symbols unix.c references when linked without a machine kit */
const struct ctil_state_var CTIL_N(state)[] = { { NULL, NULL, 0 } };

#if defined(CTIL_WINDOW_WAYLAND)
/* ---- self-hosted Wayland compositor (socketpair, no desktop compositor) ---- */
static uint32_t out_buf[4096], out_n;
static int sfd, out_fd = -1;

static uint32_t *ev(uint32_t id, uint32_t op, uint32_t words)
{
	uint32_t *p = out_buf + out_n;
	p[0] = id;
	p[1] = op | ((words + 2) * 4) << 16;
	out_n += words + 2;
	return p + 2;
}

static uint32_t str_words(const char *s)
{
	return 1 + ((uint32_t)strlen(s) + 4) / 4;
}

static uint32_t *put_str(uint32_t *p, const char *s)
{
	uint32_t n = (uint32_t)strlen(s) + 1;
	p[0] = n;
	memset(p + 1, 0, ((n + 3) / 4) * 4);
	memcpy(p + 1, s, n);
	return p + 1 + (n + 3) / 4;
}

static void s_flush(void)
{
	if (!out_n)
		return;
	if (out_fd >= 0) {
		struct iovec iv = { out_buf, out_n * 4 };
		union {
			char b[CMSG_SPACE(sizeof(int))];
			struct cmsghdr align;
		} c;
		struct msghdr m;
		struct cmsghdr *h;
		memset(&m, 0, sizeof m);
		memset(&c, 0, sizeof c);
		m.msg_iov = &iv;
		m.msg_iovlen = 1;
		m.msg_control = c.b;
		m.msg_controllen = sizeof c.b;
		h = CMSG_FIRSTHDR(&m);
		h->cmsg_level = SOL_SOCKET;
		h->cmsg_type = SCM_RIGHTS;
		h->cmsg_len = CMSG_LEN(sizeof(int));
		memcpy(CMSG_DATA(h), &out_fd, sizeof(int));
		(void)sendmsg(sfd, &m, 0);
		close(out_fd);
		out_fd = -1;
	} else {
		ssize_t r = send(sfd, out_buf, out_n * 4, 0);
		(void)r;
	}
	out_n = 0;
}

static void send_dmabuf_feedback(uint32_t id, uint64_t dev_id)
{
	uint8_t tab[16];
	uint32_t fmt = 0x34325258u; /* XR24 */
	uint16_t idx = 0;
	uint32_t *q;
	int fd = (int)syscall(SYS_memfd_create, "dmabuf-fmt", 1u /* MFD_CLOEXEC */);
	if (fd < 0)
		return;
	memset(tab, 0, sizeof tab);
	memcpy(tab, &fmt, 4);
	if (write(fd, tab, sizeof tab) != (ssize_t)sizeof tab) {
		close(fd);
		return;
	}
	s_flush();
	out_fd = fd;
	ev(id, 1, 1)[0] = (uint32_t)sizeof tab; /* format_table(fd, size) */
	s_flush();
	q = ev(id, 2, 3); /* main_device(array) */
	q[0] = (uint32_t)sizeof dev_id;
	memcpy(q + 1, &dev_id, sizeof dev_id);
	q = ev(id, 4, 3); /* tranche_target_device(array) */
	q[0] = (uint32_t)sizeof dev_id;
	memcpy(q + 1, &dev_id, sizeof dev_id);
	q = ev(id, 5, 2); /* tranche_formats(array) */
	q[0] = 2;
	q[1] = idx;
	ev(id, 6, 1)[0] = 1; /* tranche_flags: scanout */
	ev(id, 3, 0);        /* tranche_done */
	ev(id, 0, 0);        /* done */
}

static int wl_server(int fd)
{
	uint8_t in[65536];
	uint32_t n = 0, reg = 0, comp = 0, shm = 0, wm = 0, dmabuf = 0, syncmgr = 0;
	uint32_t surf = 0, xsurf = 0, top = 0, syncsurf = 0, tl_id = 0;
	uint32_t commits = 0, dma_commits = 0, sync_commits = 0, attached = 0, shown = 0;
	uint32_t acked = 0, configured = 0, acq_set = 0;
	uint64_t rel_pt = 0, dev_id = 0;
	uint8_t is_params[4096], is_dmabuf[4096];
	int rfd = -1, fds[32], nfds = 0;
	uint32_t tl_handle = 0;
	memset(is_params, 0, sizeof is_params);
	memset(is_dmabuf, 0, sizeof is_dmabuf);
	sfd = fd;
#ifdef __linux__
	for (int k = 128; k < 192 && rfd < 0; k++) {
		char path[32];
		struct stat st;
		snprintf(path, sizeof path, "/dev/dri/renderD%d", k);
		rfd = open(path, O_RDWR | O_CLOEXEC);
		if (rfd >= 0 && fstat(rfd, &st) == 0)
			dev_id = (uint64_t)st.st_rdev;
	}
#endif
	for (;;) {
		struct iovec iv = { in + n, sizeof in - n };
		union {
			char b[CMSG_SPACE(sizeof(int) * 16)];
			struct cmsghdr align;
		} c;
		struct msghdr m;
		struct cmsghdr *h;
		ssize_t r;
		uint32_t at = 0;
		memset(&m, 0, sizeof m);
		m.msg_iov = &iv;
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
				int got[16], cnt = (int)((h->cmsg_len - CMSG_LEN(0)) / sizeof(int)), k;
				memcpy(got, CMSG_DATA(h), sizeof(int) * (size_t)cnt);
				for (k = 0; k < cnt; k++) {
					if (nfds < 32)
						fds[nfds++] = got[k];
					else
						close(got[k]);
				}
			}
		n += (uint32_t)r;
		while (n - at >= 8) {
			const uint32_t *w = (const uint32_t *)(void *)(in + at);
			uint32_t id = w[0], op = w[1] & 0xFFFF, sz = w[1] >> 16;
			const uint32_t *p = w + 2;
			uint32_t words = (sz - 8) / 4;
			if (sz < 8 || n - at < sz)
				break;
			if (id == 1 && op == 0 && words >= 1) {
				ev(p[0], 0, 1)[0] = 1; /* wl_callback.done */
			} else if (id == 1 && op == 1 && words >= 1) {
				static const char *const gname[5] = {
					"wl_compositor", "wl_shm", "xdg_wm_base",
					"zwp_linux_dmabuf_v1", "wp_linux_drm_syncobj_manager_v1"
				};
				static const uint32_t gver[5] = { 4, 1, 1, 4, 1 };
				uint32_t cnt = rfd >= 0 ? 5u : 4u, k;
				reg = p[0];
				for (k = 0; k < cnt; k++) {
					uint32_t *q = ev(reg, 0, 1 + str_words(gname[k]) + 1);
					q[0] = k + 1;
					q = put_str(q + 1, gname[k]);
					q[0] = gver[k];
				}
			} else if (id == reg && op == 0 && words >= 4) {
				uint32_t name = p[0], nid = p[words - 1];
				if (name == 1)
					comp = nid;
				else if (name == 2)
					shm = nid;
				else if (name == 3)
					wm = nid;
				else if (name == 4)
					dmabuf = nid;
				else if (name == 5)
					syncmgr = nid;
			} else if (id == comp && op == 0 && words >= 1) {
				surf = p[0];
			} else if (id == shm && op == 0 && words >= 2) {
				if (nfds > 0) {
					close(fds[0]);
					memmove(fds, fds + 1, sizeof(int) * (size_t)--nfds);
				}
			} else if (id == dmabuf && op == 1 && words >= 1) {
				if (p[0] < sizeof is_params)
					is_params[p[0]] = 1;
			} else if (id == dmabuf && (op == 2 || op == 3) && words >= 1) {
				send_dmabuf_feedback(p[0], dev_id);
			} else if (id < sizeof is_params && is_params[id]) {
				if (op == 1) { /* add(fd, ...) */
					if (nfds > 0) {
						close(fds[0]);
						memmove(fds, fds + 1, sizeof(int) * (size_t)--nfds);
					}
				} else if (op == 3 && words >= 5) { /* create_immed(buffer_id, w, h, fmt, flags) */
					if (p[0] < sizeof is_dmabuf)
						is_dmabuf[p[0]] = 1;
				} else if (op == 0) {
					is_params[id] = 0;
				}
			} else if (id == syncmgr && op == 1 && words >= 2) {
				syncsurf = p[0];
			} else if (id == syncmgr && op == 2 && words >= 1) {
				int tfd = -1;
				tl_id = p[0];
				if (nfds > 0) {
					tfd = fds[0];
					memmove(fds, fds + 1, sizeof(int) * (size_t)--nfds);
				}
#ifdef __linux__
				if (rfd >= 0 && tfd >= 0) {
					struct drm_syncobj_handle hd;
					memset(&hd, 0, sizeof hd);
					hd.fd = tfd;
					if (ioctl(rfd, DRM_IOCTL_SYNCOBJ_FD_TO_HANDLE, &hd) == 0)
						tl_handle = hd.handle;
				}
#endif
				if (tfd >= 0)
					close(tfd);
			} else if (syncsurf && id == syncsurf) {
				if (op == 1 && words >= 3) {
					acq_set = 1;
				} else if (op == 2 && words >= 3) {
					rel_pt = (uint64_t)p[1] << 32 | p[2];
				} else if (op == 0) {
					syncsurf = 0;
				}
			} else if (id == wm && op == 2 && words >= 2) {
				xsurf = p[0];
			} else if (id == xsurf && op == 1 && words >= 1) {
				top = p[0];
			} else if (id == xsurf && op == 4 && words >= 1) {
				acked = p[0];
			} else if (id == surf && op == 1 && words >= 1) {
				attached = p[0];
			} else if (id == surf && op == 6) {
				if (!configured) {
					uint32_t *q = ev(top, 0, 4);
					q[0] = 320;
					q[1] = 240;
					q[2] = 4;
					q[3] = 4; /* activated */
					ev(xsurf, 0, 1)[0] = 42;
					configured = 1;
				} else if (attached) {
					commits++;
					if (attached < sizeof is_dmabuf && is_dmabuf[attached])
						dma_commits++;
					if (acq_set) {
						sync_commits++;
						acq_set = 0;
#ifdef __linux__
						if (rfd >= 0 && tl_handle && rel_pt) {
							struct drm_syncobj_timeline_array ta;
							memset(&ta, 0, sizeof ta);
							ta.handles = (uintptr_t)&tl_handle;
							ta.points = (uintptr_t)&rel_pt;
							ta.count_handles = 1;
							(void)ioctl(rfd, DRM_IOCTL_SYNCOBJ_TIMELINE_SIGNAL, &ta);
						}
#endif
					} else if (shown && shown != attached) {
						ev(shown, 0, 0); /* wl_buffer.release */
					}
					shown = attached;
					attached = 0;
				}
			}
			at += sz;
		}
		memmove(in, in + at, n - at);
		n -= at;
		s_flush();
	}
	(void)tl_id;
	while (nfds > 0)
		close(fds[--nfds]);
	if (rfd >= 0)
		close(rfd);
	printf("vkpresent server: configured=%u acked=%u commits=%u dmabuf=%u syncobj=%u\n",
	       configured, acked, commits, dma_commits, sync_commits);
	fflush(stdout);
	return (configured && acked == 42 && commits >= 4) ? 0 : 1;
}
#endif

void CTIL_N(main)(void)
{
	signal(SIGPIPE, SIG_IGN);
#if defined(CTIL_WINDOW_WAYLAND)
	{
		int sv[2], st = 0, r;
		char v[16];
		pid_t pid;
		if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv) != 0)
			exit(1);
		pid = fork();
		if (pid == 0) {
			close(sv[0]);
			_exit(wl_server(sv[1]));
		}
		close(sv[1]);
		snprintf(v, sizeof v, "%d", sv[0]);
		setenv("WAYLAND_SOCKET", v, 1);
		unsetenv("WAYLAND_DISPLAY");
		/* Pick device 0 explicitly so native builds whose vklimits.h pins a hardware GPU still exercise
		   lavapipe when vkpresent.cmake supplies VK_DRIVER_FILES=${LVP}. */
		CTIL_N(setting_put)("VK_DEVICE", "--vk-device", "0");
		r = CTIL_N(host_vkp_open)(320, 240, 1);
		if (r == -1) {
			printf("skipped: no Vulkan device available\n");
			CTIL_N(win_close)(0);
			close(sv[0]);
			waitpid(pid, &st, 0);
			return;
		}
		if (r != 0) {
			fprintf(stderr, "FAIL: host_vkp_open returned %d\n", r);
			exit(1);
		}
		for (int f = 0; f < 4; f++) {
			CTIL_N(host_vkp_frame_begin)();
			if (CTIL_N(host_vkp_frame_end)(0) != 0) {
				fprintf(stderr, "FAIL: host_vkp_frame_end(%d)\n", f);
				CTIL_N(host_vkp_close)();
				exit(1);
			}
			for (int p = 0; p < 10; p++) {
				struct timespec ts = { 0, 1000000 };
				CTIL_N(host_vkp_poll)();
				nanosleep(&ts, NULL);
			}
		}
		CTIL_N(host_vkp_close)();
		waitpid(pid, &st, 0);
		if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) {
			fprintf(stderr, "FAIL: self-hosted Wayland server exited %d\n", st);
			exit(1);
		}
		printf("vkpresent (" CTIL_WINDOW_HOST "): PASS\n");
		return;
	}
#elif defined(CTIL_WINDOW_KMS)
	{
		int r;
		CTIL_N(setting_put)("DRM_DEV", "--drm-dev", "/dev/dri/no-such-card");
		r = CTIL_N(host_vkp_open)(320, 240, 1);
		if (r != -2) {
			fprintf(stderr, "FAIL: linux_kms host_vkp_open on missing card returned %d, want -2\n", r);
			exit(1);
		}
		printf("vkpresent (linux_kms): PASS\n");
		return;
	}
#else
	printf("vkpresent: PASS\n");
#endif
}
