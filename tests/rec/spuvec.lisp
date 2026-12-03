;; 128-bit operands and a declared space in recompiled code (src/rec/vec.lisp,
;; space.lisp, gen.lisp), on the SPU: every instruction isel covers on the
;; x86-64 table (isel_spux86) is emitted from its plan as a block of its own
;; and run from a random state, against the interpreter's step from the same
;; state: all 128 registers, pc, the FPSCR and the local store must come out
;; alike. Lowered to C the blocks are real x86-64 code; a Lisp runs the
;; reference (the interpreter), so "same" there says nothing of the code.
;;
;; The store spuglue.lisp writes on stqd's word checks the space's emitter:
;; the bytes land, the write hook hears the address and the size, and a hook
;; that answers true leaves the block before the next instruction.
(in-package :rec)

;; the write hook, as a recompiler redefines it: it keeps what it heard, and
;; says code was written when the store is at or above *code-from*
(declaim (type u32 *heard-addr* *heard-bytes* *heard* *code-from*))
(defparameter *heard-addr* 0)
(defparameter *heard-bytes* 0)
(defparameter *heard* 0)
(defparameter *code-from* #x40000)
(defun isa.spu::spu-mem-wrote (cpu addr nbytes)
  (declare (type spu cpu) (type u32 addr nbytes) (ignore cpu))
  (setq *heard-addr* addr *heard-bytes* nbytes *heard* (+ *heard* 1))
  (>= addr *code-from*))

;; a block of SPU code: uint32_t (*)(spu *cpu, uint8_t *mem). The reference
;; runs the interpreter over the words the block was made from.
(declaim (type (simple-array u32 (8)) *block*) (type u32 *block-n*))
(defparameter *block* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *block-n* 0)

(defhost host-code-run ((entry u32) (cpu spu)) u32
  (declare (ignore entry))
  (let ((n 0))
    (loop
      (when (>= n *block-n*) (return n))
      (let ((heard *heard*))
        (spu-step cpu)
        (setq n (+ n 1))
        (when (and (/= heard *heard*) (>= *heard-addr* *code-from*)) (return n))))))

(defconstant +org+ #x100)

(define-entry spu-step-one "spu_step_one" (cpu insn)
  ;; the interpreter for one instruction, called from a block: true when the
  ;; block must be left (the instruction went elsewhere than the next one)
  (declare (type spu cpu) (type u32 insn) (ignore insn))
  (let ((pc (spu-pc cpu)))
    (spu-step cpu)
    (/= (spu-pc cpu) (logand (+ pc 4) #x3FFFC))))

(defun run-block (cpu)
  "translate *block*'s words as one block at +org+, its hot registers in
   XMM aliases and an instruction with no native code through the
   interpreter, and run it on CPU -> the instructions it says it ran"
  (declare (type spu cpu))
  (rec-begin)
  (setq *rec-temps-max* 0)
  (dotimes (i *block-n*)
    (setq *rec-insn-pc* (+ +org+ (* 4 i)))
    (rec-native (aref *block* i) nil))
  (rec-choose-hot)
  (let ((entry (rec-emit-prologue)))
    (dotimes (i *block-n*)
      (rec-begin-insn)
      (setq *rec-insn-pc* (+ +org+ (* 4 i)) *rec-insn-index* i)
      (unless (rec-native (aref *block* i) t)
        (rec-emit-fallback (+ +org+ (* 4 i)) i (aref *block* i) (entry-address spu-step-one))))
    (rec-emit-end (+ +org+ (* 4 *block-n*)) *block-n*)
    (host-code-run (+ (host-code-commit *rec-code* *rec-pos*) entry) cpu)))

;;; ---- states ---------------------------------------------------------------------------

(defparameter *a* (make-spu))
(defparameter *b* (make-spu))

(defun mix (x)
  (declare (type u64 x))
  (let ((z (wrap 64 (* (logxor x (ash x -29)) #xBF58476D1CE4E5B9))))
    (declare (type u64 z))
    (logxor z (ash z -32))))

(defun init (cpu seed)
  "a state every run of SEED starts from: registers, the FPSCR, a window of
   the local store, pc at +org+ with *block*'s words there"
  (declare (type spu cpu) (type u32 seed))
  (dotimes (i 128)
    (setf (aref (spu-gpr cpu) i)
          (logior (ash (mix (+ (* seed 1000) (* 2 i))) 64) (mix (+ (* seed 1000) (* 2 i) 1)))))
  (dotimes (i 4096) (setf (aref (spu-ls cpu) i) (ldb (byte 8 0) (mix (+ seed i)))))
  (dotimes (i *block-n*)
    (dotimes (b 4)
      (setf (aref (spu-ls cpu) (+ +org+ (* 4 i) b)) (ldb (byte 8 (* 8 (- 3 b))) (aref *block* i)))))
  (setf (spu-fpscr cpu) 0 (spu-pc cpu) +org+ (spu-npc cpu) 0 (spu-status cpu) isa.spu::+spu-running+)
  nil)

(defun same-p ()
  "are *a* and *b* alike where an instruction may write?"
  (let ((ok t))
    (dotimes (i 128) (unless (= (aref (spu-gpr *a*) i) (aref (spu-gpr *b*) i)) (setq ok nil)))
    (dotimes (i 4096) (unless (= (aref (spu-ls *a*) i) (aref (spu-ls *b*) i)) (setq ok nil)))
    (and ok (= (spu-pc *a*) (spu-pc *b*)) (= (spu-fpscr *a*) (spu-fpscr *b*))
         (= (spu-status *a*) (spu-status *b*)))))

(declaim (type u32 *fails*))
(defparameter *fails* 0)

(defun check (insn seed)
  "INSN from state SEED, interpreted on *a* and recompiled on *b* -> alike?"
  (declare (type u32 insn seed))
  (setf (aref *block* 0) insn)
  (setq *block-n* 1)
  (init *a* seed)
  (init *b* seed)
  (spu-step *a*)
  (and (= (run-block *b*) 1) (same-p)))

;;; ---- every covered instruction ----------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *seed* 20261203)
  (defun lcg (n)
    (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
    (mod (ash *seed* -24) n))
  (defun word (name k)
    "the K-th sample word of instruction NAME: random fields; in the third
     sample every register field is one register"
    (let ((insn (find-insn 'spu name)) (r (lcg 128)))
      (apply #'isa-encode 'spu name
             (loop for (f pos width) in (insn-fields insn)
                   append (list (intern (symbol-name f) :keyword)
                                (if (and (= k 2) (member f (isel:guest-register-fields insn)))
                                    r
                                    (lcg (ash 1 width)))))))))

(defmacro check-covered ()
  `(progn
     ,@(loop for x in (remove 'isa.spu::stqd *tilings* :key #'car)
             collect `(let ((ok 0))
                        (declare (type u32 ok))
                        ,@(loop for k below 3
                                collect `(when (check ,(word (car x) k) ,(+ 1 (lcg 1000))) (setq ok (+ ok 1))))
                        (host-write-string ,(format nil "~(~A~): " (car x)))
                        (host-write-dec ok)
                        (host-write-string (if (= ok 3) " of 3 same" " of 3 same: DIFFERENT"))
                        (host-newline)
                        (unless (= ok 3) (setq *fails* (+ *fails* 1)))))))

(defmacro check-mutants ()
  "one instruction recompiled, another interpreted: they must not come out alike"
  `(progn
     ,@(loop for (x y) in '((isa.spu::a isa.spu::sf) (isa.spu::ah isa.spu::a) (isa.spu::and isa.spu::or)
                            (isa.spu::ai isa.spu::sfi) (isa.spu::il isa.spu::ilh) (isa.spu::brz isa.spu::brnz))
             collect (let* ((fields (list :rt 3 :ra 4 :rb 5 :i10 7 :i16 #x1234))
                            (wx (apply #'isa-encode 'spu x fields)) (wy (apply #'isa-encode 'spu y fields)))
                       `(progn
                          (setf (aref *block* 0) ,wy)
                          (setq *block-n* 1)
                          (init *a* 5)
                          (spu-step *a*)
                          (setf (aref *block* 0) ,wx)
                          (init *b* 5)
                          (run-block *b*)
                          ;; the word at pc differs by construction: put *a*'s in *b* before comparing
                          (dotimes (b 4) (setf (aref (spu-ls *b*) (+ +org+ b)) (aref (spu-ls *a*) (+ +org+ b))))
                          (let ((alike (same-p)))
                            (host-write-string ,(format nil "~(~A~) recompiled against ~(~A~) interpreted: " x y))
                            (host-write-string (if alike "same: THE TEST SEES NOTHING" "differs"))
                            (host-newline)
                            (when alike (setq *fails* (+ *fails* 1)))))))))

;;; ---- the space's store and its write hook --------------------------------------------------

(defun stored-p (cpu addr rt)
  "are the 16 bytes at ADDR of CPU's local store register RT's, least significant first?"
  (declare (type spu cpu) (type u32 addr) (type u8 rt))
  (let ((ok t))
    (dotimes (i 16)
      (unless (= (aref (spu-ls cpu) (+ addr i)) (ldb (byte 8 (* 8 i)) (aref (spu-gpr cpu) rt)))
        (setq ok nil)))
    ok))

(defmacro spu-word (name &rest fields)
  "the instruction word, encoded when the test is built"
  (apply #'isa-encode 'spu (intern (symbol-name name) :isa.spu) fields))

(defun check-store (addr code-from)
  "a block of the store (rt 5, at ADDR in ra 6's preferred word, low bits
   set to be masked off) and then ai r7,r7,1, with code from CODE-FROM on"
  (declare (type u32 addr code-from))
  (setf (aref *block* 0) (spu-word stqd :rt 5 :ra 6 :i10 0)
        (aref *block* 1) (spu-word ai :rt 7 :ra 7 :i10 1))
  (setq *block-n* 2 *code-from* code-from *heard* 0 *heard-addr* 0 *heard-bytes* 0)
  (init *b* 9)
  (setf (aref (spu-gpr *b*) 6) (ash (logior addr 5) 96))
  (let* ((r7 (aref (spu-gpr *b*) 7)) (ran (run-block *b*)) (left (>= addr code-from)))
    (host-write-string "store at ") (host-write-hex addr 5)
    (host-write-string (if left ", code there: " ", no code there: "))
    (host-write-string (if (stored-p *b* addr 5) "16 bytes stored" "BYTES NOT STORED"))
    (host-write-string ", hook heard ") (host-write-dec *heard*)
    (host-write-string " (") (host-write-hex *heard-addr* 5) (host-write-string ", ") (host-write-dec *heard-bytes*)
    (host-write-string "), ran ") (host-write-dec ran)
    (host-write-string ", pc ") (host-write-hex (spu-pc *b*) 5)
    (host-write-string (if (= (aref (spu-gpr *b*) 7) r7) ", next not run" ", next run"))
    (host-newline)
    (unless (and (stored-p *b* addr 5) (= *heard* 1) (= *heard-addr* addr) (= *heard-bytes* 16)
                 (= ran (if left 1 2)) (= (spu-pc *b*) (+ +org+ (* 4 ran)))
                 (if left (= (aref (spu-gpr *b*) 7) r7) (/= (aref (spu-gpr *b*) 7) r7)))
      (setq *fails* (+ *fails* 1)))))

;;; ---- hot registers in XMM aliases across a block ---------------------------------------------

(defmacro set-block (&rest words)
  `(progn ,@(loop for w in words for i from 0 collect `(setf (aref *block* ,i) ,w))
          (setq *block-n* ,(length words))))

(defun say-block (what steps ran ok)
  (declare (type u32 steps ran))
  (host-write-string what) (host-write-string ": ran ") (host-write-dec ran)
  (host-write-string " of ") (host-write-dec steps)
  (host-write-string (if ok ", same" ", DIFFERENT"))
  (host-newline)
  (unless ok (setq *fails* (+ *fails* 1))))

(defun check-block (what steps)
  "*block* from state 13, interpreted STEPS instructions on *a* and
   recompiled on *b*: alike, and STEPS run?"
  (declare (type u32 steps))
  (init *a* 13)
  (init *b* 13)
  (dotimes (i steps) (spu-step *a*))
  (let ((ran (run-block *b*)))
    (say-block what steps ran (and (= ran steps) (same-p) (= (spu-npc *a*) (spu-npc *b*))))))

(defun check-aliases ()
  "blocks whose registers are hot (used twice at least: held in XMM
   aliases), at each place the state must be exact: the block's end, a call
   of the interpreter (mpy has no plan) with a hot register read and
   another written by it, and a store whose hook says code was written"
  (setq *code-from* #x40000)
  (set-block (spu-word ai :rt 7 :ra 7 :i10 1) (spu-word ai :rt 7 :ra 7 :i10 2)
             (spu-word a :rt 8 :ra 7 :rb 7) (spu-word sf :rt 9 :ra 8 :rb 7))
  (check-block "hot registers to the block's end" 4)
  (set-block (spu-word ai :rt 7 :ra 7 :i10 1) (spu-word ai :rt 7 :ra 7 :i10 2)
             (spu-word mpy :rt 9 :ra 7 :rb 7) (spu-word a :rt 10 :ra 9 :rb 7) (spu-word a :rt 10 :ra 10 :rb 9))
  (check-block "hot registers around an interpreter call" 5)
  (set-block (spu-word ai :rt 7 :ra 7 :i10 1) (spu-word a :rt 7 :ra 7 :rb 7) (spu-word a :rt 7 :ra 7 :rb 7))
  (check-block "one register read and written in place" 3)
  ;; the store written for the test is no instruction of the interpreter's:
  ;; *a* runs the two before it, and the registers are compared
  (set-block (spu-word ai :rt 5 :ra 5 :i10 1) (spu-word ai :rt 5 :ra 5 :i10 3)
             (spu-word stqd :rt 5 :ra 6 :i10 0) (spu-word ai :rt 5 :ra 5 :i10 1))
  (setq *code-from* #x800)
  (init *a* 13)
  (init *b* 13)
  (setf (aref (spu-gpr *a*) 6) (ash #x900 96) (aref (spu-gpr *b*) 6) (ash #x900 96))
  (spu-step *a*)
  (spu-step *a*)
  (let ((ran (run-block *b*)) (same t))
    (dotimes (i 128) (unless (= (aref (spu-gpr *a*) i) (aref (spu-gpr *b*) i)) (setq same nil)))
    (say-block "a hot register written before a store that leaves the block" 3 ran
               (and (= ran 3) same (stored-p *b* #x900 5) (= (spu-pc *b*) (+ +org+ 12)))))
  (setq *code-from* #x40000))

(defmacro check-pairs ()
  "each covered instruction that writes no npc, twice in one block: its
   registers are then hot, read and written through their aliases"
  `(progn
     ,@(loop for x in (remove 'isa.spu::stqd *tilings* :key #'car)
             unless (some (lambda (w) (eq (car (car w)) :slot)) (third (second x)))
               collect (let ((w (apply #'isa-encode 'spu (car x)
                                       '(:rt 3 :ra 4 :rb 3 :rc 5 :i7 5 :i8 9 :i10 7 :i16 #x1234 :i18 #x2345))))
                         `(progn (set-block ,w ,w)
                                 (init *a* 17) (init *b* 17)
                                 (spu-step *a*) (spu-step *a*)
                                 (unless (and (= (run-block *b*) 2) (same-p))
                                   (host-write-string ,(format nil "~(~A~) twice in a block: DIFFERENT" (car x)))
                                   (host-newline)
                                   (setq *fails* (+ *fails* 1))))))
     (host-write-string "each instruction twice in a block, through the aliases: checked")
     (host-newline)))

;;; ---- the block's end: pc and npc at their width ------------------------------------------

(defun check-end-width ()
  "a block of ai r7,r7,1 from an FPSCR whose every byte is set: the end
   stores pc and npc (32 bits each on the SPU) and leaves the FPSCR after
   them as the interpreter does"
  (setf (aref *block* 0) (spu-word ai :rt 7 :ra 7 :i10 1))
  (setq *block-n* 1)
  (init *a* 11)
  (init *b* 11)
  (let ((ones (logior (ash #xFFFFFFFFFFFFFFFF 64) #xFFFFFFFFFFFFFFFF)))
    (setf (spu-fpscr *a*) ones (spu-fpscr *b*) ones))
  (spu-step *a*)
  (let ((ran (run-block *b*)))
    (host-write-string "block end, FPSCR all ones: ran ") (host-write-dec ran)
    (host-write-string ", pc ") (host-write-hex (spu-pc *b*) 5)
    (host-write-string ", npc ") (host-write-hex (spu-npc *b*) 5)
    (host-write-string ", FPSCR low word ") (host-write-hex (ldb (byte 32 0) (spu-fpscr *b*)) 8)
    (host-write-string (if (and (= ran 1) (same-p) (= (spu-npc *a*) (spu-npc *b*))) ", same" ", DIFFERENT"))
    (host-newline)
    (unless (and (= ran 1) (same-p) (= (spu-npc *a*) (spu-npc *b*))) (setq *fails* (+ *fails* 1)))))

(define-entry main "main" ()
  (host-code-reset)
  (check-covered)
  (check-mutants)
  (check-store #x800 #x40000)
  (check-store #x800 #x800)
  (check-store #xC40 #x800)
  (check-end-width)
  (check-aliases)
  (check-pairs)
  (host-write-string "failures: ") (host-write-dec *fails*) (host-newline)
  0)
#-ctil (main)
