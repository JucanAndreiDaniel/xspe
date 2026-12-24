;;;; codewatch.lisp - a store over a line that a recompiler read code from is queued, whichever CPU makes it (src/sys/ps2/mem.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One line of the EE's RAM and one of the IOP's are marked, a store of each size is made through the bus, and each line
;;;; printed says how many lines of either memory it queued: 1 where the store fell on the marked line. (A check made twice
;;;; does not show: the first one unmarks the line.) Loaded without the build's own switches: a build that has only the
;;;; interpreter keeps no watch.

(in-package :sys.ps2)

(defun watch-store (va bits)
  (declare (type (unsigned-byte 32) va) (type (unsigned-byte 8) bits))
  (setq *code-ndirty* 0 sys.ps2.iopram::*code-ndirty* 0)
  (code-mark #x1200)
  (sys.ps2.iopram::code-mark (+ +iop-flat+ #x1200))
  (case bits
    (8 (isa.mips::mips-bus-write8 va 1))
    (16 (isa.mips::mips-bus-write16 va 1))
    (32 (isa.mips::mips-bus-write32 va 1))
    (64 (isa.mips::mips-bus-write64 va 1))
    (t (isa.mips::mips-bus-write128 va 1)))
  (host-write-string " ") (host-write-udec bits)
  (host-write-string ":") (host-write-udec *code-ndirty*)
  (host-write-string "/") (host-write-udec sys.ps2.iopram::*code-ndirty*)
  nil)

(defun watch-place (who va last)
  (declare (type (unsigned-byte 32) va) (type (unsigned-byte 8) last))
  (host-write-string who) (host-write-string " ") (host-write-hex va 8)
  (loop for bits of-type (unsigned-byte 8) in '(8 16 32 64 128)
        while (<= bits last) do (watch-store va bits))
  (host-newline)
  nil)

(defun watch-main ()
  (host-write-string "size:lines of the EE's RAM/of the IOP's") (host-newline)
  ;; RAM, its mirrors and segments; the line before and the line after; the IOP's RAM; the scratchpad; VU0's memory
  (dolist (va '(#x00001200 #x000012F0 #x20001210 #x32001210 #x80001200 #xA0001200 #x000011F0 #x00001300
                #x1C001210 #x9C001210 #xBC001210 #x70001200 #x11001200))
    (watch-place "ee " va 128))
  (setq *iop-bus* 1)
  (dolist (va '(#x00001200 #x000012F0 #x80001210 #xA0201200 #x00001300 #x1F800200))
    (watch-place "iop" va 32))
  (setq *iop-bus* 0)
  nil)

(watch-main)
