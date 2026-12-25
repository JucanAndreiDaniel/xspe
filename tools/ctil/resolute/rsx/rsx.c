/* rsx.c - the rsx resolute: LV2 hardware RSX via window/lv2rsx.c, or reference fallback elsewhere.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include <stdint.h>

#include "ctilrt.h"
#include "rsx.h"

#ifdef CTIL_RSX_LV2
#include "../window/winlv2.h"

static uint32_t rsx_vram_addr, rsx_vram_off, rsx_vram_len;
static uint32_t rsx_io_addr, rsx_io_off, rsx_io_len;
static int32_t rsx_ready;

int32_t CTIL_N(host_rsx_open)(void)
{
	if (rsx_ready)
		return 0;
	rsx_vram_addr = lv2rsx_host_vram(&rsx_vram_off, &rsx_vram_len);
	if (!rsx_vram_addr || !rsx_vram_len)
		return -1;
	rsx_io_addr = lv2rsx_host_io(&rsx_io_off, &rsx_io_len);
	if (!rsx_io_addr || !rsx_io_len)
		return -1;
	rsx_ready = 1;
	return 0;
}

uint32_t CTIL_N(host_rsx_vram_offset)(void) { return rsx_vram_off; }
uint32_t CTIL_N(host_rsx_vram_bytes)(void) { return rsx_vram_len; }
uint32_t CTIL_N(host_rsx_io_offset)(void) { return rsx_io_off; }
uint32_t CTIL_N(host_rsx_io_bytes)(void) { return rsx_io_len; }

void CTIL_N(host_rsx_vram_write32)(uint32_t off, uint32_t val)
{
	if (rsx_ready && off >= rsx_vram_off && off - rsx_vram_off + 4 <= rsx_vram_len)
		*(volatile uint32_t *)(uintptr_t)(rsx_vram_addr + (off - rsx_vram_off)) = val;
}

uint32_t CTIL_N(host_rsx_vram_read32)(uint32_t off)
{
	if (rsx_ready && off >= rsx_vram_off && off - rsx_vram_off + 4 <= rsx_vram_len)
		return *(const volatile uint32_t *)(uintptr_t)(rsx_vram_addr + (off - rsx_vram_off));
	return 0;
}

void CTIL_N(host_rsx_io_write32)(uint32_t off, uint32_t val)
{
	if (rsx_ready && off >= rsx_io_off && off - rsx_io_off + 4 <= rsx_io_len)
		*(volatile uint32_t *)(uintptr_t)(rsx_io_addr + (off - rsx_io_off)) = val;
}

uint32_t CTIL_N(host_rsx_io_read32)(uint32_t off)
{
	if (rsx_ready && off >= rsx_io_off && off - rsx_io_off + 4 <= rsx_io_len)
		return *(const volatile uint32_t *)(uintptr_t)(rsx_io_addr + (off - rsx_io_off));
	return 0;
}

int32_t CTIL_N(host_rsx_submit)(uint32_t io_off, uint32_t count)
{
	if (!rsx_ready || io_off < rsx_io_off || count == 0 ||
	    io_off - rsx_io_off + count * 4u > rsx_io_len)
		return -1;
	return lv2rsx_host_submit((const uint32_t *)(uintptr_t)(rsx_io_addr + (io_off - rsx_io_off)), count);
}

uint32_t CTIL_N(host_rsx_flip_gen)(void) { return lv2rsx_host_flip_gen(); }

void CTIL_N(host_rsx_close)(void)
{
	if (rsx_ready)
		lv2win_idle();
	rsx_ready = 0;
}

#else

int32_t CTIL_N(host_rsx_open)(void) { return -1; }
uint32_t CTIL_N(host_rsx_vram_offset)(void) { return 0; }
uint32_t CTIL_N(host_rsx_vram_bytes)(void) { return 0; }
uint32_t CTIL_N(host_rsx_io_offset)(void) { return 0; }
uint32_t CTIL_N(host_rsx_io_bytes)(void) { return 0; }
void CTIL_N(host_rsx_vram_write32)(uint32_t off, uint32_t val) { (void)off; (void)val; }
uint32_t CTIL_N(host_rsx_vram_read32)(uint32_t off) { (void)off; return 0; }
void CTIL_N(host_rsx_io_write32)(uint32_t off, uint32_t val) { (void)off; (void)val; }
uint32_t CTIL_N(host_rsx_io_read32)(uint32_t off) { (void)off; return 0; }
int32_t CTIL_N(host_rsx_submit)(uint32_t io_off, uint32_t count) { (void)io_off; (void)count; return -1; }
uint32_t CTIL_N(host_rsx_flip_gen)(void) { return 0; }
void CTIL_N(host_rsx_close)(void) {}

#endif
