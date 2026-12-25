;;;; dsp_ax.lisp - GameCube AX DSP HLE command-list processing, ADPCM/PCM voice decoding, filters, updates, and PB writeback (#4768, #5141).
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
(defun pass (cycles) (setq *now* (+ *now* cycles)) (run-events))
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
  (pass 2500)
  (read-mail))

;; Reference DSP-ADPCM sample calculation for test oracle (header = (pred << 4) | scale)
(defun ref-adpcm-step (nibble scale c1 c2 yn1 yn2)
  (let* ((sn (if (>= nibble 8) (- nibble 16) nibble))
         (v (+ (* sn (ash 1 scale)) (ash (+ (* c1 yn1) (* c2 yn2) 1024) -11))))
    (max -32768 (min 32767 v))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 1: GC AX (CRC 4E8A8B21 — omitted LPF, legacy mixer_control) one-shot ADPCM + 2500-cycle mail delay
;;; -----------------------------------------------------------------------------------------------
(gc-reset)
(setq *dsp-ucode-kind* 1 *dsp-ucode-crc* #x4E8A8B21)

;; Place 24 ADPCM frames (24 * 14 = 336 samples, ~2.1 frames of 160 samples) in ARAM at byte 0x1000
;; (nibble 0x2000). Frame header = 0x05 (pred 0, scale 5 -> step 32), coef pair 0 = (2048, 0) (1.0*yn1).
(let ((ar-byte #x1000))
  (dotimes (f 24)
    (let ((base (+ ar-byte (* f 8))))
      (dsp-aram-write8 base #x05) ; pred=0, scale=5 (32)
      (dsp-aram-write8 (+ base 1) #x11)
      (dsp-aram-write8 (+ base 2) #xFF)
      (dsp-aram-write8 (+ base 3) #x2F)
      (dsp-aram-write8 (+ base 4) #x10)
      (dsp-aram-write8 (+ base 5) #x1F)
      (dsp-aram-write8 (+ base 6) #x1F)
      (dsp-aram-write8 (+ base 7) #x1F))))

;; Build AXPB at MRAM 0x00100000 (legacy 4E8A8B21 layout, LPF omitted -> 118 words)
(let ((setup-addr #x00101000)
      (pb-addr    #x00100000)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 64)
  (clear-mem pb-addr 256)
  (clear-mem sur-addr 640)
  (clear-mem lr-addr 640)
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
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0000
                                #x0003
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    ;; Verify DCD10002 is deferred ~2,500 cycles (not delivered at +0 or +2499, delivered at +2500)
    (send-mail (logior #xBABE0000 n))
    (send-mail cmd-addr)
    (let ((m-imm (read-mail)))
      (pass 2499)
      (let ((m-early (read-mail)))
        (pass 1)
        (let* ((m1 (read-mail))
               (cur1 (read-pb-u32 pb-addr +ax-gc-cur-addr-hi+))
               (run1 (read-pb-word pb-addr +ax-gc-running+))
               (r0 (sext 16 (mem-read 16 lr-addr)))
               (l0 (sext 16 (mem-read 16 (+ lr-addr 2))))
               (r1 (sext 16 (mem-read 16 (+ lr-addr 4))))
               (l1 (sext 16 (mem-read 16 (+ lr-addr 6))))
               (ref0 (ref-adpcm-step 1 5 2048 0 0 0))       ; 32
               (ref1 (ref-adpcm-step 1 5 2048 0 ref0 0))    ; 64
               (env0 (ash (* ref0 #x7FFF) -15))
               (env1 (ash (* ref1 #x7FFF) -15))
               (want-l0 (ash (* env0 #x8000) -15))
               (want-r0 (ash (* env0 #x4000) -15))
               (want-l1 (ash (* env1 #x8000) -15))
               (want-r1 (ash (* env1 #x4000) -15)))
          (check "gc-adpcm-delay" (and (= m-imm 0) (= m-early 0) (= m1 #x5CD10002)))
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
                        cur1 cur2 cur3 run1 run2 run3 l0 r0 l1 r1 l4)))))))))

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
  (write-pb-word pb-addr +ax-gc-adpcm-coefs+ 0)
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
          (last-l (sext 16 (mem-read 16 (+ lr-addr (* 159 4) 2)))))
      (check "gc-loop-run" (= run 1))
      (check "gc-loop-cur" (= cur #x2018))
      (check "gc-loop-nonzero" (/= last-l 0))
      (format t "gc-adpcm-loop: run=~D cur=~X last-l=~D~%" run cur last-l))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 3: GC AX PCM16 (0x0A) with linear SRC (0.5x) and PCM8 (0x19), plus negative PCM8 & gscale=1 wrap
;;; -----------------------------------------------------------------------------------------------
(dotimes (k 64)
  (let ((v (* (+ k 1) 200)))
    (dsp-aram-write8 (+ #x4000 (* k 2)) (logand (ash v -8) #xFF))
    (dsp-aram-write8 (+ #x4000 (* k 2) 1) (logand v #xFF))))
(dotimes (k 64) (dsp-aram-write8 (+ #x5000 k) 16))
;; Negative PCM8 at ARAM 0x5100: byte 0xF0 (-16 * 256 = -4096)
(dotimes (k 64) (dsp-aram-write8 (+ #x5100 k) #xF0))
;; Large negative PCM16 (-32768) at ARAM 0x5200 (halfword addr 0x2900) for gscale=1 val32 wrap
(dotimes (k 32)
  (dsp-aram-write8 (+ #x5200 (* k 2)) #x80)
  (dsp-aram-write8 (+ #x5200 (* k 2) 1) #x00))

(let ((setup-addr #x00101000)
      (pb1-addr   #x00100800)
      (pb2-addr   #x00100A00)
      (pb3-addr   #x00100E00)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 64)
  (clear-mem pb1-addr 256)
  (clear-mem pb2-addr 256)
  (clear-mem pb3-addr 256)
  (clear-mem lr-addr 640)
  (write-pb-u32  pb1-addr +ax-gc-next-pb-hi+ pb2-addr)
  (write-pb-word pb1-addr +ax-gc-src-type+ 1) ; LINEAR
  (write-pb-word pb1-addr +ax-gc-mixer-control+ #x0001) ; MAIN_L
  (write-pb-word pb1-addr +ax-gc-running+ 1)
  (write-pb-word pb1-addr +ax-gc-mix-main-l+ #x8000)
  (write-pb-word pb1-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb1-addr +ax-gc-looping+ 1)
  (write-pb-word pb1-addr +ax-gc-sample-format+ #x000A) ; PCM16
  (write-pb-u32  pb1-addr +ax-gc-loop-addr-hi+ #x00002000)
  (write-pb-u32  pb1-addr +ax-gc-end-addr-hi+  #x0000203F)
  (write-pb-u32  pb1-addr +ax-gc-cur-addr-hi+  #x00002000)
  (write-pb-word pb1-addr +ax-gc-adpcm-gain+ #x0800)
  (write-pb-u32  pb1-addr +ax-gc-src-ratio-hi+ #x00008000) ; 0.5x

  (write-pb-word pb2-addr +ax-gc-src-type+ 2) ; NEAREST
  (write-pb-word pb2-addr +ax-gc-mixer-control+ #x0002) ; MAIN_R
  (write-pb-word pb2-addr +ax-gc-running+ 1)
  (write-pb-word pb2-addr +ax-gc-mix-main-r+ #x8000)
  (write-pb-word pb2-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb2-addr +ax-gc-looping+ 1)
  (write-pb-word pb2-addr +ax-gc-sample-format+ #x0019) ; PCM8
  (write-pb-u32  pb2-addr +ax-gc-loop-addr-hi+ #x00005000)
  (write-pb-u32  pb2-addr +ax-gc-end-addr-hi+  #x0000503F)
  (write-pb-u32  pb2-addr +ax-gc-cur-addr-hi+  #x00005000)
  (write-pb-word pb2-addr +ax-gc-adpcm-gain+ #x0100)
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0800
                                #x0003
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    (submit-ax cmd-addr n)
    (let ((cur1 (read-pb-u32 pb1-addr +ax-gc-cur-addr-hi+))
          (cur2 (read-pb-u32 pb2-addr +ax-gc-cur-addr-hi+))
          (l10  (sext 16 (mem-read 16 (+ lr-addr (* 10 4) 2))))
          (r0   (sext 16 (mem-read 16 lr-addr))))
      (check "gc-pcm16-cur" (= cur1 #x2010))
      (check "gc-pcm16-l10" (> l10 0))
      (check "gc-pcm8-cur" (= cur2 #x5020))
      (check "gc-pcm8-r0" (= r0 4095))
      ;; Negative PCM8 (0xF0 * 0x100 -> -4096) & gscale=1 PCM16 wrap (0x001A, sum > INT32_MAX)
      (write-pb-word pb3-addr +ax-gc-src-type+ 2)
      (write-pb-word pb3-addr +ax-gc-mixer-control+ #x0001)
      (write-pb-word pb3-addr +ax-gc-running+ 1)
      (write-pb-word pb3-addr +ax-gc-mix-main-l+ #x8000)
      (write-pb-word pb3-addr +ax-gc-vol-cur+ #x7FFF)
      (write-pb-word pb3-addr +ax-gc-looping+ 1)
      (write-pb-word pb3-addr +ax-gc-sample-format+ #x0019)
      (write-pb-u32  pb3-addr +ax-gc-loop-addr-hi+ #x00005100)
      (write-pb-u32  pb3-addr +ax-gc-end-addr-hi+  #x0000513F)
      (write-pb-u32  pb3-addr +ax-gc-cur-addr-hi+  #x00005100)
      (write-pb-word pb3-addr +ax-gc-adpcm-gain+ #x0100)
      (let ((n3 (write-cmdlist cmd-addr
                               (list #x0000 #x0010 #x1000
                                     #x0002 #x0010 #x0E00
                                     #x0003
                                     #x000E #x0010 #x2000 #x0010 #x3000
                                     #x000F))))
        (submit-ax cmd-addr n3)
        (let ((neg-l0 (sext 16 (mem-read 16 (+ lr-addr 2)))))
          (check "gc-pcm8-neg" (= neg-l0 -4096))
          ;; gscale=1 PCM16 with three (-32768)*(-32768) products summing to 3*2^30 > INT32_MAX
          (clear-mem pb3-addr 256)
          (write-pb-word pb3-addr +ax-gc-src-type+ 2)
          (write-pb-word pb3-addr +ax-gc-mixer-control+ #x0001)
          (write-pb-word pb3-addr +ax-gc-running+ 1)
          (write-pb-word pb3-addr +ax-gc-mix-main-l+ #x8000)
          (write-pb-word pb3-addr +ax-gc-vol-cur+ #x7FFF)
          (write-pb-word pb3-addr +ax-gc-looping+ 1)
          (write-pb-word pb3-addr +ax-gc-sample-format+ #x001A) ; PCM16, gscale=1 (shift=0)
          (write-pb-u32  pb3-addr +ax-gc-loop-addr-hi+ #x00002900)
          (write-pb-u32  pb3-addr +ax-gc-end-addr-hi+  #x0000291F)
          (write-pb-u32  pb3-addr +ax-gc-cur-addr-hi+  #x00002900)
          (write-pb-word pb3-addr +ax-gc-adpcm-coefs+ #x8000)
          (write-pb-word pb3-addr (+ +ax-gc-adpcm-coefs+ 1) #x8000)
          (write-pb-word pb3-addr +ax-gc-adpcm-gain+ #x8001)
          (write-pb-word pb3-addr +ax-gc-adpcm-yn1+ #x8000)
          (write-pb-word pb3-addr +ax-gc-adpcm-yn2+ #x8000)
          (submit-ax cmd-addr n3)
          (let ((wrap-l0 (sext 16 (mem-read 16 (+ lr-addr 2)))))
            (check "gc-pcm16-gscale1-wrap" (= wrap-l0 -32767))
            (format t "gc-pcm: pcm16-cur=~X l10=~D pcm8-cur=~X r0=~D neg=~D wrap=~D~%"
                    cur1 l10 cur2 r0 neg-l0 wrap-l0)))))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 4: ADPCM end-nibble quirks (0 -> start+1 no stop, 1 -> start no stop, 5 -> stop)
;;; -----------------------------------------------------------------------------------------------
(let ((setup-addr #x00101000)
      (pb-addr    #x00100E00)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (flet ((run-end (end-addr)
           (clear-mem setup-addr 64)
           (clear-mem pb-addr 256)
           (write-pb-word pb-addr +ax-gc-src-type+ 2)
           (write-pb-word pb-addr +ax-gc-mixer-control+ #x0001)
           (write-pb-word pb-addr +ax-gc-running+ 1)
           (write-pb-word pb-addr +ax-gc-mix-main-l+ #x8000)
           (write-pb-word pb-addr +ax-gc-vol-cur+ #x7FFF)
           (write-pb-word pb-addr +ax-gc-looping+ 0)
           (write-pb-word pb-addr +ax-gc-sample-format+ #x0000)
           (write-pb-u32  pb-addr +ax-gc-loop-addr-hi+ #x00002002)
           (write-pb-u32  pb-addr +ax-gc-end-addr-hi+  end-addr)
           (write-pb-u32  pb-addr +ax-gc-cur-addr-hi+  #x00002002)
           (write-pb-word pb-addr +ax-gc-adpcm-pred-scale+ #x05)
           (let ((n (write-cmdlist cmd-addr
                                   (list #x0000 #x0010 #x1000
                                         #x0002 #x0010 #x0E00
                                         #x0003
                                         #x000E #x0010 #x2000 #x0010 #x3000
                                         #x000F))))
             (submit-ax cmd-addr n)
             (read-pb-word pb-addr +ax-gc-running+))))
    (let ((r-end0 (run-end #x00002010))
          (r-end1 (run-end #x00002011))
          (r-end5 (run-end #x00002005)))
      (check "gc-adpcm-end0" (= r-end0 1))
      (check "gc-adpcm-end1" (= r-end1 1))
      (check "gc-adpcm-end5" (= r-end5 0))
      (format t "gc-adpcm-ends: nib0=~D nib1=~D nib5=~D~%" r-end0 r-end1 r-end5))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 5: LPF, volume ramping + saturation, AUXA mix, GC PBUpdates (4E8A8B21 gap remap),
;;;         compressor release clamp (> 11), and CMD_SET_LR opposite INT32_MIN
;;; -----------------------------------------------------------------------------------------------
;; Constant PCM16 = 4096 at ARAM 0x5400 (halfword addr 0x2A00)
(dotimes (k 64)
  (dsp-aram-write8 (+ #x5400 (* k 2)) #x10)
  (dsp-aram-write8 (+ #x5400 (* k 2) 1) #x00))

(let ((setup-addr #x00101000)
      (pb-addr    #x00100E00)
      (upd-addr   #x00101800)
      (aux-ul     #x00105000)
      (aux-dl     #x00106000)
      (setlr-addr #x00107000)
      (comp-tbl   #x00108000)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  ;; 5a. LPF + ramping + AUXA upload/mix (CRC 3AD3B7AC)
  (clear-mem setup-addr 64)
  (clear-mem pb-addr 256)
  (clear-mem aux-ul 1920)
  (clear-mem aux-dl 1920)
  (clear-mem lr-addr 640)
  ;; Put +500 in aux-dl Left channel
  (dotimes (i 160) (mem-write 32 (+ aux-dl (* i 4)) 500))
  (write-pb-word pb-addr +ax-gc-src-type+ 2)
  (write-pb-word pb-addr +ax-gc-mixer-control+ #x001B) ; MAIN_L | MAIN_R | MAIN_RAMP | AUXA_L
  (write-pb-word pb-addr +ax-gc-running+ 1)
  (write-pb-word pb-addr +ax-gc-mix-main-l+ #x4000)      ; ramp start 0.5
  (write-pb-word pb-addr (+ +ax-gc-mix-main-l+ 1) #x0080) ; ramp delta +128/sample
  (write-pb-word pb-addr +ax-gc-mix-main-r+ #xFFFF)       ; high gain -> saturates with +aux
  (write-pb-word pb-addr +ax-gc-mix-auxa-l+ #x8000)
  (write-pb-word pb-addr +ax-gc-vol-cur+ #x7FFF)
  (write-pb-word pb-addr +ax-gc-looping+ 1)
  (write-pb-word pb-addr +ax-gc-sample-format+ #x000A)
  (write-pb-u32  pb-addr +ax-gc-loop-addr-hi+ #x00002A00)
  (write-pb-u32  pb-addr +ax-gc-end-addr-hi+  #x00002A3F)
  (write-pb-u32  pb-addr +ax-gc-cur-addr-hi+  #x00002A00)
  (write-pb-word pb-addr +ax-gc-adpcm-gain+ #x0800)
  (write-pb-word pb-addr +ax-gc-lpf-on+ 1)
  (write-pb-word pb-addr (+ +ax-gc-lpf-on+ 1) 0)      ; yn1 = 0
  (write-pb-word pb-addr (+ +ax-gc-lpf-on+ 2) #x4000) ; a0 = 0.5
  (write-pb-word pb-addr (+ +ax-gc-lpf-on+ 3) #x4000) ; b0 = 0.5
  ;; Fill 22-frame compressor table (22 * 320 bytes = 7040 bytes) with 0.5 gain (0x4000)
  (dotimes (i (* 22 160)) (mem-write 16 (+ comp-tbl (* i 2)) #x4000))
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0002 #x0010 #x0E00
                                #x0003
                                #x0004 #x0010 #x5000 #x0010 #x6000 ; CMD_MIX_AUXA
                                #x000E #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    (submit-ax cmd-addr n)
    (let ((aux-l0 (sext 32 (mem-read 32 aux-ul)))
          (aux-l1 (sext 32 (mem-read 32 (+ aux-ul 4))))
          (out-l0 (sext 16 (mem-read 16 (+ lr-addr 2))))
          (out-l5 (sext 16 (mem-read 16 (+ lr-addr (* 5 4) 2)))))
      ;; LPF on 4095: s0=2047, s1=3071 -> AUXA_L gets 2047, 3071; Main L = 2047*0.5 + 500 = 1523
      (check "gc-lpf-aux" (and (= aux-l0 2047) (= aux-l1 3071)))
      (check "gc-ramp-aux" (and (= out-l0 1523) (> out-l5 out-l0)))

      ;; 5b. GC PBUpdates with legacy 4E8A8B21 gap remap (on-RAM word 93 -> logical +ax-gc-loop-counter+ = 97)
      (setq *dsp-ucode-crc* #x4E8A8B21)
      (clear-mem pb-addr 256)
      (clear-mem upd-addr 128)
      (mem-write 16 upd-addr +ax-gc-lpf-on+) ; raw on-RAM offset 93 -> remaps to loop-counter (97)
      (mem-write 16 (+ upd-addr 2) #x1234)
      (write-pb-word pb-addr +ax-gc-running+ 0) ; inactive voice, still applies updates & writes back
      (write-pb-word pb-addr +ax-gc-upd-num+ 1)
      (write-pb-u32  pb-addr +ax-gc-upd-data-hi+ upd-addr)
      (let ((nu (write-cmdlist cmd-addr
                               (list #x0002 #x0010 #x0E00
                                     #x0003
                                     #x000F))))
        (submit-ax cmd-addr nu)
        ;; On-RAM word 93 holds loop-counter for 4E8A8B21
        (let ((lc (read-pb-word pb-addr +ax-gc-lpf-on+)))
          (check "gc-upd-gap" (= lc #x1234))

          ;; 5c. CMD_SET_LR opposite (#x11) with INT32_MIN + compressor clamp (release=50 > 11)
          (setq *dsp-ucode-crc* #x3AD3B7AC)
          (dotimes (i 160) (mem-write 32 (+ setlr-addr (* i 4)) #x80000000))
          (mem-write 32 setlr-addr 2000) ; sample 0 = +2000, sample 1..159 = INT32_MIN
          (let ((nc (write-cmdlist cmd-addr
                                   (list #x0011 #x0010 #x7000
                                         #x0012 1000 50 #x0010 #x8000 ; thr=1000, rel=50 (clamped to 11!)
                                         #x000E #x0010 #x2000 #x0010 #x3000
                                         #x000F))))
            (submit-ax cmd-addr nc)
            (let ((cl0 (sext 16 (mem-read 16 (+ lr-addr 2))))
                  (cr0 (sext 16 (mem-read 16 lr-addr)))
                  (cl1 (sext 16 (mem-read 16 (+ lr-addr 6))))
                  (pos *ax-compressor-pos*))
              ;; Sample 0: L=-2000, R=+2000 -> compressed by 0.5 -> L=-1000, R=+1000
              ;; Sample 1: INT32_MIN -> negated safely, compressed by 0.5, clamped to -32768
              (check "gc-setlr-comp" (and (= cl0 -1000) (= cr0 1000) (= cl1 -32768) (= pos 11)))
              (format t "gc-fx: lpf=(~D,~D) out=(~D,~D) upd-lc=~4,'0X comp=(~D,~D,~D) pos=~D~%"
                      aux-l0 aux-l1 out-l0 out-l5 lc cl0 cr0 cl1 pos))))))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 6: Guards (cyclic PB, cyclic CMD_MORE, OOB addr, unknown opcode, ratio > 8) & AICR.AIDFR
;;; -----------------------------------------------------------------------------------------------
(let ((pb-addr  #x00100C00)
      (cmd-addr #x00104400))
  (clear-mem pb-addr 256)
  (write-pb-u32 pb-addr +ax-gc-next-pb-hi+ pb-addr) ; self-cycle -> voice cap diagnostic
  (let ((n (write-cmdlist cmd-addr
                          (list #x0002 #x0010 #x0C00
                                #x0003
                                #x000D #x0010 #x4400 8)))) ; cyclic CMD_MORE -> rejected diagnostic
    (let ((m (submit-ax cmd-addr n))
          (m-oob (submit-ax #x017FFFF0 32)))
      (check "gc-guard-mail" (and (= m #x5CD10002) (= m-oob #x5CD10002)))
      ;; Unknown opcode (#x0099) + oversized cmdlist (512 words) + ratio > 8.0x (#x00090000)
      (write-cmdlist cmd-addr (list #x0099))
      (submit-ax cmd-addr 1)
      (submit-ax cmd-addr 1) ; second unknown opcode must NOT repeat warning
      (submit-ax cmd-addr 512)
      (clear-mem pb-addr 256)
      (write-pb-word pb-addr +ax-gc-src-type+ 1)
      (write-pb-word pb-addr +ax-gc-running+ 1)
      (write-pb-word pb-addr +ax-gc-sample-format+ #x000A)
      (write-pb-u32  pb-addr +ax-gc-loop-addr-hi+ #x00002A00)
      (write-pb-u32  pb-addr +ax-gc-end-addr-hi+  #x00002A3F)
      (write-pb-u32  pb-addr +ax-gc-cur-addr-hi+  #x00002A00)
      (write-pb-u32  pb-addr +ax-gc-src-ratio-hi+ #x00090000) ; > 8.0x
      (let ((nr (write-cmdlist cmd-addr (list #x0002 #x0010 #x0C00 #x0003 #x000F))))
        (submit-ax cmd-addr nr))
      (check "gc-guard-unmapped" (= *gc-unmapped* 0))
      (check "gc-guard-warns" (= *ax-warn-bits* #x3F)))))

;; AICR.AIDFR live toggle reschedules active AI DMA event cleanly
(w32 #x0C006C00 0)        ; 48 kHz -> 81000 cycles/block
(w32 #x0C005030 #x00103000)
(w16 #x0C005036 #x8014)   ; 20 blocks
(let ((t48 (- (aref *ev-at* ev-aid) *now*)))
  (w32 #x0C006C00 #x40)    ; switch to 32 kHz -> 121500 cycles/block
  (let ((t32 (- (aref *ev-at* ev-aid) *now*)))
    (check "aidfr-resched" (and (= t48 81000) (= t32 121500)))
    (format t "gc-guards-aidfr: unmapped=~D warns=~2,'0X t48=~D t32=~D~%"
            *gc-unmapped* *ax-warn-bits* t48 t32)))
