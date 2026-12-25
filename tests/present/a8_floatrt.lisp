;;;; a8_floatrt.lisp - GPU-free test (present_a8_floatrt_{a610,a830}): verifies declarative float render targets
;;;; (RGBA16F RT 4, RGBA32F RT 5, R32F RT 6), HDR upload/download roundtrip, mixed-format MRT PM4 emission,
;;;; HDR clear emission, logic-op refusal on float targets, and nearest-only gating for 32-bit float textures.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(defparameter *flt-fs-hash* #x33445566778899AA)

(defun a8r-fp-hash () *flt-fs-hash*)

(defun a8r-fp-compile ()
  (setf (aref isel::*ad-code* 0) (isa.adreno:ir3-encode "bary.f" :full 1 :repeat 3 :ei 1 :src1_r 1 :dst 4
                                                        :src1 (isa.adreno:ir3-encode "#mulitsrc-immed" :immed 0)
                                                        :src2 (isa.adreno:ir3-encode "#multisrc-gpr" :src 0))
        (aref isel::*ad-code* 1) (isa.adreno:ir3-encode "end")
        isel::*ad-footprint* 4
        isel::*ad-stack* 0
        isel::*ad-full-quad* 0
        isel::*ad-cb-n* 0)
  2)

(defun a8r-varyings-ready ()
  (dotimes (k 16) (setf (aref *a8r-vary* k) (if (= k 0) 0 255)))
  nil)

(defun flt-reg-offset (name)
  (let ((lb (position #\[ name)))
    (if lb
        (let* ((rb (position #\] name)) (a (isa.adreno:adreno-array-spec (subseq name 0 lb)))
               (idx (parse-integer (subseq name (1+ lb) rb)))
               (mem (isa.adreno:adreno-member-spec (subseq name 0 lb) (subseq name (+ rb 2)))))
          (+ (third a) (* idx (fourth a)) (third mem)))
        (third (isa.adreno:adreno-reg-spec name)))))

(defun flt-walk-pm4 (map-id start-dw end-dw)
  (let ((pos start-dw) (regs (make-hash-table)))
    (loop while (< pos end-dw)
          do (let* ((hdr (isa.adreno::host-adreno-map-read32 map-id (* 4 pos)))
                    (typ (isa.adreno:adreno-pkt-type hdr))
                    (cnt (if (= typ 4) (isa.adreno:adreno-pkt4-count hdr) (isa.adreno:adreno-pkt7-count hdr))))
               (unless (and (or (= typ 4) (= typ 7)) (isa.adreno:adreno-pkt-valid hdr))
                 (error "a8_floatrt: invalid PM4 packet at dword ~D: ~8,'0X" pos hdr))
               (when (= typ 4)
                 (let ((base (ldb (byte 19 8) hdr)))
                   (dotimes (j cnt)
                     (setf (gethash (+ base j) regs)
                           (isa.adreno::host-adreno-map-read32 map-id (* 4 (+ pos 1 j)))))))
               (incf pos (+ 1 cnt))))
    (unless (= pos end-dw) (error "a8_floatrt: PM4 overrun pos=~D end=~D" pos end-dw))
    regs))

(defun flt-assert (cond msg &rest args)
  (unless cond (error "a8_floatrt FAILED: ~?" msg args)))

;;; 1. Declarative format classification from RSX *texfmts*
(let ((c-rgba8 #x12008) (c-f16 #x1200B) (c-f32x4 #x1200C) (c-f32 #x1200D))
  (flt-assert (= (a8r-rt-kind c-rgba8) 0) "a8r8g8b8 must map to RT 0, got ~D" (a8r-rt-kind c-rgba8))
  (flt-assert (= (a8r-rt-kind c-f16) 4) "f-w16z16y16x16 must map to RT 4, got ~D" (a8r-rt-kind c-f16))
  (flt-assert (= (a8r-rt-kind c-f32x4) 5) "f-w32z32y32x32 must map to RT 5, got ~D" (a8r-rt-kind c-f32x4))
  (flt-assert (= (a8r-rt-kind c-f32) 6) "f-x32 must map to RT 6, got ~D" (a8r-rt-kind c-f32))
  (dolist (c (list c-rgba8 c-f16 c-f32x4 c-f32))
    (flt-assert (= (a8r-format-ok c) 1) "format ~X must be accepted" c))
  ;; 32-bit float texture plans carry nearest-only bit 30; 16-bit float texture does not
  (let ((pf16 (a8r-tex-plan (tf-code (texfmt-find 'isa.rsx::rsx-tex-w16-z16-y16-x16-float))))
        (pf32x4 (a8r-tex-plan (tf-code (texfmt-find 'isa.rsx::rsx-tex-w32-z32-y32-x32-float))))
        (pf32 (a8r-tex-plan (tf-code (texfmt-find 'isa.rsx::rsx-tex-x32-float)))))
    (flt-assert (and (/= pf16 0) (not (logbitp 30 pf16))) "f16 tex plan must be filterable (bit 30 clear)")
    (flt-assert (and (/= pf32x4 0) (logbitp 30 pf32x4)) "f32x4 tex plan must set nearest-only bit 30")
    (flt-assert (and (/= pf32 0) (logbitp 30 pf32)) "f32 tex plan must set nearest-only bit 30"))
  (format t "classify: a8r8g8b8=rt0 f16=rt4 f32x4=rt5 f32=rt6 tex-f32-nearest-only=OK~%"))

;;; 2. Open reference KGSL context and verify HDR upload/download roundtrips (values > 1.0 and < 0)
(setq isa.adreno::*kmd-kernel* :kgsl
      isa.adreno::*kmd-trace* nil
      isa.adreno::*kmd-maps* nil
      isa.adreno::*kmd-ref-ts* 5
      isa.adreno::*kmd-ref-submits* 0
      isa.adreno::*kmd-ref-waits* 0
      *a8r-state* 0
      *a8r-dispatch-mode* 1)
(flt-assert (= (a8r-open) 1) "a8r-open on reference KGSL must succeed")

(defun flt-setup-slot (slot fmt w h base)
  (setf (aref *sw-sf-used* slot) 1 (aref *sw-sf-depth* slot) 0
        (aref *sw-sf-address* slot) (+ #xC0000000 (* slot #x40000))
        (aref *sw-sf-width* slot) w (aref *sw-sf-height* slot) h
        (aref *sw-sf-pitch* slot) (* 4 w) (aref *sw-sf-format* slot) fmt
        (aref *sw-sf-base* slot) base (aref *sw-sf-dirty* slot) 0
        (aref *a8r-sf-inplace* slot) 0 (aref *a8r-sf-size* slot) 0
        (aref *a8r-sf-gpu* slot) 0 (aref *a8r-sf-cclear* slot) 0)
  (flt-assert (= (a8r-surface slot 0) 1) "a8r-surface slot ~D must succeed" slot))

;; Slot 0: RGBA16F (8 B/px -> pitch 128 for w=16)
(flt-setup-slot 0 #x1200B 16 4 0)
(flt-assert (and (= (a8r-slot-bpp 0) 8) (= (a8r-pitch 0) 128)) "RGBA16F bpp=8 pitch=128")
(setf (aref *sw-color* 0) 4.5 (aref *sw-color* 1) -1.25 (aref *sw-color* 2) 0.5 (aref *sw-color* 3) 2.0)
(a8r-upload 0)
(dotimes (c 4) (setf (aref *sw-color* c) 0.0))
(a8r-download 0)
(flt-assert (and (= (aref *sw-color* 0) 4.5) (= (aref *sw-color* 1) -1.25)
                 (= (aref *sw-color* 2) 0.5) (= (aref *sw-color* 3) 2.0))
            "RGBA16F HDR roundtrip mismatch: ~S ~S ~S ~S"
            (aref *sw-color* 0) (aref *sw-color* 1) (aref *sw-color* 2) (aref *sw-color* 3))

;; Slot 1: RGBA32F (16 B/px -> pitch 256 for w=16)
(flt-setup-slot 1 #x1200C 16 4 256)
(flt-assert (and (= (a8r-slot-bpp 1) 16) (= (a8r-pitch 1) 256)) "RGBA32F bpp=16 pitch=256")
(setf (aref *sw-color* 256) 12345.625 (aref *sw-color* 257) -0.0001220703125
      (aref *sw-color* 258) 99.5 (aref *sw-color* 259) -7.75)
(a8r-upload 1)
(dotimes (c 4) (setf (aref *sw-color* (+ 256 c)) 0.0))
(a8r-download 1)
(flt-assert (and (= (aref *sw-color* 256) 12345.625) (= (aref *sw-color* 257) -0.0001220703125)
                 (= (aref *sw-color* 258) 99.5) (= (aref *sw-color* 259) -7.75))
            "RGBA32F HDR roundtrip mismatch")

;; Slot 2: R32F (4 B/px -> pitch 64 for w=16)
(flt-setup-slot 2 #x1200D 16 4 512)
(flt-assert (and (= (a8r-slot-bpp 2) 4) (= (a8r-pitch 2) 64)) "R32F bpp=4 pitch=64")
(setf (aref *sw-color* 512) -42.125 (aref *sw-color* 513) 9.0 (aref *sw-color* 514) 8.0 (aref *sw-color* 515) 7.0)
(a8r-upload 2)
(dotimes (c 4) (setf (aref *sw-color* (+ 512 c)) 0.0))
(a8r-download 2)
(flt-assert (and (= (aref *sw-color* 512) -42.125) (= (aref *sw-color* 513) 0.0)
                 (= (aref *sw-color* 514) 0.0) (= (aref *sw-color* 515) 1.0))
            "R32F HDR roundtrip mismatch")
(format t "roundtrip: f16=OK f32x4=OK f32=OK~%")

;;; 3. PM4 draw emission for single float RTs + mixed-format MRT + logic-op refusal
(let ((gfx (make-gfx)))
  (dotimes (u 8) (setf (aref *sw-tx-on* u) 0))
  (setf *sw-dslot* +sw-surfaces+ *sw-dwidth* 16
        *sw-vx* 0.0 *sw-vy* 0.0 *sw-vw* 16.0 *sw-vh* 4.0 *sw-vn* 0.0 *sw-vf* 1.0 *sw-z-neg* 0
        *sw-rx0* 0 *sw-ry0* 0 *sw-rx1* 16 *sw-ry1* 4
        *sw-depth-test* 0 *sw-depth-write* 0 *sw-stencil-test* 0 *sw-alpha-test* 0 *sw-logic* 0
        *sw-ntri* 1)
  (dotimes (c 3)
    (setf (sw-v c 0) (if (= c 1) 1.0 -1.0) (sw-v c 1) (if (= c 2) 1.0 -1.0)
          (sw-v c 2) 0.0 (sw-v c 3) 1.0
          (sw-v c 4) 2.5 (sw-v c 5) -0.5 (sw-v c 6) 4.0 (sw-v c 7) 0.5))
  (setf (aref *sw-ta* 0) 0 (aref *sw-tb* 0) 1 (aref *sw-tc* 0) 2 (aref *sw-tkind* 0) 0)

  ;; Logic-op and hardware 8-bit alpha-test on float RT must be refused to CPU
  (setf *sw-ncolor* 1 (aref *sw-cslot* 0) 0 (aref *sw-wmask* 0) 15 (aref *sw-blend-on* 0) 0 *sw-logic* 1)
  (flt-assert (= (a8r-takeable) +a8r-r-state+) "logic-op on float RT must be refused as +a8r-r-state+")
  (setf *sw-logic* 0 *sw-alpha-test* 1)
  (flt-assert (= (a8r-takeable) +a8r-r-state+) "alpha-test on float RT must be refused as +a8r-r-state+")
  (setf *sw-alpha-test* 0)

  ;; Draw into RGBA16F (slot 0), then RGBA32F (slot 1), then R32F (slot 2)
  (dolist (spec (list (list 0 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_16_16_16_16_FLOAT") "FMT6_16_16_16_16_FLOAT" 128)
                      (list 1 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_32_32_32_32_FLOAT") "FMT6_32_32_32_32_FLOAT" 256)
                      (list 2 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_32_FLOAT") "FMT6_32_FLOAT" 64)))
    (destructuring-bind (sl fcode fname want-pitch) spec
      (setf *sw-ncolor* 1 (aref *sw-cslot* 0) sl (aref *sw-wmask* 0) 15 (aref *sw-blend-on* 0) 0)
      (a8r-flush-batch)
      (a8r-wait-all)
      (flt-assert (= (present-sw-gpu-draw gfx) 1) "draw into ~A must run on Adreno" fname)
      (let* ((regs (flt-walk-pm4 (aref (isa.adreno::kmd-map *a8r-k*) 0) *a8r-cmd-base* *a8r-cmd-at*))
             (want-buf (isa.adreno:adreno-reg-value ("RB_MRT" "BUF_INFO") :color_format fcode
                                                    :color_tile_mode "TILE6_LINEAR" :color_swap "WZYX"))
             (want-sp (isa.adreno:adreno-reg-value ("SP_PS_MRT" "REG") :color_format fcode :color_uint 0))
             (want-lrz (isa.adreno:adreno-reg-value "GRAS_LRZ_MRT_BUFFER_INFO_0" :color_format fcode)))
        (flt-assert (eql (gethash (flt-reg-offset "RB_MRT[0].BUF_INFO") regs) want-buf)
                    "~A RB_MRT[0].BUF_INFO mismatch" fname)
        (flt-assert (eql (gethash (flt-reg-offset "RB_MRT[0].PITCH") regs) (ash want-pitch -6))
                    "~A RB_MRT[0].PITCH mismatch" fname)
        (flt-assert (eql (gethash (flt-reg-offset "SP_PS_MRT[0].REG") regs) want-sp)
                    "~A SP_PS_MRT[0].REG mismatch" fname)
        (flt-assert (eql (gethash (flt-reg-offset "GRAS_LRZ_MRT_BUFFER_INFO_0") regs) want-lrz)
                    "~A GRAS_LRZ_MRT_BUFFER_INFO_0 mismatch" fname))))
  (format t "single-rt-pm4: f16=OK f32x4=OK f32=OK logic-op-refused=OK~%")

  ;; Mixed-format MRT: RT0=RGBA8 (slot 3), RT1=RGBA16F (slot 0), RT2=RGBA32F (slot 1)
  (flt-setup-slot 3 #x12008 16 4 768)
  (setf *sw-ncolor* 3
        (aref *sw-cslot* 0) 3 (aref *sw-cslot* 1) 0 (aref *sw-cslot* 2) 1
        (aref *sw-wmask* 0) 15 (aref *sw-wmask* 1) 15 (aref *sw-wmask* 2) 15
        (aref *sw-blend-on* 0) 0 (aref *sw-blend-on* 1) 0 (aref *sw-blend-on* 2) 0)
  (a8r-flush-batch)
  (a8r-wait-all)
  (flt-assert (= (present-sw-gpu-draw gfx) 1) "mixed-format MRT draw must run on Adreno")
  (let ((regs (flt-walk-pm4 (aref (isa.adreno::kmd-map *a8r-k*) 0) *a8r-cmd-base* *a8r-cmd-at*)))
    (dolist (m (list (list 0 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_8_8_8_8_UNORM") "FMT6_8_8_8_8_UNORM" 64)
                     (list 1 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_16_16_16_16_FLOAT") "FMT6_16_16_16_16_FLOAT" 128)
                     (list 2 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_32_32_32_32_FLOAT") "FMT6_32_32_32_32_FLOAT" 256)))
      (destructuring-bind (idx fcode fname want-pitch) m
        (let ((want-buf (isa.adreno:adreno-reg-value ("RB_MRT" "BUF_INFO") :color_format fcode
                                                     :color_tile_mode "TILE6_LINEAR" :color_swap "WZYX"))
              (want-sp (isa.adreno:adreno-reg-value ("SP_PS_MRT" "REG") :color_format fcode :color_uint 0)))
          (flt-assert (eql (gethash (flt-reg-offset (format nil "RB_MRT[~D].BUF_INFO" idx)) regs) want-buf)
                      "MRT ~D (~A) RB_MRT.BUF_INFO mismatch" idx fname)
          (flt-assert (eql (gethash (flt-reg-offset (format nil "RB_MRT[~D].PITCH" idx)) regs) (ash want-pitch -6))
                      "MRT ~D (~A) RB_MRT.PITCH mismatch" idx fname)
          (flt-assert (eql (gethash (flt-reg-offset (format nil "SP_PS_MRT[~D].REG" idx)) regs) want-sp)
                      "MRT ~D (~A) SP_PS_MRT.REG mismatch" idx fname)))))
  (format t "mixed-mrt-pm4: rt0=RGBA8 rt1=RGBA16F rt2=RGBA32F OK~%")

  ;; HDR colour clear on RGBA16F (slot 0) must preserve >1.0 and negative clear values and emit FMT6_16_16_16_16_FLOAT
  (setf *sw-ncolor* 1 (aref *sw-cslot* 0) 0
        (aref *sw-cchan* 0) (logior 16 (ash 3 8)) (aref *sw-cchan* 1) (logior 16 (ash 3 8))
        (aref *sw-cchan* 2) (logior 16 (ash 3 8)) (aref *sw-cchan* 3) (logior 16 (ash 3 8))
        (gs clear aspects) 1 (gs clear attachment) 0 (gs clear write-mask) 15
        (gs clear x) 0 (gs clear y) 0 (gs clear width) 16 (gs clear height) 4
        (gs clear r) 2.5 (gs clear g) -0.5 (gs clear b) 4.0 (gs clear a) 0.5
        (gs pass y) 0 (gs pass height) 4)
  (flt-assert (= (present-sw-gpu-clear gfx) 1) "HDR full clear on RGBA16F must run on Adreno")
  (flt-assert (and (= (aref *a8r-sf-cclear* 0) 1)
                   (= (aref *a8r-sf-cr* 0) 2.5) (= (aref *a8r-sf-cg* 0) -0.5)
                   (= (aref *a8r-sf-cb* 0) 4.0) (= (aref *a8r-sf-ca* 0) 0.5))
              "HDR deferred clear must preserve unclamped float values")
  (a8r-flush-color-clear 0)
  (let* ((regs (flt-walk-pm4 (aref (isa.adreno::kmd-map *a8r-k*) 0) 0 isa.adreno::*apr-at*))
         (want-buf (isa.adreno:adreno-reg-value ("RB_MRT" "BUF_INFO") :color_format "FMT6_16_16_16_16_FLOAT"
                                                :color_tile_mode "TILE6_LINEAR" :color_swap "WZYX")))
    (flt-assert (eql (gethash (flt-reg-offset "RB_MRT[0].BUF_INFO") regs) want-buf)
                "HDR clear quad must emit FMT6_16_16_16_16_FLOAT"))
  (format t "hdr-clear-pm4: f16=OK~%")

  ;; Same-IB delta draws switching RT0: RGBA8 (slot 3) -> RGBA16F (slot 0) -> RGBA32F (slot 1) without flushing
  (a8r-flush-batch)
  (a8r-wait-all)
  (setf *sw-ncolor* 1 (aref *sw-wmask* 0) 15 (aref *sw-blend-on* 0) 0)
  (let ((delta0 *a8r-gs-delta-draws*))
    (setf (aref *sw-cslot* 0) 3)
    (flt-assert (= (present-sw-gpu-draw gfx) 1) "same-IB base RGBA8 draw must run")
    (dolist (spec (list (list 0 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_16_16_16_16_FLOAT") "FMT6_16_16_16_16_FLOAT" 128)
                        (list 1 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_32_32_32_32_FLOAT") "FMT6_32_32_32_32_FLOAT" 256)))
      (destructuring-bind (sl fcode fname want-pitch) spec
        (let ((before *a8r-cmd-at*) (prev-delta *a8r-gs-delta-draws*))
          (setf (aref *sw-cslot* 0) sl)
          (flt-assert (= (present-sw-gpu-draw gfx) 1) "same-IB delta ~A draw must run" fname)
          (flt-assert (= *a8r-gs-delta-draws* (+ prev-delta 1)) "same-IB ~A transition must use adreno-draw-delta" fname)
          (let* ((regs (flt-walk-pm4 (aref (isa.adreno::kmd-map *a8r-k*) 0) before *a8r-cmd-at*))
                 (want-buf (isa.adreno:adreno-reg-value ("RB_MRT" "BUF_INFO") :color_format fcode
                                                        :color_tile_mode "TILE6_LINEAR" :color_swap "WZYX"))
                 (want-sp (isa.adreno:adreno-reg-value ("SP_PS_MRT" "REG") :color_format fcode :color_uint 0))
                 (want-lrz (isa.adreno:adreno-reg-value "GRAS_LRZ_MRT_BUFFER_INFO_0" :color_format fcode)))
            (flt-assert (eql (gethash (flt-reg-offset "RB_MRT[0].BUF_INFO") regs) want-buf)
                        "delta ~A RB_MRT[0].BUF_INFO mismatch" fname)
            (flt-assert (eql (gethash (flt-reg-offset "RB_MRT[0].PITCH") regs) (ash want-pitch -6))
                        "delta ~A RB_MRT[0].PITCH mismatch" fname)
            (flt-assert (eql (gethash (flt-reg-offset "SP_PS_MRT[0].REG") regs) want-sp)
                        "delta ~A SP_PS_MRT[0].REG mismatch" fname)
            (flt-assert (eql (gethash (flt-reg-offset "GRAS_LRZ_MRT_BUFFER_INFO_0") regs) want-lrz)
                        "delta ~A GRAS_LRZ_MRT_BUFFER_INFO_0 mismatch" fname)))))
    (flt-assert (= *a8r-gs-delta-draws* (+ delta0 2)) "expected 2 delta RT transitions"))
  (a8r-flush-batch)
  (a8r-wait-all)
  (format t "delta-rt-pm4: rgba8->f16->f32x4=OK~%"))

;;; 4. Regression: 32-bit float texture cache key distinguishes LINEAR (4 B/px RGBA8) vs NEAREST (16 B/px RGBA32F)
(let* ((f32-code (tf-code (texfmt-find 'isa.rsx::rsx-tex-w32-z32-y32-x32-float)))
       (at #x30000))
  ;; Write 4x4 texels (16 bytes each = 256 bytes, big-endian IEEE f32) into guest memory
  (dotimes (i 64)
    (let ((w (f32-bits (case (logand i 3) (0 0.75) (1 0.5) (2 0.25) (t 1.0)))))
      (mem-write 8 (+ at (* 4 i)) (ldb (byte 8 24) w))
      (mem-write 8 (+ at (* 4 i) 1) (ldb (byte 8 16) w))
      (mem-write 8 (+ at (* 4 i) 2) (ldb (byte 8 8) w))
      (mem-write 8 (+ at (* 4 i) 3) (ldb (byte 8 0) w))))
  (a8r-tc-clear)
  (setq *a8r-tc-hits* 0 *a8r-tc-misses* 0)
  (dotimes (u 8) (setf (aref *sw-tx-on* u) 0))
  (setf (aref *sw-tx-on* 0) 1
        (aref *sw-tx-kind* 0) (gfx-code shade-dim dim-2d)
        (aref *sw-tx-unnorm* 0) 0
        (aref *sw-tx-format* 0) f32-code
        (aref *sw-tx-address* 0) at
        (aref *sw-tx-layout* 0) (gfx-code texture-layout linear)
        (aref *sw-tx-width* 0) 4 (aref *sw-tx-height* 0) 4 (aref *sw-tx-depth* 0) 1
        (aref *sw-tx-pitch* 0) 64 (aref *sw-tx-levels* 0) 1
        (aref *sw-tx-codec* 0) 0 (aref *sw-tx-bytes* 0) 16
        (aref *sw-tx-edge* 0) 0 (aref *sw-tx-border* 0) 0
        (aref *sw-tx-swizzle* 0) #o3210
        (aref *sw-tx-addr-u* 0) 0 (aref *sw-tx-addr-v* 0) 0
        (aref *sw-tx-hash* 0) 0)
  (let ((dm (aref (isa.adreno::kmd-map *a8r-k*) 3))
        (fmt-rgba8 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_8_8_8_8_UNORM"))
        (fmt-f32x4 (isa.adreno::adreno-enum-value "a6xx_format" "FMT6_32_32_32_32_FLOAT")))
    (flet ((desc-fmt ()
             (if (= (isa.adreno:adreno-chip) 8)
                 (ldb (byte 8 0) (isa.adreno::host-adreno-map-read32 dm (+ *a8r-cur-doff* 12)))
                 (ldb (byte 8 22) (isa.adreno::host-adreno-map-read32 dm *a8r-cur-doff*))))
           (samp-word ()
             (isa.adreno::host-adreno-map-read32 dm (+ *a8r-cur-doff* 512))))
      ;; 1) LINEAR -> decoded RGBA8 slice (miss #1)
      (setf (aref *sw-tx-mag* 0) (gfx-code filter linear))
      (flt-assert (= (a8r-textures 0) 1) "LINEAR 32F upload must succeed")
      (flt-assert (and (= *a8r-tc-n* 1) (= *a8r-tc-misses* 1) (= *a8r-tc-hits* 0))
                  "LINEAR 32F must create cache entry 0")
      (flt-assert (= (desc-fmt) fmt-rgba8) "LINEAR 32F descriptor must use FMT6_8_8_8_8_UNORM, got ~D" (desc-fmt))
      (let ((off-lin (aref *a8r-tc-off* 0)) (sw-lin (samp-word)))
        ;; 2) NEAREST on exact same texture -> raw RGBA32F slice (must NOT hit LINEAR entry!)
        (setf (aref *sw-tx-mag* 0) (gfx-code filter nearest))
        (flt-assert (= (a8r-textures 0) 1) "NEAREST 32F upload must succeed")
        (flt-assert (and (= *a8r-tc-n* 2) (= *a8r-tc-misses* 2) (= *a8r-tc-hits* 0))
                    "NEAREST 32F must create distinct cache entry 1, got n=~D hits=~D" *a8r-tc-n* *a8r-tc-hits*)
        (flt-assert (= (desc-fmt) fmt-f32x4) "NEAREST 32F descriptor must use FMT6_32_32_32_32_FLOAT, got ~D" (desc-fmt))
        (let ((off-near (aref *a8r-tc-off* 1)) (sw-near (samp-word)))
          (flt-assert (/= off-near off-lin) "NEAREST and LINEAR 32F slices must not alias BO 6 offset ~D" off-lin)
          (flt-assert (/= sw-near sw-lin) "NEAREST and LINEAR sampler words must differ")
          ;; 3) Repeat NEAREST -> cache hit on entry 1
          (flt-assert (= (a8r-textures 0) 1) "second NEAREST 32F must succeed")
          (flt-assert (and (= *a8r-tc-n* 2) (= *a8r-tc-hits* 1) (= (desc-fmt) fmt-f32x4)) "second NEAREST 32F must hit")
          ;; 4) Switch back to LINEAR -> cache hit on entry 0 (zero cross-aliasing either way)
          (setf (aref *sw-tx-mag* 0) (gfx-code filter linear))
          (flt-assert (= (a8r-textures 0) 1) "return to LINEAR 32F must succeed")
          (flt-assert (and (= *a8r-tc-n* 2) (= *a8r-tc-hits* 2) (= (desc-fmt) fmt-rgba8)) "return to LINEAR 32F must hit entry 0"))))))
(format t "tex32f-cache-key: linear-nearest-distinct=OK~%")

(format t "a8_floatrt: PASS (chip A~DXX)~%" (isa.adreno:adreno-chip))
