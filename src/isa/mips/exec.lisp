;;;; exec.lisp - MIPS as a guest: per model, the executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFMIPS forms. For each model M of the build
;;;; (model.lisp) DEFINE-MIPS-CPUS defines
;;;;
;;;;   (M-execute cpu insn)  run INSN (decision tree over M's encodings)
;;;;   (M-decode insn)       its instruction's index in M, or -1
;;;;   (M-step cpu)          one instruction
;;;;   (M-run cpu stop max)  steps until pc = STOP, an exception, or MAX steps
;;;;
;;;; A step, as the R3000A and R5900 pipelines behave in program order
;;;; ([MIPSIV] 1.6 "Branch delay slot", [R3000] 2.5 "Load delay slot"):
;;;;   - the word at pc is fetched (a pc not word-aligned is an address error);
;;;;   - nnpc is set to npc + 4, jmp to 0, and the instruction runs: a taken
;;;;     branch writes nnpc (BRANCH-TO), a likely branch not taken skips its
;;;;     slot (NULLIFY);
;;;;   - a model with :load-delay then lets the load issued by the previous
;;;;     instruction land, unless this instruction wrote the same register
;;;;     (see below);
;;;;   - with no exception pending, pc <- npc, npc <- nnpc, and bd records
;;;;     whether the next instruction is a delay slot.
;;;; An exception is left in mips-exc with pc at the instruction (and bd
;;;; saying whether it is in a delay slot): the caller decides (a machine's
;;;; HLE or its coprocessor 0 exception entry, such as cop0r3k.lisp's
;;;; R3000A-TAKE-EXCEPTION, or a test). A model can add to its step by
;;;; defining the macros M-STEP-PRE and M-STEP-POST (no arguments, CPU
;;;; bound) in its own files, before this one: they run before the fetch and
;;;; after the instruction.
;;;;
;;;; The load delay slot, exactly ([R3000] 2.5, [PSXSPX] "Caution - Load
;;;; Delay", "Unaligned Load/Store"). A load (core's SET-REG-LOAD) leaves its
;;;; register and value in ldr/ldv; the next step moves them to lfr/lfv (in
;;;; flight while the next instruction runs: it reads the register's old
;;;; value, but lwl/lwr merge with the loaded one) and commits them after
;;;; that instruction, unless the instruction wrote the same register,
;;;; whose write wins: an ALU result, a link, or a second load to it (which
;;;; replaces the first; the R3000A's pipeline writes the register once).
;;;; Which register an instruction writes is known statically: for these
;;;; models the step runs M-EXECUTE-W, the same decision tree as M-execute
;;;; whose leaves also return, from the instruction's semantics (its writes
;;;; of the GPR file, SET-REG, SET-REG-EXT, SET-REG-LOAD, read at compile
;;;; time with the model's helpers expanded), the register it writes, plus
;;;; 32 if it is a branch or jump (BRANCH-TO in its body). So the semantics stay as they are (no record
;;;; of the write at run time, the same tiles for isel), and the commit is
;;;; exact even when the slot writes the value the register already held.
;;;; An instruction that raises an exception writes nothing: the load lands.
;;;; The branch bit gives Cause.BD for the slot of a branch not taken too
;;;; (bd 1, bt 0), as the R3000A sets it; in the other models bd is set by a
;;;; taken branch only.

(in-package :isa.mips)

(defun mips-fetch (addr)
  "the instruction word at ADDR: 32 bits, little-endian"
  (declare (type (unsigned-byte 32) addr))
  (mips-load 32 addr))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun mips-sym (m suffix)
    (intern (concatenate 'string (symbol-name m) "-" suffix) :isa.mips))

  (defun mips-hook (m suffix)
    (let ((s (mips-sym m suffix)))
      (if (macro-function s) (list (list s)) nil)))

  (defun mips-expand-own (form isa)
    "FORM with the MIPS area's own macros expanded for ISA (its model's
     helpers as the instruction runs them), BRANCH-TO kept: what the load
     delay reads"
    (let ((*isa-context* isa) (pkg (find-package :isa.mips)))
      (labels ((walk (x)
                 (cond ((or (atom x) (eq (car x) 'quote) (cdr (last x))) x)
                       ((member (car x) '(let let*))
                        (list* (car x)
                               (mapcar (lambda (b) (if (consp b) (list (first b) (walk (second b))) b))
                                       (second x))
                               (mapcar #'walk (cddr x))))
                       ((and (symbolp (car x)) (eq (symbol-package (car x)) pkg)
                             (not (eq (car x) 'branch-to)) (macro-function (car x)))
                        (walk (macroexpand-1 x)))
                       (t (mapcar #'walk x)))))
        (walk form))))

  (defun mips-body-gpr-writes (body)
    "the register forms of every GPR write in BODY (MIPS-EXPAND-OWN): (set-reg
     gpr n v), (set-reg-ext gpr n ...), a load's (set-reg-load gpr n v) and a
     delayed load written out, (setf (mips-ldr cpu) n ...)"
    (let ((out nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (eq (car x) 'quote)) (null (cdr (last x))))
                   (cond ((and (member (car x) '(set-reg set-reg-ext set-reg-load)) (symbolp (second x))
                               (string= (symbol-name (second x)) "GPR"))
                          (pushnew (third x) out :test #'equal))
                         ((and (eq (car x) 'setf) (equal (second x) '(mips-ldr cpu)))
                          (pushnew (third x) out :test #'equal)))
                   (mapc #'walk x))))
        (walk body))
      out))

  (defun mips-body-has (body sym)
    (labels ((walk (x)
               (cond ((eq x sym) t)
                     ((and (consp x) (not (eq (car x) 'quote)) (null (cdr (last x))))
                      (some #'walk x)))))
      (walk body)))

  (defun mips-delay-leaf (i)
    "the leaf of M-EXECUTE-W for instruction I: run it, -> the GPR it writes
     (0: none) plus 32 if it is a branch"
    (let* ((body (mips-expand-own (insn-body i) (insn-isa i)))
           (writes (mips-body-gpr-writes body))
           (dest (cond ((null writes) 0)
                       ((cdr writes)
                        (error "~A writes more than one GPR (~S): the load delay needs one" (insn-name i) writes))
                       ((integerp (car writes)) (car writes))
                       (t (let ((f (find (car writes) (insn-fields i) :key #'first)))
                            (unless f
                              (error "~A writes GPR ~S, not a field" (insn-name i) (car writes)))
                            `(ldb (byte ,(third f) ,(second f)) insn)))))
           (branch (mips-body-has body 'branch-to)))
      `(progn (,(insn-fn i) cpu insn)
              ,(if branch (if (integerp dest) (+ 32 dest) `(+ 32 ,dest)) dest)))))

(defmacro define-mips-cpu (m)
  (let ((isa (mips-model-isa m))
        (execute (mips-sym m "EXECUTE")) (decode (mips-sym m "DECODE"))
        (execute-w (mips-sym m "EXECUTE-W"))
        (illegal (mips-sym m "ILLEGAL")) (step (mips-sym m "STEP")) (run (mips-sym m "RUN"))
        (delay (model-has-all m '(:load-delay))))
    `(progn
       (defun ,illegal (cpu insn)
         (declare (type mips cpu) (type (unsigned-byte 32) insn) (ignore insn))
         (with-isa (,isa) (raise :illegal)))
       (define-executor ,execute ,isa :illegal ,illegal)
       (define-decoder ,decode ,isa)
       ,@(when delay
           ;; M-execute that also returns what the instruction wrote (header)
           `((defun ,execute-w (cpu insn)
               (declare (type mips cpu) (type (unsigned-byte 32) insn))
               ,(decode-tree (isa-insn-list isa) 0 #'mips-delay-leaf `(progn (,illegal cpu insn) 0)))))
       (defun ,step (cpu)
         (declare (type mips cpu))
         (with-isa (,isa)
           ,@(mips-hook m "STEP-PRE")
           (if (/= (wrap 2 (mips-pc cpu)) 0)
               (raise :address-error :access :fetch)
               (let ((insn (mips-fetch (mips-pc cpu)))
                     ,@(when delay '((r (mips-ldr cpu)) (w 0))))
                 ,@(when delay
                     '((setf (mips-lfr cpu) r (mips-lfv cpu) (mips-ldv cpu) (mips-ldr cpu) 0)))
                 (step-begin)
                 ,(if delay
                      `(setq w (,execute-w cpu insn))
                      `(,execute cpu insn))
                 ,@(when delay
                     ;; the load in flight lands unless the instruction wrote its register
                     '((when (and (/= r 0) (or (/= (mips-exc cpu) 0) (/= (wrap 5 w) r)))
                         (setf (aref (mips-gpr cpu) r) (mips-lfv cpu)))
                       (setf (mips-lfr cpu) 0)))
                 ,@(mips-hook m "STEP-POST")
                 (when (= (mips-exc cpu) 0)
                   (step-end)
                   ,(if delay
                        '(setf (mips-bd cpu) (bit-at w 5) (mips-bt cpu) (mips-jmp cpu))
                        '(setf (mips-bd cpu) (mips-jmp cpu))))))))
       ;; step until pc = STOP, an exception is pending, or MAX steps ran; ->
       ;; the number of steps (the contract of ppu-run, docs/rec.md)
       (defun ,run (cpu stop max)
         (declare (type mips cpu) (type (unsigned-byte 32) stop max))
         (let ((n 0))
           (declare (type (unsigned-byte 32) n))
           (loop
             (when (or (= (mips-pc cpu) stop) (/= (mips-exc cpu) 0) (>= n max)) (return n))
             (,step cpu)
             (setq n (+ n 1))))))))

(defmacro define-mips-cpus ()
  `(progn ,@(mapcar (lambda (m) `(define-mips-cpu ,m)) (mips-models))))

(define-mips-cpus)

(defun mips-reset (cpu pc)
  "start CPU at PC: npc and nnpc follow it, nothing pending"
  (declare (type mips cpu) (type (unsigned-byte 32) pc))
  (setf (mips-pc cpu) pc
        (mips-npc cpu) (wrap 32 (+ pc 4))
        (mips-nnpc cpu) (wrap 32 (+ pc 8))
        (mips-bd cpu) 0 (mips-jmp cpu) 0 (mips-ldr cpu) 0 (mips-exc cpu) 0
        (mips-lfr cpu) 0 (mips-bt cpu) 0))
