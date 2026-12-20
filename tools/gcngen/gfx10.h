/* SPDX-License-Identifier: GPL-3.0-or-later */
/* gcngen --family gfx10: RDNA's semantics from the guide's text (gfx10.c: src/isa/rdna/gen/sem-<model>.lisp,
   unread-<model>.lisp), its families and opcode tables from AMD's XML (xml10.c: gen/fmt-<model>.lisp,
   <model>.lisp) */
#ifndef GCNGEN_GFX10_H
#define GCNGEN_GFX10_H
int gfx10_main(const char* text, const char* sha, const char* dir, const char* model);
int gfx10_xml(const char* xml, const char* sha, const char* dir, const char* model);
int gfx9_text(const char* text, const char* sha, const char* dir, const char* model);
#endif
