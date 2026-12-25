;;;; exec.lisp - Tilera TILE-Gx / TILEPro 64-bit VLIW bundle executor, decoders, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.tile)

(defun tile-illegal32 (cpu insn)
  (declare (type tile cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (tile-x0) (raise :illegal)))

(defun tile-illegal16 (cpu insn)
  (declare (type tile cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (tile-y2) (raise :illegal)))

(define-executor tile-x0-execute tile-x0 :illegal tile-illegal32)
(define-executor tile-x1-execute tile-x1 :illegal tile-illegal32)
(define-executor tile-y0-execute tile-y0 :illegal tile-illegal32)
(define-executor tile-y1-execute tile-y1 :illegal tile-illegal32)
(define-executor tile-y2-execute tile-y2 :illegal tile-illegal16)

(define-decoder tile-x0-decode tile-x0)
(define-decoder tile-x1-decode tile-x1)
(define-decoder tile-y0-decode tile-y0)
(define-decoder tile-y1-decode tile-y1)
(define-decoder tile-y2-decode tile-y2)

(defun tile-pack-x (x0 x1)
  "Pack X0 (31-bit) and X1 (31/32-bit) slots into a 64-bit X-mode bundle."
  (declare (type (unsigned-byte 32) x0 x1))
  (logior (logand x0 #x7FFFFFFF)
          (ash (the (unsigned-byte 64) x1) 31)))

(defun tile-pack-y (y0 y1 y2)
  "Pack Y0, Y1 and Y2 slots into a 64-bit Y-mode bundle."
  (declare (type (unsigned-byte 32) y0 y1) (type (unsigned-byte 16) y2))
  (with-isa (tile-x0)
    (feature-case
      (:tilegx
       (logior (logand y0 #x780FFFFF)
               (ash (the (unsigned-byte 64) (logand y1 #x780FFFFF)) 31)
               (ash (the (unsigned-byte 64) (logand y2 #x7F)) 20)
               (ash (the (unsigned-byte 64) (logand (ash y2 -7) #x7F)) 51)
               (ash (the (unsigned-byte 64) (logand (ash y2 -14) 3)) 62)))
      (t ; :tilepro
       (logior (logand y0 #x780FFFFF)
               (ash (the (unsigned-byte 64) (logand y1 #xF00FFFFF)) 31)
               (ash (the (unsigned-byte 64) (logand y2 #x7F)) 20)
               (ash (the (unsigned-byte 64) (logand (ash y2 -7) #xFF)) 51)
               #x8000000000000000)))))

(defun tile-step (cpu)
  "Execute one 64-bit Tilera VLIW bundle (2 parallel X slots or 3 parallel Y slots)."
  (declare (type tile cpu))
  (with-isa (tile-x0)
    (let* ((pc (tile-pc cpu))
           (bundle (mem 64 (logand pc #xFFFFFFFF))))
      ;; Snapshot visible register file -> pending register file
      (dotimes (k 64)
        (setf (aref (tile-rnext cpu) k) (aref (tile-r cpu) k)))
      (setf (tile-npc cpu) (wrap 64 (+ pc 8)))
      (feature-case
        (:tilegx
         (let ((mode (logand (ash bundle -62) 3)))
           (if (= mode 0)
               (let ((s0 (logand bundle #x7FFFFFFF))
                     (s1 (logand (ash bundle -31) #x7FFFFFFF)))
                 (tile-x0-execute cpu s0)
                 (when (= (tile-exc cpu) 0) (tile-x1-execute cpu s1)))
               (let ((s0 (logand bundle #x780FFFFF))
                     (s1 (logand (ash bundle -31) #x780FFFFF))
                     (s2 (logior (ash mode 14)
                                 (ash (logand (ash bundle -51) #x7F) 7)
                                 (logand (ash bundle -20) #x7F))))
                 (tile-y0-execute cpu s0)
                 (when (= (tile-exc cpu) 0) (tile-y1-execute cpu s1))
                 (when (= (tile-exc cpu) 0) (tile-y2-execute cpu s2))))))
        (t ; :tilepro
         (let ((ymode (/= (logand (ash bundle -63) 1) 0)))
           (if (not ymode)
               (let ((s0 (logand bundle #x7FFFFFFF))
                     (s1 (logand (ash bundle -31) #xFFFFFFFF)))
                 (tile-x0-execute cpu s0)
                 (when (= (tile-exc cpu) 0) (tile-x1-execute cpu s1)))
               (let ((s0 (logand bundle #x780FFFFF))
                     (s1 (logand (ash bundle -31) #xF00FFFFF))
                     (s2 (logior (ash (logand (ash bundle -51) #xFF) 7)
                                 (logand (ash bundle -20) #x7F))))
                 (tile-y0-execute cpu s0)
                 (when (= (tile-exc cpu) 0) (tile-y1-execute cpu s1))
                 (when (= (tile-exc cpu) 0) (tile-y2-execute cpu s2)))))))
      ;; Commit parallel bundle writes (keeping r63 = 0) and advance PC
      (when (= (tile-exc cpu) 0)
        (setf (aref (tile-rnext cpu) 63) 0)
        (dotimes (k 64)
          (setf (aref (tile-r cpu) k) (aref (tile-rnext cpu) k)))
        (setf (tile-cycles cpu) (wrap 64 (+ (tile-cycles cpu) 1)))
        (setf (tile-pc cpu) (tile-npc cpu))))))

(define-isa-run-loop tile-run :state tile :step tile-step :stop-pc (tile-pc cpu) :stop-type (unsigned-byte 64) :until (/= (tile-exc cpu) 0))
