;;;; flow.lisp - control flow: pc, the next pc, delay slots, links, in one model for every ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 4. Every ISA has the instruction executing (pc) and
;;;; the next one (npc); an ISA with a branch delay slot also the one after
;;;; (nnpc). A step sets the fall-through, runs the instruction, and with no
;;;; exception pending moves the chain forward. The ISA declares where they
;;;; live and its parameters once,
;;;;
;;;;   (defcontrol mips :pc (mips-pc cpu) :npc (mips-npc cpu) :nnpc (mips-nnpc cpu)
;;;;     :taken (mips-jmp cpu) :delay 1 :addr-width 32 :insn-bytes 4 :rel-base :next
;;;;     :load-delay (:reg (mips-ldr cpu) :value (mips-ldv cpu) :when (model-has :load-delay)))
;;;;
;;;; and the bodies say
;;;;
;;;;   (insn-pc)                the instruction's address
;;;;   (branch-to target)       the next instruction (delay 0) or the one after the
;;;;                            delay slot (delay 1) is at TARGET, wrapped to the
;;;;                            address width (aligned down with :align)
;;;;   (pc-rel offset)          a relative target: pc (:rel-base :pc), the delay
;;;;                            slot's address as pc + insn-bytes (:next), or
;;;;                            the next instruction's address npc (:npc) plus
;;;;                            OFFSET
;;;;   (link-address)           the return address, past the delay slot: from
;;;;                            pc, or from npc with :rel-base :npc
;;;;
;;;; :next and :npc differ only for a branch in another branch's delay slot,
;;;; whose next instruction is the first branch's target: a CPU that forms
;;;; its targets and links from the next instruction's address (the VR4300,
;;;; src/isa/mips) declares :npc. :rel-base may be a model form that
;;;; expands to the keyword (STATIC-VALUE), for an ISA whose models differ.
;;;;   (nullify)                a branch-likely not taken: its delay slot is skipped
;;;;   (branch-now target)      in an ISA with a delay slot, a branch that has
;;;;                            none (SuperH's BT and BF): the next instruction
;;;;                            is at TARGET; in an ISA without one, branch-to
;;;;   (set-reg-load f n v)     a load into a register, through the load delay slot
;;;;                            where one is in effect
;;;;   (end-block)              ends a translation block (nothing at run time)
;;;;   (step-begin) (step-end)  the step's fall-through and its move forward

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *controls* (make-hash-table :test 'eq) "state type -> its control plist")

  (defun find-control (key &optional (errorp t))
    (or (gethash (isa-key key) *controls*)
        (and errorp (error "no control flow is declared for ~S (DEFCONTROL)" key))))

  (defun env-control (env form)
    (find-control (isa-in-scope env form)))

  (defun control-place (c key form)
    (or (getf c key) (error "~S: the ISA declares no ~S (DEFCONTROL)" form key))))

(defmacro defcontrol (state &rest props &key pc npc nnpc taken (delay 0) load-delay
                                             (addr-width 64) storage align (insn-bytes 4) (rel-base :pc))
  "declare the ISA's control flow (see the header): the places of PC, NPC and
   NNPC (with a delay slot), TAKEN (1 when a branch was taken), DELAY (0 or 1),
   LOAD-DELAY (:reg place :value place :when test), ADDR-WIDTH, STORAGE (the
   places' width in the state when wider than ADDR-WIDTH), ALIGN,
   INSN-BYTES, REL-BASE (:pc, :next or :npc, or a model form giving one)"
  (declare (ignore props))
  (unless (member delay '(0 1)) (error "DEFCONTROL ~S: :delay is 0 or 1" state))
  (when (and (= delay 1) (null nnpc)) (error "DEFCONTROL ~S: a delay slot needs :nnpc" state))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',state *controls*)
           '(:pc ,pc :npc ,npc :nnpc ,nnpc :taken ,taken :delay ,delay :load-delay ,load-delay
             :addr-width ,addr-width :storage ,storage :align ,align :insn-bytes ,insn-bytes :rel-base ,rel-base))
     ',state))

(defmacro insn-pc (&environment env)
  (control-place (env-control env '(insn-pc)) :pc '(insn-pc)))

(defmacro branch-to (target &environment env)
  (let* ((c (env-control env `(branch-to ,target)))
         (aw (getf c :addr-width))
         (to (if (getf c :align)
                 `(wrap ,aw (logandc2 ,target ,(1- (getf c :align))))
                 `(wrap ,aw ,target))))
    (if (= (getf c :delay) 0)
        `(progn (setf ,(getf c :npc) ,to) nil)
        `(progn (setf ,(getf c :nnpc) ,to
                      ,@(when (getf c :taken) (list (getf c :taken) 1)))
                nil))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun control-rel-base (c env)
    "the :rel-base of control plist C in ENV: a keyword, or a model form giving one"
    (let ((b (getf c :rel-base)))
      (if (consp b) (static-value b env) b))))

(defmacro pc-rel (offset &environment env)
  (let ((c (env-control env `(pc-rel ,offset))))
    (ecase (control-rel-base c env)
      (:pc `(+ ,(getf c :pc) ,offset))
      (:next `(+ ,(getf c :pc) ,(getf c :insn-bytes) ,offset))
      (:npc `(+ ,(control-place c :npc '(pc-rel)) ,offset)))))

(defmacro link-address (&environment env)
  (let ((c (env-control env '(link-address))))
    (cond ((eq (getf c :insn-bytes) :variable)
           (getf c :npc))      ; variable length: the step set npc to the next instruction
          ((eq (control-rel-base c env) :npc)
           `(+ ,(getf c :npc) ,(* (getf c :insn-bytes) (getf c :delay))))
          (t `(+ ,(getf c :pc) ,(* (getf c :insn-bytes) (1+ (getf c :delay))))))))

(defmacro nullify (&environment env)
  (let ((c (env-control env '(nullify))))
    (unless (= (getf c :delay) 1) (error "(nullify) in an ISA without delay slots"))
    `(progn (setf ,(getf c :npc) ,(getf c :nnpc)
                  ,(getf c :nnpc) (wrap ,(getf c :addr-width) (+ ,(getf c :nnpc) ,(getf c :insn-bytes))))
            nil)))

(defmacro branch-now (target &environment env)
  (let* ((c (env-control env `(branch-now ,target)))
         (aw (getf c :addr-width))
         (to (if (getf c :align)
                 `(wrap ,aw (logandc2 ,target ,(1- (getf c :align))))
                 `(wrap ,aw ,target))))
    (if (= (getf c :delay) 0)
        `(progn (setf ,(getf c :npc) ,to) nil)
        (let ((g (gensym "TO")))
          `(let ((,g ,to))
             (setf ,(getf c :npc) ,g
                   ,(getf c :nnpc) (wrap ,aw (+ ,g ,(getf c :insn-bytes))))
             nil)))))

(defmacro set-reg-load (file n v &environment env)
  (let* ((c (env-control env `(set-reg-load ,file)))
         (ld (getf c :load-delay)))
    (if (and ld (static-value (getf ld :when t) env))
        ;; a load into register 0 still makes its access (SET-REG, regs.lisp)
        (let* ((g (if (atom n) n (gensym "N")))
               (x (if (atom v) v (gensym "V")))
               (binds (append (unless (atom n) `((,g ,n))) (unless (atom v) `((,x ,v))))))
          `(,@(if binds `(let ,binds) '(progn))
             (unless (= ,g 0) (setf ,(getf ld :reg) ,g ,(getf ld :value) ,x))
             nil))
        `(set-reg ,file ,n ,v))))

(defmacro end-block () nil)

(defmacro step-begin (&optional length &environment env)
  "the fall-through before an instruction; LENGTH, its decoded length, for an ISA of variable-length
   instructions (:insn-bytes :variable)"
  (let* ((c (env-control env '(step-begin))) (aw (getf c :addr-width))
         (b (if (eq (getf c :insn-bytes) :variable)
                (or length (error "(step-begin) of a variable-length ISA needs the length"))
                (getf c :insn-bytes))))
    (if (= (getf c :delay) 0)
        `(progn (setf ,(getf c :npc) (wrap ,aw (+ ,(getf c :pc) ,b))) nil)
        `(progn (setf ,(getf c :nnpc) (wrap ,aw (+ ,(getf c :npc) ,b))
                      ,@(when (getf c :taken) (list (getf c :taken) 0)))
                nil))))

(defmacro step-end (&environment env)
  (let ((c (env-control env '(step-end))))
    (if (= (getf c :delay) 0)
        `(progn (setf ,(getf c :pc) ,(getf c :npc)) nil)
        `(progn (setf ,(getf c :pc) ,(getf c :npc) ,(getf c :npc) ,(getf c :nnpc)) nil))))
