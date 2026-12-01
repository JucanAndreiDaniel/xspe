;;;; model.lisp - MIPS CPU models: several in one build, each instantiated from the one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One MIPS description serves every MIPS CPU of the kit: the PS1's R3000A
;;;; (MIPS I, 32-bit) and the PS2's R5900 (MIPS III and the Emotion Engine's
;;;; own instructions, 64-bit registers with 128-bit multimedia halves). A
;;;; machine can need two at once: the PS2 runs its EE (R5900) beside its IOP
;;;; (an R3000A, the PS1's CPU, which is how a PS2 plays PS1 discs). So,
;;;; unlike PowerPC's one model per build, every model file loaded is a model
;;;; of the build, and each is its own ISA in the sense of src/core/isa.lisp:
;;;;
;;;;   (defmodel r3000a :family mips :level 1 :xlen 32 :features (...))
;;;;   (defisa r3000a :width 32 :endian :little :state mips)
;;;;     core's model (src/core/model.lisp, docs/norm.md topic 9) and the ISA
;;;;     R3000A (32-bit little-endian words, state MIPS);
;;;;   (defmips addu (:asm ...) (:doc ...) body)          (defmips.lisp)
;;;;     defines R3000A/ADDU and R5900/ADDU, one DEFINSN per loaded model whose
;;;;     encoding table (gen/opcodes.lisp) has ADDU, each with BODY.
;;;;
;;;; DEFINSN runs a body with its ISA in scope (WITH-ISA), so core's model
;;;; forms in it (model-case, feature-case, model-value, model-has) and the
;;;; helpers that depend on the model (state.lisp's SET-GPR32, which writes a
;;;; 32-bit result zero-extended in a 32-bit model and sign-extended in a
;;;; 64-bit one: an ordinary DEFMACRO that reads the model through its
;;;; &environment) resolve for that model when the body expands.
;;;;
;;;; Everything is chosen at transpile time: the generated C has one function
;;;; per model and instruction and tests no model at run time (docs/design.md,
;;;; "Zero cost"). WITH-MIPS-MODEL puts a model's ISA in scope for other code
;;;; (exec.lisp's step functions).

(in-package :isa.mips)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun mips-models ()
    "the build's MIPS models, as keywords, in load order"
    (mapcar (lambda (m) (intern (symbol-name m) :keyword)) (family-models 'mips)))

  (defun mips-model-isa (m)
    "the ISA symbol of model M (:r3000a -> R3000A), as DEFISA names it"
    (intern (symbol-name m) :isa.mips))

  (defun mips-model-prop (key m)
    "model M's property KEY (an error when it has none)"
    (model-prop m key))

  (defun mips-model-features (m)
    (model-features m))

  (defun env-xlen (env)
    "the GPR width of the model in scope in ENV: 32 or 64"
    (static-value '(model-value :xlen) env)))

(defmacro with-mips-model ((m) &body body)
  "BODY with model M's ISA (M a keyword) in scope"
  `(with-isa (,(mips-model-isa m)) ,@body))
