;; 128-bit operands and a declared space in recompiled code (src/rec/vec.lisp,
;; space.lisp, gen.lisp), on the SPU: every instruction isel covers on the
;; x86-64 table (isel_spux86) is emitted from its plan as a block of its own
;; and run from a random state, against the interpreter's step from the same
;; state: all 128 registers, pc, the FPSCR and the local store must come out
;; alike. Lowered to C the blocks are real x86-64 code; a Lisp runs the
;; reference (the interpreter), so "same" there says nothing of the code.
;;
;; A store through the space (isel's plan for stqd, or the one spuglue.lisp
;; writes while there is none): the bytes land, the write hook hears the
;; address and the size, and a hook that answers true leaves the block
;; before the next instruction.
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
(declaim (type (simple-array u32 (4)) *block*) (type u32 *block-n*))
(defparameter *block* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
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

(defun store-pc32 (off v)
  (declare (type u32 off v))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* (x86-form-index 'mov.r/m32.imm32) 0 (rec-reg :context) 16 1 off 0 v))
  nil)

(defun emit-end (pc n)
  "the block's end, as rec-emit-end's with the SPU's 32-bit pc and npc (its
   64-bit stores would run into the FPSCR, which follows them in the state)"
  (declare (type u32 pc n))
  (rec-flush-dirty)
  (if (= *rec-npc-set* 1)
      (progn (rec-x86-ctx (x86-form-index 'mov.r32.r/m32) 0 (rec-npc-off))
             (rec-x86-ctx (x86-form-index 'mov.r/m32.r32) 0 (rec-pc-off)))
      (progn (store-pc32 (rec-pc-off) pc)
             (store-pc32 (rec-npc-off) pc)))
  (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 n)
  (rec-emit-epilogue)
  (rec-pool-flush))

(defun run-block (cpu)
  "translate *block*'s words as one block at +org+ and run it on CPU -> the
   instructions it says it ran, or 99 when one of them has no native code"
  (declare (type spu cpu))
  (rec-begin)
  (dotimes (g *rec-gprs*) (setf (aref *rec-alias* g) 255 (aref *rec-uses* g) 0))
  (setq *rec-temps-max* 0)
  (let ((native t))
    (dotimes (i *block-n*)
      (setq *rec-insn-pc* (+ +org+ (* 4 i)))
      (unless (rec-native (aref *block* i) nil) (setq native nil)))
    (if native
        (let ((entry (rec-emit-prologue)))
          (dotimes (i *block-n*)
            (rec-begin-insn)
            (setq *rec-insn-pc* (+ +org+ (* 4 i)) *rec-insn-index* i)
            (rec-native (aref *block* i) t))
          (emit-end (+ +org+ (* 4 *block-n*)) *block-n*)
          (host-code-run (+ (host-code-commit *rec-code* *rec-pos*) entry) cpu))
        99)))

;;; ---- states ---------------------------------------------------------------------------

(defparameter *a* (make-spu))
(defparameter *b* (make-spu))

(defun mix (x)
  (declare (type u64 x))
  (let ((z (wrap 64 (* (logxor x (ash x -29)) #xBF58476D1CE4E5B9))))
    (declare (type u64 z))
    (logxor z (ash z -32))))

(defun init (cpu seed)
  "a state every run of SEED starts from: registers, the FPSCR, the local
   store, pc at +org+ with *block*'s words there"
  (declare (type spu cpu) (type u32 seed))
  (dotimes (i 128)
    (setf (aref (spu-gpr cpu) i)
          (logior (ash (mix (+ (* seed 1000) (* 2 i))) 64) (mix (+ (* seed 1000) (* 2 i) 1)))))
  (dotimes (i 262144) (setf (aref (spu-ls cpu) i) (ldb (byte 8 0) (+ (* i 7) (ash i -8) seed))))
  (dotimes (i *block-n*)
    (dotimes (b 4)
      (setf (aref (spu-ls cpu) (+ +org+ (* 4 i) b)) (ldb (byte 8 (* 8 (- 3 b))) (aref *block* i)))))
  (setf (spu-fpscr cpu) 0 (spu-pc cpu) +org+ (spu-npc cpu) 0 (spu-status cpu) isa.spu::+spu-running+)
  nil)

(defun same-p ()
  "are *a* and *b* alike where an instruction may write?"
  (let ((ok t))
    (dotimes (i 128) (unless (= (aref (spu-gpr *a*) i) (aref (spu-gpr *b*) i)) (setq ok nil)))
    (dotimes (i 262144) (unless (= (aref (spu-ls *a*) i) (aref (spu-ls *b*) i)) (setq ok nil)))
    (and ok (= (spu-pc *a*) (spu-pc *b*)) (= (spu-npc *a*) (spu-npc *b*)) (= (spu-fpscr *a*) (spu-fpscr *b*))
         (= (spu-status *a*) (spu-status *b*)))))

(defun say-difference (insn ran)
  "where *a* and *b* differ after INSN, for the log of a failure"
  (declare (type u32 insn ran))
  (host-write-string "  ") (host-write-hex insn 8) (host-write-string " ran ") (host-write-dec ran)
  (dotimes (i 128)
    (unless (= (aref (spu-gpr *a*) i) (aref (spu-gpr *b*) i))
      (host-write-string " r") (host-write-dec i) (host-write-string " ")
      (host-write-hex (ldb (byte 64 64) (aref (spu-gpr *a*) i)) 16) (host-write-hex (ldb (byte 64 0) (aref (spu-gpr *a*) i)) 16)
      (host-write-string "/")
      (host-write-hex (ldb (byte 64 64) (aref (spu-gpr *b*) i)) 16) (host-write-hex (ldb (byte 64 0) (aref (spu-gpr *b*) i)) 16)))
  (unless (= (spu-pc *a*) (spu-pc *b*))
    (host-write-string " pc ") (host-write-hex (spu-pc *a*) 5) (host-write-string "/") (host-write-hex (spu-pc *b*) 5))
  (unless (= (spu-npc *a*) (spu-npc *b*))
    (host-write-string " npc ") (host-write-hex (spu-npc *a*) 5) (host-write-string "/") (host-write-hex (spu-npc *b*) 5))
  (unless (= (spu-fpscr *a*) (spu-fpscr *b*))
    (host-write-string " fpscr ") (host-write-hex (ldb (byte 64 64) (spu-fpscr *a*)) 16)
    (host-write-hex (ldb (byte 64 0) (spu-fpscr *a*)) 16) (host-write-string "/")
    (host-write-hex (ldb (byte 64 64) (spu-fpscr *b*)) 16) (host-write-hex (ldb (byte 64 0) (spu-fpscr *b*)) 16))
  (unless (= (spu-status *a*) (spu-status *b*)) (host-write-string " status"))
  (host-newline))

(declaim (type u32 *fails*))
(defparameter *fails* 0)

(defun check (insn seed)
  "INSN from state SEED, interpreted on *a* and recompiled on *b* -> 1 when
   they come out alike, 0 when not, 2 when the instruction has no native
   code for these fields (a plan's guard fails)"
  (declare (type u32 insn seed))
  (setf (aref *block* 0) insn)
  (setq *block-n* 1)
  (init *a* seed)
  (init *b* seed)
  (spu-step *a*)
  (let ((ran (run-block *b*)))
    (cond ((= ran 99) 2)                ; no plan for these fields (a guard): not native
          ((and (= ran 1) (same-p)) 1)
          (t (say-difference insn ran) 0))))

;;; ---- every covered instruction ----------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *seed* 20261203)
  (defun lcg (n)
    (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
    (mod (ash *seed* -24) n))
  ;; fields of an instruction's first sample that are not random: iret
  ;; without its D and E bits, the form that has native code (with one of
  ;; them it changes the interrupt enable, through the interpreter)
  (defparameter *first-sample* '((isa.spu::iret isa.spu::rb 0)))
  (defun word (name k)
    "the K-th sample word of instruction NAME: random fields; in the third
     sample every register field is one register"
    (let ((insn (find-insn 'spu name)) (r (lcg 128)))
      (apply #'isa-encode 'spu name
             (loop for (f pos width) in (insn-fields insn)
                   append (list (intern (symbol-name f) :keyword)
                                (let ((v (if (and (= k 2) (member f (isel:guest-register-fields insn)))
                                             r
                                             (lcg (ash 1 width))))
                                      (fixed (and (= k 0) (find-if (lambda (x) (and (eq (first x) name) (eq (second x) f)))
                                                                   *first-sample*))))
                                  (if fixed (third fixed) v))))))))

(defmacro check-covered ()
  `(progn
     ,@(loop for x in (if *real-store* *tilings* (remove 'isa.spu::stqd *tilings* :key #'car))
             collect `(let ((ok 0) (guarded 0))
                        (declare (type u32 ok guarded))
                        ,@(loop for k below 3
                                collect `(let ((r (check ,(word (car x) k) ,(+ 1 (lcg 1000)))))
                                           (declare (type u32 r))
                                           (when (= r 1) (setq ok (+ ok 1)))
                                           (when (= r 2) (setq guarded (+ guarded 1)))))
                        (host-write-string ,(format nil "~(~A~): " (car x)))
                        (host-write-dec ok)
                        (host-write-string " of ") (host-write-dec (- 3 guarded))
                        (host-write-string (if (and (= (+ ok guarded) 3) (> ok 0)) " same" " same: DIFFERENT"))
                        (when (> guarded 0)
                          (host-write-string " (") (host-write-dec guarded)
                          (host-write-string " sample not native: a guard on its fields)"))
                        (host-newline)
                        (unless (and (= (+ ok guarded) 3) (> ok 0)) (setq *fails* (+ *fails* 1)))))))

(defmacro check-mutants (&optional (pairs '((isa.spu::a isa.spu::sf) (isa.spu::ah isa.spu::a) (isa.spu::and isa.spu::or)
                                            (isa.spu::ai isa.spu::sfi) (isa.spu::il isa.spu::ilh)
                                            (isa.spu::brz isa.spu::brnz))))
  "one instruction recompiled, another interpreted: they must not come out alike"
  `(progn
     ,@(loop for (x y) in pairs
             collect (let* ((fields (list :rt 3 :ra 4 :rb 5 :rc 6 :i10 7 :i16 #x1234))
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

(defmacro define-stored-p ()
  "the test's own store's check; with isel's stqd the interpreter is the check"
  (unless *real-store*
    '(defun stored-p (cpu addr rt)
       "are the 16 bytes at ADDR of CPU's local store register RT's, least significant first?"
       (declare (type spu cpu) (type u32 addr) (type u8 rt))
       (let ((ok t))
         (dotimes (i 16)
           (unless (= (aref (spu-ls cpu) (+ addr i)) (ldb (byte 8 (* 8 i)) (aref (spu-gpr cpu) rt)))
             (setq ok nil)))
         ok))))

(define-stored-p)

(defmacro spu-word (name &rest fields)
  "the instruction word, encoded when the test is built"
  (apply #'isa-encode 'spu (intern (symbol-name name) :isa.spu) fields))

(defmacro store-ok-p (addr)
  "did the store of the block land? isel's stqd: as the interpreter's on
   *a*; the test's own: rt 5's bytes at ADDR"
  (if *real-store* '(same-p) `(stored-p *b* ,addr 5)))

(defun check-store (addr code-from)
  "a block of the store (rt 5, at ADDR in ra 6's preferred word, low bits
   set to be masked off) and then ai r7,r7,1, with code from CODE-FROM on"
  (declare (type u32 addr code-from))
  (setf (aref *block* 0) (spu-word stqd :rt 5 :ra 6 :i10 0)
        (aref *block* 1) (spu-word ai :rt 7 :ra 7 :i10 1))
  (setq *block-n* 2 *code-from* code-from)
  (init *a* 9)
  (init *b* 9)
  (setf (aref (spu-gpr *a*) 6) (ash (logior addr 5) 96)
        (aref (spu-gpr *b*) 6) (ash (logior addr 5) 96))
  (let ((left (>= addr code-from)))
    ;; the interpreter: the store, and the next instruction unless the hook said code was written
    (spu-step *a*)
    (unless left (spu-step *a*))
    (setq *heard* 0 *heard-addr* 0 *heard-bytes* 0)
    (let* ((r7 (aref (spu-gpr *b*) 7)) (ran (run-block *b*)) (stored (store-ok-p addr)))
      (host-write-string "store at ") (host-write-hex addr 5)
      (host-write-string (if left ", code there: " ", no code there: "))
      (host-write-string (if stored "16 bytes stored" "BYTES NOT STORED"))
      (host-write-string ", hook heard ") (host-write-dec *heard*)
      (host-write-string " (") (host-write-hex *heard-addr* 5) (host-write-string ", ") (host-write-dec *heard-bytes*)
      (host-write-string "), ran ") (host-write-dec ran)
      (host-write-string ", pc ") (host-write-hex (spu-pc *b*) 5)
      (host-write-string (if (= (aref (spu-gpr *b*) 7) r7) ", next not run" ", next run"))
      (host-newline)
      (unless (and stored (= *heard* 1) (= *heard-addr* addr) (= *heard-bytes* 16)
                   (= ran (if left 1 2)) (= (spu-pc *b*) (+ +org+ (* 4 ran)))
                   (if left (= (aref (spu-gpr *b*) 7) r7) (/= (aref (spu-gpr *b*) 7) r7)))
        (setq *fails* (+ *fails* 1))))))

;;; ---- shufb's control bytes ------------------------------------------------------------------

(defun check-shufb (c0 c1 what)
  "shufb r3,r4,r5,r6 with the control C0 (its high doubleword) and C1 in r6,
   from state 21, recompiled against interpreted"
  (declare (type u64 c0 c1))
  (setf (aref *block* 0) (spu-word shufb :rt 3 :ra 4 :rb 5 :rc 6))
  (setq *block-n* 1)
  (init *a* 21)
  (init *b* 21)
  (setf (aref (spu-gpr *a*) 6) (logior (ash c0 64) c1)
        (aref (spu-gpr *b*) 6) (logior (ash c0 64) c1))
  (spu-step *a*)
  (let* ((ran (run-block *b*)) (ok (and (= ran 1) (same-p))))
    (host-write-string "shufb, ") (host-write-string what)
    (host-write-string (if ok ": same" ": DIFFERENT"))
    (host-newline)
    (unless ok
      (say-difference (aref *block* 0) ran)
      (setq *fails* (+ *fails* 1)))))

(defun check-shufb-controls ()
  "every kind of control byte: a byte of ra (0x00-0x0F), of rb (0x10-0x1F),
   the same under the bits a select ignores (0x20-0x7F), and the three
   constants (10xxxxxx: 0x00, 110xxxxx: 0xFF, 111xxxxx: 0x80) at their
   bounds"
  (check-shufb #x0001020304050607 #x08090A0B0C0D0E0F "the bytes of ra in order")
  (check-shufb #x0F0E0D0C0B0A0908 #x0706050403020100 "the bytes of ra reversed")
  (check-shufb #x1011121314151617 #x18191A1B1C1D1E1F "the bytes of rb in order")
  (check-shufb #x1F1E1D1C1B1A1918 #x1716151413121110 "the bytes of rb reversed")
  (check-shufb #x001F100F1E011D02 #x0F100F1F00101F0F "ra and rb mixed")
  (check-shufb #x2030405060707F3F #x2F5F6F4A5B6C7D3E "selects under the ignored bits")
  (check-shufb #x80818F909FA0BFAA #xBFBFBFBF9F9F9F9F "10xxxxxx: zero")
  (check-shufb #xC0C1CFD0DFC5DAC0 #xDFDFDFDFCFCFCFCF "110xxxxx: 0xFF")
  (check-shufb #xE0E1EFF0FFE5FAE0 #xFFFFFFFFEFEFEFEF "111xxxxx: 0x80")
  (check-shufb #x007F80BFC0DFE0FF #x1F10209F7EA0C1E1 "every kind in one control")
  (check-shufb (mix 4242) (mix 2424) "a random control")
  (check-shufb (mix 77) (mix 78) "another random control"))

;;; ---- single precision on edge operands (the float run, spufloat.lisp) ----------------------

(declaim (type (simple-array u32 (16)) *edges*))
(defparameter *edges*
  (make-array 16 :element-type '(unsigned-byte 32)
                 :initial-contents '(#x00000000 #x80000000 #x00000001 #x007FFFFF #x00800000 #x80800001 #x3F800000
                                     #xBF800000 #x3F7FFFFF #x40490FDB #x34000000 #x7F000000 #x7F7FFFFF #x7F800000
                                     #xFFC00000 #x7FFFFFFF))
  "single-precision lanes at the format's edges: both zeros, the smallest and
   the largest denormal, the smallest normals, 1 and its neighbour below, pi,
   2^-23, large numbers, and the patterns IEEE reads as infinity and NaN,
   which are numbers on the SPU")

(defun check-float-edges (insn what)
  "INSN (its operands among r4, r5 and r6) on every pair of *edges*' lanes
   in r4 and r5, four pairs a run, r6's lanes moving through the edges
   too, recompiled against interpreted"
  (declare (type u32 insn))
  (let ((bad 0) (guarded 0))
    (declare (type u32 bad guarded))
    (dotimes (i 16)
      (dotimes (q 4)
        (let ((ra 0) (rb 0) (rc 0))
          (declare (type (unsigned-byte 128) ra rb rc))
          (dotimes (l 4)
            (setq ra (logior (wrap 128 (ash ra 32)) (aref *edges* i))
                  rb (logior (wrap 128 (ash rb 32)) (aref *edges* (+ (* 4 q) l)))
                  rc (logior (wrap 128 (ash rc 32)) (aref *edges* (logand (+ i (* 5 q) (* 3 l)) 15)))))
          (setf (aref *block* 0) insn)
          (setq *block-n* 1)
          (init *a* 33)
          (init *b* 33)
          (setf (aref (spu-gpr *a*) 4) ra (aref (spu-gpr *b*) 4) ra
                (aref (spu-gpr *a*) 5) rb (aref (spu-gpr *b*) 5) rb
                (aref (spu-gpr *a*) 6) rc (aref (spu-gpr *b*) 6) rc)
          (spu-step *a*)
          (let ((ran (run-block *b*)))
            (cond ((= ran 99) (setq guarded (+ guarded 1)))
                  ((and (= ran 1) (same-p)))
                  (t (when (< bad 4) (say-difference insn ran))
                     (setq bad (+ bad 1))))))))
    (host-write-string what) (host-write-string ", 256 pairs of edge lanes in 64 runs: ")
    (cond ((= guarded 64) (host-write-string "not native (a guard on its fields)"))
          ((and (= bad 0) (= guarded 0)) (host-write-string "same"))
          (t (host-write-dec bad) (host-write-string " runs DIFFERENT, ")
             (host-write-dec guarded) (host-write-string " not native")))
    (host-newline)
    (unless (or (= guarded 64) (and (= bad 0) (= guarded 0))) (setq *fails* (+ *fails* 1)))))

(defmacro check-floats ()
  "each float instruction with an emitter: its operands apart, a square
   (ra = rb), and the result over an operand (rt = ra)"
  `(progn
     ,@(loop for name in '(isa.spu::fm isa.spu::fa isa.spu::fs isa.spu::fma isa.spu::fms isa.spu::fnms)
             when (assoc name *tilings*)
               append (let ((rc (and (member 'isa.spu::rc (mapcar #'first (insn-fields (find-insn 'spu name))))
                                     (list :rc 6)))
                            (n (string-downcase (symbol-name name))))
                        (list `(check-float-edges ,(apply #'isa-encode 'spu name :rt 3 :ra 4 :rb 5 rc) ,n)
                              `(check-float-edges ,(apply #'isa-encode 'spu name :rt 3 :ra 4 :rb 4 rc)
                                                  ,(format nil "~A, ra = rb" n))
                              `(check-float-edges ,(apply #'isa-encode 'spu name :rt 4 :ra 4 :rb 5 rc)
                                                  ,(format nil "~A, rt = ra" n)))))))

(defmacro say-unfit ()
  `(progn (host-write-string ,(format nil "covered by isel, no variant fits the scratch registers: ~D~{ ~(~A~)~}"
                                      (length *unfit*) *unfit*))
          (host-newline)))

;;; ---- the block's end: pc and npc at their width ------------------------------------------

(defmacro end-width-word ()
  "the block's one instruction, one the run covers: ai, or fm in a run of
   the float instructions alone"
  (if (assoc 'isa.spu::ai *tilings*)
      `(spu-word ai :rt 7 :ra 7 :i10 1)
      `(spu-word fm :rt 7 :ra 7 :rb 7)))

(defun check-end-width ()
  "a block of one instruction (END-WIDTH-WORD) from an FPSCR whose every
   byte is set: the end stores pc and npc (32 bits each on the SPU) and
   leaves the FPSCR after them as the interpreter does"
  (setf (aref *block* 0) (end-width-word))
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
(defmacro all-or-floats (all floats)
  "ALL in the run of every covered instruction, FLOATS in the float run
   (spufloat.lisp sets isel's tilings to the float instructions alone)"
  (if (assoc 'isa.spu::shufb *tilings*) all floats))

(define-entry main "main" ()
  (host-code-reset)
  (check-covered)
  (all-or-floats
   (progn
     (check-mutants)
     (check-store #x800 #x40000)
     (check-store #x800 #x800)
     (check-store #xC40 #x800)
     (check-shufb-controls))
   (progn
     (check-mutants ((isa.spu::fm isa.spu::fa) (isa.spu::fa isa.spu::fs) (isa.spu::fs isa.spu::fm)
                     (isa.spu::fma isa.spu::fms) (isa.spu::fms isa.spu::fnms) (isa.spu::fnms isa.spu::fma)))
     (check-floats)))
  (say-unfit)
  (check-end-width)
  (host-write-string "failures: ") (host-write-dec *fails*) (host-newline)
  0)
#-ctil (main)
