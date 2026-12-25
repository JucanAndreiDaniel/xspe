;;;; cost.lisp - Unified NVIDIA SASS (DocumentSASS) scheduling cost & pairwise latency queries.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Maps SASS instruction names (e.g. IADD3-RR, IMAD-WIDE-RR, UIADD3-RI, QMMA)
;;;; onto the scheduling classes, execution pipes, pipeline occupancies, and
;;;; pairwise dependency matrices of the active or requested nvsass cost model.

(in-package :isa.nvsass)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *nvsass-form-suffixes* '("-RR" "-RI" "-RC" "-IR" "-CR" "-UR" "-RU" "-U" "-IDX")
    "Operand-form suffixes stripped to obtain the canonical SASS mnemonic.")

  (defun nvsass-default-cost-model ()
    "Default DocumentSASS cost model symbol for the active nvsass model, or NIL."
    (model-prop (nvsass-model) :cost-model))

  (defun nvsass-mnemonic-base (op)
    "Canonical uppercase SASS mnemonic string for instruction symbol or string OP."
    (let* ((s (string-upcase (if (symbolp op) (symbol-name op) op)))
           (n (length s)))
      (dolist (suf *nvsass-form-suffixes*)
        (let ((sl (length suf)))
          (when (and (> n sl) (string= suf (subseq s (- n sl))))
            (setq s (subseq s 0 (- n sl)) n (length s))
            (return))))
      (cond
        ((or (string= s "IMAD-WIDE") (string= s "IMAD-HI")) "IMAD")
        ((or (string= s "UIMAD-WIDE") (string= s "UIMAD-HI")) "UIMAD")
        (t s))))

  (defun nvsass-op-sets-of (op &optional (model (nvsass-default-cost-model)))
    "List of scheduling op-set keywords in MODEL that contain OP's canonical mnemonic."
    (when model
      (let* ((m (find-cost-model model))
             (mnem (nvsass-mnemonic-base op))
             (op-sets (getf (costm-props m) :op-sets))
             (out nil))
        (dolist (entry op-sets (nreverse out))
          (when (member mnem (cdr entry) :test #'string=)
            (push (car entry) out))))))

  (defun nvsass-op-class (op &optional (model (nvsass-default-cost-model)))
    "Primary defcostmodel row class keyword for OP in MODEL (e.g. :fxu-ops, :imad-op, :udp-subset)."
    (when model
      (let ((m (find-cost-model model)))
        (dolist (cls (nvsass-op-sets-of op m))
          (when (and (not (member cls '(:mio-cbu-ops :all-ops :all-ops-without-cbu)))
                     (cost-class-entry m cls))
            (return-from nvsass-op-class cls)))
        (dolist (cls (nvsass-op-sets-of op m))
          (when (cost-class-entry m cls)
            (return-from nvsass-op-class cls)))
        nil)))

  (defun nvsass-op-pipe (op &optional (model (nvsass-default-cost-model)))
    "Hardware execution pipe keyword for OP in MODEL (e.g. :int-pipe, :fmalighter-pipe, :udp-pipe)."
    (when model
      (dolist (cls (nvsass-op-sets-of op model))
        (let* ((name (symbol-name cls))
               (len (length name)))
          (when (and (> len 5) (string= "-PIPE" (subseq name (- len 5))))
            (return-from nvsass-op-pipe cls))))
      nil))

  (defun nvsass-insn-cost (op &optional (model (nvsass-default-cost-model)))
    "-> (values cost-entry class) for SASS instruction OP under MODEL."
    (when model
      (let* ((m (find-cost-model model))
             (cls (nvsass-op-class op m)))
        (values (and cls (cost-class-entry m cls)) cls))))

  (defun nvsass-insn-cost-units (op &optional (model (nvsass-default-cost-model)))
    "Integer BURS cost units (round(1000*rtp) + round(lat)) for OP under MODEL, or NIL."
    (let ((entry (nvsass-insn-cost op model)))
      (and entry (cost-units entry))))

  (defun nvsass-pair-latency (producer consumer &key (table :true-gpr) (model (nvsass-default-cost-model)))
    "Pairwise scheduling latency in SM cycles from PRODUCER to CONSUMER in TABLE
     (:true-gpr, :output-gpr, :anti-gpr, :true-ugpr, :true-pred, :true-upred, ...).
     PRODUCER and CONSUMER may be instruction names/mnemonics or op-set keywords.
     Returns NIL if MODEL is NIL or no pairwise entry exists in TABLE."
    (when model
      (let* ((m (find-cost-model model))
             (mat (getf (costm-props m) table))
             (p-sets (if (keywordp producer) (list producer) (nvsass-op-sets-of producer m)))
             (c-sets (if (keywordp consumer) (list consumer) (nvsass-op-sets-of consumer m))))
        (dolist (ps p-sets)
          (let ((row (assoc ps mat)))
            (when row
              (dolist (cs c-sets)
                (let ((cell (assoc cs (cdr row))))
                  (when cell
                    (return-from nvsass-pair-latency (second cell))))))))
        nil)))

  (defun nvsass-pipeline-occupancy (op &optional (model (nvsass-default-cost-model)))
    "-> (values resource-keyword cycles) from MODEL's :pipeline-occupancy table for OP, or NIL."
    (when model
      (let* ((m (find-cost-model model))
             (occ (getf (costm-props m) :pipeline-occupancy))
             (sets (nvsass-op-sets-of op m))
             (primary (nvsass-op-class op m)))
        (when primary
          (let ((hit (assoc primary occ)))
            (when hit
              (return-from nvsass-pipeline-occupancy (values (second hit) (third hit))))))
        (dolist (cls sets)
          (unless (member cls '(:all-ops :all-ops-without-bar :all-ops-without-cbu :mio-cbu-ops))
            (let ((hit (assoc cls occ)))
              (when hit
                (return-from nvsass-pipeline-occupancy (values (second hit) (third hit)))))))
        (dolist (cls sets)
          (let ((hit (assoc cls occ)))
            (when hit
              (return-from nvsass-pipeline-occupancy (values (second hit) (third hit))))))
        nil)))

  (defun nvsass-grv-cost-sum (model &rest ops)
    "Sum DocumentSASS BURS cost units under MODEL for SASS instruction symbols OPS (default 2000 each)."
    (loop for op in ops
          sum (or (and model (nvsass-insn-cost-units op model)) 2000)))

  (defun nvsass-grv-leaf-cost (expr kind)
    "Cost of materialising constant leaf EXPR of KIND in grvnv.lisp (0 is +sass-rz+, non-zero u32 is MOV32I, bool is ISETP)."
    (if (integerp expr)
        (let ((model (nvsass-default-cost-model)))
          (case kind
            (:u32 (if (= expr 0) 0 (nvsass-grv-cost-sum model 'mov-ir)))
            (:u64 (nvsass-grv-cost-sum model 'mov-ir 'mov-ir))
            (:bool (nvsass-grv-cost-sum model 'isetp-rr))
            (t 0)))
        0))

  (defun nvsass-grv-leaf-key ()
    "Cache key for NVSASS-GRV-LEAF-COST under the active nvsass cost model."
    (let ((model (nvsass-default-cost-model)))
      (list :nvg-leaf model (nvsass-grv-cost-sum model 'mov-ir) (nvsass-grv-cost-sum model 'isetp-rr))))

  (defgpucostprofile :nvsass
    :op-tags ((pred-at . :select))
    :fallbacks ((:fma . :fmul) (:brev . :bitcnt) (:bfi . :shift) (:bfe . :shift) (:mulhi . :imul)))

  (defun nvsass-definsn-cost-class (op &optional (isa (nvsass-model)))
    "Derive the canonical GPU functional-unit class of SASS instruction OP from its DEFINSN body."
    (let* ((sym (if (symbolp op) op (find-symbol (string-upcase op) :isa.nvsass)))
           (insn (and sym isa (find-insn isa sym))))
      (when (and insn (insn-body insn))
        (nth-value 0 (gpu-definsn-class insn :profile :nvsass)))))

  (defun nvsass-grv-kind-costs ()
    "Per-grv-kind direct cost alist for grvnv.lisp from the active DocumentSASS cost model."
    (let ((m (nvsass-default-cost-model)))
      (gpu-expand-kind-costs
       (lambda (op) (or (and m (nvsass-insn-cost-units op m)) 2000))
       '((iadd3-rr  ("add" "sub") (2 "add64" "sub64"))
         (imad-rr   ("mul") (4 "mul64"))
         (lop3-rr   ("not" "and" "or" "xor") (2 "not64" "and64" "or64" "xor64"))
         (shf-rr    ("shl" "shr" "asr"))
         (popc-rr   ("popcnt"))
         (:sum "clz" (flo-rr isetp-ir mov-ir sel-rr))
         (sel-rr    ("select") (2 "select64"))
         (isetp-rr  ("eq" "ne" "ult" "ule" "slt" "sle")
                    (2 "eq64" "ne64" "ult64" "ule64" "slt64" "sle64"))
         (plop3     ("bnot" "band" "bor" "bxor"))
         (:sum "zext64" (mov-rr mov-ir))
         (:sum "sext64" (mov-rr mov-ir shf-rr))
         (mov-rr    ("trunc64" "hi64") (2 "pack64"))
         (:sum "shl64" ((2 shf-rr) isetp-rr (2 sel-rr)))
         (:sum "shr64" ((2 shf-rr) isetp-rr (2 sel-rr)))
         (:sum "asr64" ((2 shf-rr) isetp-rr (2 sel-rr)))
         (fadd-rr   ("fadd" "fsub"))
         (fmul-rr   ("fmul"))
         (ffma-rr   ("fmad" "ffma"))
         (fmnmx-rr  ("fmin" "fmax"))
         (:sum "fmin2" (fsetp-rr sel-rr))
         (:sum "fmax2" (fsetp-rr sel-rr))
         (:sum "fcos"  (mov-ir fmul-rr mufu-rr))
         (:sum "fsin"  (mov-ir fmul-rr mufu-rr))
         (mufu-rr   ("fex2" "flg2" "frcp" "frsq" "fsqrt"))
         (:sum "fdiv"  (mufu-rr fmul-rr))
         (:sum "fpow"  ((2 mufu-rr) fmul-rr))
         (frnd-rr   ("ffloor" "ftrunc" "fround"))
         (:sum "ffract" (frnd-rr fadd-rr))
         (fsetp-rr  ("flt" "feq" "fle" "fne"))
         (f2i-rr    ("f2i" "f2u"))
         (i2f-rr    ("i2f" "u2f"))
         (f2f-rr    ("f2h" "h2f") (2 "fquant16"))
         (dadd-rr   ("fadd64" "fsub64"))
         (dmul-rr   ("fmul64"))
         (dfma-rr   ("fmad64" "ffma64"))
         (frnd64-rr ("ffloor64" "ftrunc64" "fround64"))
         (dsetp-rr  ("flt64" "feq64" "fle64" "fne64"))
         (f2f64-rr  ("f2d" "d2f"))
         (i2f64-rr  ("i2d" "u2d" "i64-to-d" "u64-to-d" "i64-to-f" "u64-to-f"))
         (f2i64-rr  ("d2i" "d2u" "d2i64" "d2u64" "f2i64" "f2u64")))))))
