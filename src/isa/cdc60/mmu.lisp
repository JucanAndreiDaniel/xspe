;;;; mmu.lisp - CDC 6600 / 7600 / Cyber 170 CM RA/FL bounds relocation and ECS/LCM RAE/FLE storage management.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C6000HR], [C170HR] 4-2, 4-8, 5-7: Central Memory Reference Address (RA) and
;;;;     Field Length (FL) bounds checking & one's-complement relocation; Extended Core
;;;;     Storage (ECS) / Large Core Memory (LCM) RAE/FLE relocation for RL (011),
;;;;     WL (012), RXE (014), and WXE (015).

(in-package :isa.cdc60)

(defun cdc60-oc-add-w (w a b)
  "W-bit one's complement subtractive addition A + B (used for RA + relative address)."
  (declare (type (unsigned-byte 8) w) (type (unsigned-byte 32) a b))
  (let* ((mask (- (ash 1 w) 1))
         (x (logand a mask))
         (y (logxor (logand b mask) mask))
         (borrow (if (< x y) 1 0)))
    (declare (type (unsigned-byte 32) mask x y borrow))
    (the (unsigned-byte 32) (logand (- x y borrow) mask))))

(defun cdc60-cm-in-range-p (cpu rel-addr rawidth)
  "Return 1 if relative CM address REL-ADDR < FL, else 0."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) rel-addr) (type (unsigned-byte 8) rawidth))
  (let* ((mask (- (ash 1 rawidth) 1))
         (r (logand rel-addr mask)))
    (declare (type (unsigned-byte 32) mask r))
    (the (unsigned-byte 8) (if (< r (cdc60-fl cpu)) 1 0))))

(defun cdc60-cm-reloc (cpu rel-addr rawidth)
  "Relocate relative CM address REL-ADDR by RA using RAWIDTH-bit one's-complement adder
(matches state.lisp cm-abs and [DTCYBER] cpuAddRa per [C170HR] 4-2)."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) rel-addr) (type (unsigned-byte 8) rawidth))
  (the (unsigned-byte 32) (cdc60-oc-add-w rawidth (cdc60-ra cpu) rel-addr)))

(defun cdc60-cm-read-rel (cpu rel-addr rawidth)
  "Checked relocated 60-bit Central Memory read; latches +exit-address+ and returns 0 if out of FL."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) rel-addr) (type (unsigned-byte 8) rawidth))
  (if (= (cdc60-cm-in-range-p cpu rel-addr rawidth) 0)
      (progn
        (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
        (the (unsigned-byte 64) 0))
      (let* ((abs-a (cdc60-cm-reloc cpu rel-addr rawidth))
             (sz (cdc60-cmwords cpu)))
        (declare (type (unsigned-byte 32) abs-a sz))
        (if (= sz 0)
            (the (unsigned-byte 64) 0)
            (the (unsigned-byte 64) (wrap 60 (mem-read 64 (* 8 (mod abs-a sz)) :be)))))))

(defun cdc60-cm-write-rel (cpu rel-addr val rawidth)
  "Checked relocated 60-bit Central Memory write; latches +exit-address+ and drops write if out of FL."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) rel-addr)
           (type (unsigned-byte 64) val) (type (unsigned-byte 8) rawidth))
  (if (= (cdc60-cm-in-range-p cpu rel-addr rawidth) 0)
      (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
      (let* ((abs-a (cdc60-cm-reloc cpu rel-addr rawidth))
             (sz (cdc60-cmwords cpu)))
        (declare (type (unsigned-byte 32) abs-a sz))
        (when (/= sz 0)
          (mem-write 64 (* 8 (mod abs-a sz)) (wrap 60 val) :be))))
  nil)

;;; ---- Extended Core Storage (ECS / LCM) Relocation & Transfers --------------

(defun cdc60-ecs-in-range-p (cpu ecs-rel count)
  "Check that [ECS-REL, ECS-REL + COUNT) fits within FLE and attached ECS/LCM capacity."
  (declare (type cdc60 cpu) (type (unsigned-byte 64) ecs-rel) (type (unsigned-byte 32) count))
  (let ((fle (cdc60-fle cpu))
        (rae (cdc60-rae cpu))
        (cap (min (cdc60-ecs-words cpu) +cdc60-ecs-cap+)))
    (declare (type (unsigned-byte 32) fle rae cap))
    (if (and (<= (+ ecs-rel count) fle)
             (<= (+ rae ecs-rel count) cap))
        (the (unsigned-byte 8) 1)
        (the (unsigned-byte 8) 0))))

(defun cdc60-sys-ecs-block (cpu write-p cm-rel ecs-rel count rawidth)
  "Checked ECS/LCM block transfer (RL: WRITE-P=0, WL: WRITE-P=1) of COUNT 60-bit words.
Returns 1 on full completion, 0 on bounds violation (setting +exit-address+)."
  (declare (type cdc60 cpu) (type (unsigned-byte 8) write-p rawidth)
           (type (unsigned-byte 32) cm-rel ecs-rel count))
  (when (= count 0)
    (return-from cdc60-sys-ecs-block (the (unsigned-byte 8) 1)))
  (when (or (= (cdc60-ecs-in-range-p cpu ecs-rel count) 0)
            (> (+ cm-rel count) (cdc60-fl cpu)))
    (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
    (return-from cdc60-sys-ecs-block (the (unsigned-byte 8) 0)))
  (let ((ecs-arr (cdc60-ecs cpu))
        (rae (cdc60-rae cpu))
        (sz (cdc60-cmwords cpu)))
    (declare (type (unsigned-byte 32) rae sz))
    (when (= sz 0)
      (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
      (return-from cdc60-sys-ecs-block (the (unsigned-byte 8) 0)))
    (dotimes (k count)
      (let ((cm-abs (mod (cdc60-cm-reloc cpu (+ cm-rel k) rawidth) sz))
            (ecs-abs (+ rae ecs-rel k)))
        (declare (type (unsigned-byte 32) cm-abs ecs-abs))
        (if (/= write-p 0)
            (setf (aref ecs-arr ecs-abs) (wrap 60 (mem-read 64 (* 8 cm-abs) :be)))
            (mem-write 64 (* 8 cm-abs) (wrap 60 (aref ecs-arr ecs-abs)) :be)))))
  (the (unsigned-byte 8) 1))

(defun cdc60-sys-ecs-word (cpu write-p ecs-rel val)
  "Checked single-word ECS/LCM transfer (RXE: WRITE-P=0, WXE: WRITE-P=1).
Returns 60-bit word (read) or 0 (write) on success, (ash 1 60) on out-of-range."
  (declare (type cdc60 cpu) (type (unsigned-byte 8) write-p)
           (type (unsigned-byte 64) ecs-rel val))
  (if (= (cdc60-ecs-in-range-p cpu ecs-rel 1) 0)
      (progn
        (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
        (the (unsigned-byte 64) (ash 1 60)))
      (let ((ecs-abs (+ (cdc60-rae cpu) (wrap 32 ecs-rel))))
        (declare (type (unsigned-byte 32) ecs-abs))
        (if (/= write-p 0)
            (progn
              (setf (aref (cdc60-ecs cpu) ecs-abs) (wrap 60 val))
              (the (unsigned-byte 64) 0))
            (the (unsigned-byte 64) (wrap 60 (aref (cdc60-ecs cpu) ecs-abs)))))))
