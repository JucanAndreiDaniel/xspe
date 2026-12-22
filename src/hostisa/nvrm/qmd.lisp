;;;; qmd.lisp - declared QMD layouts and the QMD fields that every version xspe builds shares.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A QMD (queue meta data) is the 256-byte launch descriptor of a compute class. Each QMD version is one
;;;; DEFNVRM-QMD form: its major and minor version, its header in [OPENGPUDOC] (classes/compute/, commit
;;;; 9fdf5c4062007929d9f4e6cbad9c9771fe61b880, MIT) with the prefix of its names, and the MW(HI:LO) bit range
;;;; of each field xspe writes, with the stride in bits of an array field. NVRM-QMD-PUT finds a field at
;;;; macroexpansion time: a body names fields, never bit numbers, and a field that a version does not have
;;;; stops the build with its name. The layouts are qmd3.lisp's (v3.00: Ampere 0xC7C0, Ada 0xC9C0),
;;;; qmd2.lisp's (v2.03: Turing 0xC5C0) and qmd1.lisp's (v2.01: Pascal 0xC0C0/0xC1C0).

(in-package :hostisa.nvrm)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *nvrm-qmd-layouts* nil "alist NAME -> (MAJOR MINOR HEADER PREFIX FIELDS) of the declared QMD versions")

  (defun nvrm-qmd-layout (name)
    "The declared QMD layout NAME: (MAJOR MINOR HEADER PREFIX FIELDS)."
    (let ((l (assoc name *nvrm-qmd-layouts*)))
      (unless l (error "nvrm: no QMD layout ~S" name))
      (cdr l)))

  (defun nvrm-qmd-field (name field)
    "(HI LO STRIDE) of FIELD in QMD layout NAME; an error names a field that the version does not have."
    (let ((f (assoc field (fifth (nvrm-qmd-layout name)))))
      (unless f (error "nvrm: QMD layout ~S has no field ~S (~A)" name field (third (nvrm-qmd-layout name))))
      (list (second f) (third f) (or (fourth f) 0)))))

(defmacro defnvrm-qmd (name major minor header prefix &rest fields)
  "Declare QMD layout NAME, version MAJOR.MINOR, from HEADER's PREFIX names: FIELDS are (FIELD HI LO [STRIDE])."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *nvrm-qmd-layouts*
           (cons (list ',name ,major ,minor ,header ,prefix ',fields)
                 (remove ',name *nvrm-qmd-layouts* :key #'first)))))

(defmacro nvrm-qmd-put (get32 set32 arg-off layout field val &optional (index 0))
  "Write VAL into FIELD (element INDEX of an array field) of the QMD LAYOUT at byte offset ARG-OFF."
  (destructuring-bind (hi lo stride) (nvrm-qmd-field layout field)
    (when (and (integerp index) (/= index 0) (= stride 0))
      (error "nvrm: QMD layout ~S field ~S is not an array" layout field))
    (if (integerp index)
        `(nvrm-set-bits-body ,get32 ,set32 ,arg-off ,(+ lo (* index stride)) ,(+ hi (* index stride)) ,val)
        `(nvrm-set-bits-body ,get32 ,set32 ,arg-off (+ ,lo (* ,index ,stride)) (+ ,hi (* ,index ,stride)) ,val))))

(defmacro nvrm-qmd-version-body (get32 set32 arg-off layout)
  "Write LAYOUT's QMD_MAJOR_VERSION and QMD_VERSION at byte offset ARG-OFF."
  (destructuring-bind (major minor &rest more) (nvrm-qmd-layout layout)
    (declare (ignore more))
    `(progn
       (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :qmd-version ,minor)
       (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :qmd-major-version ,major))))

(defun nvrm-qmd-sm-config (kib)
  "The *_SM_CONFIG_SHARED_MEM_SIZE code of a KIB carveout of shared memory: KIB/4 + 1 ([MESATU] nak/qmd.rs
gv100_smem_size_to_hw; 32 KiB -> #x09, 64 KiB -> #x11, 100 KiB -> #x1A)."
  (declare (type u32 kib))
  (+ (ash kib -2) 1))

;;; ---- The fields that every declared QMD version shares ---------------------------------------------

(defmacro nvrm-qmd-init-common-body (get32 set32 arg-off layout pva gx gy gz bx by bz regs smem-max-kib)
  "Write the shared launch fields of a zeroed QMD of LAYOUT at ARG-OFF: caches, grid GX*GY*GZ of CTAs of
BX*BY*BZ threads, REGS registers a thread, a 32 KiB carveout up to SMEM-MAX-KIB and the program at PVA.
Every argument but the first four is a variable (evaluated more than once)."
  `(progn
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :qmd-group-id #x3F)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :sm-global-caching-enable 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-texture-header-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-texture-sampler-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-texture-data-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-shader-data-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-instruction-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :invalidate-shader-constant-cache 1)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cwd-membar-type
                   (wrap 64 (nvrm-const "NVRM_QMD_CWD_MEMBAR_L1_SYSMEMBAR")))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :api-visible-call-limit 1)        ; NO_CHECK
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :sampler-index 1)                 ; VIA_HEADER_INDEX
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-raster-width (wrap 64 ,gx))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-raster-height (wrap 64 ,gy))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-raster-depth (wrap 64 ,gz))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :min-sm-config-shared-mem-size (wrap 64 (nvrm-qmd-sm-config 32)))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :max-sm-config-shared-mem-size
                   (wrap 64 (nvrm-qmd-sm-config ,smem-max-kib)))
     (nvrm-qmd-version-body ,get32 ,set32 ,arg-off ,layout)
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-thread-dimension0 (wrap 64 ,bx))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-thread-dimension1 (wrap 64 ,by))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :cta-thread-dimension2 (wrap 64 ,bz))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :register-count-v (wrap 64 ,regs))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :target-sm-config-shared-mem-size (wrap 64 (nvrm-qmd-sm-config 32)))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :program-address-lower (wrap 64 (wrap 32 ,pva)))
     (nvrm-qmd-put ,get32 ,set32 ,arg-off ,layout :program-address-upper (logand (ash ,pva -32) #x1FFFF))))

(defmacro nvrm-qmd-set-cbuf-layout-body (get32 set32 arg-off layout slot cb-gpu-va cb-bytes)
  "Configure constant buffer SLOT (0..7) of the QMD of LAYOUT at ARG-OFF: CB-BYTES at CB-GPU-VA."
  (let ((off (gensym "OFF")) (s (gensym "SLOT")) (va (gensym "VA")) (sz4 (gensym "SZ4")))
    `(let* ((,off ,arg-off)
            (,s ,slot)
            (,va ,cb-gpu-va)
            (,sz4 (logand (ash (+ ,cb-bytes 15) -4) #x1FFF)))
       (declare (type u32 ,off ,s ,sz4) (type u64 ,va))
       (nvrm-qmd-put ,get32 ,set32 ,off ,layout :constant-buffer-valid 1 ,s)
       (nvrm-qmd-put ,get32 ,set32 ,off ,layout :constant-buffer-addr-lower (wrap 64 (wrap 32 ,va)) ,s)
       (nvrm-qmd-put ,get32 ,set32 ,off ,layout :constant-buffer-addr-upper (logand (ash ,va -32) #x1FFFF) ,s)
       (nvrm-qmd-put ,get32 ,set32 ,off ,layout :constant-buffer-invalidate 1 ,s)
       (nvrm-qmd-put ,get32 ,set32 ,off ,layout :constant-buffer-size-shifted4 (wrap 64 ,sz4) ,s)
       nil)))
