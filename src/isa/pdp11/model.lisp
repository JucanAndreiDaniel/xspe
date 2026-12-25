;;;; model.lisp - PDP-11 CPU models: every member of the family from the one description, chosen at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description serves the family [PDP11AH] [PDP11PH]: the LSI-11
;;;; (KD11-F, the 11/03), the 11/34 (KD11-E), the 11/45 (KB11-A), the
;;;; 11/70 (KB11-C) and the J-11 (KDJ11-A, the 11/73; the 11/83 and 11/93
;;;; are the same chip on other boards). As for the 680x0, each variant
;;;; sold is a model of its own (the maintainer chose this): the LSI-11
;;;; bare and with the KEV11 (lsi11, lsi11kev), the 11/34, 11/45 and 11/70
;;;; without and with their floating point option (pdp1134 and pdp1134f
;;;; ...). The J-11 has the FP11 set in its microcode ([PDP11AH] 6): one
;;;; model. Each is a model (core's defmodel,
;;;; docs/norm.md topic 9) and, as the 680x0's, its own ISA of one state
;;;; (PDP11): every model file loaded is a model of the build
;;;; (XSPE_PDP11_MODELS), and DEFPDP11 (defpdp11.lisp) defines an
;;;; instruction once per model whose encoding table (gen/opcodes.lisp)
;;;; has it. Which subsets a model has is binutils' (gas's -mcpu sets,
;;;; [BINUTILS] gas/config/tc-pdp11.c), with the floating point named in
;;;; tools/isagen/pdp11.lisp/CMakeLists.txt.
;;;;
;;;; What differs between the models is a property or a feature, read in a
;;;; body by model-value, model-has, feature-case and model-case. The
;;;; facts are the Processor Handbook's table of the differences between
;;;; the models [PDP11PH] *(unverified: the table is not at hand)*, as
;;;; [SIMH] (pdp11_defs.h "Feature sets", pdp11_cpumod.h) records them per
;;;; model; each property names its SIMH set:
;;;;
;;;;   :modes      the processor modes: nil (no modes: the LSI-11 is always
;;;;               in kernel mode and its PSW is a byte), :ku (kernel and
;;;;               user, the 11/34), :ksu (kernel, supervisor, user)
;;;;   :psw-mask   the PSW bits the model has (SIMH PSW_xxxx)
;;;;   :mmu        nil, :kt11d (the 11/34: 18 bits, no I/D, no MMR3),
;;;;               :kt11c (the 11/45: 18 bits, I/D, supervisor, the PDR's
;;;;               trap modes), :kt11c22 (the 11/70: the 11/45's with 22
;;;;               bits), :kdj11 (the J-11: 22 bits, I/D, supervisor, no
;;;;               trap modes) (mmu.lisp)
;;;;   :par-mask :pdr-mask :mmr0-mask :mmr3-mask   the bits of the MMU's
;;;;               registers the model has (SIMH PAR_ PDR_ MM0_ MM3_)
;;;;   :stack-limit nil (no check: the LSI-11), :fixed (a kernel stack
;;;;               below 400 is a yellow zone trap: the 11/34, the J-11,
;;;;               SIMH HAS_STKLF), :register (STKLIM, with the red zone
;;;;               abort: the 11/45 and 11/70, SIMH HAS_STKLR)
;;;;   :jmp-reg-vector  the trap of JMP or JSR to a register: 4 (SIMH
;;;;               HAS_JREG4: the LSI-11 and the 11/34) or 10
;;;;   :fpu        nil, :fis (the KEV11's FADD FSUB FMUL FDIV), :fp11 (the
;;;;               FP11 instruction set) (fis.lisp, fpp.lisp)
;;;;   :fp-option  which FP11: :fp11a (the 11/34A's), :fp11b (the 11/45's),
;;;;               :fp11c (the 11/70's), :j11 (the J-11's microcode); nil
;;;;               without one. Where they differ (LDEXP out of range, the
;;;;               maintenance mode, MOD's product) fpp.lisp says
;;;;   :mfpt       MFPT's processor type (the J-11: 5), or nil
;;;; and the features
;;;;   :odd-trap   a word access at an odd address traps to 4 (SIMH
;;;;               HAS_ODD: all but the LSI-11, which accesses the even word)
;;;;   :sdsd       a double operand instruction with a register source and a
;;;;               memory destination computes the destination address
;;;;               before it reads the source register, so that MOV R,(R)+
;;;;               stores the stepped R (SIMH IS_SDSD: the J-11; the
;;;;               others read the source first)
;;;;   :mxpy       MFPI MTPI MFPD MTPD (all but the LSI-11, SIMH HAS_MXPY)
;;;;   :halt-trap  HALT outside kernel mode traps to 4 (SIMH HAS_HALT4: the
;;;;               11/45, 11/70, J-11); the 11/34 traps to 10
;;;;   :regsets    two sets of R0-R5, PSW bit 11 (SIMH HAS_2REG)
;;;;   :mmu-traps  the PDR's trap modes and MMR0's trap bits (SIMH HAS_MMTR)
;;;;   :pirq       the program interrupt request register (the 11/45, 11/70, J-11)
;;;;   :rti-trace  RTI that sets T traps at once, RTT after the next
;;;;               instruction (SIMH HAS_RTT: every model here)
;;;;
;;;; Everything is chosen at transpile time: the generated C has one
;;;; function per model and instruction and tests no model at run time
;;;; (docs/design.md, "Zero cost").

(in-package :isa.pdp11)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors pdp11)

;;; A model's own functions. A helper that needs the model (its MMU, its
;;; modes) and is too large to be a macro is a function per model:
;;;
;;;   (defpdpfn read16 (va space) body...)    LSI11-READ16, J11-READ16 ...
;;;   (mcall read16 va space)                 in a body: the model's own
;;;
;;; DEFPDPFN defines (M-NAME cpu args...) for every model, BODY with the
;;; model's ISA in scope and in a block PDP11-SEM, which a raise leaves
;;; (state.lisp's defexceptions :exit). Both are resolved at transpile
;;; time.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *pdp11-fn-types* (make-hash-table :test #'equal) "a model function's result type, by name"))

;; NAME is a symbol, or (name type) with the type of its result (the
;; default: (unsigned-byte 32)); an argument is a symbol (32 bits) or
;; (name type)
(defmacro defpdpfn (name-spec args &body body)
  (let ((decls (loop while (and (consp (car body)) (eq (caar body) 'declare)) collect (pop body)))
        (name (if (consp name-spec) (first name-spec) name-spec))
        (type (if (consp name-spec) (second name-spec) '(unsigned-byte 32))))
    (setf (gethash (symbol-name name) *pdp11-fn-types*) type)
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ,(symbol-name name) *pdp11-fn-types*) ',type))
       ,@(mapcar (lambda (m)
                   `(defun ,(pdp11-sym m name) (cpu ,@(mapcar (lambda (a) (if (consp a) (first a) a)) args))
                      (declare (type pdp11 cpu)
                               ,@(loop for a in args
                                       collect (if (consp a)
                                                   `(type ,(second a) ,(first a))
                                                   `(type (unsigned-byte 32) ,a))))
                      ,@decls
                      (the ,type
                           (with-isa (,(pdp11-model-isa m))
                             (block pdp11-sem ,@body)))))
                 (pdp11-models))
       ',name)))

(defmacro mcall (name &rest args &environment env)
  `(the ,(gethash (symbol-name name) *pdp11-fn-types* '(unsigned-byte 32))
        (,(pdp11-sym (isa-in-scope env `(mcall ,name)) name) cpu ,@args)))

;; the clause of CLAUSES whose key (a value or a list of values, t the
;; default) holds the model's property KEY: chosen at transpile time
(defmacro prop-case (key &rest clauses &environment env)
  (let* ((v (model-prop (isa-model (isa-in-scope env `(prop-case ,key))) key))
         (c (find-if (lambda (c) (or (eq (car c) t) (eql (car c) v)
                                     (and (consp (car c)) (member v (car c)))))
                     clauses)))
    (and c `(progn ,@(cdr c)))))
