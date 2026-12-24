;;;; sndout.lisp - the sound output's sources (SOUNDCNT bits 8-13) on channels of its own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only the static subset (docs/lisp.md): ctil evaluates it (nds_sound_out,
;;;; with runsndo.lisp) and lowers it to C (lower_nds_sound_out); both must
;;;; print tests/golden/nds_sound_out.out. A capture unit takes the mixer, not
;;;; the output, so the mix runs here (SPU-RUN, spu.lisp) and each case reads
;;;; the first output frame of a mixed sample from the host's block.
;;;;
;;;; Channels 0, 1 and 3 loop a constant PCM16 sample at the whole volume, so
;;;; each gives a side its sample by (128 - pan)/128 left, pan/128 right:
;;;;   channel 0:  1000h, pan 64: left  2048 (0800h), right 2048 (0800h)
;;;;   channel 1:  2000h, pan 32: left  6144 (1800h), right 2048 (0800h)
;;;;   channel 3: -0400h, pan 96: left  -256 (FF00h), right -768 (FD00h)
;;;; The mixer of the three is 7936 (1F00h) left, 3328 (0D00h) right; without
;;;; channels 1 and 3 it is channel 0's. 1 + 3 is 5888 (1700h), 1280 (0500h).
;;;; The master volume 64 halves them. Then channel 1 is off: as a source it
;;;; gives 0. Then the two samples unit 0 takes while channel 3 is
;;;; the left output: the mixer's left without channel 1, 1792 (0700h) twice.
;;;; Last, a capture's length written in parts: each write keeps the bytes that it leaves out.

(in-package :sys.nds)

(defconstant +t-samples+ #x02100000)
(defconstant +t-capture+ #x02110000)

(defun t-channel (i sample pan)
  "channel I loops the constant SAMPLE at PAN, a sample of its own each mixed one"
  (declare (type u32 i sample pan))
  (let ((src (+ +t-samples+ (* 64 i))) (regs (+ #x04000400 (* 16 i))))
    (declare (type u32 src regs))
    (dotimes (k 8) (bus-write 32 (+ src (* 4 k)) (logior sample (wrap 32 (ash sample 16)))))
    (spu-write 32 (+ regs 4) src)
    (spu-write 32 (+ regs 8) #xFE00)        ; the timer 512 cycles, the loop from the start
    (spu-write 32 (+ regs 12) 8)
    (spu-write 32 regs (logior #xA800007F (wrap 32 (ash pan 16)))))
  nil)

(defun t-mix (count)
  "the next COUNT mixed samples"
  (declare (type u32 count))
  (dotimes (k count)
    (setq *cycles* (+ *cycles* 1024))
    (spu-run))
  nil)

(defun t-side (off)
  "the 16 bits of the block's f32 at byte OFF"
  (declare (type u32 off))
  (logand (truncate (* (bits-f32 (mem-read 32 (+ lib::*sound-block* off))) 32768.0)) #xFFFF))

(defun t-case (cnt)
  "a sample with SOUNDCNT = CNT, its first output frame said"
  (declare (type u32 cnt))
  (spu-write 16 #x04000500 cnt)
  (setq lib::*sound-at* 0)
  (t-mix 1)
  (host-write-string "soundcnt ")
  (host-write-hex cnt 4)
  (host-write-string ": left ")
  (host-write-hex (t-side 0) 4)
  (host-write-string " right ")
  (host-write-hex (t-side 4) 4)
  (host-newline)
  nil)

(define-entry main "main" ()
  (setq *fmt-verbose* 0)
  (board-power-on)
  (t-channel 0 #x1000 64)
  (t-channel 1 #x2000 32)
  (t-channel 3 #xFC00 96)
  (spu-write 16 #x04000500 #x807F)
  (t-mix 8)                                 ; past each channel's start
  (t-case #x807F)                           ; the mixer
  (t-case #x817F)                           ; left: channel 1, channel 3, 1 + 3
  (t-case #x827F)
  (t-case #x837F)
  (t-case #x847F)                           ; right: the same
  (t-case #x887F)
  (t-case #x8C7F)
  (t-case #x8F7F)                           ; both 1 + 3
  (t-case #x907F)                           ; channel 1 kept out of the mixer, then channel 3, then both
  (t-case #xA07F)
  (t-case #xB07F)
  (t-case #xB97F)                           ; both kept out, and they are the output: 1 left, 3 right
  (t-case #x8F40)                           ; the master volume 64 on channels 1 + 3
  (spu-write 32 #x04000410 0)               ; channel 1 off: its source gives nothing
  (t-case #x877F)
  ;; unit 0, once, one word: two samples of the mixer's left, channel 3 the output
  (spu-write 16 #x04000500 #x827F)
  (spu-write 32 #x04000418 #xFE00)          ; unit 0's timer: channel 1's
  (spu-write 32 #x04000510 +t-capture+)
  (spu-write 32 #x04000514 1)
  (spu-write 8 #x04000508 #x84)
  (t-mix 2)
  (host-write-string "capture: ")
  (host-write-hex (bus-read 32 +t-capture+) 8)
  (host-newline)
  ;; unit 1's length by a halfword, then its upper byte, then the halfword beside it: 302h words
  (spu-write 16 #x0400051C #x0102)
  (spu-write 8 #x0400051D #x03)
  (spu-write 16 #x0400051E #xFFFF)
  (host-write-string "capture 1: ")
  (host-write-hex (cap-bytes 1) 8)
  (host-write-string " bytes")
  (host-newline)
  0)
