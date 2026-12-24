/* SPDX-License-Identifier: GPL-3.0-or-later */
/* state.h - where the GUI keeps its state: the source clone, the build trees, the config and the log (state.c) */
#ifndef XSPE_STATE_H
#define XSPE_STATE_H

#include "../ctil/resolute/statedir.h"

#include <stdint.h>

/* what the usage texts say of the two paths a user looks for */
#if XSPE_FILE_SPEC_COMPLIANT
#define STATE_OUT_TEXT "~/Library/Caches/dev.xspe.gui/build/HASH/MACHINE.MODE (HASH: of SRC's path)"
#define STATE_CONF_TEXT "~/Library/Application Support/dev.xspe.gui/"
#else
#define STATE_OUT_TEXT "SRC/build-kit/MACHINE.MODE"
#define STATE_CONF_TEXT "$XDG_CONFIG_HOME/xspe/ or else ~/.config/xspe/"
#endif

/* each function that answers a path writes it to OUT (SIZE bytes) and returns 0, or -1: a path that would be cut
   short is refused, never used */

/* the app's own folder of KIND: "xspe" on the platform's base, "dev.xspe.gui" on macOS (the portable config: xspe) */
int state_app(enum state_kind kind, char *out, size_t size);

/* create the platform's base folder for KIND with 0755 and the app's own folder with 0700; an existing folder
   keeps its mode. A path in an app bundle is refused by name. 0 when the app's folder is a folder at the end */
int state_mkapp(enum state_kind kind);

/* PATH and its missing parents made with 0700; an existing folder keeps its mode. A path in an app bundle is
   refused by name. 0 when PATH is a folder at the end, else -1 with the reason in errno */
int state_mkdir(const char *path);

/* 1 when PATH, which need not exist, is inside an app bundle once its links are resolved */
int state_in_bundle(const char *path);

/* 1 when DIR can hold the portable build's state: writable, and not inside a bundle */
int state_holds(const char *dir);

/* 1 when DIR is a source tree of xspe */
int state_is_tree(const char *dir);

/* the source tree in the platform's data folder: the clone there, else on macOS the one an older build made in
   Application Support/xspe, used where it is and named once on stderr, else the path to clone to */
int state_src(char *out, size_t size);

/* PROG's config file, its folder made when CREATE or when the spec build copies an older file. The spec build copies
   the portable build's file once, when it has none of its own; the old file stays */
int state_conf(const char *prog, int create, char *out, size_t size);

/* the FNV-1a 64 of a source tree's path, which names its folder in the spec build's cache [FNV] */
uint64_t state_hash_path(const char *src);

/* the folder of SRC's build trees, and the tree of one machine and mode in it */
int state_build_root(const char *src, char *out, size_t size);
int state_out(const char *src, const char *machine, const char *mode, char *out, size_t size);

/* the log of the build in BUILD, its folder made */
int state_log(const char *build, char *out, size_t size);

#endif
