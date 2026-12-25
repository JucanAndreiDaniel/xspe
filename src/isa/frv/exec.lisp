;;;; exec.lisp - Fujitsu FR-V VLIW packet executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each VLIW packet consists of 1 to 8 consecutive 32-bit big-endian words;
;;;; bit 31 (P / F_PACK) = 0 means "continue packet (parallel)", bit 31 = 1
;;;; marks the last instruction in the packet. Every instruction in the packet
;;;; sees the packet's start address (or its own PC for PC-relative branches)
;;;; and the packet advances PC to the word after the P=1 terminator unless a
;;;; branch in the packet was taken.

(in-package :isa.frv)

(defun frv-illegal (cpu insn)
  (declare (type frv cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (frv) (raise :illegal)))

(define-executor frv-execute frv :illegal frv-illegal)
(define-decoder frv-decode frv)

(defun frv-fetch (addr)
  (declare (type (unsigned-byte 32) addr))
  (with-isa (frv) (mem 32 addr)))

(defun frv-step (cpu)
  "Execute one complete FR-V VLIW packet (1..8 32-bit big-endian instructions)."
  (declare (type frv cpu))
  (with-isa (frv)
    (let* ((start (frv-pc cpu))
           (n 0)
           (cur start))
      (declare (type (unsigned-byte 32) start cur) (type (unsigned-byte 8) n))
      ;; First pass: find packet length (up to 8 words, stopping at P=1)
      (loop
        (let ((w (frv-fetch cur)))
          (setq n (+ n 1))
          (setq cur (wrap 32 (+ cur 4)))
          (when (or (/= (logand w #x80000000) 0) (>= n 8))
            (return))))
      ;; Fall-through address is the word after the entire VLIW packet
      (setf (frv-npc cpu) cur
            (frv-branch-taken cpu) 0)
      ;; Execute each slot in the packet
      (let ((slot-pc start))
        (declare (type (unsigned-byte 32) slot-pc))
        (dotimes (k n)
          (let ((w (frv-fetch slot-pc)))
            (setf (frv-pc cpu) slot-pc)
            (frv-execute cpu w)
            (when (/= (frv-exc cpu) 0)
              (setf (frv-pc cpu) start)
              (return))
            (setq slot-pc (wrap 32 (+ slot-pc 4))))))
      (when (= (frv-exc cpu) 0)
        (setf (frv-pc cpu) (frv-npc cpu))))))

(define-isa-run-loop frv-run :state frv :step frv-step :stop-pc (frv-pc cpu) :until (/= (frv-exc cpu) 0))
