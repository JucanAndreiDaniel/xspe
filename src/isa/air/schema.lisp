;;;; schema.lisp - LLVM/AIR 2.9 bitcode schema, MTLB container layout, and air.* registries.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Constants and tables pinned to [LLVMBC] and [AIRSPEC] (AIR 2.9,
;;;; target air64_v29-apple-macosx27.2.0, MTLB v1.2.9).

(in-package :isa.air)

;;; ---- Bitstream primitives & LLVM block IDs ([LLVMBC]) -------------------------------------

(defconstant +bc-end-block+ 0)
(defconstant +bc-enter-subblock+ 1)
(defconstant +bc-define-abbrev+ 2)
(defconstant +bc-unabbrev-record+ 3)

(defconstant +bc-abbrev-literal+ 1)
(defconstant +bc-abbrev-fixed+ 1)
(defconstant +bc-abbrev-vbr+ 2)
(defconstant +bc-abbrev-array+ 3)
(defconstant +bc-abbrev-char6+ 4)
(defconstant +bc-abbrev-blob+ 5)

;; Block IDs
(defconstant +blk-blockinfo+ 0)
(defconstant +blk-module+ 8)
(defconstant +blk-paramattr+ 9)
(defconstant +blk-paramattr-group+ 10)
(defconstant +blk-constants+ 11)
(defconstant +blk-function+ 12)
(defconstant +blk-identification+ 13)
(defconstant +blk-value-symtab+ 14)
(defconstant +blk-metadata+ 15)
(defconstant +blk-metadata-attachment+ 16)
(defconstant +blk-type+ 17)
(defconstant +blk-metadata-kind+ 22)
(defconstant +blk-strtab+ 23)
(defconstant +blk-symtab+ 25)

;; Identification block codes
(defconstant +id-code-string+ 1)
(defconstant +id-code-epoch+ 2)

;; Module block codes
(defconstant +mod-code-version+ 1)
(defconstant +mod-code-triple+ 2)
(defconstant +mod-code-datalayout+ 3)
(defconstant +mod-code-globalvar+ 7)
(defconstant +mod-code-function+ 8)
(defconstant +mod-code-vstoffset+ 13)
(defconstant +mod-code-source-filename+ 16)

;; ParamAttr block codes
(defconstant +pa-code-entry+ 2)
(defconstant +pag-code-entry+ 3)

;; Type block codes (AIR 2.9 uses typed pointers: TYPE_CODE_POINTER = 8)
(defconstant +ty-code-numentry+ 1)
(defconstant +ty-code-void+ 2)
(defconstant +ty-code-float+ 3)
(defconstant +ty-code-double+ 4)
(defconstant +ty-code-label+ 5)
(defconstant +ty-code-integer+ 7)
(defconstant +ty-code-pointer+ 8)
;; LLVM TYPE_CODE_OPAQUE: the type of a texture or sampler in the TYPE block
;; ([AIRSPEC]: Apple's own AIR emits `<OPAQUE op0=0/>`).  Metal reads the
;; parameter's metadata to know it is a texture, not this type, but the type
;; must exist for the module to match what the toolchain produces.
(defconstant +ty-code-opaque+ 9)
(defconstant +ty-code-half+ 10)
(defconstant +ty-code-array+ 11)
(defconstant +ty-code-vector+ 12)
(defconstant +ty-code-metadata+ 16)
(defconstant +ty-code-struct-anon+ 18)
(defconstant +ty-code-function+ 21)

;; Constants block codes
(defconstant +cst-code-settype+ 1)
(defconstant +cst-code-null+ 2)
(defconstant +cst-code-undef+ 3)
(defconstant +cst-code-integer+ 4)
(defconstant +cst-code-float+ 6)
(defconstant +cst-code-aggregate+ 7)
(defconstant +cst-code-data+ 22)

;; Metadata block codes
(defconstant +md-code-string-old+ 1)
(defconstant +md-code-value+ 2)
(defconstant +md-code-node+ 3)
(defconstant +md-code-name+ 4)
(defconstant +md-code-distinct-node+ 5)
(defconstant +md-code-named-node+ 10)

;; Strtab / ValueSymtab codes
(defconstant +strtab-blob+ 1)
(defconstant +vst-fnentry+ 3)

;; Function block instruction codes
(defconstant +fn-code-declareblocks+ 1)
(defconstant +fn-code-binop+ 2)
(defconstant +fn-code-cast+ 3)
(defconstant +fn-code-select+ 5)
(defconstant +fn-code-extractelt+ 6)
(defconstant +fn-code-insertelt+ 7)
(defconstant +fn-code-shufflevec+ 8)
(defconstant +fn-code-ret+ 10)
(defconstant +fn-code-br+ 11)
(defconstant +fn-code-unreachable+ 15)
(defconstant +fn-code-phi+ 16)
(defconstant +fn-code-alloca+ 19)
(defconstant +fn-code-load+ 20)
(defconstant +fn-code-extractval+ 26)
(defconstant +fn-code-insertval+ 27)
(defconstant +fn-code-cmp2+ 28)
(defconstant +fn-code-vselect+ 29)
(defconstant +fn-code-call+ 34)
(defconstant +fn-code-gep+ 43)
(defconstant +fn-code-store+ 44)
(defconstant +fn-code-unop+ 56)

;; Binary opcodes (BINOP)
(defconstant +binop-add+ 0)
(defconstant +binop-sub+ 1)
(defconstant +binop-mul+ 2)
(defconstant +binop-udiv+ 3)
(defconstant +binop-sdiv+ 4)
(defconstant +binop-urem+ 5)
(defconstant +binop-srem+ 6)
(defconstant +binop-shl+ 7)
(defconstant +binop-lshr+ 8)
(defconstant +binop-ashr+ 9)
(defconstant +binop-and+ 10)
(defconstant +binop-or+ 11)
(defconstant +binop-xor+ 12)

;; Unary opcodes (UNOP)
(defconstant +unop-fneg+ 0)

;; Cast opcodes (CAST)
(defconstant +cast-trunc+ 0)
(defconstant +cast-zext+ 1)
(defconstant +cast-sext+ 2)
(defconstant +cast-fptoui+ 3)
(defconstant +cast-fptosi+ 4)
(defconstant +cast-uitofp+ 5)
(defconstant +cast-sitofp+ 6)
(defconstant +cast-fptrunc+ 7)
(defconstant +cast-fpext+ 8)
(defconstant +cast-bitcast+ 11)

;; FCMP / ICMP predicates ([LLVMBC] InstrTypes.h)
(defconstant +fcmp-false+ 0)
(defconstant +fcmp-oeq+ 1)
(defconstant +fcmp-ogt+ 2)
(defconstant +fcmp-oge+ 3)
(defconstant +fcmp-olt+ 4)
(defconstant +fcmp-ole+ 5)
(defconstant +fcmp-one+ 6)
(defconstant +fcmp-ord+ 7)
(defconstant +fcmp-uno+ 8)
(defconstant +fcmp-ueq+ 9)
(defconstant +fcmp-ugt+ 10)
(defconstant +fcmp-uge+ 11)
(defconstant +fcmp-ult+ 12)
(defconstant +fcmp-ule+ 13)
(defconstant +fcmp-une+ 14)
(defconstant +fcmp-true+ 15)

(defconstant +icmp-eq+ 32)
(defconstant +icmp-ne+ 33)
(defconstant +icmp-ugt+ 34)
(defconstant +icmp-uge+ 35)
(defconstant +icmp-ult+ 36)
(defconstant +icmp-ule+ 37)
(defconstant +icmp-sgt+ 38)
(defconstant +icmp-sge+ 39)
(defconstant +icmp-slt+ 40)
(defconstant +icmp-sle+ 41)

;; Fast-math flags ([LLVMBC] FastMathMap)
(defconstant +air-fmf-none+ 0)
(defconstant +air-fmf-nnan+ 2)
(defconstant +air-fmf-ninf+ 4)
(defconstant +air-fmf-nsz+ 8)
(defconstant +air-fmf-arcp+ 16)
(defconstant +air-fmf-contract+ 32)
(defconstant +air-fmf-afn+ 64)
(defconstant +air-fmf-reassoc+ 128)
(defconstant +air-fmf-fast+ 254)

;; Metal AIR address spaces ([AIRSPEC])
(defconstant +air-addr-thread+ 0)
(defconstant +air-addr-device+ 1)
(defconstant +air-addr-constant+ 2)
(defconstant +air-addr-threadgroup+ 3)

;; Bitcode wrapper header ([LLVMBC])
(defconstant +bc-wrapper-magic+ #x0B17C0DE)

;; MTLB container constants ([AIRSPEC], MetalLib v1.2.9)
(defconstant +mtlb-magic+ #x424C544D)         ; "MTLB" little-endian
(defconstant +mtlb-hdr-size+ 88)
(defconstant +mtlb-ver-major+ #x8001)         ; MacOSTarget (0x8000) | 1
(defconstant +mtlb-ver-minor+ 2)
(defconstant +mtlb-ver-patch+ 9)
(defconstant +mtlb-arch-macos+ #x8100)        ; Arch64Bit (0x8000) | Platform macOS (1 << 8)
(defconstant +mtlb-plat-major+ 27)
(defconstant +mtlb-plat-minor+ 2)
(defconstant +mtlb-air-major+ 2)
(defconstant +mtlb-air-minor+ 9)
(defconstant +mtlb-mtl-major+ 4)
(defconstant +mtlb-mtl-minor+ 0)

(defconstant +mtlb-func-vertex+ 0)
(defconstant +mtlb-func-fragment+ 1)
(defconstant +mtlb-func-compute+ 2)

;; Target triple & datalayout ([AIRSPEC] AIR 2.9 macOS 27.2)
(defparameter *air-triple* "air64_v29-apple-macosx27.2.0")
(defparameter *air-datalayout*
  "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32")

;;; ---- Compile-time operation & metadata registry ---------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defstruct (air-op (:conc-name airo-))
    name        ; string, e.g. "fadd", "air.fma"
    kind        ; :binop :unop :cast :icmp :fcmp :select :intr :tex :deriv :barrier
    code        ; bitcode opcode/predicate or nil
    doc
    sem)

  (defvar *air-ops* (make-hash-table :test 'equal)
    "name (string) -> air-op")
  (defvar *air-op-list* nil
    "list of air-op in registration order")

  (defun air-op-key (op)
    (if (stringp op) op (string-downcase (symbol-name op))))

  (defun air-register-op (name kind code &optional doc)
    (let* ((k (air-op-key name))
           (existing (gethash k *air-ops*)))
      (if existing
          (progn (setf (airo-kind existing) kind (airo-code existing) code)
                 (when doc (setf (airo-doc existing) doc))
                 existing)
          (let ((o (make-air-op :name k :kind kind :code code :doc doc)))
            (setf (gethash k *air-ops*) o)
            (setq *air-op-list* (append *air-op-list* (list o)))
            o))))

  (defun air-find-op (op &optional (errorp t))
    (or (gethash (air-op-key op) *air-ops*)
        (and errorp (error "unknown AIR operation ~S" op))))

  (defun air-op-list () *air-op-list*)

  ;; Stage metadata & compile option keys ([AIRSPEC])
  (defparameter *air-stage-metadata-keys*
    '(:vertex "air.vertex" :fragment "air.fragment" :kernel "air.kernel"
      :position "air.position" :invariant "air.invariant"
      :vertex-output "air.vertex_output" :fragment-input "air.fragment_input"
      :render-target "air.render_target" :buffer "air.buffer"
      :texture "air.texture" :sampler "air.sampler"
      :raster-order-group "air.raster_order_group"
      :location-index "air.location_index" :address-space "air.address_space"
      :read "air.read" :write "air.write" :read-write "air.read_write"
      :vertex-id "air.vertex_id" :instance-id "air.instance_id"
      :thread-pos "air.thread_position_in_grid"
      :compile-options "air.compile_options"
      :denorms-disable "air.compile.denorms_disable"
      :fast-math-disable "air.compile.fast_math_disable"
      :fast-math-enable "air.compile.fast_math_enable"
      :fb-fetch-enable "air.compile.framebuffer_fetch_enable"
      :fb-fetch-disable "air.compile.framebuffer_fetch_disable"))

  ;; Register core LLVM/AIR instructions & air.* intrinsics
  (dolist (spec
           `(;; integer arithmetic & bitwise
             ("add" :binop ,+binop-add+)
             ("sub" :binop ,+binop-sub+)
             ("mul" :binop ,+binop-mul+)
             ("udiv" :binop ,+binop-udiv+)
             ("sdiv" :binop ,+binop-sdiv+)
             ("urem" :binop ,+binop-urem+)
             ("srem" :binop ,+binop-srem+)
             ("shl" :binop ,+binop-shl+)
             ("lshr" :binop ,+binop-lshr+)
             ("ashr" :binop ,+binop-ashr+)
             ("and" :binop ,+binop-and+)
             ("or" :binop ,+binop-or+)
             ("xor" :binop ,+binop-xor+)
             ("not" :intr nil)
             ;; integer comparisons
             ("icmp.eq" :icmp ,+icmp-eq+)
             ("icmp.ne" :icmp ,+icmp-ne+)
             ("icmp.ugt" :icmp ,+icmp-ugt+)
             ("icmp.uge" :icmp ,+icmp-uge+)
             ("icmp.ult" :icmp ,+icmp-ult+)
             ("icmp.ule" :icmp ,+icmp-ule+)
             ("icmp.sgt" :icmp ,+icmp-sgt+)
             ("icmp.sge" :icmp ,+icmp-sge+)
             ("icmp.slt" :icmp ,+icmp-slt+)
             ("icmp.sle" :icmp ,+icmp-sle+)
             ;; casts & select
             ("trunc" :cast ,+cast-trunc+)
             ("zext" :cast ,+cast-zext+)
             ("sext" :cast ,+cast-sext+)
             ("fptoui" :cast ,+cast-fptoui+)
             ("fptosi" :cast ,+cast-fptosi+)
             ("uitofp" :cast ,+cast-uitofp+)
             ("sitofp" :cast ,+cast-sitofp+)
             ("fptrunc" :cast ,+cast-fptrunc+)
             ("fpext" :cast ,+cast-fpext+)
             ("bitcast" :cast ,+cast-bitcast+)
             ("select" :select nil)
             ;; integer air.* intrinsics
             ("air.clz" :intr nil)
             ("air.ctz" :intr nil)
             ("air.popcount" :intr nil)
             ("air.reverse_bits" :intr nil)
             ("air.mulhi.s" :intr nil)
             ("air.mulhi.u" :intr nil)
             ("air.abs.s" :intr nil)
             ("air.min.s" :intr nil)
             ("air.min.u" :intr nil)
             ("air.max.s" :intr nil)
             ("air.max.u" :intr nil)
             ("air.clamp.s" :intr nil)
             ("air.clamp.u" :intr nil)
             ;; float arithmetic & unop
             ("fadd" :binop ,+binop-add+)
             ("fsub" :binop ,+binop-sub+)
             ("fmul" :binop ,+binop-mul+)
             ("fdiv" :binop ,+binop-sdiv+)
             ("frem" :binop ,+binop-srem+)
             ("fneg" :unop ,+unop-fneg+)
             ;; float comparisons
             ("fcmp.false" :fcmp ,+fcmp-false+)
             ("fcmp.oeq" :fcmp ,+fcmp-oeq+)
             ("fcmp.ogt" :fcmp ,+fcmp-ogt+)
             ("fcmp.oge" :fcmp ,+fcmp-oge+)
             ("fcmp.olt" :fcmp ,+fcmp-olt+)
             ("fcmp.ole" :fcmp ,+fcmp-ole+)
             ("fcmp.one" :fcmp ,+fcmp-one+)
             ("fcmp.ord" :fcmp ,+fcmp-ord+)
             ("fcmp.uno" :fcmp ,+fcmp-uno+)
             ("fcmp.ueq" :fcmp ,+fcmp-ueq+)
             ("fcmp.ugt" :fcmp ,+fcmp-ugt+)
             ("fcmp.uge" :fcmp ,+fcmp-uge+)
             ("fcmp.ult" :fcmp ,+fcmp-ult+)
             ("fcmp.ule" :fcmp ,+fcmp-ule+)
             ("fcmp.une" :fcmp ,+fcmp-une+)
             ("fcmp.true" :fcmp ,+fcmp-true+)
             ;; float air.* intrinsics
             ("air.fma" :intr nil)
             ("air.fabs" :intr nil)
             ("air.fmin" :intr nil)
             ("air.fmax" :intr nil)
             ("air.fclamp" :intr nil)
             ("air.saturate" :intr nil)
             ("air.floor" :intr nil)
             ("air.ceil" :intr nil)
             ("air.trunc" :intr nil)
             ("air.rint" :intr nil)
             ("air.fract" :intr nil)
             ("air.sqrt" :intr nil)
             ("air.rsqrt" :intr nil)
             ("air.exp" :intr nil)
             ("air.exp2" :intr nil)
             ("air.log" :intr nil)
             ("air.log2" :intr nil)
             ("air.sin" :intr nil)
             ("air.cos" :intr nil)
             ("air.pow" :intr nil)
             ("air.isnan" :intr nil)
             ("air.isinf" :intr nil)
             ("air.dot" :intr nil)
             ;; texture sampling, quad/SIMD derivatives, barriers
             ("air.sample_texture_1d" :tex nil)
             ("air.sample_texture_2d" :tex nil)
             ("air.sample_texture_2d_lod" :tex nil)
             ("air.sample_texture_2d_bias" :tex nil)
             ("air.sample_texture_2d_grad" :tex nil)
             ("air.sample_texture_3d" :tex nil)
             ("air.sample_texture_cube" :tex nil)
             ("air.sample_compare_texture_2d" :tex nil)
             ("air.read_texture_2d" :tex nil)
             ("air.gather_texture_2d" :tex nil)
             ("air.dfdx" :deriv nil)
             ("air.dfdy" :deriv nil)
             ("air.wg.barrier" :barrier nil)
             ("air.simdgroup.barrier" :barrier nil)))
    (apply #'air-register-op spec)))

;;; ---- an operation's code by its name ---------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun air-op-code (op)
    "LLVM's code of the instruction that DEFAIR calls OP, and its class; nil: a call ([LLVMBC])"
    (let ((dot (position #\. op))
          (float (cdr (assoc op '(("fadd" . "add") ("fsub" . "sub") ("fmul" . "mul") ("fdiv" . "sdiv")) :test #'string=))))
      (flet ((code (class name)
               (let ((s (find-symbol (string-upcase (format nil "+~A-~A+" class name)) :isa.air)))
                 (and s (symbol-value s)))))
        (cond ((and dot (string= (subseq op 0 dot) "icmp")) (values (code "icmp" (subseq op (+ dot 1))) :icmp))
              ((and dot (string= (subseq op 0 dot) "fcmp")) (values (code "fcmp" (subseq op (+ dot 1))) :fcmp))
              ;; a float operation has the integer one's code, the signed one of a division
              (float (values (code "binop" float) :fop))
              ((code "binop" op) (values (code "binop" op) :binop))
              ((code "cast" op) (values (code "cast" op) :cast))
              ((string= op "fneg") (values +unop-fneg+ :unop)))))))
