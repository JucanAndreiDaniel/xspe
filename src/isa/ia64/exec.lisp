;;;; exec.lisp - the IA-64 guest role: bundles and templates, the executor and decoder, step and run; illegal and not-described encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A bundle ([ITANIUM] Vol. 3, 4, Figure 4-1) is 128 bits, little-endian:
;;;; bits 4-0 the template, 45-5 slot 0, 86-46 slot 1, 127-87 slot 2. The
;;;; template (Table 4-2) gives each slot's execution unit, and the stops;
;;;; the reserved templates are an Illegal Operation fault. The slots run
;;;; in order, from PSR.ri (ri) to 2; within an instruction group the
;;;; architecture lets an implementation run them together, and a program
;;;; whose group has no dependency the architecture forbids (Vol. 1, 3.4)
;;;; sees the same result as in sequence, which is what this model does:
;;;; the stops are not needed and not read.
;;;;
;;;; Slots and units: an instruction word of the decoder is 44 bits, the
;;;; unit the template gives the slot (I 0, M 1, F 2, B 3, X 4) above the
;;;; slot's 41 bits, as gen/opcodes.lisp writes the encodings. The L slot of
;;;; an MLX bundle is no instruction: the X slot (slot 2) runs with it in
;;;; lslot (movl, brl, break.x, nop.x, hint.x).
;;;;
;;;; A taken branch (taken) ends the bundle: its later slots do not run
;;;; (Vol. 1, 4.5). With no interruption the bundle ends, ip <- npc and ri
;;;; <- 0. An interruption is left pending in exc with ip at the bundle and
;;;; ri at the slot (the run-loop contract, docs/isa.md): the machine
;;;; delivers it (its IVT), or a harness answers it (a break's system call)
;;;; and resumes after it (IA64-RESUME-NEXT).
;;;;
;;;; An encoding of the table without semantics is refused
;;;; (+refused-undescribed+): the step stops with stop 3 and refused names
;;;; it. An encoding a model lacks (DEFIA64's :feature) and a word outside
;;;; the table are an Illegal Operation fault.
;;;;
;;;; stop: 0 running, 3 refused.

(in-package :isa.ia64)

;;; the units of each template: slot k's in bits 3k+2..3k; 7 a reserved
;;; template; L 5, an L slot (Table 4-2)
(defconstant +u-i+ 0)
(defconstant +u-m+ 1)
(defconstant +u-f+ 2)
(defconstant +u-b+ 3)
(defconstant +u-x+ 4)
(defconstant +u-l+ 5)
(defconstant +u-none+ #o777)

(defmacro templ (a b c) (logior a (ash b 3) (ash c 6)))

(defun ia64-bundle-units (tmpl)
  "the units of template TMPL's slots, slot k in bits 3k+2..3k; #o777 for a reserved template"
  (declare (type (unsigned-byte 5) tmpl))
  (case (ash tmpl -1)
    (0 (templ 1 0 0))                     ; MII
    (1 (templ 1 0 0))                     ; MI_I
    (2 (templ 1 5 4))                     ; MLX
    (4 (templ 1 1 0))                     ; MMI
    (5 (templ 1 1 0))                     ; M_MI
    (6 (templ 1 2 0))                     ; MFI
    (7 (templ 1 1 2))                     ; MMF
    (8 (templ 1 0 3))                     ; MIB
    (9 (templ 1 3 3))                     ; MBB
    (11 (templ 3 3 3))                    ; BBB
    (12 (templ 1 1 3))                    ; MMB
    (14 (templ 1 2 3))                    ; MFB
    (t +u-none+)))

;; the encodings of the table that a model lacks or that have no semantics yet
(defmacro define-ia64-missing ()
  (let ((have (mapcar #'insn-name (isa-insn-list 'ia64))))
    `(progn
       ,@(loop for e in (ia64-encodings)
               unless (member (first e) have)
                 collect (if (member (first e) *ia64-illegal*)
                             `(definsn ia64 ,(first e) ,(second e) (:doc "not in this model: Illegal Operation")
                                (block ia64-sem (raise :illegal) 0))
                             `(definsn ia64 ,(first e) ,(second e) (:doc "not described yet: refused")
                                (block ia64-sem (refuse +refused-undescribed+) 0)))))))
(define-ia64-missing)

(defun ia64-illegal (cpu insn)
  (declare (type ia64 cpu) (type (unsigned-byte 44) insn) (ignorable insn))
  (with-isa (ia64)
    (block ia64-sem
      (raise :illegal)
      0)))

(define-executor ia64-execute ia64 :illegal ia64-illegal)
(define-decoder ia64-decode ia64)

(defun ia64-slot-word (lo hi k)
  "slot K (0-2) of the bundle whose low and high halves are LO and HI"
  (declare (type (unsigned-byte 64) lo hi) (type (unsigned-byte 2) k))
  (case k
    (0 (bit-field lo 5 41))
    (1 (logior (bit-field lo 46 18) (ash (bit-field hi 0 23) 18)))
    (t (bit-field hi 23 41))))

(defun ia64-step (cpu)
  "one bundle from slot ri (or up to its interruption); 0"
  (declare (type ia64 cpu))
  (with-isa (ia64)
    (when (< (ia64-stop cpu) 2)
      (let* ((ip (ia64-ip cpu))
             (lo (mem 64 ip)) (hi (mem 64 (wrap 64 (+ ip 8))))
             (units (ia64-bundle-units (bit-field lo 0 5)))
             (k (ia64-ri cpu)))
        (declare (type (unsigned-byte 8) k))
        (step-begin)
        (setf (ia64-taken cpu) 0)
        (if (= units +u-none+)
            (ia64-illegal cpu 0)
            (loop while (and (< k 3) (= (ia64-exc cpu) 0) (= (ia64-taken cpu) 0))
                  do (let ((u (bit-field units (* 3 k) 3)))
                       (setf (ia64-ri cpu) k)
                       (unless (= u +u-l+)
                         (when (= u +u-x+)
                           (setf (ia64-lslot cpu) (ia64-slot-word lo hi 1)))
                         (ia64-execute cpu (logior (ash u 41) (ia64-slot-word lo hi k))))
                       (when (= (ia64-exc cpu) 0)
                         (setq k (+ k 1))))))
        (let ((code (ia64-exc cpu)))
          (cond
            ((= code 0) (setf (ia64-ri cpu) 0) (step-end))
            ((= code +exc-refused+) (setf (ia64-ri cpu) k (ia64-stop cpu) 3))
            (t (setf (ia64-ri cpu) k))))))
    0))

(define-isa-run-loop ia64-run :state ia64 :step ia64-step :while (and (< (ia64-stop cpu) 2) (= (ia64-exc cpu) 0)))

(defun ia64-resume-next (cpu)
  "the pending interruption answered (a break's system call): on from the next slot; 0"
  (declare (type ia64 cpu))
  (setf (ia64-exc cpu) 0)
  (if (>= (ia64-ri cpu) 2)
      (setf (ia64-ri cpu) 0 (ia64-ip cpu) (wrap 64 (+ (ia64-ip cpu) 16)))
      (setf (ia64-ri cpu) (+ (ia64-ri cpu) 1)))
  0)

(defun ia64-start (cpu ip)
  "CPU at the bundle IP, slot 0, with nothing pending, at CPL 3: FR1 = 1.0, PR0 = 1 (Vol. 1, 3.1.2, 5.1.3); 0"
  (declare (type ia64 cpu) (type (unsigned-byte 64) ip))
  (setf (ia64-exc cpu) 0 (ia64-stop cpu) 0 (ia64-refused cpu) 0
        (ia64-ip cpu) ip (ia64-npc cpu) ip (ia64-ri cpu) 0
        (aref (ia64-fr cpu) 0) 0
        (aref (ia64-fr cpu) 1) +fr-one+
        (ia64-pr cpu) (logior (ia64-pr cpu) 1)
        (ia64-psr cpu) (dpb 3 (byte 2 32) (ia64-psr cpu))
        (aref (ia64-ar cpu) +ar-bsp+) (ia64-bsp cpu))
  0)
