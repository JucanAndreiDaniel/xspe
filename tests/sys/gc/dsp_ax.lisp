;;;; dsp_ax.lisp - GameCube AX DSP HLE command-list processing, ADPCM/PCM voice decoding, mixing, and PB writeback (#4768).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.gc)

(defun w16 (pa v) (gc-write16 pa v))
(defun r16 (pa) (gc-read16 pa))
(defun w32 (pa v) (gc-write32 pa v))
(defun r32 (pa) (gc-read32 pa))
(defun send-mail (m)
  (w16 #x0C005000 (logand (ash m -16) #xFFFF))
  (w16 #x0C005002 (logand m #xFFFF)))
(defun read-mail ()
  (let ((hi (r16 #x0C005004)))
    (if (= (ldb (byte 1 15) hi) 0)
        0
        (logior (ash (logand hi #x7FFF) 16) (r16 #x0C005006)))))
(defun check (name ok)
  (unless ok (error "FAIL: ~A" name)))

(defun write-pb-word (pb-addr word-off val)
  (mem-write 16 (+ pb-addr (* word-off 2)) (wrap 16 val)))
(defun read-pb-word (pb-addr word-off)
  (mem-read 16 (+ pb-addr (* word-off 2))))
(defun write-pb-u32 (pb-addr hi-off val)
  (write-pb-word pb-addr hi-off (logand (ash val -16) #xFFFF))
  (write-pb-word pb-addr (+ hi-off 1) (logand val #xFFFF)))
(defun read-pb-u32 (pb-addr hi-off)
  (logior (ash (the u32 (read-pb-word pb-addr hi-off)) 16)
          (the u32 (read-pb-word pb-addr (+ hi-off 1)))))

(defun clear-mem (addr bytes)
  (dotimes (i bytes) (mem-write 8 (+ addr i) 0)))

(defun write-cmdlist (addr words)
  (let ((i 0))
    (dolist (w words)
      (mem-write 16 (+ addr (* i 2)) (wrap 16 w))
      (setq i (+ i 1)))
    i))

(defun submit-ax (addr nwords)
  (send-mail (logior #xBABE0000 nwords))
  (send-mail addr)
  (read-mail))

;; Reference DSP-ADPCM sample calculation for test oracle (header = (pred << 4) | scale)
(defun ref-adpcm-step (nibble scale c1 c2 yn1 yn2)
  (let* ((sn (if (>= nibble 8) (- nibble 16) nibble))
         (v (+ (* sn (ash 1 scale)) (ash (+ (* c1 yn1) (* c2 yn2) 1024) -11))))
    (max -32768 (min 32767 v))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 1: GC AX (CRC 4E8A8B21 — omitted LPF, legacy mixer_control) one-shot ADPCM voice
;;; -----------------------------------------------------------------------------------------------
(gc-reset)
(setq *dsp-ucode-kind* 1 *dsp-ucode-crc* #x4E8A8B21)

;; Place 24 ADPCM frames (24 * 14 = 336 samples, ~2.1 frames of 160 samples) in ARAM at byte 0x1000
;; (nibble 0x2000). Frame header = 0x05 (pred 0, scale 5 -> step 32), coef pair 0 = (2048, 0) (1.0*yn1).
;; Nibbles alternate +1, +1, -1, -1 so decoded samples climb and fall cleanly without clipping.
(let ((ar-byte #x1000))
  (dotimes (f 24)
    (let ((base (+ ar-byte (* f 8))))
      (dsp-aram-write8 base #x05) ; pred=0, scale=5 (32)
      ;; 7 data bytes = 14 nibbles: 1, 1, F(-1), F(-1), 2, F(-1), 1, 0, ...
      (dsp-aram-write8 (+ base 1) #x11)
      (dsp-aram-write8 (+ base 2) #xFF)
      (dsp-aram-write8 (+ base 3) #x2F)
      (dsp-aram-write8 (+ base 4) #x10)
      (dsp-aram-write8 (+ base 5) #x1F)
      (dsp-aram-write8 (+ base 6) #x1F)
      (dsp-aram-write8 (+ base 7) #x1F))))

;; Build AXPB at MRAM 0x00100000 (legacy 4E8A8B21 layout, LPF omitted -> 118 words)
;; Start nibble = 0x2002 (first data nibble of frame 0), end nibble = 0x2000 + 23*16 + 15 = 0x217F
(let ((setup-addr #x00101000)
      (pb-addr    #x00100000)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 64)
  (clear-mem pb-addr 256)
  (clear-mem sur-addr 640)
  (clear-mem lr-addr 640)
  ;; PB fields: nearest SRC (type=2), mixer_control=0 (legacy 4E8A8B21 enables Main L+R unconditionally)
  (write-pb-word pb-addr +ax-gc-src-type+ 2)
  (write-pb-word pb-addr +ax-gc-mixer-control+ 0)
  (write-pb-word pb-addr +ax-gc-running+ 1)
  (write-pb-word pb-addr +ax-gc-mix-main-l+ #x8000) ; 1.0 left
  (write-pb-word pb-addr +ax-gc-mix-main-r+ #x4000) ; 0.5 right
  (write-pb-word pb-addr +ax-gc-vol-cur+ #x7FFF)    ; signed max positive (~1.0) on GC
  (write-pb-word pb-addr +ax-gc-looping+ 0)
  (write-pb-word pb-addr +ax-gc-sample-format+ #x0000) ; ADPCM
  (write-pb-u32  pb-addr +ax-gc-loop-addr-hi+ #x00002002)
  (write-pb-u32  pb-addr +ax-gc-end-addr-hi+  #x0000217F)
  (write-pb-u32  pb-addr +ax-gc-cur-addr-hi+  #x00002002)
  (write-pb-word pb-addr +ax-gc-adpcm-coefs+ 2048)  ; coef[0] = 2048 (1.0), coef[1] = 0
  (write-pb-word pb-addr +ax-gc-adpcm-pred-scale+ #x05)
  (write-pb-u32  pb-addr +ax-gc-src-ratio-hi+ #x00010000)
  ;; Command list: SETUP, PB_ADDR, PROCESS, OUTPUT(sur, lr), END
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0000
                                #x0003
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    ;; Frame 1: 160 samples decoded, cur_addr advances past 0x2002, still running=1
    (let* ((m1 (submit-ax cmd-addr n))
           (cur1 (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
           (run1 (read-pb-word pb-addr +ax-gc-running+))
           ;; First output stereo pair: Right at +0, Left at +2
           (r0 (sext 16 (mem-read 16 lr-addr)))
           (l0 (sext 16 (mem-read 16 (+ lr-addr 2))))
           (r1 (sext 16 (mem-read 16 (+ lr-addr 4))))
           (l1 (sext 16 (mem-read 16 (+ lr-addr 6))))
           ;; Reference for sample 0 (nibble 1) and sample 1 (nibble 1):
           (ref0 (ref-adpcm-step 1 5 2048 0 0 0))       ; 32
           (ref1 (ref-adpcm-step 1 5 2048 0 ref0 0))    ; 64
           (env0 (ash (* ref0 #x7FFF) -15))
           (env1 (ash (* ref1 #x7FFF) -15))
           (want-l0 (ash (* env0 #x8000) -15))
           (want-r0 (ash (* env0 #x4000) -15))
           (want-l1 (ash (* env1 #x8000) -15))
           (want-r1 (ash (* env1 #x4000) -15)))
      (check "gc-adpcm-mail1" (= m1 #x5CD10002))
      (check "gc-adpcm-adv1" (> cur1 #x2002))
      (check "gc-adpcm-run1" (= run1 1))
      (check "gc-adpcm-s0" (and (= l0 want-l0) (= r0 want-r0) (/= l0 0)))
      (check "gc-adpcm-s1" (and (= l1 want-l1) (= r1 want-r1) (/= l1 0)))
      ;; Frame 2: 320 samples total, still running=1
      (submit-ax cmd-addr n)
      (let ((cur2 (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
            (run2 (read-pb-word pb-addr +ax-gc-running+)))
        (check "gc-adpcm-adv2" (> cur2 cur1))
        (check "gc-adpcm-run2" (= run2 1))
        ;; Frame 3: reaches end_addr (336 samples < 480) -> writes running=0
        (submit-ax cmd-addr n)
        (let ((cur3 (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
              (run3 (read-pb-word pb-addr +ax-gc-running+)))
          (check "gc-adpcm-stop" (= run3 0))
          ;; Frame 4: stopped voice produces silence and does not advance
          (submit-ax cmd-addr n)
          (let ((cur4 (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
                (l4 (sext 16 (mem-read 16 (+ lr-addr 2)))))
            (check "gc-adpcm-silent" (and (= cur4 cur3) (= l4 0)))
            (format t "gc-adpcm-oneshot: cur ~X->~X->~X run ~D->~D->~D s0=(~D,~D) s1=(~D,~D) silent=~D~%"
                    cur1 cur2 cur3 run1 run2 run3 l0 r0 l1 r1 l4)))))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 2: GC AX (CRC 3AD3B7AC — newer layout with LPF & 14-bit mixer_control) looping ADPCM
;;; -----------------------------------------------------------------------------------------------
(setq *dsp-ucode-kind* 1 *dsp-ucode-crc* #x3AD3B7AC)
(let ((setup-addr #x00101000)
      (pb-addr    #x00100400)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 64)
  (clear-mem pb-addr 256)
  (clear-mem lr-addr 640)
  ;; Short 2-frame (28-sample) loop at ARAM 0x1000 (nibbles 0x2002..0x201F)
  (write-pb-word pb-addr +ax-gc-src-type+ 2)
  (write-pb-word pb-addr +ax-gc-mixer-control+ #x0003) ; MAIN_L | MAIN_R
  (write-pb-word pb-addr +ax-gc-running+ 1)
  (write-pb-word pb-addr +ax-gc-mix-main-l+ #x8000)
  (write-pb-word pb-addr +ax-gc-mix-main-r+ #x8000)
  (write-pb-word pb-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb-addr +ax-gc-looping+ 1)
  (write-pb-word pb-addr +ax-gc-sample-format+ #x0000)
  (write-pb-u32  pb-addr +ax-gc-loop-addr-hi+ #x00002002)
  (write-pb-u32  pb-addr +ax-gc-end-addr-hi+  #x0000201F)
  (write-pb-u32  pb-addr +ax-gc-cur-addr-hi+  #x00002002)
  (write-pb-word pb-addr +ax-gc-adpcm-coefs+ 0)        ; direct scaled nibbles
  (write-pb-word pb-addr +ax-gc-adpcm-pred-scale+ #x05)
  (write-pb-word pb-addr +ax-gc-loop-pred-scale+ #x05)
  (write-pb-word pb-addr +ax-gc-loop-yn1+ 0)
  (write-pb-word pb-addr +ax-gc-loop-yn2+ 0)
  (write-pb-u32  pb-addr +ax-gc-src-ratio-hi+ #x00010000)
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0400
                                #x0003
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    (submit-ax cmd-addr n)
    (let ((run (read-pb-word pb-addr +ax-gc-running+))
          (cur (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
          ;; After 160 samples in a 28-sample loop: 160 mod 28 = 20 samples into loop:
          ;; frame 0 (14 samples) + 6 samples into frame 1 -> nibble 0x2012 + 6 = 0x2018
          (last-l (sext 16 (mem-read 16 (+ lr-addr (* 159 4) 2)))))
      (check "gc-loop-run" (= run 1))
      (check "gc-loop-cur" (= cur #x2018))
      (check "gc-loop-nonzero" (/= last-l 0))
      (format t "gc-adpcm-loop: run=~D cur=~X last-l=~D~%" run cur last-l))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 3: GC AX PCM16 (0x0A) with linear SRC (ratio 0x00008000 = 0.5x) and PCM8 (0x19)
;;; -----------------------------------------------------------------------------------------------
;; Store 64 PCM16 samples at ARAM byte 0x4000 (halfword addr 0x2000): sample k = (k + 1) * 200
(dotimes (k 64)
  (let ((v (* (+ k 1) 200)))
    (dsp-aram-write8 (+ #x4000 (* k 2)) (logand (ash v -8) #xFF))
    (dsp-aram-write8 (+ #x4000 (* k 2) 1) (logand v #xFF))))
;; Store 64 PCM8 samples at ARAM byte 0x5000: constant 16 (16 * 256 = 4096)
(dotimes (k 64)
  (dsp-aram-write8 (+ #x5000 k) 16))

(let ((setup-addr #x00101000)
      (pb1-addr   #x00100800)
      (pb2-addr   #x00100A00)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 64)
  (clear-mem pb1-addr 256)
  (clear-mem pb2-addr 256)
  (clear-mem lr-addr 640)
  ;; Voice 1: PCM16 (0x0A), linear SRC at 0.5x -> advances 80 samples per 160-sample frame, links to Voice 2
  (write-pb-u32  pb1-addr +ax-gc-next-pb-hi+ pb2-addr)
  (write-pb-word pb1-addr +ax-gc-src-type+ 1) ; LINEAR
  (write-pb-word pb1-addr +ax-gc-mixer-control+ #x0001) ; MAIN_L only
  (write-pb-word pb1-addr +ax-gc-running+ 1)
  (write-pb-word pb1-addr +ax-gc-mix-main-l+ #x8000)
  (write-pb-word pb1-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb1-addr +ax-gc-looping+ 1)
  (write-pb-word pb1-addr +ax-gc-sample-format+ #x000A) ; PCM16
  (write-pb-u32  pb1-addr +ax-gc-loop-addr-hi+ #x00002000)
  (write-pb-u32  pb1-addr +ax-gc-end-addr-hi+  #x0000203F)
  (write-pb-u32  pb1-addr +ax-gc-cur-addr-hi+  #x00002000)
  (write-pb-word pb1-addr +ax-gc-adpcm-gain+ #x0800) ; 1.0x gain (2048 >> 11)
  (write-pb-u32  pb1-addr +ax-gc-src-ratio-hi+ #x00008000) ; 0.5x
  ;; Voice 2: PCM8 (0x19), nearest SRC, MAIN_R only
  (write-pb-word pb2-addr +ax-gc-src-type+ 2) ; NEAREST
  (write-pb-word pb2-addr +ax-gc-mixer-control+ #x0002) ; MAIN_R only
  (write-pb-word pb2-addr +ax-gc-running+ 1)
  (write-pb-word pb2-addr +ax-gc-mix-main-r+ #x8000)
  (write-pb-word pb2-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb2-addr +ax-gc-looping+ 1)
  (write-pb-word pb2-addr +ax-gc-sample-format+ #x0019) ; PCM8
  (write-pb-u32  pb2-addr +ax-gc-loop-addr-hi+ #x00005000)
  (write-pb-u32  pb2-addr +ax-gc-end-addr-hi+  #x0000503F)
  (write-pb-u32  pb2-addr +ax-gc-cur-addr-hi+  #x00005000)
  (write-pb-word pb2-addr +ax-gc-adpcm-gain+ #x0100) ; << 8
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0800
                                #x0003
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    (submit-ax cmd-addr n)
    ;; Voice 1 (0.5x linear): 160 output samples read 80 input samples -> 80 mod 64 = 16 -> cur = 0x2010
    ;; Voice 2 (nearest PCM8): sample = 16<<8 = 4096, env = (4096*32767)>>15 = 4095, R = 4095
    (let ((cur1 (read-pb-u32 pb1-addr +ax-gc-cur-addr-hi+))
          (cur2 (read-pb-u32 pb2-addr +ax-gc-cur-addr-hi+))
          (l10  (sext 16 (mem-read 16 (+ lr-addr (* 10 4) 2))))
          (r0   (sext 16 (mem-read 16 lr-addr))))
      (check "gc-pcm16-cur" (= cur1 #x2010))
      (check "gc-pcm16-l10" (> l10 0))
      (check "gc-pcm8-cur" (= cur2 #x5020)) ; 160 mod 64 = 32 = 0x20
      (check "gc-pcm8-r0" (= r0 4095))
      (format t "gc-pcm: pcm16-cur=~X l10=~D pcm8-cur=~X r0=~D~%" cur1 l10 cur2 r0))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 4: Guards (cyclic PB, cyclic CMD_MORE, OOB addr) & AICR.AIDFR live reschedule
;;; -----------------------------------------------------------------------------------------------
(let ((pb-addr  #x00100C00)
      (cmd-addr #x00104400))
  (clear-mem pb-addr 256)
  (write-pb-u32 pb-addr +ax-gc-next-pb-hi+ pb-addr) ; self-cycle!
  (let ((n (write-cmdlist cmd-addr
                          (list #x0002 #x0010 #x0C00
                                #x0003
                                #x000D #x0010 #x4400 7)))) ; cyclic CMD_MORE!
    (let ((m (submit-ax cmd-addr n))
          (m-oob (submit-ax #x017FFFF0 32)))
      (check "gc-guard-mail" (and (= m #x5CD10002) (= m-oob #x5CD10002)))
      (check "gc-guard-unmapped" (= *gc-unmapped* 0)))))

;; AICR.AIDFR live toggle reschedules active AI DMA event cleanly
(w32 #x0C006C00 0)        ; 48 kHz -> 81000 cycles/block
(w32 #x0C005030 #x00103000)
(w16 #x0C005036 #x8014)   ; 20 blocks
(let ((t48 (- (aref *ev-at* ev-aid) *now*)))
  (w32 #x0C006C00 #x40)    ; switch to 32 kHz -> 121500 cycles/block
  (let ((t32 (- (aref *ev-at* ev-aid) *now*)))
    (check "aidfr-resched" (and (= t48 81000) (= t32 121500)))
    (format t "gc-guards-aidfr: unmapped=~D t48=~D t32=~D~%" *gc-unmapped* t48 t32)))
