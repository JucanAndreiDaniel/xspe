/* SPDX-License-Identifier: GPL-3.0-or-later
 *
 * rastdiff.c - random GP0 command streams run on an independent PS1 GPU,
 * for tests/isa/psxgpu/rastdiff.lisp (test psxgpu_rastdiff).
 *
 * The reference is xps1emu's GPU (gpu.c's command decoding, gpu_raster.c's
 * integer rasterizer; the PS1 emulator of xpos, its core derived from psxe
 * by Lisandro Alarcon, MIT), compiled here on the host: the build passes its
 * directory (XSPE_XPS1EMU_DIR) as an include path, nothing of it is
 * copied. Deferred rasterization is off (no defer state), so every command
 * draws when it arrives.
 *
 * A run: a random texture area uploaded with GP0(A0h) (4-, 8- and 15-bit
 * texels and CLUTs, some texels 0000h, some with bit 15), then N random
 * commands: environment (E1h-E6h: pages, semi-transparency modes, dither,
 * texture windows, drawing areas, offsets, mask bits), polygons (every one
 * of the 32 flag combinations), lines and polylines, rectangles of every
 * size and flag, fills and in-bounds copies; after every 16 commands, and
 * at the end, an FNV-1a hash of all of VRAM.
 *
 * Output: a Lisp file defining +rd-nwords+, *rd-words* (the GP0 words, a
 * word FFFFFFFFh before each checkpoint) and *rd-hashes* (the hashes at
 * the checkpoints), one form per 64 words (a single list reads slowly in
 * ctil).
 *
 * usage: rastdiff N SEED [EVERY] > rastcases.lisp   (a checkpoint every EVERY commands, 16)
 */

#include "gpu.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* what gpu.c needs of the rest of xps1emu, unused here */
void psx_ic_irq(psx_ic_t* ic, int irq) { (void)ic; (void)irq; }
void log_log(int level, const char* file, int line, const char* f, ...) { (void)level; (void)file; (void)line; (void)f; }

static uint64_t rng;

static uint32_t rnd(void) {
    /* xorshift64* */
    rng ^= rng >> 12;
    rng ^= rng << 25;
    rng ^= rng >> 27;
    return (uint32_t)((rng * 2685821657736338717ull) >> 32);
}

static uint32_t rn(uint32_t n) { return rnd() % n; }

static psx_gpu_t gpu;
static uint32_t words[1 << 20];
static uint32_t nwords;
static uint64_t hashes[4096];
static uint32_t nhashes;

static void put(uint32_t w) {
    words[nwords++] = w;
    psx_gpu_write32(&gpu, 0, w);
}

static uint64_t vram_hash(void) {
    uint64_t h = 0xCBF29CE484222325ull;

    for (uint32_t y = 0; y < 512; y++)
        for (uint32_t x = 0; x < 1024; x++)
            h = (h ^ gpu.vram[x + y * 1024]) * 0x100000001B3ull;

    return h;
}

static void checkpoint(void) {
    words[nwords++] = 0xFFFFFFFFu;
    hashes[nhashes++] = vram_hash();
}

/* a vertex near the drawing area (offset included later by the GPU) */
static uint32_t vtx(void) {
    int32_t x = (int32_t)rn(200) - 20, y = (int32_t)rn(160) - 20;

    return ((uint32_t)(y & 0x7ff) << 16) | (uint32_t)(x & 0x7ff);
}

static uint32_t color(void) {
    switch (rn(4)) {
        case 0: return 0x808080;
        case 1: return rnd() & 0xffffff;
        case 2: return (rnd() & 0x7f7f7f) | 0x404040;
        default: return rnd() & 0x1f1f1f;
    }
}

static uint32_t texpage(void) {
    /* pages over the texture area (x 512-767, y 256): depth 0-2, any semi mode */
    return (8 + rn(4)) | 0x10 | (rn(4) << 5) | (rn(3) << 7);
}

static uint32_t clut(void) {
    /* CLUTs at x 512-767, y 500-511 */
    return ((512 + rn(16) * 16) >> 4) | ((500 + rn(12)) << 6);
}

static void upload_textures(void) {
    /* 256 x 256 texels at (512, 256), CLUTs at (512, 500) */
    put(0xA0000000);
    put((256u << 16) | 512);
    put((256u << 16) | 256);
    for (int i = 0; i < 256 * 256 / 2; i++) {
        uint32_t a = rnd(), b = rnd();
        uint32_t lo = (a & 7) == 0 ? 0 : (a & 0xffff);
        uint32_t hi = (b & 7) == 0 ? 0 : (b & 0xffff);
        put(lo | hi << 16);
    }
    put(0xA0000000);
    put((500u << 16) | 512);
    put((12u << 16) | 256);
    for (int i = 0; i < 256 * 12 / 2; i++) {
        uint32_t a = rnd(), b = rnd();
        uint32_t lo = (a & 15) == 0 ? 0 : (a & 0xffff);
        uint32_t hi = (b & 15) == 0 ? 0 : (b & 0xffff);
        put(lo | hi << 16);
    }
}

static void env(void) {
    switch (rn(6)) {
        case 0: put(0xE1000000 | texpage() | (rn(2) << 9) | (rn(2) << 10)); break;
        case 1: put(rn(3) ? 0xE2000000 : 0xE2000000 | (rnd() & 0xfffff)); break;
        case 2: put(0xE3000000 | (rn(40) << 10) | rn(40)); break;
        case 3: put(0xE4000000 | ((160 + rn(100)) << 10) | (200 + rn(100))); break;
        case 4: put(0xE5000000 | ((uint32_t)(rn(40) - 10) & 0x7ff) << 11 | ((uint32_t)(rn(40) - 10) & 0x7ff)); break;
        default: put(0xE6000000 | rn(4)); break;
    }
}

static void polygon(void) {
    uint32_t flags = rn(32);
    int iip = (flags >> 4) & 1, quad = (flags >> 3) & 1, tme = (flags >> 2) & 1;
    int n = quad ? 4 : 3;

    put(((0x20 | flags) << 24) | color());

    for (int i = 0; i < n; i++) {
        if (iip && i > 0)
            put(color());

        put(vtx());

        if (tme) {
            uint32_t uv = rnd() & 0xffff;

            if (i == 0) uv |= clut() << 16;
            if (i == 1) uv |= texpage() << 16;

            put(uv);
        }
    }
}

static void line(void) {
    uint32_t flags = rn(32) & 0x1a;    /* gouraud, polyline, semi-transparency */
    int iip = (flags >> 4) & 1, pll = (flags >> 3) & 1;

    put(((0x40 | flags) << 24) | color());
    put(vtx());

    if (!pll) {
        if (iip) put(color());
        put(vtx());
        return;
    }

    for (int k = 1 + rn(4); k > 0; k--) {
        if (iip) put(color());
        put(vtx());
    }

    put(0x55555555);
}

static void rect(void) {
    uint32_t flags = rn(32);
    int siz = (flags >> 3) & 3, tme = (flags >> 2) & 1;

    put(((0x60 | flags) << 24) | color());
    put(vtx());

    if (tme)
        put((rnd() & 0xffff) | (clut() << 16));

    if (siz == 0)
        put(((rn(80)) << 16) | rn(120));
}

int main(int argc, char** argv) {
    uint32_t n = argc > 1 ? (uint32_t)atoi(argv[1]) : 200;
    uint32_t every = argc > 3 ? (uint32_t)atoi(argv[3]) : 16;

    rng = argc > 2 ? strtoull(argv[2], 0, 0) * 0x9E3779B97F4A7C15ull + 1 : 1;
    psx_gpu_init(&gpu, NULL);
    memset(gpu.vram, 0, PSX_GPU_VRAM_SIZE);

    /* the area (0, 0)-(319, 239) */
    put(0xE3000000);
    put(0xE4000000 | (239 << 10) | 319);
    upload_textures();
    checkpoint();

    for (uint32_t i = 0; i < n; i++) {
        uint32_t k = rn(20);

        if (k < 4) env();
        else if (k < 10) polygon();
        else if (k < 13) line();
        else if (k < 17) rect();
        else if (k < 18) {
            put(0x02000000 | color());
            put((rn(200) << 16) | rn(300));
            put((rn(64) << 16) | rn(100));
        } else {
            /* in-bounds copies only (xps1emu clips where the PS1 wraps), and
               without the mask bits, which xps1emu does not apply to copies */
            put(0xE6000000);
            put(0x80000000);
            put((rn(200) << 16) | rn(400));
            put((rn(200) << 16) | rn(400));
            put(((1 + rn(60)) << 16) | (1 + rn(60)));
        }

        if (i % every == every - 1)
            checkpoint();
    }

    checkpoint();

    printf(";; generated by tests/isa/psxgpu/rastdiff.c %u %s: do not edit\n", n, argc > 2 ? argv[2] : "1");
    printf("(in-package :isa.psxgpu)\n");
    printf("(defconstant +rd-nwords+ %u)\n(defconstant +rd-nhashes+ %u)\n", nwords, nhashes);
    printf("(declaim (type (simple-array (unsigned-byte 32) (%u)) *rd-words*))\n", nwords);
    printf("(defvar *rd-words* (make-array %u :element-type '(unsigned-byte 32) :initial-element 0))\n", nwords);
    printf("(declaim (type (simple-array (unsigned-byte 64) (%u)) *rd-hashes*))\n", nhashes);
    printf("(defvar *rd-hashes* (make-array %u :element-type '(unsigned-byte 64) :initial-element 0))\n", nhashes);

    for (uint32_t i = 0; i < nwords; i += 64) {
        printf("(let ((v '(");
        for (uint32_t k = i; k < nwords && k < i + 64; k++)
            printf("%s#x%X", k > i ? " " : "", words[k]);
        printf("))) (dotimes (k (length v)) (setf (aref *rd-words* (+ %u k)) (nth k v))))\n", i);
    }

    for (uint32_t i = 0; i < nhashes; i++)
        printf("(setf (aref *rd-hashes* %u) #x%llX)\n", i, (unsigned long long)hashes[i]);

    return 0;
}
