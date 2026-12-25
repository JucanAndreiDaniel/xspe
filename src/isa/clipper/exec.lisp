;;;; exec.lisp - the CLIPPER as a guest: the executor, decoder, step, run, and the trap sequence INTRAP.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (clipper-execute cpu word)   the 64-bit WORD (four parcels, the first high)
;;;;   (clipper-step cpu)           the instruction at PC: its length from the
;;;;                                first parcel, then its row; an exception
;;;;                                leaves PC at the instruction and NPC after it
;;;;   (clipper-run cpu stop max)   steps until PC is STOP, an exception, or MAX
;;;;                                steps -> the steps that ran
;;;;   (clipper-intrap cpu vec pc cts)
;;;;                                the trap sequence of [DS100] p.33, for a
;;;;                                machine: PSW (with CTS), SSW and PC pushed on
;;;;                                the supervisor stack, the supervisor mode,
;;;;                                the new PC and SSW from VEC and VEC+4

(in-package :isa.clipper)

(defun clipper-illegal (cpu insn)
  "a word that no row decodes: the illegal operation trap ([DS100] p.37)"
  (declare (type clipper cpu) (type (unsigned-byte 64) insn) (ignore insn))
  (setf (clipper-exc cpu) +exc-illegal+)
  nil)

(define-executor clipper-execute clipper :illegal clipper-illegal)
(define-decoder clipper-decode clipper)

(defun clipper-step (cpu)
  (declare (type clipper cpu))
  (with-isa (clipper)
    (let* ((pc (clipper-pc cpu))
           (p0 (mem 16 pc))
           (len (aref *clipper-lengths* (ash p0 -4)))
           (w (logior (ash p0 48) (ash (mem 16 (wrap 32 (+ pc 2))) 32)
                      (ash (mem 16 (wrap 32 (+ pc 4))) 16) (mem 16 (wrap 32 (+ pc 6))))))
      (declare (type (unsigned-byte 32) pc) (type (unsigned-byte 16) p0) (type (unsigned-byte 8) len)
               (type (unsigned-byte 64) w))
      (step-begin len)
      (clipper-execute cpu w)
      (when (= (clipper-exc cpu) +exc-none+)
        (step-end)
        (setf (clipper-steps cpu) (+ (clipper-steps cpu) 1)))))
  nil)

(define-isa-run-loop clipper-run :state clipper :step clipper-step :stop-pc (clipper-pc cpu) :max-type (unsigned-byte 64) :until (/= (clipper-exc cpu) +exc-none+) :count-when (= (clipper-exc cpu) +exc-none+))

(defun clipper-intrap (cpu vector pc cts)
  (declare (type clipper cpu) (type (unsigned-byte 32) vector pc) (type (unsigned-byte 8) cts))
  (with-isa (clipper)
    (let* ((ssw (clipper-ssw cpu))
           (psw (dpb cts (byte 4 24) (clipper-psw cpu))))
      (clipper-set-mode cpu 0)
      (when (/= (clipper-sys-mode cpu) 0)
        ;; Clear SSW.UU and pending exc so supervisor stack pushes translate in Supervisor space
        (setf (clipper-ssw cpu) (logandc2 (clipper-ssw cpu) +ssw-uu+)
              (clipper-exc cpu) +exc-none+))
      (let ((sp (wrap 32 (- (aref (clipper-r cpu) 15) 12))))
        (if (/= (clipper-sys-mode cpu) 0)
            (progn
              (clipper-sys-store cpu 32 sp psw)
              (clipper-sys-store cpu 32 (wrap 32 (+ sp 4)) ssw)
              (clipper-sys-store cpu 32 (wrap 32 (+ sp 8)) pc))
            (progn
              (set-mem 32 sp psw)
              (set-mem 32 (wrap 32 (+ sp 4)) ssw)
              (set-mem 32 (wrap 32 (+ sp 8)) pc)))
        (setf (aref (clipper-r cpu) 15) sp))
      ;; Page-0 vector fetches are hardwired physical ([DS100] p.41)
      ;; P <- U; U, K, UU, KU cleared; the PSW cleared; the new SSW keeps P
      (let ((new (mem 32 (wrap 32 (+ vector 4)))))
        (setf (clipper-psw cpu) 0
              (clipper-ssw cpu) (logior (logand new #x7FFFFFFF) (ash (bit-at ssw 30) 31))
              (clipper-pc cpu) (mem 32 vector)
              (clipper-exc cpu) +exc-none+)
        ;; the new SSW's U decides the mode
        (when (logbitp 30 new)
          (setf (clipper-ssw cpu) (logand (clipper-ssw cpu) (lognot #x40000000)))
          (clipper-set-mode cpu 1)))))
  nil)
