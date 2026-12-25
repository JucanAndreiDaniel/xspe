/* SPDX-License-Identifier: GPL-3.0-or-later
 * Regression test for #5116: cbcaot loop-idiom synthesis must not vectorize or widen
 * loops containing volatile loads or stores, while identical non-volatile control
 * loops in the same TU continue to synthesize wide idioms.
 */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

void cf_vol(volatile unsigned *d, const volatile unsigned *s, int n) {
    for (int i = 0; i < n; i++) d[i] = s[i];
}

void cf_plain(unsigned *d, const unsigned *s, int n) {
    for (int i = 0; i < n; i++) d[i] = s[i];
}

unsigned vf_vol(const volatile unsigned char *s, int n) {
    unsigned a = 0;
    for (int i = 0; i < n; i++) a += s[i];
    return a;
}

unsigned vf_plain(const unsigned char *s, int n) {
    unsigned a = 0;
    for (int i = 0; i < n; i++) a += s[i];
    return a;
}

void cf_vol_dw(volatile unsigned *d, const volatile unsigned *s, int n) {
    if (n <= 0) return;
    int i = 0;
    do { d[i] = s[i]; i++; } while (i < n);
}

void cf_plain_dw(unsigned *d, const unsigned *s, int n) {
    if (n <= 0) return;
    int i = 0;
    do { d[i] = s[i]; i++; } while (i < n);
}

unsigned vf_vol_dw(const volatile unsigned char *s, int n) {
    if (n <= 0) return 0;
    unsigned a = 0;
    int i = 0;
    do { a += s[i]; i++; } while (i < n);
    return a;
}

unsigned vf_plain_dw(const unsigned char *s, int n) {
    if (n <= 0) return 0;
    unsigned a = 0;
    int i = 0;
    do { a += s[i]; i++; } while (i < n);
    return a;
}

void fill_vol(volatile unsigned char *d, unsigned char v, size_t n) {
    for (size_t i = 0; i < n; i++) d[i] = v;
}

void fill_plain(unsigned char *d, unsigned char v, size_t n) {
    for (size_t i = 0; i < n; i++) d[i] = v;
}

size_t scan_vol(const volatile unsigned char *s) {
    const volatile unsigned char *p = s;
    while (*p) p++;
    return (size_t)(p - s);
}

size_t scan_plain(const unsigned char *s) {
    const unsigned char *p = s;
    while (*p) p++;
    return (size_t)(p - s);
}

int main(void) {
    static const int lens[] = { 0, 1, 7, 16, 33, 64, 128 };
    unsigned usrc[129], udst[129];
    unsigned char bsrc[129], bdst[129];

    for (int i = 0; i < 129; i++) {
        usrc[i] = (unsigned)(0x12340000u + (unsigned)(i * 37));
        bsrc[i] = (unsigned char)((i * 13 + 5) & 0xFF);
    }

    for (int li = 0; li < (int)(sizeof(lens) / sizeof(lens[0])); li++) {
        int n = lens[li];

        for (int i = 0; i < 129; i++) udst[i] = 0xDEADBEEFu;
        cf_vol(udst, usrc, n);
        for (int i = 0; i < n; i++) {
            if (udst[i] != usrc[i]) { fprintf(stderr, "cf_vol mismatch n=%d i=%d\n", n, i); return 1; }
        }
        if (udst[n] != 0xDEADBEEFu) { fprintf(stderr, "cf_vol overrun n=%d\n", n); return 2; }

        for (int i = 0; i < 129; i++) udst[i] = 0xCAFEBABEu;
        cf_vol_dw(udst, usrc, n);
        for (int i = 0; i < n; i++) {
            if (udst[i] != usrc[i]) { fprintf(stderr, "cf_vol_dw mismatch n=%d i=%d\n", n, i); return 3; }
        }
        if (udst[n] != 0xCAFEBABEu) { fprintf(stderr, "cf_vol_dw overrun n=%d\n", n); return 4; }

        for (int i = 0; i < 129; i++) udst[i] = 0x11223344u;
        cf_plain(udst, usrc, n);
        for (int i = 0; i < n; i++) {
            if (udst[i] != usrc[i]) { fprintf(stderr, "cf_plain mismatch n=%d i=%d\n", n, i); return 5; }
        }
        if (udst[n] != 0x11223344u) { fprintf(stderr, "cf_plain overrun n=%d\n", n); return 6; }

        for (int i = 0; i < 129; i++) udst[i] = 0x55667788u;
        cf_plain_dw(udst, usrc, n);
        for (int i = 0; i < n; i++) {
            if (udst[i] != usrc[i]) { fprintf(stderr, "cf_plain_dw mismatch n=%d i=%d\n", n, i); return 7; }
        }
        if (udst[n] != 0x55667788u) { fprintf(stderr, "cf_plain_dw overrun n=%d\n", n); return 8; }

        unsigned want = 0;
        for (int i = 0; i < n; i++) want += bsrc[i];
        if (vf_vol(bsrc, n) != want) { fprintf(stderr, "vf_vol mismatch n=%d\n", n); return 9; }
        if (vf_vol_dw(bsrc, n) != want) { fprintf(stderr, "vf_vol_dw mismatch n=%d\n", n); return 10; }
        if (vf_plain(bsrc, n) != want) { fprintf(stderr, "vf_plain mismatch n=%d\n", n); return 11; }
        if (vf_plain_dw(bsrc, n) != want) { fprintf(stderr, "vf_plain_dw mismatch n=%d\n", n); return 12; }

        for (int i = 0; i < 129; i++) bdst[i] = 0xAA;
        fill_vol(bdst, 0x5A, (size_t)n);
        for (int i = 0; i < n; i++) {
            if (bdst[i] != 0x5A) { fprintf(stderr, "fill_vol mismatch n=%d i=%d\n", n, i); return 13; }
        }
        if (bdst[n] != 0xAA) { fprintf(stderr, "fill_vol overrun n=%d\n", n); return 14; }

        for (int i = 0; i < 129; i++) bdst[i] = 0xBB;
        fill_plain(bdst, 0x3C, (size_t)n);
        for (int i = 0; i < n; i++) {
            if (bdst[i] != 0x3C) { fprintf(stderr, "fill_plain mismatch n=%d i=%d\n", n, i); return 15; }
        }
        if (bdst[n] != 0xBB) { fprintf(stderr, "fill_plain overrun n=%d\n", n); return 16; }
    }

    for (int i = 0; i < 64; i++) bdst[i] = (unsigned char)('A' + (i % 26));
    bdst[64] = 0;
    if (scan_vol(bdst) != 64) { fprintf(stderr, "scan_vol mismatch\n"); return 17; }
    if (scan_plain(bdst) != 64) { fprintf(stderr, "scan_plain mismatch\n"); return 18; }

    printf("idiom_volatile ok\n");
    return 0;
}
