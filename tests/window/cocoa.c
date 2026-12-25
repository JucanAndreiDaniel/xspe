/* SPDX-License-Identifier: GPL-3.0-or-later
 * Exercise the selected ABI and the two backing scales without opening a desktop window. */
#include "window.h"

#ifndef __APPLE__
/* window.c's injected events need a clock even when the test never injects one. */
uint64_t CTIL_N(win_now_ns)(void) { return 1; }
uint32_t CTIL_N(win_pump)(void) { return 0; }
void CTIL_N(win_close)(uint32_t w) { (void)w; }
int CTIL_N(win_open)(uint32_t w, uint32_t width, uint32_t height, uint32_t flags)
{
	(void)w; (void)width; (void)height; (void)flags;
	return -1;
}
#endif

int main(void)
{
	if (!CTIL_WIN_SYSTEM || CTIL_WIN_HOST != CTIL_WIN_HOST_COCOA ||
	    CTIL_WIN_PIC(0xff332211u) != 0xff112233u)
		return 1;
	for (uint32_t i = 0; i < 2; i++) {
		CTIL_N(win_note)(i, CTIL_WIN_EV_SCALE, (i + 1) << 16, 1);
		CTIL_N(win_note)(i, CTIL_WIN_EV_RESIZE, 640 | (480u << 16), 2);
	}
	if (CTIL_N(win).size[0] != (640 | (480u << 16)) || CTIL_N(win).size[1] != (320 | (240u << 16)))
		return 2;
#ifdef __APPLE__
	void *layer;
	if (CTIL_N(win_native)(0, CTIL_WIN_NATIVE_NSWINDOW) ||
	    CTIL_N(win_metal_layer)(1, &layer) != -1 || layer || CTIL_N(win_pic_begin)(0, 16, 16))
		return 3;
#endif
	return 0;
}
