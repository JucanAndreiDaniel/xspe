;;;; grvenc.lisp - tests for src/core/grvenc.lisp across RSX (128-bit big-endian, multi-slot),
;;;;               Adreno (64-bit little-endian), and wide (>32-bit) cross-word fields.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defparameter *ge-pass* 0)
(defparameter *ge-fail* 0)
(declaim (type u32 *ge-pass* *ge-fail*))

(defun ge-check (tag ok)
  (declare (type u32 ok))
  (if (/= ok 0)
      (setq *ge-pass* (+ *ge-pass* 1))
      (progn
        (setq *ge-fail* (+ *ge-fail* 1))
        (format t "FAIL: ~A~%" tag)))
  nil)

;;; ---- synthetic wide-field ISAs (for 40-bit >32-bit cross-word coverage) ----

(defisa ge-wide-le :width 64 :endian :little :state shade :doc "synthetic 64-bit LE ISA with 40-bit cross-word field")
(definsn ge-wide-le ge-wop-le "10100101 imm40:40 dst:16" (:doc "wide LE test op") nil)

(defisa ge-wide-be :width 128 :endian :big :state shade :doc "synthetic 128-bit BE ISA with 40-bit cross-word field")
(definsn ge-wide-be ge-wop-be "11000011 pad:24 imm40:40 dst:16 tail:40" (:doc "wide BE test op") nil)

;;; ---- RSX 128-bit big-endian writer instance --------------------------------

(declaim (type (simple-array u32 (4)) *ge-rsx-w* *ge-wbe-w*)
         (type (simple-array u32 (16)) *ge-rsx-code*)
         (type (simple-array u32 (2)) *ge-ad-w* *ge-wle-w*)
         (type (simple-array u32 (8)) *ge-ad-code*)
         (type u32 *ge-rsx-n* *ge-rsx-last* *ge-rsx-ovf* *ge-ad-n* *ge-ad-last* *ge-ad-ovf*))
(defvar *ge-rsx-w* (make-array 4 :element-type 'u32 :initial-element 0))
(defvar *ge-rsx-code* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *ge-wle-w* (make-array 2 :element-type 'u32 :initial-element 0))
(defvar *ge-wbe-w* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *ge-rsx-n* 0)
(defparameter *ge-rsx-last* 0)
(defparameter *ge-rsx-ovf* 0)

(define-grv-enc-writer gersx :isa isa.rsx::rsx-vpv :max-insns 4
  :code *ge-rsx-code* :count *ge-rsx-n* :last *ge-rsx-last* :work *ge-rsx-w*
  :on-overflow (setq *ge-rsx-ovf* (+ *ge-rsx-ovf* 1)))

;;; ---- Adreno 64-bit little-endian 2x32 writer instance ----------------------

(defvar *ge-ad-w* (make-array 2 :element-type 'u32 :initial-element 0))
(defvar *ge-ad-code* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *ge-ad-n* 0)
(defparameter *ge-ad-last* 0)
(defparameter *ge-ad-ovf* 0)

(define-grv-enc-writer gead :isa isa.adreno::adreno :max-insns 4
  :code *ge-ad-code* :count *ge-ad-n* :last *ge-ad-last* :work *ge-ad-w*
  :on-overflow (setq *ge-ad-ovf* (+ *ge-ad-ovf* 1)))

;;; ---- 1. Word geometry derived from DEFISA ----------------------------------

(ge-check "rsx-vpv-bits" (if (= (grv-enc-word-bits 'isa.rsx::rsx-vpv) 128) 1 0))
(ge-check "rsx-vpv-words" (if (= (grv-enc-word-count 'isa.rsx::rsx-vpv) 4) 1 0))
(ge-check "rsx-vpv-endian" (if (eq (grv-enc-endian 'isa.rsx::rsx-vpv) :big) 1 0))
(ge-check "rsx-vp-masks"
          (if (and (= (grv-enc-field-mask 'isa.rsx::rsx-vpv 'isa.rsx::vnop :dtmp) 63)
                   (= (grv-enc-field-mask 'isa.rsx::rsx-vpv 'isa.rsx::vnop :stmp) 63)
                   (= (grv-enc-field-mask 'isa.rsx::rsx-vpv 'isa.rsx::vnop :dst) 31))
              1 0))
(ge-check "rsx-fp-bits" (if (= (grv-enc-word-bits 'isa.rsx::rsx-fp) 128) 1 0))
(ge-check "rsx-fp-endian" (if (eq (grv-enc-endian 'isa.rsx::rsx-fp) :big) 1 0))
(ge-check "adreno-bits" (if (= (grv-enc-word-bits 'isa.adreno::adreno) 64) 1 0))
(ge-check "adreno-words" (if (= (grv-enc-word-count 'isa.adreno::adreno) 2) 1 0))
(ge-check "adreno-endian" (if (eq (grv-enc-endian 'isa.adreno::adreno) :little) 1 0))

;;; ---- 2. RSX VP multi-slot template parity vs vp-assemble -------------------

(let ((ok 1))
  (dolist (op '(isa.rsx::vmov isa.rsx::vmul isa.rsx::vadd isa.rsx::vmad isa.rsx::vdp4 isa.rsx::vslt))
    (let* ((want (isa.rsx::vp-encode-words
                  (isa.rsx::vp-assemble :vec op :vmask "" :smask "" :src0 0 :src1 0 :src2 0)))
           (got (grv-enc-multi-template `((isa.rsx::rsx-vpv ,op) (isa.rsx::rsx-vps isa.rsx::snop))
                                        :ccnd 7 :cswy 1 :cswz 2 :csww 3 :dtmp 63 :stmp 63 :dst 31)))
      (unless (equal want got) (setq ok 0))))
  (dolist (op '(isa.rsx::smov isa.rsx::srcp isa.rsx::srsq isa.rsx::ssin isa.rsx::scos))
    (let* ((want (isa.rsx::vp-encode-words
                  (isa.rsx::vp-assemble :sca op :vmask "" :smask "" :src0 0 :src1 0 :src2 0)))
           (got (grv-enc-multi-template `((isa.rsx::rsx-vpv isa.rsx::vnop) (isa.rsx::rsx-vps ,op))
                                        :ccnd 7 :cswy 1 :cswz 2 :csww 3 :dtmp 63 :stmp 63 :dst 31)))
      (unless (equal want got) (setq ok 0))))
  (ge-check "rsx-vp-templates" ok))

;;; ---- 3. RSX FP template parity vs fp-assemble ------------------------------

(let ((ok 1))
  (dolist (op '(isa.rsx::nop isa.rsx::mov isa.rsx::mul isa.rsx::add isa.rsx::mad isa.rsx::kil isa.rsx::tex))
    (let* ((w (isa.rsx::fp-assemble op :mask "" :src0 0 :src1 0 :src2 0))
           (want (grv-enc-split-words 'isa.rsx::rsx-fp w))
           (got (grv-enc-template 'isa.rsx::rsx-fp op :egt 1 :eeq 1 :elt 1 :cswy 1 :cswz 2 :csww 3)))
      (unless (and (equal want got) (= (grv-enc-join-words 'isa.rsx::rsx-fp got) w))
        (setq ok 0))))
  (ge-check "rsx-fp-templates" ok))

;;; ---- 4. RSX VP runtime put/set/read + OOB LOAD-SLOT/STORE-SLOT guards ------

(defun ge-test-rsx-vp (s0 s2 dtmp isrc csrc)
  (declare (type u32 s0 s2 dtmp isrc csrc))
  (setq *ge-rsx-n* 0 *ge-rsx-last* 0 *ge-rsx-ovf* 0)
  (macrolet ((tpl () `(gersx-begin ,@(grv-enc-multi-template
                                      '((isa.rsx::rsx-vpv isa.rsx::vadd) (isa.rsx::rsx-vps isa.rsx::snop))
                                      :ccnd 7 :cswy 1 :cswz 2 :csww 3 :dtmp 63 :stmp 63 :dst 31))))
    (tpl))
  (grv-enc-put-many *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop
                    "SRC0" s0 "SRC2" s2 "ISRC" isrc "CSRC" csrc "VMX" 1 "VMZ" 1)
  (grv-enc-set-many *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop
                    "DTMP" dtmp "CCT" 1 "CCND" 5 "CSWY" 0 "CSWZ" 0 "CSWW" 0)
  (gersx-end)
  ;; Patch END bit on slot 0 via LOAD-SLOT / PUT / STORE-SLOT
  (gersx-load-slot *ge-rsx-last*)
  (grv-enc-put *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop "END" 1)
  (gersx-store-slot *ge-rsx-last*)
  (let ((r-s0 (grv-enc-read *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop "SRC0"))
        (r-s2 (grv-enc-read *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop "SRC2"))
        (r-dtmp (grv-enc-read *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop "DTMP"))
        (r-end (grv-enc-read *ge-rsx-w* isa.rsx::rsx-vpv isa.rsx::vnop "END")))
    (declare (type u32 r-s0 r-s2 r-dtmp r-end))
    (ge-check "rsx-vp-roundtrip-fields"
              (if (and (= r-s0 s0) (= r-s2 s2) (= r-dtmp dtmp) (= r-end 1)) 1 0)))
  ;; Overflow test: emit 4 more slots (capacity is 4, slot 0 already used -> 1 overflow)
  (dotimes (k 4) (gersx-end))
  (ge-check "rsx-vp-writer-overflow" (if (and (= *ge-rsx-n* 4) (= *ge-rsx-ovf* 1)) 1 0))
  ;; OOB LOAD-SLOT and STORE-SLOT guards: must fire on-overflow and zero work on OOB load
  (gersx-load-slot 4)
  (ge-check "rsx-vp-oob-load"
            (if (and (= *ge-rsx-ovf* 2)
                     (= (aref *ge-rsx-w* 0) 0) (= (aref *ge-rsx-w* 1) 0)
                     (= (aref *ge-rsx-w* 2) 0) (= (aref *ge-rsx-w* 3) 0))
                1 0))
  (gersx-store-slot 4)
  (ge-check "rsx-vp-oob-store" (if (= *ge-rsx-ovf* 3) 1 0))
  nil)

(let* ((s0 (isa.rsx::vp-src-bits :input 0 :swz "zwxy" :neg t))
       (s2 (isa.rsx::vp-src-bits :const 0 :swz "yzwx" :neg nil))
       (want (isa.rsx::vp-encode-words
              (isa.rsx::vp-assemble :vec 'isa.rsx::vadd :dtmp 7 :vmask "xz" :smask ""
                                    :src0 s0 :src1 0 :src2 s2 :isrc 5 :csrc 123
                                    :cct t :cond 5 :csw "xxxx" :end t))))
  (ge-test-rsx-vp s0 s2 7 5 123)
  (ge-check "rsx-vp-word-exact"
            (if (and (= (aref *ge-rsx-code* 0) (nth 0 want))
                     (= (aref *ge-rsx-code* 1) (nth 1 want))
                     (= (aref *ge-rsx-code* 2) (nth 2 want))
                     (= (aref *ge-rsx-code* 3) (nth 3 want)))
                1 0)))

;;; ---- 5. Adreno 64-bit little-endian: u64 builder + 2x32 writer parity ------

(defun ge-test-adreno (dst src1n src2n rpt)
  (declare (type u32 dst src1n src2n rpt))
  (setq *ge-ad-n* 0 *ge-ad-last* 0 *ge-ad-ovf* 0)
  (let* ((w64 (grv-enc-word-u64 isa.adreno::adreno isa.adreno::add.f
                                :full 1 :dst dst :src1_n src1n :src2_n src2n :repeat rpt))
         (ref (isa.adreno:ir3-encode "add.f" :full 1 :dst dst :src1 src1n :src2 src2n :repeat rpt)))
    (declare (type u64 w64 ref))
    (ge-check "adreno-u64-exact" (if (= w64 ref) 1 0))
    (ge-check "adreno-u64-read"
              (if (and (= (grv-enc-read-u64 w64 isa.adreno::adreno isa.adreno::add.f :dst) dst)
                       (= (grv-enc-read-u64 w64 isa.adreno::adreno isa.adreno::add.f :src1_n) src1n)
                       (= (grv-enc-read-u64 w64 isa.adreno::adreno isa.adreno::add.f :src2_n) src2n)
                       (= (grv-enc-read-u64 w64 isa.adreno::adreno isa.adreno::add.f :repeat) rpt))
                  1 0))
    (macrolet ((tpl () `(gead-begin ,@(grv-enc-template 'isa.adreno::adreno 'isa.adreno::add.f :full 1))))
      (tpl))
    (grv-enc-put-many *ge-ad-w* isa.adreno::adreno isa.adreno::add.f
                      :dst dst :src1_n src1n :src2_n src2n :repeat rpt)
    (gead-end)
    (let ((lo (aref *ge-ad-code* 0))
          (hi (aref *ge-ad-code* 1)))
      (declare (type u32 lo hi))
      (ge-check "adreno-2x32-exact"
                (if (and (= lo (ldb (byte 32 0) ref))
                         (= hi (ldb (byte 32 32) ref)))
                    1 0)))
    (gead-load-slot *ge-ad-last*)
    (grv-enc-set *ge-ad-w* isa.adreno::adreno isa.adreno::add.f :repeat 3)
    (gead-store-slot *ge-ad-last*)
    (let ((ref2 (isa.adreno:ir3-encode "add.f" :full 1 :dst dst :src1 src1n :src2 src2n :repeat 3)))
      (declare (type u64 ref2))
      (ge-check "adreno-2x32-patch"
                (if (and (= (aref *ge-ad-code* 0) (ldb (byte 32 0) ref2))
                         (= (aref *ge-ad-code* 1) (ldb (byte 32 32) ref2))
                         (= (grv-enc-read *ge-ad-w* isa.adreno::adreno isa.adreno::add.f :repeat) 3))
                    1 0))))
  nil)

(ge-test-adreno 12 4 9 2)
(ge-test-adreno 47 18 33 0)

;;; ---- 6. Wide (>32-bit) cross-word fields on :little and :big ISAs ----------

(defun ge-test-wide (v1 v2 dst)
  (declare (type u64 v1 v2) (type u32 dst))
  ;; 64-bit :little ISA (imm40 spans bits 16..55 across word 0 and word 1)
  (macrolet ((init-le ()
               (let ((ws (grv-enc-template 'ge-wide-le 'ge-wop-le)))
                 `(setf (aref *ge-wle-w* 0) ,(nth 0 ws) (aref *ge-wle-w* 1) ,(nth 1 ws)))))
    (init-le))
  (grv-enc-put *ge-wle-w* ge-wide-le ge-wop-le :dst dst)
  (grv-enc-put *ge-wle-w* ge-wide-le ge-wop-le :imm40 v1)
  (ge-check "wide-le-put-read"
            (if (and (= (grv-enc-read *ge-wle-w* ge-wide-le ge-wop-le :imm40) v1)
                     (= (grv-enc-read *ge-wle-w* ge-wide-le ge-wop-le :dst) dst))
                1 0))
  (grv-enc-set *ge-wle-w* ge-wide-le ge-wop-le :imm40 v2)
  (ge-check "wide-le-set-rt"
            (if (and (= (grv-enc-read *ge-wle-w* ge-wide-le ge-wop-le :imm40) v2)
                     (= (grv-enc-read *ge-wle-w* ge-wide-le ge-wop-le :dst) dst))
                1 0))
  (grv-enc-set *ge-wle-w* ge-wide-le ge-wop-le :imm40 #xC301234567)
  (ge-check "wide-le-set-const"
            (if (= (grv-enc-read *ge-wle-w* ge-wide-le ge-wop-le :imm40) #xC301234567) 1 0))
  ;; 128-bit :big ISA (imm40 spans bits 56..95 across word 1 and word 2)
  (macrolet ((init-be ()
               (let ((ws (grv-enc-template 'ge-wide-be 'ge-wop-be)))
                 `(setf (aref *ge-wbe-w* 0) ,(nth 0 ws) (aref *ge-wbe-w* 1) ,(nth 1 ws)
                        (aref *ge-wbe-w* 2) ,(nth 2 ws) (aref *ge-wbe-w* 3) ,(nth 3 ws)))))
    (init-be))
  (grv-enc-put *ge-wbe-w* ge-wide-be ge-wop-be :dst dst)
  (grv-enc-put *ge-wbe-w* ge-wide-be ge-wop-be :imm40 v1)
  (ge-check "wide-be-put-read"
            (if (and (= (grv-enc-read *ge-wbe-w* ge-wide-be ge-wop-be :imm40) v1)
                     (= (grv-enc-read *ge-wbe-w* ge-wide-be ge-wop-be :dst) dst))
                1 0))
  (grv-enc-set *ge-wbe-w* ge-wide-be ge-wop-be :imm40 v2)
  (ge-check "wide-be-set-rt"
            (if (= (grv-enc-read *ge-wbe-w* ge-wide-be ge-wop-be :imm40) v2) 1 0))
  nil)

(ge-test-wide #xAB12345678 #x55FEDCBA98 #xBEEF)

(format t "grvenc: ~D passed, ~D failed~%" *ge-pass* *ge-fail*)
(when (/= *ge-fail* 0)
  (error "isel_grvenc: ~D check(s) failed" *ge-fail*))
