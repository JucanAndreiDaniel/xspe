;;;; code.lisp - the lines of MEM1 the GameCube's recompiler holds code of (src/sys/gc/bus.lisp), on hand-made cases.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The recompiler's fetch marks a line (CODE-MARK); a store to it through the bus, or a GX copy over it
;;;; (src/isa/gx/copy.lisp, GX-COPIED), queues it once (*CODE-DIRTY*); when more are stored to than the queue holds,
;;;; every block is to go (*CODE-OVERFLOW*). Each value is checked by hand in the comment beside the case.

(in-package :sys.gc)

(defun drain ()
  "the physical address of every line queued, then whether there were more; none are queued any more"
  (dotimes (i *code-ndirty*) (format t " ~8,'0X" (ash (aref *code-dirty* i) 8)))
  (format t "~A~%" (if (= *code-overflow* 1) " and more" ""))
  (setq *code-ndirty* 0 *code-overflow* 0))

(gc-reset)

;; code read at 1000h marks line 10h; a store to 1004h queues it, a second store to it does not
;; (unmarked by the first); a store to 2000h (no code read there) queues nothing: 00001000
(code-mark #x1000)
(format t "line 10h after the code read: ~D~%" (aref *code-lines* #x10))
(gc-write32 #x00001004 0)
(gc-write32 #x00001008 0)
(gc-write32 #x00002000 0)
(format t "stores:")
(drain)

;; a halfword store to a line's last bytes, at 30FEh, and one before the line: 00003000
(code-mark #x3000)
(gc-write16 #x00002FFE 0)
(gc-write16 #x000030FE 0)
(format t "its ends:")
(drain)

;; as many lines stored to as the queue holds (64), and one more, which is not in it: 64, 0, then 64, 1
(dotimes (n 2)
  (dotimes (i (+ 64 n)) (code-mark (+ #x00100000 (* i 256))))
  (dotimes (i (+ 64 n)) (gc-write32 (+ #x00100000 (* i 256)) 0))
  (format t "~D lines: ~D queued, more ~D~%" (+ 64 n) *code-ndirty* *code-overflow*)
  (setq *code-ndirty* 0 *code-overflow* 0))

;; a copy's bytes from its destination (COPY-SPAN):
;; - RGB565 (16 bits), 8 x 8, rows of tiles 2 units apart: texel (7, 7) in tile (1, 1) at 32 * (1 * 2 + 1) +
;;   2 * (4 * 3 + 3) = 126, its 2 bytes: 128
;; - RGBA8 (32 bits), 4 x 4, 2 units: texel (3, 3) at 2 * (4 * 3 + 3) = 30, its green and blue 32 on: 64
;; - I4 (4 bits), 8 x 8, 1 unit: texel (7, 7) at 4 * 7 + 3 = 31, its byte: 32
;; - half size (CTL bit 9) RGB565 16 x 16 is 8 x 8: 128
;; - a display copy (CTL bit 14) 640 x 2, lines 40 units apart: 40 * 32 + 2 * 640 = 2560; one pixel wide: 0
(format t "spans: ~D ~D ~D ~D ~D ~D~%"
        (isa.gx::copy-span *gx* #x40 8 8 0 2) (isa.gx::copy-span *gx* #x60 4 4 0 2)
        (isa.gx::copy-span *gx* #x00 8 8 0 1) (isa.gx::copy-span *gx* #x240 16 16 0 2)
        (isa.gx::copy-span *gx* #x4000 640 2 0 40) (isa.gx::copy-span *gx* #x4000 1 2 0 40))

;; a GX copy, RGB565 8 x 8 to 1FC0h (its 128 bytes through 203Fh), over lines 1Fh and 20h, code read in both
;; and in 21h: 1Fh and 20h queued, 21h kept: 00001F00 00002000, line 21h 1
(code-mark #x1F00)
(code-mark #x2000)
(code-mark #x2100)
(let ((bp (isa.gx:fl-bp *gx*)))
  (setf (aref bp #x49) 0 (aref bp #x4A) (logior 7 (ash 7 10)) (aref bp #x4B) (ash #x1FC0 -5) (aref bp #x4D) 2
        (aref bp #x52) #x40))
(isa.gx::gx-copy *gx*)
(format t "copy:")
(drain)
(format t "line 21h after the copy: ~D~%" (aref *code-lines* #x21))
