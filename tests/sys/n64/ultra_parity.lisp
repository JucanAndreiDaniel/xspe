;;;; ultra_parity.lisp - os/ultra pattern-matching parity against VR4300 guest execution.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies that os/ultra's default code-pattern scan does NOT replace functions whose
;;;; guest behaviour depends on FCR31 rounding/flags/traps, NaN payloads, CU1, full EntryHi/
;;;; Status/Index bits, 64-bit address/TLB probe state, or VR4300 DDIV/DMULTU LO/HI semantics,
;;;; while still matching and accurately executing safe canonical leaves.

(in-package :sys.n64)

(defun up-put (pa insns)
  "Assemble VR4300 INSNS at KSEG0 address (+ #x80000000 PA) and store into RDRAM at PA."
  (let ((words (isa.mips:mips-assemble :vr4300 insns (+ #x80000000 pa))))
    (loop for w in words for i from 0 do
      (mem-write 32 (+ pa (* 4 i)) w))))

(defun up-run-guest (entry &key (sr #x24000000) (fcr31 0) (a0 0) (a1 0) (a2 0) (a3 0) (f12 0))
  "Run from ENTRY through ULTRA-STEP / VR4300-STEP until return to #x80001000 or exception.
   Returns (values exc-code ce)."
  (mips-reset *cpu* entry)
  (setf (aref (mips-gpr *cpu*) 4) (wrap 64 a0)
        (aref (mips-gpr *cpu*) 5) (wrap 64 a1)
        (aref (mips-gpr *cpu*) 6) (wrap 64 a2)
        (aref (mips-gpr *cpu*) 7) (wrap 64 a3)
        (aref (mips-gpr *cpu*) 31) #xFFFFFFFF80001000
        (mips-fcr31 *cpu*) fcr31)
  (vr4300-cop0-write *cpu* 12 sr)
  (vr4300-cop0-write *cpu* 10 0)
  (vr4300-cop0-write *cpu* 0 0)
  (setf (aref (mips-cop0 *cpu*) 13) 0)
  (vr4300-fpr-write32 *cpu* 12 f12)
  (vr4300-fpr-write32 *cpu* 0 0)
  (dotimes (step 64)
    (when (= (mips-pc *cpu*) #x80001000) (return))
    (let ((h (os.ultra:ultra-step *cpu* 0)))
      (when (= h 0)
        (vr4300-step *cpu*)
        (when (/= (mips-exc *cpu*) 0)
          (vr4300-take-exception *cpu*)
          (return)))))
  (let ((cause (aref (mips-cop0 *cpu*) 13)))
    (values (ldb (byte 5 2) cause) (ldb (byte 2 28) cause))))

(n64-power-on)
(n64-reset)

;; Plant guest function bodies in RDRAM at physical #x2000..#x2300
(up-put #x2000 '((sqrt.s 0 12) (jr 31) (sll 0 0 0)))
(up-put #x2020 '((abs.s 0 12) (jr 31) (sll 0 0 0)))
(up-put #x2040 '((mtc0 4 10) (jr 31) (sll 0 0 0)))
(up-put #x2060 '((mfc0 8 12) (or 8 8 4) (mtc0 8 12) (jr 31) (sll 0 0 0)))
(up-put #x2080 '((cfc1 2 31) (jr 31) (sll 0 0 0)))
(up-put #x20A0 '((cfc1 2 31) (ctc1 4 31) (jr 31) (sll 0 0 0)))
(up-put #x20C0 '((dsll32 8 4 0) (dsll32 9 5 0) (dsrl32 9 9 0) (or 8 8 9)
                 (dsll32 10 6 0) (dsll32 11 7 0) (dsrl32 11 11 0) (or 10 10 11)
                 (ddiv 8 10) (mflo 12) (dsra32 2 12 0) (dsll32 3 12 0) (dsra32 3 3 0)
                 (jr 31) (sll 0 0 0)))
(up-put #x2140 '((mfc0 8 10) (mtc0 4 0) (lui 9 #x8000) (mtc0 9 10) (mtc0 0 2) (mtc0 0 3)
                 (sll 0 0 0) (tlbwi) (sll 0 0 0) (sll 0 0 0) (sll 0 0 0) (sll 0 0 0)
                 (mtc0 8 10) (jr 31) (sll 0 0 0)))
(up-put #x21C0 '((lui 1 #x8000) (sltu 1 4 1) (bne 1 0 28) (sll 0 0 0)
                 (lui 1 #xC000) (sltu 1 4 1) (beq 1 0 16) (sll 0 0 0)
                 (lui 1 #x1FFF) (ori 1 1 #xFFFF) (and 2 4 1) (jr 31) (sll 0 0 0)))
(up-put #x2240 '((mfc0 2 9) (jr 31) (sll 0 0 0)))
(up-put #x2260 '((mfc0 2 12) (jr 31) (sll 0 0 0)))
(up-put #x2280 '((lui 1 #x8000) (or 2 4 1) (jr 31) (sll 0 0 0)))

;; Scan the whole code region with os/ultra's pattern matcher
(os.ultra:ultra-reset 0 *rdram-size*)
(setq os.ultra:*ultra-calls* 0 os.ultra:*ultra-sites* 0)
(os.ultra:ultra-scan #x2000 #x300)

;; 1. Removed patterns must NOT match
(let ((unmatched-ok 1))
  (dolist (pc '(#x80002000 #x80002020 #x80002040 #x80002060 #x80002080 #x800020A0
                #x800020C0 #x80002140 #x800021C0))
    (when (/= (os.ultra::ultra-site pc) 0)
      (format t "FAIL: unexpected pattern match at ~8,'0X~%" pc)
      (setq unmatched-ok 0)))
  (format t "unmatched ~D~%" unmatched-ok))

;; 2. Safe canonical leaves MUST still match
(let ((matched-ok 1))
  (dolist (pc '(#x80002240 #x80002260 #x80002280))
    (when (= (os.ultra::ultra-site pc) 0)
      (format t "FAIL: expected pattern match at ~8,'0X~%" pc)
      (setq matched-ok 0)))
  (format t "matched ~D~%" matched-ok))

;; 3. sqrtf: round toward +inf of 2.0f -> 3FB504F4 with inexact flag+cause set
(up-run-guest #x80002000 :sr #x24000000 :fcr31 2 :f12 #x40000000)
(format t "sqrtf-ru ~8,'0X fcr31 ~8,'0X~%" (vr4300-fpr-read32 *cpu* 0) (mips-fcr31 *cpu*))

;; 4. sqrtf: signaling NaN 7FC00000 -> MIPS default quiet NaN 7FBFFFFF with invalid flag+cause
(up-run-guest #x80002000 :sr #x24000000 :fcr31 0 :f12 #x7FC00000)
(format t "sqrtf-nan ~8,'0X fcr31 ~8,'0X~%" (vr4300-fpr-read32 *cpu* 0) (mips-fcr31 *cpu*))

;; 5. sqrtf: sqrt(-1.0f) with invalid trap enabled raises FPE (ExcCode 15)
(multiple-value-bind (ec ce)
    (up-run-guest #x80002000 :sr #x24000000 :fcr31 #x00000800 :f12 #xBF800000)
  (declare (ignore ce))
  (format t "sqrtf-trap exc ~D~%" ec))

;; 6. fabsf: signaling NaN 7FC00000 -> 7FBFFFFF with invalid flag+cause
(up-run-guest #x80002020 :sr #x24000000 :fcr31 0 :f12 #x7FC00000)
(format t "fabsf-nan ~8,'0X fcr31 ~8,'0X~%" (vr4300-fpr-read32 *cpu* 0) (mips-fcr31 *cpu*))

;; 7. osSetTLBASID(0x12345067) -> EntryHi = 12344067
(up-run-guest #x80002040 :a0 #x12345067)
(format t "settlbasid ~16,'0X~%" (vr4300-cop0-read *cpu* 10))

;; 8. __osRestoreInt(0xFF01) from Status 0x20000000 -> Status 2000FF01
(up-run-guest #x80002060 :sr #x20000000 :a0 #x0000FF01)
(format t "restoreint ~8,'0X~%" (wrap 32 (vr4300-cop0-read *cpu* 12)))

;; 9. __osGetFpcCsr & __osSetFpcCsr with CU1 = 0 raise CpU (ExcCode 11, CE 1)
(multiple-value-bind (ec1 ce1) (up-run-guest #x80002080 :sr #x00000000)
  (multiple-value-bind (ec2 ce2) (up-run-guest #x800020A0 :sr #x00000000 :a0 0)
    (format t "fpccsr-cu1-off get ~D/~D set ~D/~D~%" ec1 ce1 ec2 ce2)))

;; 10. __osSetFpcCsr with CU1 = 1 and matching cause+enable bits raises FPE (ExcCode 15)
(multiple-value-bind (ec ce) (up-run-guest #x800020A0 :sr #x24000000 :a0 #x00010800)
  (declare (ignore ce))
  (format t "setfpccsr-trap exc ~D~%" ec))

;; 11. __ll_div(1, 0) -> VR4300 DDIV returns -1 (v0 = FFFFFFFFFFFFFFFF, v1 = FFFFFFFFFFFFFFFF)
(up-run-guest #x800020C0 :a0 0 :a1 1 :a2 0 :a3 0)
(format t "ll-div0 ~16,'0X ~16,'0X~%" (aref (mips-gpr *cpu*) 2) (aref (mips-gpr *cpu*) 3))

;; 12. osUnmapTLB(0x80000025) preserves Index.P and bit 5 -> Index 80000025
(up-run-guest #x80002140 :a0 #x80000025)
(format t "unmaptlb-index ~8,'0X~%" (wrap 32 (vr4300-cop0-read *cpu* 0)))

;; 13. Kept safe leaf osPhysicalToVirtual(0x00123456) runs via HLE and returns FFFFFFFF80123456
(let ((before os.ultra:*ultra-calls*))
  (up-run-guest #x80002280 :a0 #x00123456)
  (format t "ptov ~16,'0X calls ~D~%" (aref (mips-gpr *cpu*) 2) (- os.ultra:*ultra-calls* before)))
