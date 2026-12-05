/* weak.c - tests/lower/weak.lisp: a lock that counts how often it was taken */
/* SPDX-License-Identifier: GPL-3.0-or-later */
#include "unix.h"

static unsigned int wk_taken;

void CTIL_N(host_wk_lock)(void) { wk_taken++; }
void CTIL_N(host_wk_unlock)(void) {}
unsigned int CTIL_N(host_wk_taken)(void) { return wk_taken; }
