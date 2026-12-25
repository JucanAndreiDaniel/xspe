/* linux_menu_test.c - automated headless Wayland (self-hosted socketpair server) and X11 (Xvfb)
 * verification harness for the zero-SDL native Linux Lisp menu binaries (xspe-wayland, xspe-x11).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE 1
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "xraw.c"

/* ---- self-hosted Wayland server for xspe-wayland ------------------------------------------------ */

static int s_fd = -1;
static uint8_t s_out[65536];
static size_t s_out_n;
static uint32_t s_serial = 10;

static void wl_flush(void)
{
	size_t off = 0;
	while (off < s_out_n) {
		ssize_t r = send(s_fd, s_out + off, s_out_n - off, MSG_NOSIGNAL);
		if (r <= 0)
			break;
		off += (size_t)r;
	}
	s_out_n = 0;
}

static uint32_t *wl_ev(uint32_t obj, uint16_t op, uint32_t nwords)
{
	size_t bytes = (size_t)(2 + nwords) * 4;
	uint32_t *p;
	if (s_out_n + bytes > sizeof s_out)
		wl_flush();
	p = (uint32_t *)(void *)(s_out + s_out_n);
	p[0] = obj;
	p[1] = ((uint32_t)bytes << 16) | op;
	s_out_n += bytes;
	return p + 2;
}

static void wl_global(uint32_t reg, uint32_t name, const char *iface, uint32_t ver)
{
	size_t len = strlen(iface) + 1;
	uint32_t sw = (uint32_t)((len + 3) / 4);
	uint32_t *p = wl_ev(reg, 0, 3 + sw);
	p[0] = name;
	p[1] = (uint32_t)len;
	memset(p + 2, 0, (size_t)sw * 4);
	memcpy(p + 2, iface, len);
	p[2 + sw] = ver;
}

static uint64_t mono_ms(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000ull + (uint64_t)ts.tv_nsec / 1000000ull;
}

static int run_wayland(const char *bin, const char *dir, const char *conf)
{
	int sv[2], st = 0;
	char fd_str[32];
	pid_t pid;
	uint8_t in[65536];
	size_t n = 0;
	uint32_t reg_id = 0, comp_id = 0, shm_id = 0, wm_id = 0, seat_id = 0, out_id = 0;
	uint32_t surf_id = 0, xdg_surf_id = 0, top_id = 0, kb_id = 0, ptr_id = 0;
	uint32_t attached_buf = 0;
	uint32_t configured = 0, acked = 0, commits = 0, nav_sent = 0, esc_sent = 0, close_sent = 0;
	uint64_t deadline = mono_ms() + 15000ull;

	if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv) != 0) {
		perror("socketpair");
		return 1;
	}
	pid = fork();
	if (pid < 0) {
		perror("fork");
		return 1;
	}
	if (pid == 0) {
		close(sv[1]);
		snprintf(fd_str, sizeof fd_str, "%d", sv[0]);
		setenv("WAYLAND_SOCKET", fd_str, 1);
		unsetenv("WAYLAND_DISPLAY");
		unsetenv("DISPLAY");
		setenv("HOME", dir, 1);
		setenv("XDG_CONFIG_HOME", dir, 1);
		execl(bin, bin, dir, conf, (char *)NULL);
		perror("execl");
		_exit(127);
	}
	close(sv[0]);
	s_fd = sv[1];

	for (;;) {
		struct pollfd pfd;
		uint8_t cbuf[512];
		struct iovec iov;
		struct msghdr msg;
		ssize_t r;
		size_t at = 0;
		int pr;

		if (mono_ms() > deadline) {
			fprintf(stderr, "FAIL: wayland menu timed out (commits=%u nav=%u esc=%u)\n",
				commits, nav_sent, esc_sent);
			kill(pid, SIGKILL);
			waitpid(pid, &st, 0);
			close(s_fd);
			return 1;
		}
		pfd.fd = s_fd;
		pfd.events = POLLIN;
		pr = poll(&pfd, 1, 200);
		if (pr < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (pr == 0) {
			if (nav_sent && !esc_sent && kb_id) {
				uint32_t *q = wl_ev(kb_id, 3, 4);
				q[0] = ++s_serial; q[1] = 100; q[2] = 1; q[3] = 1; /* KEY_ESC press */
				q = wl_ev(kb_id, 3, 4);
				q[0] = ++s_serial; q[1] = 101; q[2] = 1; q[3] = 0; /* KEY_ESC release */
				esc_sent = 1;
				wl_flush();
			} else if (esc_sent && !close_sent && top_id) {
				wl_ev(top_id, 1, 0); /* xdg_toplevel.close */
				close_sent = 1;
				wl_flush();
			}
			continue;
		}
		memset(&msg, 0, sizeof msg);
		iov.iov_base = in + n;
		iov.iov_len = sizeof in - n;
		msg.msg_iov = &iov;
		msg.msg_iovlen = 1;
		msg.msg_control = cbuf;
		msg.msg_controllen = sizeof cbuf;
		r = recvmsg(s_fd, &msg, 0);
		if (r <= 0)
			break;
		n += (size_t)r;
		for (struct cmsghdr *cm = CMSG_FIRSTHDR(&msg); cm; cm = CMSG_NXTHDR(&msg, cm)) {
			if (cm->cmsg_level == SOL_SOCKET && cm->cmsg_type == SCM_RIGHTS) {
				int nf = (int)((cm->cmsg_len - CMSG_LEN(0)) / sizeof(int));
				int *fp = (int *)(void *)CMSG_DATA(cm);
				for (int i = 0; i < nf; i++)
					close(fp[i]);
			}
		}
		while (n - at >= 8) {
			uint32_t id, hdr, sz, op, *p;
			memcpy(&id, in + at, 4);
			memcpy(&hdr, in + at + 4, 4);
			sz = hdr >> 16;
			op = hdr & 0xFFFFu;
			if (sz < 8 || sz > n - at)
				break;
			p = (uint32_t *)(void *)(in + at + 8);
			if (id == 1 && op == 0) { /* wl_display.sync */
				uint32_t *q = wl_ev(p[0], 0, 1);
				q[0] = ++s_serial;
			} else if (id == 1 && op == 1) { /* wl_display.get_registry */
				reg_id = p[0];
				wl_global(reg_id, 1, "wl_compositor", 4);
				wl_global(reg_id, 2, "wl_shm", 1);
				wl_global(reg_id, 3, "xdg_wm_base", 2);
				wl_global(reg_id, 4, "wl_seat", 7);
				wl_global(reg_id, 5, "wl_output", 2);
			} else if (id == reg_id && op == 0) { /* wl_registry.bind */
				uint32_t name = p[0], slen = p[1], sw = (slen + 3) / 4;
				uint32_t new_id = p[2 + sw + 1];
				if (name == 1) comp_id = new_id;
				else if (name == 2) shm_id = new_id;
				else if (name == 3) wm_id = new_id;
				else if (name == 4) {
					uint32_t *q;
					seat_id = new_id;
					q = wl_ev(seat_id, 0, 1);
					q[0] = 3u; /* WL_SEAT_CAPABILITY_POINTER | KEYBOARD */
				} else if (name == 5) {
					uint32_t *q;
					out_id = new_id;
					q = wl_ev(out_id, 1, 4); /* wl_output.mode */
					q[0] = 3u; q[1] = 1280; q[2] = 720; q[3] = 60000;
					wl_ev(out_id, 2, 0); /* wl_output.done */
				}
			} else if (id == comp_id && op == 0) {
				surf_id = p[0];
			} else if (id == shm_id && op == 0) {
				/* wl_shm.create_pool: fd already closed above */
			} else if (id == wm_id && op == 2) {
				xdg_surf_id = p[0];
			} else if (id == xdg_surf_id && op == 1) { /* get_toplevel */
				uint32_t *q;
				top_id = p[0];
				q = wl_ev(top_id, 0, 4); /* xdg_toplevel.configure(1280, 720, [4]) */
				q[0] = 1280; q[1] = 720; q[2] = 4; q[3] = 4;
				q = wl_ev(xdg_surf_id, 0, 1); /* xdg_surface.configure */
				q[0] = 42;
				configured++;
			} else if (id == xdg_surf_id && op == 4) { /* ack_configure */
				acked = p[0];
			} else if (id == seat_id && op == 0) { /* get_pointer */
				ptr_id = p[0];
			} else if (id == seat_id && op == 1) { /* get_keyboard */
				kb_id = p[0];
			} else if (id == surf_id && op == 1) { /* wl_surface.attach */
				attached_buf = p[0];
			} else if (id == surf_id && op == 6) { /* wl_surface.commit */
				if (attached_buf) {
					commits++;
					wl_ev(attached_buf, 0, 0); /* wl_buffer.release */
					attached_buf = 0;
				}
				if (commits >= 1 && !nav_sent && kb_id && ptr_id && surf_id) {
					uint32_t *q;
					/* keyboard enter + Right, Down, Left navigation */
					q = wl_ev(kb_id, 1, 3);
					q[0] = ++s_serial; q[1] = surf_id; q[2] = 0;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 10; q[2] = 106; q[3] = 1;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 11; q[2] = 106; q[3] = 0;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 12; q[2] = 108; q[3] = 1;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 13; q[2] = 108; q[3] = 0;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 14; q[2] = 105; q[3] = 1;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 15; q[2] = 105; q[3] = 0;
					/* pointer enter + motion + left click */
					q = wl_ev(ptr_id, 0, 4);
					q[0] = ++s_serial; q[1] = surf_id; q[2] = 640u << 8; q[3] = 360u << 8;
					q = wl_ev(ptr_id, 2, 3);
					q[0] = 16; q[1] = 300u << 8; q[2] = 260u << 8;
					q = wl_ev(ptr_id, 3, 4);
					q[0] = ++s_serial; q[1] = 17; q[2] = 0x110u; q[3] = 1;
					q = wl_ev(ptr_id, 3, 4);
					q[0] = ++s_serial; q[1] = 18; q[2] = 0x110u; q[3] = 0;
					wl_ev(ptr_id, 5, 0); /* wl_pointer.frame */
					nav_sent = 1;
				} else if (commits >= 2 && nav_sent && !esc_sent && kb_id) {
					uint32_t *q;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 30; q[2] = 1; q[3] = 1;
					q = wl_ev(kb_id, 3, 4); q[0] = ++s_serial; q[1] = 31; q[2] = 1; q[3] = 0;
					esc_sent = 1;
				} else if (commits >= 4 && esc_sent && !close_sent && top_id) {
					wl_ev(top_id, 1, 0); /* xdg_toplevel.close */
					close_sent = 1;
				}
			}
			at += sz;
		}
		memmove(in, in + at, n - at);
		n -= at;
		wl_flush();
	}
	close(s_fd);
	waitpid(pid, &st, 0);
	printf("wayland menu: configured=%u acked=%u seat=%u kb=%u ptr=%u commits=%u nav=%u esc=%u exit=%d\n",
	       configured, acked, seat_id != 0, kb_id != 0, ptr_id != 0, commits, nav_sent, esc_sent,
	       WIFEXITED(st) ? WEXITSTATUS(st) : -1);
	fflush(stdout);
	if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
		return 1;
	if (!configured || acked != 42 || !seat_id || !kb_id || !ptr_id || commits < 2 || !nav_sent)
		return 1;
	return 0;
}

/* ---- headless X11 (Xvfb) driver for xspe-x11 using raw X11 wire protocol (xraw.c) --------------- */

enum { XK_ATOM = XK_USER, XK_TREE };
static uint32_t g_atom, g_child_win;

static inline void xr_on_event(const uint8_t *p, uint32_t len) { (void)p; (void)len; }
static inline void xr_on_error(uint32_t seq, const uint8_t *err) { (void)seq; (void)err; }
static inline void xr_on_reply(uint16_t kind, uint16_t arg, uint32_t seq, const uint8_t *p, uint32_t len, const uint8_t *err)
{
	(void)arg;
	(void)seq;
	if (!p || err)
		return;
	if (kind == XK_ATOM && len >= 12) {
		g_atom = get32(p + 8);
	} else if (kind == XK_TREE && len >= 32) {
		uint16_t nch = get16(p + 16);
		if (nch > 0 && len >= 32u + (uint32_t)nch * 4u)
			g_child_win = get32(p + 32);
	}
}

static uint32_t x11_intern(const char *name)
{
	uint32_t n = (uint32_t)strlen(name), bytes = 8 + pad4(n);
	uint8_t *q = xr_req(16 /* InternAtom */, 0, bytes);
	uint32_t seq;
	if (!q)
		return 0;
	put16(q + 4, n);
	put16(q + 6, 0);
	memcpy(q + 8, name, n);
	g_atom = 0;
	seq = xr_expect(XK_ATOM, 0);
	xr_wait(seq);
	return g_atom;
}

static void x11_send_key(uint32_t win, uint8_t type, uint8_t keycode)
{
	uint8_t ev[32];
	uint8_t *q = xr_req(25 /* SendEvent */, 0, 44);
	if (!q)
		return;
	memset(ev, 0, sizeof ev);
	ev[0] = type; /* 2=KeyPress, 3=KeyRelease */
	ev[1] = keycode;
	put32(ev + 8, X.root);
	put32(ev + 12, win);
	put32(q + 4, win);
	put32(q + 8, (type == 2) ? 1u : 2u); /* KeyPressMask / KeyReleaseMask */
	memcpy(q + 12, ev, 32);
}

static void x11_send_close(uint32_t win, uint32_t wm_proto, uint32_t wm_del)
{
	uint8_t ev[32];
	uint8_t *q = xr_req(25 /* SendEvent */, 0, 44);
	if (!q)
		return;
	memset(ev, 0, sizeof ev);
	ev[0] = 33; /* ClientMessage */
	ev[1] = 32;
	put32(ev + 4, win);
	put32(ev + 8, wm_proto);
	put32(ev + 12, wm_del);
	put32(q + 4, win);
	put32(q + 8, 0);
	memcpy(q + 12, ev, 32);
}

static void x11_send_ptr(uint32_t win, uint8_t type, uint8_t detail, int16_t px, int16_t py)
{
	uint8_t ev[32];
	uint8_t *q = xr_req(25 /* SendEvent */, 0, 44);
	if (!q)
		return;
	memset(ev, 0, sizeof ev);
	ev[0] = type; /* 4=ButtonPress, 5=ButtonRelease, 6=MotionNotify */
	ev[1] = detail;
	put32(ev + 8, X.root);
	put32(ev + 12, win);
	put16(ev + 24, (uint16_t)px);
	put16(ev + 26, (uint16_t)py);
	put32(q + 4, win);
	put32(q + 8, (type == 4) ? 4u : (type == 5) ? 8u : 64u);
	memcpy(q + 12, ev, 32);
}

static int run_x11(const char *bin, const char *dir, const char *conf)
{
	pid_t pid;
	int st = 0;
	uint32_t win = 0, wm_proto = 0, wm_del = 0;
	uint64_t deadline = mono_ms() + 15000ull;
	const char *disp = getenv("DISPLAY");

	if (xr_connect(disp) != 0) {
		fprintf(stderr, "FAIL: x11 harness could not connect to DISPLAY=%s\n",
			disp ? disp : "(unset)");
		return 1;
	}
	wm_proto = x11_intern("WM_PROTOCOLS");
	wm_del = x11_intern("WM_DELETE_WINDOW");

	pid = fork();
	if (pid < 0) {
		perror("fork");
		xr_disconnect();
		return 1;
	}
	if (pid == 0) {
		unsetenv("WAYLAND_DISPLAY");
		unsetenv("WAYLAND_SOCKET");
		setenv("HOME", dir, 1);
		setenv("XDG_CONFIG_HOME", dir, 1);
		execl(bin, bin, dir, conf, (char *)NULL);
		perror("execl");
		_exit(127);
	}

	while (mono_ms() < deadline) {
		uint8_t *q = xr_req(15 /* QueryTree */, 0, 8);
		if (q) {
			uint32_t seq;
			g_child_win = 0;
			put32(q + 4, X.root);
			seq = xr_expect(XK_TREE, 0);
			xr_wait(seq);
			if (g_child_win) {
				win = g_child_win;
				break;
			}
		}
		if (waitpid(pid, &st, WNOHANG) == pid) {
			fprintf(stderr, "FAIL: xspe-x11 exited before mapping a window (status=%d)\n", st);
			xr_disconnect();
			return 1;
		}
		{
			struct timespec ts = { 0, 20000000 };
			nanosleep(&ts, NULL);
		}
	}
	if (!win) {
		fprintf(stderr, "FAIL: xspe-x11 did not map a window on Xvfb\n");
		kill(pid, SIGKILL);
		waitpid(pid, &st, 0);
		xr_disconnect();
		return 1;
	}
	/* Allow initial frames to render, then send Right, Down, Left, Esc and WM_DELETE_WINDOW */
	{
		struct timespec ts = { 0, 150000000 };
		nanosleep(&ts, NULL);
	}
	x11_send_key(win, 2, 114); /* evdev KEY_RIGHT(106)+8 */
	x11_send_key(win, 3, 114);
	x11_send_key(win, 2, 116); /* evdev KEY_DOWN(108)+8 */
	x11_send_key(win, 3, 116);
	x11_send_key(win, 2, 113); /* evdev KEY_LEFT(105)+8 */
	x11_send_key(win, 3, 113);
	x11_send_ptr(win, 6, 0, 300, 260); /* MotionNotify */
	x11_send_ptr(win, 4, 1, 300, 260); /* ButtonPress 1 */
	x11_send_ptr(win, 5, 1, 300, 260); /* ButtonRelease 1 */
	xr_flush();
	{
		struct timespec ts = { 0, 100000000 };
		nanosleep(&ts, NULL);
	}
	x11_send_key(win, 2, 9); /* evdev KEY_ESC(1)+8 */
	x11_send_key(win, 3, 9);
	x11_send_close(win, wm_proto, wm_del);
	xr_flush();

	while (mono_ms() < deadline) {
		if (waitpid(pid, &st, WNOHANG) == pid) {
			xr_disconnect();
			printf("x11 menu: window=0x%x exit=%d\n", win, WIFEXITED(st) ? WEXITSTATUS(st) : -1);
			fflush(stdout);
			return (WIFEXITED(st) && WEXITSTATUS(st) == 0) ? 0 : 1;
		}
		{
			struct timespec ts = { 0, 20000000 };
			nanosleep(&ts, NULL);
		}
	}
	fprintf(stderr, "FAIL: xspe-x11 did not exit cleanly after Esc/WM_DELETE_WINDOW\n");
	kill(pid, SIGKILL);
	waitpid(pid, &st, 0);
	xr_disconnect();
	return 1;
}

int main(int argc, char **argv)
{
	signal(SIGPIPE, SIG_IGN);
	if (argc != 5) {
		fprintf(stderr, "usage: %s --wayland|--x11 <bin> <dir> <conf>\n", argv[0]);
		return 2;
	}
	if (!strcmp(argv[1], "--wayland"))
		return run_wayland(argv[2], argv[3], argv[4]);
	if (!strcmp(argv[1], "--x11"))
		return run_x11(argv[2], argv[3], argv[4]);
	return 2;
}
