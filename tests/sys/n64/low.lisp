;;;; low.lisp - the N64 machine as a program, evaluated and lowered to C: a boot, DMA, the joybus, frames and their hashes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only the static subset (docs/lisp.md): ctil evaluates it (n64_low,
;;;; with run.lisp) and lowers it to C (lower_n64_low); both must print
;;;; tests/golden/n64_low.out. A made-up cartridge boots (HLE), a picture
;;;; is put in RDRAM by PI DMA (from the ROM) and SP DMA (through DMEM),
;;;; the VI shows it, the machine runs three fields on a CPU that does
;;;; nothing (the processors' contract, or its stub), a pad is read through
;;;; SI and the PIF.

(in-package :sys.n64)

(defun put32 (p v) (declare (type u32 p v)) (mips-bus-write32 p v))

(defun low-rom ()
  "a cartridge of 16 KiB: a header, a picture of 64 x 48 32-bit pixels at 1000h"
  (dotimes (i #x800) (mem-write 64 (+ +rom-base+ (* 8 i)) 0))
  (mem-write 32 +rom-base+ #x80371240)
  (mem-write 32 (+ +rom-base+ 8) #x80000400)
  (mem-write 32 (+ +rom-base+ #x10) #xC0FFEE01)
  (mem-write 8 (+ +rom-base+ #x3E) 69)                   ; E: NTSC
  (dotimes (i (* 64 48))
    (mem-write 32 (+ +rom-base+ #x1000 (* 4 i)) (wrap 32 (* (+ i 1) #x01030507))))
  (cart-parse #x4000))

(define-entry main "main" ()
  (setq *fmt-verbose* 0)
  (n64-power-on)
  (host-write-string "parse ")
  (host-write-dec (low-rom))
  (host-newline)
  (cart-resolve 0 0)
  (n64-reset)
  (n64-hle-boot 0)
  (host-write-string "pc ")
  (host-write-hex (mips-pc *cpu*) 8)
  (host-newline)
  ;; the picture: rows 0-23 by PI DMA from the ROM, rows 24-47 by SP DMA through DMEM
  (put32 #x04600000 #x100000)
  (put32 #x04600004 #x10001000)
  (put32 #x0460000C (- (* 64 24 4) 1))
  (dotimes (k 6)                                          ; 6 x 1 KiB, each to DMEM, then to RDRAM
    (guest-move +dmem+ (+ +rom-base+ #x2800 (* k #x400)) #x400)
    (put32 #x04040000 0)
    (put32 #x04040004 (+ #x101800 (* k #x400)))
    (put32 #x0404000C #x3FF))
  ;; the VI: 32-bit, 64 wide, at 100000h, 64 x 48
  (put32 #x04400004 #x100000)
  (put32 #x04400008 64)
  (put32 #x04400024 64)                                   ; H_VIDEO 0-64
  (put32 #x04400028 96)                                   ; V_VIDEO 0-96 half-lines
  (put32 #x04400030 #x400)                                ; X_SCALE 1.0
  (put32 #x04400034 #x400)
  (put32 #x04400000 3)
  (put32 #x0430000C #xAAA)                                ; every line enabled
  ;; three fields, each hashed, on a CPU that does nothing (997 PClocks a step)
  (setq *hash-every* 1 *cpi* 997 *frame-limit* 3 *insn-limit* 0)
  (n64-run)
  (host-write-string "frames ")
  (host-write-udec *frames*)
  (host-write-string " insns ")
  (host-write-udec *insns*)
  (host-write-string " mi ")
  (host-write-hex *mi-intr* 2)
  (host-newline)
  ;; a pad read through SI: channel 0 reads the buttons
  (setf (aref *pad-buttons* 0) #x8020 (aref *pad-x* 0) 17 (aref *pad-y* 0) -9)
  (dotimes (i 8) (mem-write 64 (+ #x3000 (* 8 i)) 0))
  (mem-write 32 #x3000 #x010401FF)
  (mem-write 32 #x3004 #xFFFFFFFE)
  (mem-write 8 #x303F 1)
  (put32 #x04800000 #x3000)
  (put32 #x04800010 #x1FC007C0)
  (put32 #x04800000 #x3040)
  (put32 #x04800004 #x1FC007C0)
  (host-write-string "pad ")
  (host-write-hex (mem-read 32 #x3040) 8)
  (host-write-string " ")
  (host-write-hex (mem-read 32 #x3044) 8)
  (host-newline))

#-ctil (main)
