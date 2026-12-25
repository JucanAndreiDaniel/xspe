;;;; sid.lisp - standalone MOS 6581/8580 SID unit test.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :test.sid (:use :cl :core :dev.audio.sid))
(in-package :test.sid)

(defparameter *fails* 0)
(defun chk (name ok)
  (unless ok
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A~%" name)))

(defun run ()
  (sid-reset)
  (sid-set-pots #x34 #x78)
  (chk "potx" (= (sid-read #x19) #x34))
  (chk "poty" (= (sid-read #x1A) #x78))
  ;; Voice 1: sawtooth + pulse, fast attack (0), sustain 12, routed through LP filter
  (sid-write #x00 #x00) (sid-write #x01 #x28) ; freq = 0x2800
  (sid-write #x02 #x00) (sid-write #x03 #x08) ; pw = 0x0800 (50%)
  (sid-write #x05 #x00)                       ; A=0, D=0
  (sid-write #x06 #xC0)                       ; S=12, R=0
  ;; Voice 3: noise + gate on so OSC3/ENV3 readback works
  (sid-write #x0E #x00) (sid-write #x0F #x40) ; freq = 0x4000
  (sid-write #x13 #x00) (sid-write #x14 #xF0) ; A=0, S=15
  (sid-write #x12 #x81)                       ; Noise + Gate
  ;; Filter: cutoff ~ 1024, res=8, route Voice 1, LP enabled, master vol 15
  (sid-write #x15 #x00) (sid-write #x16 #x80)
  (sid-write #x17 #x81)
  (sid-write #x18 #x1F)
  ;; Gate on Voice 1 (Sawtooth + Gate)
  (sid-write #x04 #x21)
  (let ((min-s 32767) (max-s -32768) (nz 0))
    (dotimes (i 3000)
      (sid-step)
      (let ((s (sid-sample)))
        (when (< s min-s) (setq min-s s))
        (when (> s max-s) (setq max-s s))
        (when (/= s 0) (setq nz (+ nz 1)))))
    (chk "audio-active" (> nz 500))
    (chk "audio-bipolar" (and (< min-s -200) (> max-s 200))))
  (chk "env1-reached" (> (aref *sid-env* 0) 150))
  (chk "env3-read" (> (sid-read #x1C) 150))
  ;; Gate off Voice 1 and verify release decays envelope
  (let ((before (aref *sid-env* 0)))
    (sid-write #x04 #x20)
    (sid-step-n 3000)
    (chk "env1-release" (< (aref *sid-env* 0) before)))
  ;; MOS 6581 D418h volume digi samples: with all three voices silent, toggling volume 15 and 0 produces audible swing
  (sid-reset)
  (sid-write #x18 #x00)
  (sid-step)
  (let ((v0 (sid-sample)))
    (sid-write #x18 #x08)
    (sid-step)
    (let ((v8 (sid-sample)))
      (sid-write #x18 #x0F)
      (sid-step)
      (let ((v15 (sid-sample)))
        (chk "digi-vol0" (= v0 0))
        (chk "digi-vol8" (/= v8 0))
        (chk "digi-vol15" (= v15 -213))
        (chk "digi-mono" (> (abs v15) (abs v8))))))
  ;; 3OFF (register 24 bit 7): disconnects voice 3 from the direct path alone;
  ;; when voice 3 is routed through the filter (register 23 bit 2), it still sounds.
  (sid-reset)
  (sid-write #x0E #x00) (sid-write #x0F #x28) ; voice 3 freq = 0x2800
  (sid-write #x13 #x00) (sid-write #x14 #xF0) ; A=0, D=0, S=15, R=0
  (sid-write #x15 #x00) (sid-write #x16 #x80) ; LP cutoff
  (sid-write #x17 #x00)                       ; voice 3 unrouted (direct path)
  (sid-write #x18 #x9F)                       ; 3OFF=1, LP=1, vol=15
  (sid-step)
  (let ((base (sid-sample)))                  ; silent mixer DC baseline at vol=15
    (sid-write #x12 #x21)                     ; voice 3 sawtooth + gate
    (let ((min-s 32767) (max-s -32768) (moved 0))
      (dotimes (i 2000)
        (sid-step)
        (let ((s (sid-sample)))
          (when (< s min-s) (setq min-s s))
          (when (> s max-s) (setq max-s s))
          (when (/= s base) (setq moved (+ moved 1)))))
      (chk "3off-direct-muted" (and (= moved 0) (= min-s base) (= max-s base))))
    (sid-write #x17 #x04)                     ; route voice 3 through filter (bit 2)
    (let ((min-s 32767) (max-s -32768) (moved 0))
      (dotimes (i 2000)
        (sid-step)
        (let ((s (sid-sample)))
          (when (< s min-s) (setq min-s s))
          (when (> s max-s) (setq max-s s))
          (when (/= s base) (setq moved (+ moved 1)))))
      (chk "3off-filtered-active" (> moved 500))
      (chk "3off-filtered-bipolar" (and (< (- min-s base) -200) (> (- max-s base) 200)))))
  (format t "dev-sid: ~D failures~%" *fails*)
  (if (= *fails* 0) (format t "PASS~%") (format t "FAIL~%")))

(run)
