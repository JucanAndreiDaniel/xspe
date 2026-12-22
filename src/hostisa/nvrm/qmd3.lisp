;;;; qmd3.lisp - OS-independent QMD v3.00 builders parameterised for Ampere 0xC7C0 (sm86) and Ada 0xC9C0 (sm89).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verified field-by-field against [OPENGPUDOC] classes/compute/clc7c0qmd.h (Ampere 0xC7C0) and
;;;; clc9c0qmd.h (Ada 0xC9C0), commit 9fdf5c4062007929d9f4e6cbad9c9771fe61b880 (MIT). All active
;;;; QMD v3.00 bitfields match between 0xC7C0 and 0xC9C0 except:
;;;;   - SASS_VERSION MW(1663:1656): #x86 on Ampere 0xC7C0, #x89 on Ada 0xC9C0.
;;;;   - SM_DISABLE_MASK_EXT_LOWER MW(377:372) and SM_DISABLE_MASK_EXT_UPPER MW(380:379): defined on
;;;;     Ada 0xC9C0; reserved (must remain 0) on Ampere 0xC7C0.

(in-package :hostisa.nvrm)

(defun nvrm-qmd3-round-gpr-count (gpr-count)
  "Reserve 2 GPR slots beyond highest user GPR and round to an 8-register bank quantum [16..255]."
  (declare (type u32 gpr-count))
  (let* ((need (+ gpr-count 2))
         (clamped (if (< need 16) 16 need))
         (rounded (logand (+ clamped 7) #x3F8)))
    (declare (type u32 need clamped rounded))
    (if (> rounded 255) 255 rounded)))

;;; ---- Single-source-of-truth QMD v3.00 & compute pushbuffer macros -----------------------------------

(defnvrm-qmd :v3 3 0 "classes/compute/clc7c0qmd.h" "NVC7C0_QMDV03_00_"
  (:qmd-group-id 133 128)
  (:sm-global-caching-enable 134 134)
  (:invalidate-texture-header-cache 186 186)
  (:invalidate-texture-sampler-cache 187 187)
  (:invalidate-texture-data-cache 188 188)
  (:invalidate-shader-data-cache 189 189)
  (:invalidate-instruction-cache 190 190)
  (:invalidate-shader-constant-cache 191 191)
  (:program-prefetch-addr-lower-shifted 287 256)
  (:cwd-membar-type 369 368)
  (:api-visible-call-limit 378 378)
  (:sampler-index 382 382)
  (:cta-raster-width 415 384)
  (:cta-raster-height 431 416)
  (:cta-raster-depth 463 448)
  (:min-sm-config-shared-mem-size 567 562)
  (:max-sm-config-shared-mem-size 574 569)
  (:qmd-version 579 576)
  (:qmd-major-version 583 580)
  (:cta-thread-dimension0 607 592)
  (:cta-thread-dimension1 623 608)
  (:cta-thread-dimension2 639 624)
  (:constant-buffer-valid 640 640 1)
  (:register-count-v 656 648)
  (:target-sm-config-shared-mem-size 662 657)
  (:constant-buffer-addr-lower 1055 1024 64)
  (:constant-buffer-addr-upper 1072 1056 64)
  (:constant-buffer-invalidate 1074 1074 64)
  (:constant-buffer-size-shifted4 1087 1075 64)
  (:program-address-lower 1567 1536)
  (:program-address-upper 1584 1568)
  (:program-prefetch-addr-upper-shifted 1640 1632)
  (:program-prefetch-size 1649 1641)
  (:sass-version 1663 1656))

(defmacro nvrm-qmd3-init-body (get32 set32 arg-off class-id prog-gpu-va gx gy gz bx by bz gpr-count)
  "Populate a 256-byte QMD v3.00 descriptor for CLASS-ID (0xC7C0 Ampere / 0xC9C0 Ada) -> 256."
  (let ((off (gensym "OFF")) (cls (gensym "CLS")) (pva (gensym "PVA"))
        (vgx (gensym "GX")) (vgy (gensym "GY")) (vgz (gensym "GZ"))
        (vbx (gensym "BX")) (vby (gensym "BY")) (vbz (gensym "BZ"))
        (i (gensym "I")) (regs (gensym "REGS")) (sass (gensym "SASS")) (smem (gensym "SMEM")))
    `(let ((,off ,arg-off) (,cls ,class-id) (,pva ,prog-gpu-va)
           (,vgx ,gx) (,vgy ,gy) (,vgz ,gz)
           (,vbx ,bx) (,vby ,by) (,vbz ,bz)
           (,regs (nvrm-qmd3-round-gpr-count ,gpr-count))
           (,sass (nvrm-qmd3-sass-version ,class-id))
           (,smem (nvrm-smem-max-kib-for-class ,class-id))
           (,i 0))
       (declare (type u32 ,off ,cls ,vgx ,vgy ,vgz ,vbx ,vby ,vbz ,regs ,sass ,smem ,i) (type u64 ,pva))
       (loop while (< ,i 64) do
         (,set32 (+ ,off (* ,i 4)) 0)
         (incf ,i))
       (nvrm-qmd-init-common-body ,get32 ,set32 ,off :v3 ,pva ,vgx ,vgy ,vgz ,vbx ,vby ,vbz ,regs ,smem)
       (nvrm-qmd-put ,get32 ,set32 ,off :v3 :program-prefetch-addr-lower-shifted (wrap 64 (wrap 32 (ash ,pva -8))))
       (nvrm-qmd-put ,get32 ,set32 ,off :v3 :program-prefetch-addr-upper-shifted (logand (ash ,pva -40) #x1FF))
       (nvrm-qmd-put ,get32 ,set32 ,off :v3 :program-prefetch-size 4)                ; 1024 B
       (nvrm-qmd-put ,get32 ,set32 ,off :v3 :sass-version (wrap 64 ,sass))
       (nvrm-const "NVRM_QMDV03_00_BYTES"))))

(defmacro nvrm-qmd3-set-cbuf-body (get32 set32 arg-off slot cb-gpu-va cb-bytes)
  "Configure QMD v3.00 constant buffer SLOT (0..7) at byte offset ARG-OFF."
  `(nvrm-qmd-set-cbuf-layout-body ,get32 ,set32 ,arg-off :v3 ,slot ,cb-gpu-va ,cb-bytes))

(defmacro nvrm-qmd3-set-release-body (get32 set32 arg-off slot sem-gpu-va payload)
  "Configure QMD v3.00 RELEASE slot (0 or 1) FE_SYSMEMBAR 4-word semaphore release at ARG-OFF."
  (let ((off (gensym "OFF")) (va (gensym "VA")) (pay (gensym "PAY")) (base (gensym "BASE")))
    `(let ((,off ,arg-off)
           (,va ,sem-gpu-va)
           (,pay ,payload)
           (,base (+ 768 (* (logand ,slot 1) 128))))
       (declare (type u32 ,off ,pay ,base) (type u64 ,va))
       (nvrm-set-bits-body ,get32 ,set32 ,off ,base (+ ,base 31) (wrap 64 (wrap 32 ,va)))
       (nvrm-set-bits-body ,get32 ,set32 ,off (+ ,base 32) (+ ,base 39) (logand (ash ,va -32) #xFF))
       (nvrm-set-bits-body ,get32 ,set32 ,off (+ ,base 51) (+ ,base 51)
                           (wrap 64 (nvrm-const "NVRM_QMDV03_00_RELEASE_MEMBAR_SYSMEMBAR")))
       (nvrm-set-bits-body ,get32 ,set32 ,off (+ ,base 55) (+ ,base 55) 1)
       (nvrm-set-bits-body ,get32 ,set32 ,off (+ ,base 62) (+ ,base 63)
                           (wrap 64 (nvrm-const "NVRM_QMDV03_00_RELEASE_STRUCT_FOUR_WORDS")))
       (nvrm-set-bits-body ,get32 ,set32 ,off (+ ,base 64) (+ ,base 95) (wrap 64 ,pay))
       nil)))

(defmacro nvrm-qmd3-set-shared-body (get32 set32 arg-off shared-bytes barrier-count)
  "Configure QMD v3.00 CTA shared-memory byte allocation and BARRIER_COUNT at ARG-OFF."
  (let ((off (gensym "OFF")) (sh (gensym "SH")) (bc (gensym "BC")))
    `(let ((,off ,arg-off) (,sh ,shared-bytes) (,bc ,barrier-count))
       (declare (type u32 ,off ,sh ,bc))
       (nvrm-set-bits-body ,get32 ,set32 ,off 544 561 (wrap 64 (logand ,sh #x3FFFF)))
       (nvrm-set-bits-body ,get32 ,set32 ,off 663 663 (if (> ,sh 0) 1 0))
       (nvrm-set-bits-body ,get32 ,set32 ,off 763 767 (wrap 64 (logand ,bc #x1F)))
       nil)))

(defmacro nvrm-qmd3-set-dependent-body (get32 set32 arg-off dep-qmd-gpu-va action prefetch)
  "Configure QMD v3.00 DEPENDENT_QMD0 pointer, action and prefetch at ARG-OFF."
  (let ((off (gensym "OFF")) (dva (gensym "DVA")) (act (gensym "ACT")) (pf (gensym "PF")))
    `(let ((,off ,arg-off) (,dva ,dep-qmd-gpu-va) (,act ,action) (,pf ,prefetch))
       (declare (type u32 ,off ,act ,pf) (type u64 ,dva))
       (nvrm-set-bits-body ,get32 ,set32 ,off 480 511 (wrap 64 (wrap 32 (ash ,dva -8))))
       (nvrm-set-bits-body ,get32 ,set32 ,off 512 512 1)
       (nvrm-set-bits-body ,get32 ,set32 ,off 513 515 (wrap 64 (logand ,act 7)))
       (nvrm-set-bits-body ,get32 ,set32 ,off 516 516 (if (/= ,pf 0) 1 0))
       nil)))

(defmacro nvrm-qmd3-set-dependence-counter-body (get32 set32 arg-off count)
  "Set QMD v3.00 DEPENDENCE_COUNTER [157:142] at ARG-OFF."
  `(progn
     (nvrm-set-bits-body ,get32 ,set32 ,arg-off 142 157 (wrap 64 (logand ,count #xFFFF)))
     nil))

(defmacro nvrm-qmd3-set-sm-disable-ext-body (get32 set32 arg-off class-id mask-ext)
  "Set Ada 0xC9C0 QMD v3.00 SM_DISABLE_MASK_EXT_{LOWER,UPPER} ([377:372], [380:379]).
On Ampere 0xC7C0 those bits are reserved (QMD_RESERVED11B/C) and remain 0."
  (let ((off (gensym "OFF")) (cls (gensym "CLS")) (m (gensym "MASK")))
    `(let ((,off ,arg-off) (,cls ,class-id) (,m ,mask-ext))
       (declare (type u32 ,off ,cls ,m))
       (when (= ,cls (nvrm-const "ADA_COMPUTE_A"))
         (nvrm-set-bits-body ,get32 ,set32 ,off 372 377 (wrap 64 (logand ,m #x3F)))
         (nvrm-set-bits-body ,get32 ,set32 ,off 379 380 (wrap 64 (logand (ash ,m -6) #x03))))
       nil)))

(defmacro nvrm-pb-emit-compute-init-body (set32 arg-off)
  "Emit subchannel-1 shared/local memory window state (identical on 0xC7C0 and 0xC9C0) -> 24."
  (let ((off (gensym "OFF")) (subch (gensym "SUBCH")) (inc (gensym "INC")))
    `(let ((,off ,arg-off)
           (,subch (nvrm-const "NVRM_COMPUTE_SUBCH"))
           (,inc (nvrm-const "NV_PB_MODE_INCREMENT")))
       (declare (type u32 ,off ,subch ,inc))
       (,set32 ,off (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SHADER_SHARED_MEMORY_WINDOW_A") ,subch 2))
       (,set32 (+ ,off 4) 0)
       (,set32 (+ ,off 8) #xFE000000)
       (,set32 (+ ,off 12) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SHADER_LOCAL_MEMORY_WINDOW_A") ,subch 2))
       (,set32 (+ ,off 16) 0)
       (,set32 (+ ,off 20) #xFF000000)
       24)))

(defmacro nvrm-pb-emit-compute-bind-body (set32 arg-off class-id)
  "Emit subchannel-1 compute object bind, SPA/CWD/exception/local-mem state and windows -> 84."
  (let ((off (gensym "OFF")) (cls (gensym "CLS")) (subch (gensym "SUBCH")) (inc (gensym "INC")))
    `(let ((,off ,arg-off)
           (,cls ,class-id)
           (,subch (nvrm-const "NVRM_COMPUTE_SUBCH"))
           (,inc (nvrm-const "NV_PB_MODE_INCREMENT")))
       (declare (type u32 ,off ,cls ,subch ,inc))
       (,set32 ,off (nvrm-pb-header ,inc (nvrm-const "NVRM_COMP_SET_OBJECT") ,subch 1))
       (,set32 (+ ,off 4) ,cls)
       (,set32 (+ ,off 8) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SPA_VERSION") ,subch 1))
       (,set32 (+ ,off 12) (nvrm-spa-version-for-class ,cls))
       (,set32 (+ ,off 16) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_CWD_SLOT_COUNT") ,subch 1))
       (,set32 (+ ,off 20) 1)
       (,set32 (+ ,off 24) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SHADER_EXCEPTIONS") ,subch 1))
       (,set32 (+ ,off 28) 0)
       (,set32 (+ ,off 32) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SHADER_LOCAL_MEMORY_A") ,subch 2))
       (,set32 (+ ,off 36) 0)
       (,set32 (+ ,off 40) 0)
       (,set32 (+ ,off 44) (nvrm-pb-header ,inc (nvrm-const "NVRM_SET_SHADER_LOCAL_MEMORY_NON_THROTTLED_A") ,subch 3))
       (,set32 (+ ,off 48) 0)
       (,set32 (+ ,off 52) 0)
       (,set32 (+ ,off 56) #x100)
       (nvrm-pb-emit-compute-init-body ,set32 (+ ,off 60))
       84)))

(defmacro nvrm-pb-emit-qmd-launch-class-body (set32 arg-off qmd-gpu-va class-id)
  "Emit shader cache invalidation, SEND_PCAS_A and the signalling method of CLASS-ID's QMD version -> 24.
QMD v3 (Ampere, Ada): SEND_SIGNALING_PCAS2_B INVALIDATE_COPY_SCHEDULE ([OPENGPUDOC] clc7c0.h). QMD v1
(Pascal 0xC0C0/0xC1C0) and v2 (Turing 0xC5C0), which have no PCAS2: SEND_SIGNALING_PCAS_B with INVALIDATE and
SCHEDULE ([OPENGPUDOC] clc0c0.h, clc5c0.h; [MESATU] nvk_cmd_dispatch.c sends the same before Ampere)."
  (let ((off (gensym "OFF")) (qva (gensym "QVA")) (cls (gensym "CLS")) (subch (gensym "SUBCH"))
        (inc (gensym "INC")))
    `(let ((,off ,arg-off) (,qva ,qmd-gpu-va) (,cls ,class-id)
           (,subch (nvrm-const "NVRM_COMPUTE_SUBCH"))
           (,inc (nvrm-const "NV_PB_MODE_INCREMENT")))
       (declare (type u32 ,off ,cls ,subch ,inc) (type u64 ,qva))
       (,set32 ,off (nvrm-pb-header ,inc (nvrm-const "NVRM_INVALIDATE_SHADER_CACHES_NO_WFI") ,subch 1))
       (,set32 (+ ,off 4) (nvrm-const "NVRM_INVALIDATE_SHADER_CACHES_ALL"))
       (,set32 (+ ,off 8) (nvrm-pb-header ,inc (nvrm-const "NVRM_SEND_PCAS_A") ,subch 1))
       (,set32 (+ ,off 12) (wrap 32 (ash ,qva -8)))
       (if (or (= (nvrm-qmd-major-for-class ,cls) 1) (= (nvrm-qmd-major-for-class ,cls) 2))
           (progn
             (,set32 (+ ,off 16) (nvrm-pb-header ,inc (nvrm-const "NVRM_SEND_SIGNALING_PCAS_B") ,subch 1))
             (,set32 (+ ,off 20) (nvrm-const "NVRM_PCAS_B_INVALIDATE_SCHEDULE")))
           (progn
             (,set32 (+ ,off 16) (nvrm-pb-header ,inc (nvrm-const "NVRM_SEND_SIGNALING_PCAS2_B") ,subch 1))
             (,set32 (+ ,off 20) (nvrm-const "NVRM_PCAS2_INVALIDATE_COPY_SCHEDULE"))))
       24)))

(defmacro nvrm-pb-emit-qmd-launch-body (set32 arg-off qmd-gpu-va)
  "Emit shader cache invalidation + SEND_PCAS_A + SEND_SIGNALING_PCAS2_B (QMD v3.00) -> 24."
  `(nvrm-pb-emit-qmd-launch-class-body ,set32 ,arg-off ,qmd-gpu-va (nvrm-const "AMPERE_COMPUTE_B")))

;;; ---- Pure word-array QMD v3.00 & compute pushbuffer builders ----------------------------------------

(defun nvrm-words-set-bits (words byte-off lo-bit hi-bit val)
  "Write unsigned integer VAL into bit range [HI-BIT:LO-BIT] of WORDS relative to BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off lo-bit hi-bit) (type u64 val))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-set-bits-body w-get w-set byte-off lo-bit hi-bit val)))

(defun nvrm-words-get-bits (words byte-off lo-bit hi-bit)
  "Read unsigned bitfield [HI-BIT:LO-BIT] from WORDS relative to BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off lo-bit hi-bit))
  (let ((w-base (ash byte-off -2))
        (b lo-bit)
        (shift 0)
        (acc 0))
    (declare (type u32 w-base b shift) (type u64 acc))
    (loop while (<= b hi-bit) do
      (let* ((w (aref words (+ w-base (ash b -5))))
             (bit (logand (ash w (- (logand b 31))) 1)))
        (declare (type u32 w bit))
        (when (/= bit 0)
          (setq acc (logior acc (ash 1 shift)))))
      (incf b)
      (incf shift))
    acc))

(defun nvrm-qmd3-init (words byte-off class-id prog-gpu-va gx gy gz bx by bz gpr-count)
  "Populate a 256-byte QMD v3.00 descriptor in WORDS at BYTE-OFF for Ampere 0xC7C0 or Ada 0xC9C0 -> 256."
  (declare (type (simple-array u32 (*)) words)
           (type u32 byte-off class-id gx gy gz bx by bz gpr-count)
           (type u64 prog-gpu-va))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-init-body w-get w-set byte-off class-id prog-gpu-va gx gy gz bx by bz gpr-count)))

(defun nvrm-qmd3-set-cbuf (words byte-off slot cb-gpu-va cb-bytes)
  "Configure QMD v3.00 constant buffer SLOT (0..7) in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off slot cb-bytes) (type u64 cb-gpu-va))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-cbuf-body w-get w-set byte-off slot cb-gpu-va cb-bytes)))

(defun nvrm-qmd3-set-release (words byte-off slot sem-gpu-va payload)
  "Configure QMD v3.00 RELEASE slot (0 or 1) FE_SYSMEMBAR 4-word release in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off slot payload) (type u64 sem-gpu-va))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-release-body w-get w-set byte-off slot sem-gpu-va payload)))

(defun nvrm-qmd3-set-release0 (words byte-off sem-gpu-va payload)
  "Configure QMD v3.00 RELEASE0 FE_SYSMEMBAR 4-word release in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off payload) (type u64 sem-gpu-va))
  (nvrm-qmd3-set-release words byte-off 0 sem-gpu-va payload))

(defun nvrm-qmd3-set-release1 (words byte-off sem-gpu-va payload)
  "Configure QMD v3.00 RELEASE1 FE_SYSMEMBAR 4-word release in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off payload) (type u64 sem-gpu-va))
  (nvrm-qmd3-set-release words byte-off 1 sem-gpu-va payload))

(defun nvrm-qmd3-set-shared (words byte-off shared-bytes &optional (barrier-count 1))
  "Configure QMD v3.00 CTA shared-memory size and BARRIER_COUNT in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off shared-bytes barrier-count))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-shared-body w-get w-set byte-off shared-bytes barrier-count)))

(defun nvrm-qmd3-set-dependent (words byte-off dep-qmd-gpu-va action &optional (prefetch 1))
  "Configure QMD v3.00 DEPENDENT_QMD0 pointer, action and prefetch in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off action prefetch) (type u64 dep-qmd-gpu-va))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-dependent-body w-get w-set byte-off dep-qmd-gpu-va action prefetch)))

(defun nvrm-qmd3-set-dependence-counter (words byte-off count)
  "Set QMD v3.00 DEPENDENCE_COUNTER [157:142] in WORDS at BYTE-OFF."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off count))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-dependence-counter-body w-get w-set byte-off count)))

(defun nvrm-qmd3-set-sm-disable-ext (words byte-off class-id mask-ext)
  "Set Ada 0xC9C0 QMD v3.00 SM_DISABLE_MASK_EXT in WORDS at BYTE-OFF (no-op on Ampere 0xC7C0)."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off class-id mask-ext))
  (macrolet ((w-get (o) `(aref words (ash ,o -2)))
             (w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-qmd3-set-sm-disable-ext-body w-get w-set byte-off class-id mask-ext)))

(defun nvrm-pb-emit-compute-init (words byte-off)
  "Emit subchannel-1 shared/local memory window state into WORDS at BYTE-OFF -> 24 (bytes)."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off))
  (macrolet ((w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-pb-emit-compute-init-body w-set byte-off)))

(defun nvrm-pb-emit-compute-bind (words byte-off class-id)
  "Emit subchannel-1 compute object bind + init state into WORDS at BYTE-OFF -> 84 (bytes)."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off class-id))
  (macrolet ((w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-pb-emit-compute-bind-body w-set byte-off class-id)))

(defun nvrm-pb-emit-qmd-launch (words byte-off qmd-gpu-va)
  "Emit shader cache invalidation + SEND_PCAS_A + SEND_SIGNALING_PCAS2_B into WORDS at BYTE-OFF -> 24."
  (declare (type (simple-array u32 (*)) words) (type u32 byte-off) (type u64 qmd-gpu-va))
  (macrolet ((w-set (o v) `(setf (aref words (ash ,o -2)) ,v)))
    (nvrm-pb-emit-qmd-launch-body w-set byte-off qmd-gpu-va)))
