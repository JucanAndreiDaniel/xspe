;; The table of blocks of code in a guest's own memory (src/rec/lcode.lisp),
;; on SPU local stores: two jobs loaded one after the other at the same
;; address, in two SPUs; writes told and not told. Lowered to C (the kit's
;; table), and the same lines from ctil --eval. No block runs here: a block
;; is a RET, the table is what is checked.
(in-package :rec)

;; the HLE hooks of the PPU's instructions, stubbed (src/sys/ps3/lv2 defines them)
(defun lv2-syscall (cpu)
  (declare (type ppu cpu) (ignore cpu))
  nil)
(defun hle-trap (cpu index)
  (declare (type ppu cpu) (ignore cpu index))
  nil)

(defun test-fetch (ls addr)
  "the big-endian word at ADDR of the local store LS"
  (declare (type (simple-array (unsigned-byte 8) (262144)) ls) (type u32 addr))
  (logior (ash (aref ls addr) 24) (ash (aref ls (+ addr 1)) 16) (ash (aref ls (+ addr 2)) 8)
          (aref ls (+ addr 3))))

(define-local-code isa.spu::spu :instances 3 :fetch test-fetch
  :mem-type (simple-array (unsigned-byte 8) (262144)))

(declaim (type (simple-array isa.spu:spu (3)) *cpus*))
(defparameter *cpus* (let ((v (make-array 3))) (dotimes (i 3 v) (setf (aref v i) (isa.spu:make-spu)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun sublis-spu (x)
    "X with its symbols the SPU's: the assembler's mnemonics and labels"
    (cond ((and x (symbolp x) (not (keywordp x))) (intern (symbol-name x) :isa.spu))
          ((consp x) (cons (sublis-spu (car x)) (sublis-spu (cdr x))))
          (t x))))

(defmacro defwords (name origin &rest program)
  "NAME: the words of the SPU PROGRAM assembled at ORIGIN"
  (let ((w (isa.spu:spu-assemble (sublis-spu program) :origin origin)))
    `(progn (declaim (type (simple-array u32 (,(length w))) ,name))
            (defparameter ,name (make-array ,(length w) :element-type '(unsigned-byte 32) :initial-contents ',w)))))

;; two jobs at 0x4C00, a block each up to its branch
(defwords *job-a* #x4C00 top (ai 3 3 1) (a 4 4 3) (brnz 5 top))          ; 3 words
(defwords *job-b* #x4C00 top (ai 3 3 7) (sf 4 4 3) (ceqi 6 4 0) (brz 6 top))  ; 4 words

(defconstant +org+ #x4C00)

(defun load-job (inst which tell)
  "job A (WHICH 0) or B into the local store of INST at +org+, the write
   told to the table when TELL is 1, as the HLE's loader does"
  (declare (type u32 inst which tell))
  (let ((cpu (aref *cpus* inst)) (n (if (= which 0) 3 4)))
    (dotimes (i n)
      (isa.spu:spu-ls-store cpu (+ +org+ (* 4 i)) 4 (if (= which 0) (aref *job-a* i) (aref *job-b* i))))
    (when (= tell 1)
      (host-write-string "  told: ")
      (if (lcode-wrote inst +org+ (* 4 n))
          (host-write-string "a code page, new epoch")
          (host-write-string "no code page"))
      (host-newline))
    n))

(defun block-at (inst)
  "the block of INST at +org+, translated (a RET) when the table has none -> its slot"
  (declare (type u32 inst))
  (let* ((ls (isa.spu:spu-ls (aref *cpus* inst))) (s (lcode-find inst ls +org+)))
    (declare (type u32 s))
    (when (= s +lcode-none+)
      (setf (aref *rec-code* 0) #xC3)
      (setq *rec-pos* 1)
      (setq s (lcode-commit inst ls +org+ (if (= (test-fetch ls +org+) (aref *job-a* 0)) 3 4) 0 3)))
    s))

(defun show (inst s)
  "after its label: block S of INST and the table's counts"
  (declare (type u32 inst s))
  (host-write-string ": instance ") (host-write-udec inst)
  (host-write-string " slot ") (host-write-udec s)
  (host-write-string " words ") (host-write-udec (aref *lcode-len* s))
  (host-write-string ", blocks ") (host-write-udec *lcode-blocks*)
  (host-write-string " found ") (host-write-udec *lcode-found*)
  (host-write-string " epochs ") (host-write-udec *lcode-bumps*)
  (host-write-string " held ") (host-write-udec *lcode-held*)
  (host-newline))

(defun show-pages (addr n)
  (declare (type u32 addr n))
  (host-write-string "pages of ") (host-write-udec n) (host-write-string " bytes at ")
  (host-write-hex addr 5) (host-write-string ": ") (host-write-hex (lcode-range-pages addr n) 16)
  (host-newline))

(define-entry main "main" ()
  (show-pages #x4C00 4)
  (show-pages #x4FFC 8)
  (show-pages #x3FFF8 16)
  (show-pages 0 #x40000)
  ;; job A in SPU 0: translated once, then found in the fast table
  (load-job 0 0 1)
  (let ((a (block-at 0)))
    (declare (type u32 a))
    (host-write-string "A, first") (show 0 a)
    (host-write-string "A, again") (show 0 (block-at 0))
    ;; the same job in SPU 1: found by its words, not translated
    (load-job 1 0 1)
    (host-write-string "A in another SPU") (show 1 (block-at 1))
    ;; a write to a page with no block of SPU 0: no new epoch
    (host-write-string "data write: ")
    (if (lcode-wrote 0 #x10000 16) (host-write-string "new epoch") (host-write-string "nothing"))
    (host-newline)
    ;; the loader writes job A again over itself: a new epoch, A found again
    (load-job 0 0 1)
    (host-write-string "A rewritten") (show 0 (block-at 0))
    ;; job B over A in SPU 0: translated; SPU 1 still has A
    (load-job 0 1 1)
    (let ((b (block-at 0)))
      (declare (type u32 b))
      (host-write-string "B over A") (show 0 b)
      (host-write-string "A in SPU 1") (show 1 (block-at 1))
      ;; A back in SPU 0: found by content, nothing translated
      (load-job 0 0 1)
      (host-write-string "A back") (show 0 (block-at 0))
      ;; the SPU's own store into its code, while the run loop armed SPU 0:
      ;; the block that stored leaves after the store
      (setq *lcode-current* 0 *lcode-leave* 0)
      (host-write-string "own store into code: said ") (host-write-udec (if (lcode-written #x4C04 16) 1 0))
      (host-write-string ", leave ") (host-write-udec *lcode-leave*)
      (host-write-string ", epochs ") (host-write-udec *lcode-bumps*)
      (host-newline)
      (setq *lcode-current* +lcode-none+ *lcode-leave* 0)
      (host-write-string "a write with no instance armed: said ") (host-write-udec (if (lcode-written #x4C04 16) 1 0))
      (host-write-string ", leave ") (host-write-udec *lcode-leave*)
      (host-newline)
      ;; B over A in SPU 1 and nobody tells the table: the fast table still
      ;; gives A (what check mode is for); in check mode B is found and the
      ;; write that was not told is said
      (load-job 1 1 0)
      (host-write-string "untold write, no check: slot ")
      (let ((s (block-at 1)))
        (declare (type u32 s))
        (host-write-udec s)
        (if (= s a) (host-write-string " (A's: stale)") (host-write-string " (not A's)")))
      (host-newline)
      (setq *lcode-check* 1)
      (let ((s (block-at 1)))
        (declare (type u32 s))
        (host-write-string "untold write, check: slot ") (host-write-udec s)
        (if (= s b) (host-write-string " (B's)") (host-write-string " (not B's)"))
        (host-write-string ", stale ") (host-write-udec *lcode-stale*)
        (host-newline))
      (setq *lcode-check* 0)))
  ;; every block dropped (a full region, a loaded state): the table follows
  (rec-reset)
  (host-write-string "after rec-reset") (show 0 (block-at 0)))

#-ctil (main)
