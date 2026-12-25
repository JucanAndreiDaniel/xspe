;;;; stillcode.lisp - an SPU program that never ends, for still.c, assembled by the ISA's own assembler and printed as C
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.spu)

(format t "/* made by tests/lv2/stillcode.lisp */~%static const uint32_t spu_code[] __attribute__((aligned(16), section(\".rodata.spu\"))) = {~%")
(dolist (w (coerce (spu-assemble '(round (br round) (:align 16))) 'list)) (format t "0x~8,'0Xu,~%" w))
(format t "};~%")
