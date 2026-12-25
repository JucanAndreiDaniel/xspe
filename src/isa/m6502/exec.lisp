;;;; exec.lisp - the 6502 family as a guest: per model, the executor, decoder, step, reset and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every DEFOP. For each model M of the build DEFINE-M6502-CPUS
;;;; defines
;;;;
;;;;   (M-execute cpu insn)  run the instruction word INSN (a decision tree
;;;;                         over M's opcodes; the word is the opcode and the
;;;;                         bytes after it, little-endian)
;;;;   (M-decode insn)       its instruction's index in M, or -1
;;;;   (M-length opcode)     the bytes of OPCODE's instruction (defop.lisp)
;;;;   (M-step cpu)          one instruction, one interrupt sequence, the
;;;;                         reset sequence, or one cycle of a halted CPU
;;;;   (M-reset cpu)         the reset sequence
;;;;   (M-run cpu stop max)  steps until pc = STOP, an exception, or MAX
;;;;                         steps -> the steps run
;;;;
;;;; A step ([64DOC] "Instruction timing", "Interrupts"):
;;;;   - RESET asserted (rst): the reset sequence. A halted CPU (WAI, STP, an
;;;;     NMOS JAM) makes one cycle, until an interrupt line (WAI) or RESET
;;;;     frees it.
;;;;   - The poll latched before the last cycle of the previous instruction
;;;;     (ipoll, cycle.lisp TICK) says an interrupt is wanted: the interrupt
;;;;     sequence (seven cycles, as BRK's with B = 0, the instruction at pc
;;;;     not run).
;;;;   - Otherwise cycle 1 reads the opcode at pc; the step takes the bytes
;;;;     after it into the instruction word without a cycle (the
;;;;     instruction's own FETCH cycles read them on the bus: cycle.lisp), sets
;;;;     npc past the instruction and runs it; a taken branch or a jump wrote
;;;;     npc; pc <- npc.
;;;; An exception (:illegal: no model leaves an opcode undefined, so only a
;;;; description that refuses one) is left in exc with pc at the
;;;; instruction.
;;;;
;;;; The instruction word is read ahead from the memory (M6502-PEEK) and
;;;; not through the bus's read cycles, which the instruction makes itself;
;;;; the word's read is PEEK, the machine's side-effect-free read (bus.lisp).
;;;; Its opcode picks the instruction; on a machine's bus the operand bytes
;;;; are the ones its fetch cycles read (defop.lisp M6502-FETCH-FIELDS), so
;;;; one that changed between the two counts as the bus gave it.

(in-package :isa.m6502)

(defun m6502-illegal (cpu insn)
  (declare (type m6502 cpu) (ignore insn))
  (with-isa (m6502) (raise :illegal)))

;; the byte at logical address A as code: no cycle, no side effect
(defmacro m6502-peek (a)
  (let ((g (gensym "A")))
    `(feature-case
       (:c816 (let ((,g (pbr-addr ,a)))
                ,(if *m6502-bus*
                     `(m6502-bus-peek8 ,g)
                     `(mem 8 ,g))))
       (t (let ((,g (wrap 16 ,a)))
            (port-read ,g ,(if *m6502-bus*
                               `(m6502-bus-peek8 (bus-address ,g))
                               `(mem 8 (bus-address ,g)))))))))

;; the reset sequence [64DOC] "RESET": two reads at pc, three stack reads as
;; S counts down (the pushes of an interrupt, with no write), I set, the
;; 65C02's D cleared [W65C02S] 3.x, the vector read; on the 65C816 [W65C816S]
;; emulation mode is entered (E=1, M=1, X=1, D=0, DBR=PBR=0, SH=1)
(defmacro reset-sequence ()
  `(feature-case
     (:c816
      (c816-rd (pbr-addr (insn-pc)))
      (c816-io)
      (dotimes (k 3)
        (c816-rd (logior #x0100 (wrap 8 (reg s))))
        (set-reg s (logior #x0100 (wrap 8 (- (reg s) 1)))))
      (setf (m6502-e cpu) 1)
      (set-reg p (logand (logior (reg p) #x34) #xF7))
      (set-reg dp 0)
      (set-reg dbr 0)
      (set-reg pbr 0)
      (c816-fix-regs)
      (let* ((lo (c816-rd +c816-vec-rst-e+)) (hi (c816-rd (+ +c816-vec-rst-e+ 1))))
        (setf (m6502-pc cpu) (logior lo (ash hi 8))
              (m6502-npc cpu) (logior lo (ash hi 8))
              (m6502-halt cpu) +halt-run+
              (m6502-rst cpu) 0
              (m6502-abort cpu) 0
              (m6502-exc cpu) 0)))
     (t
      (bus-rd (insn-pc))
      (bus-rd (insn-pc))
      (dotimes (k 3)
        (stack-rd)
        (set-reg s (wrap 8 (- (reg s) 1))))
      (set-reg-field p i 1)
      (feature-case (:cmos (set-reg-field p d 0)))
      (feature-case
        (:huc6280
         (set-reg-field p tf 0)
         (setf (m6502-spd cpu) 0
               (aref (m6502-mpr cpu) 0) #xFF
               (aref (m6502-mpr cpu) 1) #xF8
               (aref (m6502-mpr cpu) 7) #x00)))
      (let* ((rvec (feature-case (:huc6280 #xFFFE) (t +vector-reset+)))
             (lo (bus-rd rvec)) (hi (bus-rd (+ rvec 1))))
        (setf (m6502-pc cpu) (logior lo (ash hi 8))
              (m6502-npc cpu) (logior lo (ash hi 8))
              (m6502-halt cpu) +halt-run+
              (m6502-rst cpu) 0
              (m6502-abort cpu) 0
              (m6502-exc cpu) 0)))))

(defmacro c816-hw-interrupt ()
  `(progn
     (c816-rd (pbr-addr (insn-pc)))
     (c816-io)
     (if (emu-p)
         (progn
           (c816-push-old (ash (insn-pc) -8))
           (c816-push-old (wrap 8 (insn-pc)))
           (let ((vec (if (/= (m6502-nmi cpu) 0)
                          (progn (setf (m6502-nmi cpu) 0) +c816-vec-nmi-e+)
                          +c816-vec-irq-e+)))
             (c816-push-old (logand (logior (reg p) #x20) #xEF))
             (set-reg-fields p i 1 d 0)
             (set-reg pbr 0)
             (let* ((lo (c816-rd vec)) (hi (c816-rd (+ vec 1))))
               (branch-to (logior lo (ash hi 8))))))
         (progn
           (c816-push-old (reg pbr))
           (c816-push-old (ash (insn-pc) -8))
           (c816-push-old (wrap 8 (insn-pc)))
           (let ((vec (if (/= (m6502-nmi cpu) 0)
                          (progn (setf (m6502-nmi cpu) 0) +c816-vec-nmi-n+)
                          +c816-vec-irq-n+)))
             (c816-push-old (reg p))
             (set-reg-fields p i 1 d 0)
             (set-reg pbr 0)
             (let* ((lo (c816-rd vec)) (hi (c816-rd (+ vec 1))))
               (branch-to (logior lo (ash hi 8)))))))
     (set-reg ipoll 0)))

(defmacro c816-abort-interrupt ()
  "W65C816S ABORTB hardware interrupt sequence ([W65C816S]): pushes PC of aborted insn, enters #xFFE8 (native) or #xFFF8 (emu)."
  `(progn
     (setf (m6502-abort cpu) 0
           (m6502-halt cpu) +halt-run+)
     (c816-rd (pbr-addr (insn-pc)))
     (c816-io)
     (if (emu-p)
         (progn
           (c816-push-old (ash (insn-pc) -8))
           (c816-push-old (wrap 8 (insn-pc)))
           (c816-push-old (logand (logior (reg p) #x20) #xEF))
           (set-reg-fields p i 1 d 0)
           (set-reg pbr 0)
           (let* ((lo (c816-rd +c816-vec-abort-e+)) (hi (c816-rd (+ +c816-vec-abort-e+ 1))))
             (branch-to (logior lo (ash hi 8)))))
         (progn
           (c816-push-old (reg pbr))
           (c816-push-old (ash (insn-pc) -8))
           (c816-push-old (wrap 8 (insn-pc)))
           (c816-push-old (reg p))
           (set-reg-fields p i 1 d 0)
           (set-reg pbr 0)
           (let* ((lo (c816-rd +c816-vec-abort-n+)) (hi (c816-rd (+ +c816-vec-abort-n+ 1))))
             (branch-to (logior lo (ash hi 8))))))
     (set-reg ipoll 0)))

;; a halted CPU's cycle: a jammed NMOS CPU reads $FFFF [SST65X02]; WAI and
;; STP stop the clock's work (an internal cycle)
(defmacro halt-cycle ()
  `(if (= (m6502-halt cpu) +halt-jam+) (progn (bus-rd #xFFFF) nil) (io)))

;; WAI ends when IRQ, NMI, or 65C816 ABORT is asserted, whatever I holds [W65C02S] 7.x / [W65C816S]
(defmacro halt-released ()
  `(and (= (m6502-halt cpu) +halt-wai+)
        (or (/= (m6502-irq cpu) 0) (/= (m6502-nmi cpu) 0)
            (feature-case (:c816 (/= (m6502-abort cpu) 0)) (t nil)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun m6502-sym (m suffix)
    (intern (concatenate 'string (symbol-name m) "-" suffix) :isa.m6502))

  (defun m6502-cpu-forms (m)
    (let ((isa (m6502-model-isa m))
          (lengths (let ((h nil))
                     (dolist (o (m6502-model-opcodes m) h)
                       (let* ((l (m6502-mode-length (m6502-op-mode o))) (c (assoc l h)))
                         (if c (push (m6502-op-opcode o) (cdr c)) (push (list l (m6502-op-opcode o)) h)))))))
      `((define-executor ,(m6502-sym isa "EXECUTE") ,isa :illegal m6502-illegal)
        (define-decoder ,(m6502-sym isa "DECODE") ,isa)
        (defun ,(m6502-sym isa "LENGTH") (op)
          (declare (type (unsigned-byte 8) op))
          (case op
            ,@(mapcar (lambda (c) `(,(sort (copy-list (cdr c)) #'<) ,(car c))) (sort (copy-list lengths) #'< :key #'car))
            (otherwise 1)))
        (defun ,(m6502-sym isa "RESET") (cpu)
          (declare (type m6502 cpu))
          (with-isa (,isa) (reset-sequence)))
        (defun ,(m6502-sym isa "STEP") (cpu)
          (declare (type m6502 cpu))
          (with-isa (,isa)
            (cond
              ((/= (m6502-rst cpu) 0) (reset-sequence))
              ((and (/= (m6502-halt cpu) +halt-run+) (not (halt-released))) (halt-cycle))
              (t
               (setf (m6502-halt cpu) +halt-run+)
               ,@(if (m6502-model-has m :c816)
                     `((when (emu-p)
                         (set-reg s (logior #x0100 (wrap 8 (reg s)))))
                       (cond
                         ((/= (m6502-abort cpu) 0)
                          (c816-abort-interrupt)
                          (step-end))
                         ((/= (reg ipoll) 0)
                          (c816-hw-interrupt)
                          (step-end))
                         (t
                          (let* ((op (c816-rd (pbr-addr (insn-pc))))
                                 (insn (logior op
                                               (ash (m6502-peek (+ (insn-pc) 1)) 8)
                                               (ash (m6502-peek (+ (insn-pc) 2)) 16)
                                               (ash (m6502-peek (+ (insn-pc) 3)) 24)))
                                 (len (case op
                                        ((#x09 #x29 #x49 #x69 #x89 #xA9 #xC9 #xE9) (if (m8-p) 2 3))
                                        ((#xA0 #xA2 #xC0 #xE0) (if (x8-p) 2 3))
                                        (otherwise (,(m6502-sym isa "LENGTH") op)))))
                            (step-begin len)
                            (,(m6502-sym isa "EXECUTE") cpu insn)
                            (when (= (m6502-exc cpu) 0)
                              (step-end))))))
                     `((if (/= (reg ipoll) 0)
                           (progn
                             (bus-rd (insn-pc))
                             (bus-rd (insn-pc))
                             (interrupt-sequence (insn-pc) 0)
                             (step-end))
                           (let* ((op (bus-rd (insn-pc)))
                                  (insn (logior op
                                                ,@(loop for k from 1 below (floor (m6502-model-prop m :insn-bits) 8)
                                                        collect `(ash (m6502-peek (+ (insn-pc) ,k)) ,(* 8 k))))))
                             (step-begin (,(m6502-sym isa "LENGTH") op))
                             (,(m6502-sym isa "EXECUTE") cpu insn)
                             (when (= (m6502-exc cpu) 0)
                               (step-end))))))))
            nil))
        (defun ,(m6502-sym isa "RUN") (cpu stop max)
          (declare (type m6502 cpu) (type (unsigned-byte 16) stop) (type (unsigned-byte 32) max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (m6502-pc cpu) stop) (/= (m6502-exc cpu) 0) (>= n max)) (return n))
              (,(m6502-sym isa "STEP") cpu)
              (setq n (+ n 1)))))))))

(defmacro define-m6502-cpus ()
  `(progn ,@(loop for m in (m6502-models) append (m6502-cpu-forms m))))

(define-m6502-cpus)

(defun m6502-init-cpu (cpu)
  "clear CPU registers, flags and control lines to cold-boot defaults (S=#xFD, P=#x34, RDY=1)"
  (declare (type m6502 cpu))
  (setf (aref (m6502-r cpu) +ra+) 0 (aref (m6502-r cpu) +rx+) 0 (aref (m6502-r cpu) +ry+) 0
        (m6502-s cpu) #xFD (m6502-p cpu) #x34
        (m6502-cyc cpu) 0 (m6502-irq cpu) 0 (m6502-nmi cpu) 0
        (m6502-rst cpu) 0 (m6502-abort cpu) 0 (m6502-rdy cpu) 1 (m6502-held cpu) 0
        (m6502-ipoll cpu) 0 (m6502-halt cpu) +halt-run+ (m6502-exc cpu) 0)
  nil)

(defun m6502-report-stop (cpu)
  "log why CPU stopped on a non-zero M6502-EXC"
  (declare (type m6502 cpu))
  (host-write-string "run: the 6502 stopped at $")
  (host-write-hex (m6502-pc cpu) 4)
  (host-write-string ": illegal opcode")
  (host-newline)
  nil)

(defmacro m6502-step-or-fault (cpu step-form stop-var &key (report t))
  "execute STEP-FORM on CPU; if M6502-EXC is non-zero, optionally log why, set STOP-VAR to 2,
   and (return) from the enclosing loop."
  `(progn
     ,step-form
     (when (/= (m6502-exc ,cpu) 0)
       ,@(when report `((m6502-report-stop ,cpu)))
       (setq ,stop-var 2)
       (return))))
