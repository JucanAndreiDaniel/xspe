;;;; context.lisp - ahead-of-time contextual facts (ISA semantics, ABI, OS, microarchitecture) for generalized solvers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Generalized solvers (instruction selection, algebraic/non-2C rewrites, emit discovery,
;;;; symbolic regression, parameter fitting) run with ahead-of-time knowledge of the active
;;;; ISA, ABI, microarchitectural cost model, and operating system. This file derives those
;;;; facts directly from the data already declared in Lisp (DEFISA, DEFREGS, DEFABI,
;;;; DEFABI-RELOCS, DEFTLS, DEFMODEL, DEFCOSTMODEL, DEFARCHCOST, and OS convention
;;;; descriptors) — zero hardcoded architecture or host cases.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *os-fact-extractors* nil
    "Optional hooks (FN os-name abi-name) -> plist of OS facts registered by OS layers.")

  (defun register-os-fact-extractor (fn)
    "Register FN as an OS contextual-fact extractor without coupling src/core/ to src/os/."
    (pushnew fn *os-fact-extractors* :test #'eq)
    fn)

  (defun solver-isa-keyword (isa)
    "Normalize ISA name (symbol, keyword, or string) to an uppercase keyword, or NIL."
    (cond ((null isa) nil)
          ((keywordp isa) isa)
          ((symbolp isa) (intern (string-upcase (symbol-name isa)) :keyword))
          ((stringp isa) (intern (string-upcase isa) :keyword))
          (t nil)))

  (defun solver-lookup-alist-or-table (key store)
    "Look up KEY case-insensitively in STORE (an alist or hash-table), returning its value or NIL."
    (cond ((or (null key) (null store)) nil)
          ((hash-table-p store)
           (or (gethash key store)
               (let ((want (string-upcase (if (symbolp key) (symbol-name key) (string key)))))
                 (block found
                   (maphash (lambda (k v)
                              (when (and (or (symbolp k) (stringp k))
                                         (string= (string-upcase (if (symbolp k) (symbol-name k) k)) want))
                                (return-from found v)))
                            store)
                   nil))))
          ((consp store)
           (let ((want (string-upcase (if (symbolp key) (symbol-name key) (string key)))))
             (cdr (assoc want store
                         :key (lambda (k) (string-upcase (if (symbolp k) (symbol-name k) (string k))))
                         :test #'string=))))
          (t nil)))

  (defun solver-infer-number-rep (isa-info)
    "Derive integer representation (:twos-complement, :ones-complement, :sign-magnitude)
     from ISA-INFO's declared instructions without naming any ISA."
    (let ((ones 0) (signmag 0))
      (when isa-info
        (dolist (insn (isa-insns isa-info))
          (let ((props (insn-props insn)))
            (when (eq (getf props :number-rep) :ones-complement) (incf ones))
            (when (eq (getf props :number-rep) :sign-magnitude) (incf signmag)))
          (labels ((scan (form)
                     (when (consp form)
                       (let ((op (car form)))
                         (when (symbolp op)
                           (let ((nm (symbol-name op)))
                             (when (or (search "ONES-COMPLEMENT" nm)
                                       (search "OC-ADD" nm)
                                       (search "OC-SUB" nm)
                                       (search "OC-NEG" nm))
                               (incf ones))
                             (when (or (search "SIGN-MAG" nm)
                                       (search "SM-ADD" nm))
                               (incf signmag)))))
                       (dolist (sub (cdr form)) (scan sub)))))
            (dolist (b (insn-body insn)) (scan b)))))
      (cond ((> ones 0) :ones-complement)
            ((> signmag 0) :sign-magnitude)
            (t :twos-complement))))

  (defun solver-infer-isa-facts (isa-name)
    "Extract ISA semantics facts directly from DEFISA and DEFREGS declarations."
    (let ((info (and isa-name (boundp '*isas*) (solver-lookup-alist-or-table isa-name *isas*))))
      (if (null info)
          nil
          (let* ((wb (isa-word-bits info))
                 (width (isa-width info))
                 (fixed-bytes (or (isa-fixed-bytes info)
                                  (and (null (isa-word info)) (null (isa-encoder info))
                                       (>= width 8) (zerop (mod width 8))
                                       (floor width 8))))
                 (gpr-width (when (and (fboundp 'find-regs) (fboundp 'rf-width))
                              (let* ((iname (isa-name info))
                                     (rfs (funcall 'find-regs iname nil))
                                     (gpr (or (and (fboundp 'rf-role)
                                                   (find :gpr rfs :key (lambda (f) (funcall 'rf-role f))))
                                              (first rfs)))
                                     (raw (when gpr
                                            (let* ((w (funcall 'rf-width gpr))
                                                   (resolved
                                                     (cond ((integerp w) w)
                                                           ((and (consp w) (eq (car w) 'model-value)
                                                                 (keywordp (second w))
                                                                 (fboundp 'isa-model) (fboundp 'find-model))
                                                            (let* ((m (funcall 'isa-model iname nil))
                                                                   (mp (and m (funcall 'find-model m nil))))
                                                              (and mp (getf mp (second w) nil))))
                                                           ((and (fboundp 'isa-model) (funcall 'isa-model iname nil)
                                                                 (fboundp 'static-value))
                                                            (let ((*isa-context* iname))
                                                              (ignore-errors (funcall 'static-value w nil)))))))
                                              (if (and (integerp resolved) (> resolved 0))
                                                  resolved
                                                  (and (fboundp 'rf-storage) (funcall 'rf-storage gpr)))))))
                                (and (integerp raw) (> raw 0) raw))))
                 (has-delay nil)
                 (has-flags nil)
                 (insn-count (length (isa-insns info))))
            (dolist (insn (isa-insns info))
              (when (getf (insn-props insn) :delay-slot)
                (setq has-delay t))
              (labels ((scan (form)
                         (when (consp form)
                           (let ((op (car form)))
                             (when (and (symbolp op)
                                        (member (symbol-name op)
                                                '("CARRY-OUT" "BORROW-OUT" "ADD-OVERFLOW" "SUB-OVERFLOW")
                                                :test #'string=))
                               (setq has-flags t)))
                           (dolist (sub (cdr form)) (scan sub)))))
                (unless has-flags
                  (dolist (b (insn-body insn)) (scan b)))))
            (list :isa isa-name
                  :isa-width width
                  :isa-word-bits wb
                  :gpr-width gpr-width
                  :endian (isa-endian info)
                  :fixed-insn-bytes fixed-bytes
                  :variable-length (null fixed-bytes)
                  :insn-count insn-count
                  :has-delay-slot has-delay
                  :has-carry-flags has-flags
                  :number-rep (solver-infer-number-rep info))))))

  (defun solver-infer-abi-facts (abi-name)
    "Extract calling convention, frame, data-model, object-model, and relocation facts from DEFABI."
    (let ((info (and abi-name (boundp '*abis*) (solver-lookup-alist-or-table abi-name *abis*))))
      (if (null info)
          nil
          (let* ((wb (getf info :word-bits))
                 (fb (or (getf info :float-bits) wb))
                 (args (getf info :args))
                 (results (getf info :results))
                 (frame (getf info :frame))
                 (cmodel (getf info :c-model))
                 (omodel (getf info :object-model))
                 (reserved (getf info :reserved))
                 (zero-entry (find :zero reserved :key #'first))
                 (toc-entry (find :toc reserved :key #'first))
                 (gp-entry (find :gp reserved :key #'first))
                 (tls-entry (find :tls reserved :key #'first))
                 (relocs (and (boundp '*abi-relocs*)
                              (solver-lookup-alist-or-table abi-name *abi-relocs*)))
                 (elf-r (getf relocs :elf))
                 (char-bits (or (getf cmodel :char-bits) 8))
                 (ptr-bytes (or (getf omodel :pointer-bytes)
                                (and wb (ceiling wb char-bits)))))
            (list :abi abi-name
                  :abi-isa (getf info :isa)
                  :word-bits wb
                  :float-bits fb
                  :pointer-bytes ptr-bytes
                  :char-bits char-bits
                  :char-signed (getf cmodel :char-signed)
                  :ldouble-bytes (getf cmodel :ldouble)
                  :max-align (or (getf cmodel :max-align) ptr-bytes)
                  :long-bytes (or (getf cmodel :long) ptr-bytes)
                  :sp (getf info :sp)
                  :fp (getf info :fp)
                  :fp-optional (getf info :fp-optional)
                  :link (getf info :link)
                  :link-in-reg (and (getf info :link) (not (eq (getf info :link) :stack)))
                  :stack-grows (or (getf info :grows) :down)
                  :stack-align (or (getf info :align) ptr-bytes)
                  :red-zone (or (getf info :red-zone) 0)
                  :int-arg-regs (getf args :int)
                  :int-arg-count (length (getf args :int))
                  :float-arg-regs (getf args :float)
                  :float-arg-count (length (getf args :float))
                  :vec-arg-regs (getf args :vec)
                  :int-ret-regs (getf results :int)
                  :float-ret-regs (getf results :float)
                  :callee-saved (getf info :callee-saved)
                  :callee-saved-count (length (getf info :callee-saved))
                  :zero-reg (second zero-entry)
                  :toc-reg (second toc-entry)
                  :gp-reg (second gp-entry)
                  :tls-reg (second tls-entry)
                  :frame-linkage (or (getf frame :linkage) 0)
                  :frame-param-save (or (getf frame :param-save) 0)
                  :frame-lr-off (getf frame :lr-caller-off)
                  :frame-toc-off (getf frame :toc-save)
                  :frame-fp-pair (getf frame :fp-pair)
                  :unwind-kind (getf info :unwind)
                  :object-model-kind (getf omodel :kind)
                  :reloc-kind (getf elf-r :rel-kind)
                  :elf-machine (getf elf-r :machine))))))

  (defun solver-infer-tls-facts (tls-name)
    "Extract TLS layout facts from DEFTLS when TLS-NAME is registered."
    (let ((info (and tls-name (boundp '*tlses*)
                     (solver-lookup-alist-or-table tls-name *tlses*))))
      (when info
        (list :tls tls-name
              :tls-pointer-reg (or (getf info :pointer) (getf info :reg))
              :tls-slot-bytes (getf info :slot-bytes)
              :tls-slots (length (getf info :slots))))))

  (defun solver-infer-os-facts (os-name abi-name)
    "Collect OS contextual facts from any registered *OS-FACT-EXTRACTORS*."
    (let ((acc nil))
      (when os-name
        (setq acc (list :os os-name))
        (dolist (fn *os-fact-extractors*)
          (let ((extra (funcall fn os-name abi-name)))
            (when extra (setq acc (append extra acc))))))
      acc))

  (defun solver-resolve-arch-cost-model (isa-name &optional explicit-model)
    "Resolve the registered CPU cost model for ISA-NAME (or EXPLICIT-MODEL) via
     CORE:ARCH-COST-MODEL without naming any ISA. Returns (values cost-model model-sym)."
    (when (fboundp 'find-cost-model)
      (cond
        (explicit-model
         (let ((m (funcall 'find-cost-model explicit-model nil)))
           (when m (values m (if (symbolp explicit-model) explicit-model (funcall 'costm-name m))))))
        (isa-name
         (let* ((isa-kw (solver-isa-keyword isa-name))
                (arch-sym (and isa-kw (fboundp 'arch-cost-model)
                               (funcall 'arch-cost-model isa-kw nil)))
                (m (and arch-sym (funcall 'find-cost-model arch-sym nil))))
           (when m
             (return-from solver-resolve-arch-cost-model (values m arch-sym)))
           ;; Fall back to any loaded :cpu cost model declaring :isa == isa-kw
           (when (and isa-kw (boundp '*cost-models*))
             (let ((hit (find-if (lambda (cm)
                                   (and (eq (funcall 'costm-role cm) :cpu)
                                        (eq (funcall 'costm-isa cm) isa-kw)))
                                 *cost-models*)))
               (when hit
                 (return-from solver-resolve-arch-cost-model
                   (values hit (funcall 'costm-name hit))))))
           ;; Finally use arch-cost-model's generic fallback (e.g. GENERIC-CPU)
           (let* ((fb-sym (and isa-kw (fboundp 'arch-cost-model)
                               (funcall 'arch-cost-model isa-kw)))
                  (fb-m (and fb-sym (funcall 'find-cost-model fb-sym nil))))
             (when fb-m (values fb-m fb-sym))))))))

  (defun solver-cost-kind-entry (model kind)
    "Resolve COST-ENTRY for core operation KIND on cost MODEL without naming any ISA.
     Lookup order:
       1. Direct class KIND on MODEL (core-kind-keyed models and DEFARCHCOST tables).
       2. Scalar class alias from GENERIC-CPU's :kinds map (e.g. :mul -> :imul, :branch -> :br).
       3. ISA class mapped for KIND in *COST-KINDS* for (COSTM-ISA MODEL)."
    (when (and model (fboundp 'cost-class-entry))
      (or (funcall 'cost-class-entry model kind)
          ;; 2. Check GENERIC-CPU's declared :kinds alias table (scalar-preserving)
          (let* ((gm (and (fboundp 'find-cost-model) (funcall 'find-cost-model 'generic-cpu nil)))
                 (gmap (and gm (getf (funcall 'costm-props gm) :kinds)))
                 (grow (and gmap (assoc kind gmap))))
            (when grow
              (loop for cls in (cdr grow)
                    for e = (funcall 'cost-class-entry model cls)
                    when e do (return e))))
          ;; 3. Check DEFCOSTKINDS mapping for the model's ISA
          (let* ((isa-k (funcall 'costm-isa model))
                 (kmap (and (boundp '*cost-kinds*) (cdr (assoc isa-k *cost-kinds*))))
                 (krow (and kmap (assoc kind (getf kmap :rows)))))
            (when krow
              (funcall 'cost-class-entry model (second krow)))))))

  (defun solver-infer-cost-facts (isa-name &optional explicit-model)
    "Derive ahead-of-time microarchitectural facts (issue width, in-order flag, branch
     mispredict penalty, and ALU/shift/mul/div/load/store/FPU latencies and reciprocal
     throughputs) from the ISA's registered cost model via CORE:ARCH-COST-MODEL."
    (multiple-value-bind (m m-id) (solver-resolve-arch-cost-model isa-name explicit-model)
      (when m
        (let* ((props (funcall 'costm-props m))
               (clock-mhz (or (getf props :clock-mhz)
                              (and (numberp (getf props :cpu-ghz-tenths))
                                   (* 100 (getf props :cpu-ghz-tenths)))))
               (br-info (getf props :branch))
               (br-miss (or (and (consp br-info) (getf br-info :miss))
                            (getf props :branch-mispredict-cycles)
                            (getf props :mispredict)
                            (and (numberp (getf props :branch-mispredict-ps))
                                 (numberp clock-mhz)
                                 (/ (* (float (getf props :branch-mispredict-ps) 1.0d0)
                                       (float clock-mhz 1.0d0))
                                    1.0d6))))
               (br-taken (or (and (consp br-info) (getf br-info :taken))
                             (getf props :taken-branch-penalty)))
               (issue-width (or (getf props :issue-width)
                                (getf props :dispatch)
                                (getf props :pipe-width)))
               (rob-entries (or (getf props :rob-entries) (getf props :rob)))
               (in-order-p (not (null (getf props :in-order))))
               (facts (list :cost-model m-id
                            :cost-model-isa (funcall 'costm-isa m)
                            :cost-model-unit (funcall 'costm-unit m)
                            :issue-width issue-width
                            :in-order-p in-order-p
                            :rob-entries rob-entries
                            :clock-mhz clock-mhz
                            :cores (getf props :cores)
                            :branch-mispredict-cycles br-miss
                            :taken-branch-penalty br-taken
                            :cache-line-bytes (or (getf props :cache-line-bytes)
                                                  (getf props :cache-line))
                            :l1d-bytes (or (getf props :l1d-bytes) (getf props :l1d-size))
                            :l1i-bytes (or (getf props :l1i-bytes) (getf props :l1i-size)))))
          (dolist (spec '((:alu     :alu-lat     :alu-rtp)
                          (:shift   :shift-lat   :shift-rtp)
                          (:mul     :mul-lat     :mul-rtp)
                          (:div32   :div32-lat   :div32-rtp)
                          (:div64   :div64-lat   :div64-rtp)
                          (:load    :load-lat    :load-rtp)
                          (:store   :store-lat   :store-rtp)
                          (:branch  :branch-lat  :branch-rtp)
                          (:fadd    :fadd-lat    :fadd-rtp)
                          (:fmul    :fmul-lat    :fmul-rtp)
                          (:fma     :fma-lat     :fma-rtp)
                          (:fdiv32  :fdiv32-lat  :fdiv32-rtp)
                          (:fdiv64  :fdiv64-lat  :fdiv64-rtp)
                          (:fsqrt32 :fsqrt32-lat :fsqrt32-rtp)
                          (:fsqrt64 :fsqrt64-lat :fsqrt64-rtp)))
            (let ((e (solver-cost-kind-entry m (first spec))))
              (when e
                (let ((lat (funcall 'cost-lat e))
                      (rtp (funcall 'cost-rtp e)))
                  (when lat (setf (getf facts (second spec)) lat))
                  (when rtp (setf (getf facts (third spec)) rtp))))))
          ;; Generic FPU summary latency/throughput from the primary FP arithmetic classes
          (let ((fpu-lat (or (getf facts :fadd-lat) (getf facts :fmul-lat) (getf facts :fma-lat)))
                (fpu-rtp (or (getf facts :fadd-rtp) (getf facts :fmul-rtp) (getf facts :fma-rtp))))
            (when fpu-lat (setf (getf facts :fpu-lat) fpu-lat))
            (when fpu-rtp (setf (getf facts :fpu-rtp) fpu-rtp)))
          facts))))

  (defun derive-solver-context (&key isa abi os tls cost-model extra)
    "Build a unified plist of ahead-of-time contextual facts derived from registered
     ISA, ABI, TLS, OS, and microarchitectural cost-model Lisp definitions (plus optional
     EXTRA overrides)."
    (let* ((abi-facts (solver-infer-abi-facts abi))
           (resolved-isa (or isa (getf abi-facts :abi-isa)))
           (isa-facts (solver-infer-isa-facts resolved-isa))
           (tls-facts (solver-infer-tls-facts tls))
           (os-facts (solver-infer-os-facts os abi))
           (cost-facts (solver-infer-cost-facts resolved-isa cost-model))
           (merged nil))
      (labels ((put-plist (pl)
                 (loop for (k v) on pl by #'cddr
                       do (setf (getf merged k) v))))
        (put-plist isa-facts)
        (put-plist abi-facts)
        (put-plist tls-facts)
        (put-plist os-facts)
        (put-plist cost-facts)
        (put-plist extra))
      ;; Derived composite invariants useful to all generalized solvers
      (let* ((wb (or (let ((v (getf merged :word-bits))) (and (integerp v) (> v 0) v))
                     (let ((v (getf merged :gpr-width))) (and (integerp v) (> v 0) v))
                     (let ((v (getf merged :isa-word-bits))) (and (integerp v) (> v 0) v))
                     64))
             (cb (or (getf merged :char-bits) 8))
             (rep (or (getf merged :number-rep) :twos-complement))
             (mask (1- (ash 1 wb)))
             (div-lat (or (getf merged :div-lat)
                          (if (>= wb 64)
                              (or (getf merged :div64-lat) (getf merged :div32-lat))
                              (or (getf merged :div32-lat) (getf merged :div64-lat)))))
             (div-rtp (or (getf merged :div-rtp)
                          (if (>= wb 64)
                              (or (getf merged :div64-rtp) (getf merged :div32-rtp))
                              (or (getf merged :div32-rtp) (getf merged :div64-rtp))))))
        (setf (getf merged :word-bits) wb
              (getf merged :word-bytes) (ceiling wb cb)
              (getf merged :word-mask) mask
              (getf merged :sign-bit) (1- wb)
              (getf merged :twos-complement-p) (eq rep :twos-complement)
              (getf merged :ones-complement-p) (eq rep :ones-complement)
              (getf merged :sign-magnitude-p) (eq rep :sign-magnitude)
              (getf merged :modular-wrap-p) (eq rep :twos-complement)
              (getf merged :has-red-zone-p) (> (or (getf merged :red-zone) 0) 0))
        (when div-lat (setf (getf merged :div-lat) div-lat))
        (when div-rtp (setf (getf merged :div-rtp) div-rtp)))
      merged))

  (defun solver-context-fact (ctx key &optional default)
    "Read contextual fact KEY from solver context plist CTX, returning DEFAULT when absent."
    (if (null ctx) default (getf ctx key default)))

  (defun solver-context-numeric-features (ctx)
    "Extract a normalized numeric prior vector (alist of (name . double-float)) from CTX
     for generalized fitting and symbolic regression solvers (AdamW, Muon, SymReg)."
    (let* ((wb (float (solver-context-fact ctx :word-bits 64) 1.0d0))
           (pb (float (or (solver-context-fact ctx :pointer-bytes nil)
                          (solver-context-fact ctx :word-bytes 8))
                      1.0d0))
           (nint (float (solver-context-fact ctx :int-arg-count 0) 1.0d0))
           (nfl (float (solver-context-fact ctx :float-arg-count 0) 1.0d0))
           (ncs (float (solver-context-fact ctx :callee-saved-count 0) 1.0d0))
           (align (float (or (solver-context-fact ctx :stack-align nil) 8) 1.0d0))
           (rz (float (solver-context-fact ctx :red-zone 0) 1.0d0))
           (ib (float (or (solver-context-fact ctx :fixed-insn-bytes nil) 0) 1.0d0))
           (feats (list (cons :word-bits wb)
                        (cons :pointer-bytes pb)
                        (cons :int-arg-count nint)
                        (cons :float-arg-count nfl)
                        (cons :callee-saved-count ncs)
                        (cons :stack-align align)
                        (cons :red-zone rz)
                        (cons :fixed-insn-bytes ib))))
      (dolist (k '(:issue-width :branch-mispredict-cycles :cache-line-bytes
                   :alu-lat :alu-rtp :shift-lat :mul-lat :div-lat
                   :load-lat :store-lat :fpu-lat :fpu-rtp))
        (let ((v (solver-context-fact ctx k nil)))
          (when (numberp v)
            (setq feats (append feats (list (cons k (float v 1.0d0))))))))
      (when (solver-context-fact ctx :cost-model nil)
        (setq feats (append feats (list (cons :in-order-p
                                              (if (solver-context-fact ctx :in-order-p nil) 1.0d0 0.0d0))))))
      feats))
)
