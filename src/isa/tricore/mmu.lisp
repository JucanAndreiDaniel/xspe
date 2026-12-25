;;;; mmu.lisp - Infineon TriCore Memory Protection Unit (MPU) range checks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [TC16ARCH] Vol. 1 Ch. 10 (Memory Protection System):
;;;; When SYSCON.PROTEN (bit 1) = 1, every data read/write and instruction fetch
;;;; is checked against the active Protection Register Set PRS = PSW[8:7] (0..3):
;;;;   - Data reads  (access = 0): DPR0..15 [L, U) enabled by DPRE[PRS] -> TIN 2 (MPR)
;;;;   - Data writes (access = 1): DPR0..15 [L, U) enabled by DPWE[PRS] -> TIN 3 (MPW)
;;;;   - Code fetch  (access = 2): CPR0..7  [L, U) enabled by CPXE[PRS] -> TIN 4 (MPX)
;;;; A range matches iff its enable bit is 1, L < U, and L <= ea and ea + nbytes <= U.

(in-package :isa.tricore)

(defmacro tc-check-range-table (regs count mask ea end)
  (let ((i (gensym "I")) (lo (gensym "LO")) (hi (gensym "HI")) (hit (gensym "HIT")))
    `(let ((,hit 0))
       (declare (type (unsigned-byte 8) ,hit))
       (dotimes (,i ,count)
         (when (/= (logand ,mask (ash 1 ,i)) 0)
           (let ((,lo (aref ,regs (ash ,i 1)))
                 (,hi (aref ,regs (logior (ash ,i 1) 1))))
             (declare (type (unsigned-byte 32) ,lo ,hi))
             (when (and (< ,lo ,hi) (>= ,ea ,lo) (<= ,end ,hi))
               (setq ,hit 1)))))
       ,hit)))

(defun tc-mpu-check (cpu ea nbytes access)
  "Check MPU protection for [EA, EA+NBYTES) under ACCESS (0=read, 1=write, 2=exec).
   Returns 1 if permitted (or SYSCON.PROTEN=0); on fault sets exc=+exc-prot+, tin=MPR/MPW/MPX and returns 0."
  (declare (type tricore cpu)
           (type (unsigned-byte 32) ea)
           (type (unsigned-byte 8) nbytes access))
  (if (= (logand (tricore-syscon cpu) +syscon-proten+) 0)
      1
      (let* ((prs (bit-field (tricore-psw cpu) 7 2))
             (end (+ ea nbytes))
             (ok (cond
                   ((= access 2)
                    (let ((mask (aref (tricore-cpxe cpu) prs)))
                      (tc-check-range-table (tricore-cprs cpu) 8 mask ea end)))
                   ((= access 1)
                    (let ((mask (aref (tricore-dpwe cpu) prs)))
                      (tc-check-range-table (tricore-dprs cpu) 16 mask ea end)))
                   (t
                    (let ((mask (aref (tricore-dpre cpu) prs)))
                      (tc-check-range-table (tricore-dprs cpu) 16 mask ea end))))))
        (declare (type (unsigned-byte 8) prs ok)
                 (type (unsigned-byte 64) end))
        (if (/= ok 0)
            1
            (progn
              (setf (tricore-exc cpu) +exc-prot+
                    (tricore-tin cpu) (cond ((= access 2) +tin-mpx+)
                                            ((= access 1) +tin-mpw+)
                                            (t +tin-mpr+)))
              0)))))

;;; Checked memory access macros used inside deftricore bodies (with block tc-sem in scope)
(defmacro tc-r (bits ea)
  (let ((a (gensym "EA")) (nb (ash bits -3)))
    `(let ((,a ,ea))
       (declare (type (unsigned-byte 32) ,a))
       (when (/= (logand (tricore-syscon cpu) +syscon-proten+) 0)
         (when (= (tc-mpu-check cpu ,a ,nb 0) 0)
           (return-from tc-sem 0)))
       (mem ,bits ,a))))

(defmacro tc-w (bits ea val)
  (let ((a (gensym "EA")) (v (gensym "VAL")) (nb (ash bits -3)))
    `(let ((,a ,ea) (,v ,val))
       (declare (type (unsigned-byte 32) ,a))
       (when (/= (logand (tricore-syscon cpu) +syscon-proten+) 0)
         (when (= (tc-mpu-check cpu ,a ,nb 1) 0)
           (return-from tc-sem 0)))
       (set-mem ,bits ,a ,v))))
