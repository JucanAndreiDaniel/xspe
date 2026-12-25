;;;; dsp_ax.lisp - Wii AXWii DSP HLE command-list processing (new & old layouts, MEM2 samples, DSP_SYNC+DSP_YIELD) (#4768).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.gc)

(defun w16 (pa v) (gc-write16 pa v))
(defun r16 (pa) (gc-read16 pa))
(defun w32 (pa v) (gc-write32 pa v))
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

(defun clear-mem (addr bytes)
  (dotimes (i bytes) (mem-write 8 (+ addr i) 0)))

(defun write-cmdlist (addr words)
  (let ((i 0))
    (dolist (w words)
      (mem-write 16 (+ addr (* i 2)) (wrap 16 w))
      (setq i (+ i 1)))
    i))

;; Map logical AXPBWii word index -> on-RAM word index for new layout (347112BA: skips 5-word updates at 53..57)
(defun wii-new-ram-off (w)
  (if (>= w +ax-wii-vol-cur+) (- w 5) w))

;; Map logical AXPBWii word index -> on-RAM word index for old layout (FA450138: skips 6-word biquad gap at 106..111)
(defun wii-old-ram-off (w)
  (if (>= w +ax-wii-remote+) (- w 6) w))

(defun wpb-w16 (base map-fn w v)
  (mem-write 16 (+ base (* (funcall map-fn w) 2)) (wrap 16 v)))
(defun rpb-w16 (base map-fn w)
  (mem-read 16 (+ base (* (funcall map-fn w) 2))))
(defun wpb-u32 (base map-fn hi-w v)
  (wpb-w16 base map-fn hi-w (logand (ash v -16) #xFFFF))
  (wpb-w16 base map-fn (+ hi-w 1) (logand v #xFFFF)))
(defun rpb-u32 (base map-fn hi-w)
  (logior (ash (the u32 (rpb-w16 base map-fn hi-w)) 16)
          (the u32 (rpb-w16 base map-fn (+ hi-w 1)))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 1: Wii AXWii new layout (CRC 347112BA, 3 ms = 96 samples, MEM2 ADPCM one-shot)
;;; -----------------------------------------------------------------------------------------------
(gc-reset)
(setq *dsp-ucode-kind* 1 *dsp-ucode-crc* #x347112BA)
(ax-reset)

;; Put 10 ADPCM frames (140 samples) in Wii MEM2 at 0x10002000 (nibble addr 0x20004000 -> byte 0x10002000)
(dotimes (f 10)
  (let ((base (+ #x10002000 (* f 8))))
    (mem-write 8 base #x06) ; pred=0, scale=6 (64)
    (dotimes (k 7) (mem-write 8 (+ base 1 k) #x11))))

(let ((setup-addr #x00101000)
      (pb-addr    #x00100000)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104000))
  (clear-mem setup-addr 128)
  (clear-mem pb-addr 320)
  (clear-mem sur-addr 384)
  (clear-mem lr-addr 384)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-src-type+ 2) ; NEAREST
  (wpb-u32 pb-addr #'wii-new-ram-off +ax-wii-mixer-control-hi+ #x00000003) ; MAIN_L | MAIN_R
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-running+ 1)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-mix-main-l+ #x8000)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-mix-main-r+ #x4000)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-vol-cur+ #x8000) ; unsigned 1.0 on Wii
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-looping+ 0)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-sample-format+ #x0000) ; ADPCM
  (wpb-u32 pb-addr #'wii-new-ram-off +ax-wii-loop-addr-hi+ #x20004002)
  (wpb-u32 pb-addr #'wii-new-ram-off +ax-wii-end-addr-hi+  #x2000409F)
  (wpb-u32 pb-addr #'wii-new-ram-off +ax-wii-cur-addr-hi+  #x20004002)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-adpcm-coefs+ 0)
  (wpb-w16 pb-addr #'wii-new-ram-off +ax-wii-adpcm-pred-scale+ #x06)
  (wpb-u32 pb-addr #'wii-new-ram-off +ax-wii-src-ratio-hi+ #x00010000)
  ;; New AXWii cmdlist: SETUP(0), PROCESS(4, pb), OUTPUT(B, vol=0x8000, sur, lr), END(E)
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0004 #x0010 #x0000
                                #x000B #x8000 #x0010 #x2000 #x0010 #x3000
                                #x000E))))
    (send-mail (logior #xBABE0000 n))
    (send-mail cmd-addr)
    ;; Wii AX OutputSamples pushes DSP_SYNC (DCD10004), then SignalWorkEnd pushes DSP_YIELD (DCD10002)
    (let* ((m1 (read-mail))
           (m2 (read-mail))
           (cur1 (rpb-u32 pb-addr #'wii-new-ram-off +ax-wii-cur-addr-hi+))
           (run1 (rpb-w16 pb-addr #'wii-new-ram-off +ax-wii-running+))
           (r0 (sext 16 (mem-read 16 lr-addr)))
           (l0 (sext 16 (mem-read 16 (+ lr-addr 2)))))
      (check "wii-new-mails" (and (= m1 #x5CD10004) (= m2 #x5CD10002)))
      (check "wii-new-adv" (> cur1 #x20004002))
      (check "wii-new-run1" (= run1 1))
      (check "wii-new-samples" (and (= l0 64) (= r0 32)))
      ;; Second 3 ms frame (192 > 140 samples) reaches end_addr -> running = 0
      (send-mail (logior #xBABE0000 n))
      (send-mail cmd-addr)
      (read-mail) (read-mail)
      (let ((run2 (rpb-w16 pb-addr #'wii-new-ram-off +ax-wii-running+)))
        (check "wii-new-stop" (= run2 0))
        (format t "wii-ax-new: m1=~8,'0X m2=~8,'0X cur1=~X run=~D->~D s0=(~D,~D)~%"
                m1 m2 cur1 run1 run2 l0 r0)))))

;;; -----------------------------------------------------------------------------------------------
;;; Test 2: Wii AXWii old layout (CRC FA450138, CMD_PB_ADDR_OLD + PBUpdatesWii, MEM1 PCM16)
;;; -----------------------------------------------------------------------------------------------
(setq *dsp-ucode-kind* 1 *dsp-ucode-crc* #xFA450138)
(ax-reset)
;; 96 PCM16 samples in MEM1 at 0x00105000 (halfword addr 0x00082800): constant 1000
(dotimes (k 96) (mem-write 16 (+ #x00105000 (* k 2)) 1000))

(let ((setup-addr #x00101000)
      (pb-addr    #x00100400)
      (upd-addr   #x00101800)
      (sur-addr   #x00102000)
      (lr-addr    #x00103000)
      (cmd-addr   #x00104400))
  (clear-mem setup-addr 128)
  (clear-mem pb-addr 320)
  (clear-mem upd-addr 128)
  (clear-mem lr-addr 384)
  ;; Update in ms 1: set mix_main_l volume to 0x4000 (0.5x)
  (mem-write 16 upd-addr +ax-wii-mix-main-l+)
  (mem-write 16 (+ upd-addr 2) #x4000)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-src-type+ 2)
  (wpb-u32 pb-addr #'wii-old-ram-off +ax-wii-mixer-control-hi+ #x00000001) ; MAIN_L
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-running+ 1)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-mix-main-l+ #x8000) ; 1.0 in ms 0
  (wpb-w16 pb-addr #'wii-old-ram-off (+ +ax-wii-upd-num+ 1) 1)   ; 1 update in ms 1
  (wpb-u32 pb-addr #'wii-old-ram-off +ax-wii-upd-data-hi+ upd-addr)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-vol-cur+ #x8000)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-looping+ 1)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-sample-format+ #x000A) ; PCM16
  (wpb-u32 pb-addr #'wii-old-ram-off +ax-wii-loop-addr-hi+ #x00082800)
  (wpb-u32 pb-addr #'wii-old-ram-off +ax-wii-end-addr-hi+  #x0008285F)
  (wpb-u32 pb-addr #'wii-old-ram-off +ax-wii-cur-addr-hi+  #x00082800)
  (wpb-w16 pb-addr #'wii-old-ram-off +ax-wii-adpcm-gain+ #x0800)
  ;; Old AXWii cmdlist: SETUP(0), PB_ADDR_OLD(4), PROCESS_OLD(5), OUTPUT_OLD(C, sur, lr), END_OLD(F)
  (let ((n (write-cmdlist cmd-addr
                          (list #x0000 #x0010 #x1000
                                #x0004 #x0010 #x0400
                                #x0005
                                #x000C #x0010 #x2000 #x0010 #x3000
                                #x000F))))
    (send-mail (logior #xBABE0000 n))
    (send-mail cmd-addr)
    (let ((m1 (read-mail))
          (m2 (read-mail))
          (l-ms0 (sext 16 (mem-read 16 (+ lr-addr 2))))
          (l-ms1 (sext 16 (mem-read 16 (+ lr-addr (* 32 4) 2)))))
      (check "wii-old-mails" (and (= m1 #x5CD10004) (= m2 #x5CD10002)))
      (check "wii-old-upd" (and (= l-ms0 1000) (= l-ms1 500)))
      (check "wii-unmapped" (= *gc-unmapped* 0))
      (format t "wii-ax-old: ms0=~D ms1=~D unmapped=~D~%" l-ms0 l-ms1 *gc-unmapped*))))
