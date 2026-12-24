;;;; codewatch.lisp - a store over a line that a recompiler read code from is queued (src/sys/ps1/sched.lisp, bus.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The line at 1200h of RAM is marked, a store of each size is made through the CPU's bus, and each line printed says
;;;; how many lines it queued: 1 where the store fell on the marked line. With the cache isolated (SR.Isc) a store reaches
;;;; the instruction cache alone, so it queues none. Then a DMA's writes. Loaded without the build's own switches: a build
;;;; that has only the interpreter keeps no watch. The last line is what SB and SH leave of the 32 data lines that they
;;;; give the bus (src/isa/mips/bus.lisp): each its own lanes.

(in-package :sys.ps1)

(defun watch-store (va bits)
  (setq *code-ndirty* 0)
  (code-mark #x1200)
  (ecase bits
    (8 (mips-bus-write8 va 1))
    (16 (mips-bus-write16 va 1))
    (32 (mips-bus-write32 va 1)))
  (format t " ~D:~D" bits *code-ndirty*))

(defun watch-place (what va)
  (format t "~12A ~8,'0X" what va)
  (dolist (bits '(8 16 32)) (watch-store va bits))
  (terpri))

(defun watch-dma (last)
  "an OTC transfer (channel 6) of 4 words down from LAST"
  (setq *code-ndirty* 0)
  (code-mark #x1200)
  (mips-bus-write32 #x1F8010F0 #x08000000)
  (mips-bus-write32 #x1F8010E0 last)
  (mips-bus-write32 #x1F8010E4 4)
  (mips-bus-write32 #x1F8010E8 #x11000002)
  (setq *now* (+ *now* 1000))
  (mips-bus-read32 #x1F8010E8)
  (format t "~12A ~8,'0X ~D~%" "DMA" last *code-ndirty*))

(ps1-reset)
(dolist (va '(#x00001200 #x000012FC #x80001210 #xA0001210 #x00201200 #x80601210 #xA0401200)) (watch-place "the line" va))
(dolist (va '(#x000011FC #x00001300 #x80003200 #x1F800200 #x9F800200 #x1FC01200)) (watch-place "beside it" va))
(setf (aref (mips-cop0 *cpu*) 12) #x10000)
(dolist (va '(#x00001200 #x80001210 #xA0001210)) (watch-place "isolated" va))
(setf (aref (mips-cop0 *cpu*) 12) 0)
(watch-place "not isolated" #x00001200)
(watch-dma #x00001208)
(watch-dma #x00001300)
(dotimes (i 4) (mips-bus-write8 (+ #x1400 i) #x44332211))
(dotimes (i 2) (mips-bus-write16 (+ #x1404 (* i 2)) #x88776655))
(format t "lanes ~8,'0X ~8,'0X~%" (mips-bus-read32 #x1400) (mips-bus-read32 #x1404))
