/* SPDX-License-Identifier: GPL-3.0-or-later
   Copyright 2026 the ScarletNX contributors */
/* From ScarletNX tools/sailgen/main.c (GPL-3.0-or-later): the allocation, file and string helpers that parse.c uses */
#include "sailgen.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static struct {
    char* text;
    size_t length, cap;
    char* strings;
    size_t string_size, string_cap;
} g_main;

void* sg_alloc(size_t size) {
    void* p = calloc(1, size ? size : 1);
    if (!p) {
        fprintf(stderr, "sailgen: out of memory for %zu bytes\n", size);
        exit(1);
    }
    return p;
}

char* sg_read(const char* path, size_t* size) {
    FILE* f = fopen(path, "rb");
    long n;
    char* text;
    if (!f) {
        fprintf(stderr, "sailgen: cannot open %s\n", path);
        exit(1);
    }
    if (fseek(f, 0, SEEK_END) || (n = ftell(f)) < 0 || fseek(f, 0, SEEK_SET)) {
        fprintf(stderr, "sailgen: cannot size %s\n", path);
        exit(1);
    }
    text = (char*)sg_alloc((size_t)n + 1);
    if (fread(text, 1, (size_t)n, f) != (size_t)n) {
        fprintf(stderr, "sailgen: cannot read %s\n", path);
        exit(1);
    }
    fclose(f);
    /* a Windows checkout's text has CRLF line ends (git's autocrlf), and every reader takes its lines by '\n' alone:
       "@operation\r" was an unknown section of an override */
    size_t w = 0;
    for (size_t r = 0; r < (size_t)n; ++r)
        if (text[r] != '\r' || r + 1 >= (size_t)n || text[r + 1] != '\n') text[w++] = text[r];
    text[w] = 0;
    *size = w;
    return text;
}

const char* sg_str(unsigned offset) { return g_main.strings + offset; }

unsigned sg_intern(const char* text, size_t length) {
    size_t at;
    if (!g_main.strings) {
        g_main.string_cap = 1u << 16;
        g_main.strings = (char*)sg_alloc(g_main.string_cap);
        g_main.string_size = 1; /* offset 0 is the empty string */
    }
    if (g_main.string_size + length + 1 > g_main.string_cap) {
        while (g_main.string_size + length + 1 > g_main.string_cap) g_main.string_cap *= 2;
        g_main.strings = (char*)realloc(g_main.strings, g_main.string_cap);
        if (!g_main.strings) {
            fprintf(stderr, "sailgen: out of memory for the strings\n");
            exit(1);
        }
    }
    at = g_main.string_size;
    memcpy(g_main.strings + at, text, length);
    g_main.strings[at + length] = 0;
    g_main.string_size += length + 1;
    return (unsigned)at;
}
