;;;; lcode.lisp - blocks of a guest whose code lives in a writable memory of its own: found by content.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Some guests run code from a small memory of their own that is written
;;;; while they run: the SPU from its local store, which the SPURS kernel
;;;; fills with one job after another at the same address, and which DMA,
;;;; the HLE and the SPU's own stores change. A block there cannot be keyed
;;;; by its address alone (block.lisp's table, for code in main memory that
;;;; does not change once run). DEFINE-LOCAL-CODE makes the block table of
;;;; such a guest (one per build), from its DEFMEM (the space's size, its
;;;; instances) and DEFCONTROL (the word):
;;;;
;;;;   - an *instance* is one copy of the memory (one SPU of the HLE's pool);
;;;;     the run loop names it, so the table needs nothing in the guest's
;;;;     state struct (a save state holds that struct, by size);
;;;;   - a block is kept with its words; it is found at an address when the
;;;;     memory there holds the same words, compared (no hash: two jobs whose
;;;;     hashes collide never share code). Its words decide where it ends, so
;;;;     equal words are the same block. Jobs loaded again, or the same job
;;;;     in two instances, find the block translated once;
;;;;   - each instance has an *epoch* and a fast table (address -> block,
;;;;     with the epoch it was checked in): a hit at the instance's current
;;;;     epoch needs no compare. An instance's epoch only grows, so a value is
;;;;     never current twice for it;
;;;;   - each instance has a mask of the *code pages* (the memory in 64
;;;;     pages) that hold a block checked in its current epoch. A write that
;;;;     touches one of them starts a new epoch (and an empty mask): every
;;;;     block is compared again when next entered, and found again unless
;;;;     the write changed its words. A write elsewhere costs nothing.
;;;;
;;;; Writes are told with their range: (lcode-wrote instance addr nbytes)
;;;; by whoever writes outside a run (the HLE's loader of jobs), and
;;;; (lcode-written addr nbytes) by the guest's own writers (its stores
;;;; and its DMA, through the ISA's write hook), which counts for the
;;;; instance the run loop armed on this host thread (host-lcode-arm) and
;;;; marks the thread to leave (host-lcode-leave) and returns true when it
;;;; hit a code page: the block that made the write leaves after it (an
;;;; interpreter entry by the mark, a native store by the hook's result), so
;;;; the rest of a block changed under it never runs.
;;;;
;;;; Several host threads may run instances at once (block.lisp): an
;;;; instance's epoch, pages and fast table are written only by the thread
;;;; that runs it, or by the HLE while it is stopped; lcode-find reads the
;;;; shared table with no lock, and lcode-commit runs under the translation
;;;; lock, its tag stored last. The counters are each thread's own.
;;;;
;;;; With *lcode-check* 1 (the lockstep harness) every entry compares the
;;;; block's words, and a block whose memory changed with no write told is
;;;; said with its instance and address, counted (lcode-stale-count), and
;;;; found again by content: such a write is a writer the table was not
;;;; told of, which this mode exists to find.
;;;;
;;;; The code itself is in the region block.lisp shares (hosts.lisp): a
;;;; full region or a full table drops every block of every guest
;;;; (rec-reset, which drops this table's through rec-reset-others).

(in-package :rec)

(defconstant +lcode-none+ #xFFFFFFFF)

;; the instance the run loop of this host thread armed (+lcode-none+ for
;; none), and its mark to leave the block: each thread's own (unix resolute)
(defvar *ref-lcode-unit* +lcode-none+ "reference only")
(defvar *ref-lcode-leave* 0 "reference only")

(defhost host-lcode-unit () u32
  *ref-lcode-unit*)

(defhost host-lcode-arm ((inst u32)) nil
  (setq *ref-lcode-unit* inst *ref-lcode-leave* 0)
  nil)

(defhost host-lcode-leave () u8
  *ref-lcode-leave*)

(defhost host-lcode-leave-set ((v u8)) nil
  (setq *ref-lcode-leave* v)
  nil)

;; the counters of a local table (host-rec-count-add's, after block.lisp's)
(defconstant +lcode-count-found+ 3 "blocks found by content (compared and equal) where the fast table had none")
(defconstant +lcode-count-bumps+ 4 "new epochs: writes that hit a code page")
(defconstant +lcode-count-stale+ 5 "check mode: blocks whose memory changed with no write told")
(defconstant +lcode-count-entered+ 6 "blocks run")
(defconstant +lcode-count-ran+ 7 "guest instructions run by blocks")
(defconstant +lcode-count-ran-native+ 8 "of those, natively")

(defun lcode-found () (host-rec-count +lcode-count-found+))
(defun lcode-bumps () (host-rec-count +lcode-count-bumps+))
(defun lcode-stale-count () (host-rec-count +lcode-count-stale+))
(defun lcode-entered () (host-rec-count +lcode-count-entered+))
(defun lcode-ran () (host-rec-count +lcode-count-ran+))
(defun lcode-ran-native () (host-rec-count +lcode-count-ran-native+))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *lcode-mem-type* nil "the type of the build's local code memory (define-local-code's :mem-type)"))

(defmacro define-local-code (isa &key instances machine fetch mem-type (fast-bits 10) (slot-bits 16) (pool-bits 20))
  "the block table of the guest ISA whose code is in memories of its own:
   INSTANCES of them (else its DEFMEM's :instances), each MEM-TYPE, read by
   (FETCH mem addr) -> the instruction word at ADDR. The memory's size is
   2^ its DEFMEM's :space bits (else DEFCONTROL's :addr-width), its words
   DEFCONTROL's :insn-bytes wide. MACHINE, the instances the machine runs
   (a count known at build time: the HLE's pool), is refused when the table
   has fewer"
  (let* ((c (find-control isa))
         (m (find-mem isa nil))
         (machine (and machine (eval machine)))
         (aw (or (getf m :space) (getf c :addr-width)))
         (ib (getf c :insn-bytes))
         (from (if instances ":instances" "DEFMEM's :instances"))
         (instances (or instances (getf m :instances)
                        (error "define-local-code: ~S declares no :instances (DEFMEM) and none is given" isa)))
         (word (if (<= ib 4) 'u32 'u64))
         (nfast (* instances (ash 1 fast-bits)))
         (slots (ash 1 slot-bits))
         (pool (ash 1 pool-bits)))
    (when (and machine (> machine instances))
      (error "define-local-code: ~S runs ~D instances (the machine's), its table has ~D (~A)"
             isa machine instances from))
    (setq *lcode-mem-type* mem-type)
    (unless (and (integerp ib) (integerp aw) (>= aw 6))
      (error "define-local-code: ~S needs a fixed :insn-bytes and an :addr-width of 6 or more (64 code pages)" isa))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute) (setq *lcode-mem-type* ',mem-type))
       (defconstant +lcode-instances+ ,instances)
       (defconstant +lcode-addr-mask+ ,(1- (ash 1 aw)) "the memory's addresses wrap")
       (defconstant +lcode-insn-bytes+ ,ib)
       (defconstant +lcode-page-shift+ ,(- aw 6) "64 code pages")
       (defconstant +lcode-fast-bits+ ,fast-bits)
       (defconstant +lcode-slot-bits+ ,slot-bits)
       (defconstant +lcode-slots+ ,slots)
       ;; at most half full, as block.lisp's table
       (defconstant +lcode-held-max+ ,(ash slots -1))
       (defconstant +lcode-pool-words+ ,pool)

       (declaim (type (simple-array u64 (,instances)) *lcode-epoch* *lcode-pages* *lcode-touched*)
                (type (simple-array u32 (,nfast)) *lcode-ftag* *lcode-fslot*)
                (type (simple-array u64 (,nfast)) *lcode-fepoch*)
                (type (simple-array u32 (,slots)) *lcode-tag* *lcode-at* *lcode-entry*)
                (type (simple-array u8 (,slots)) *lcode-len*)
                (type (simple-array u64 (,slots)) *lcode-mask*)
                (type (simple-array ,word (,pool)) *lcode-pool*)
                (type u64 *lcode-blocks*)
                (type u32 *lcode-used* *lcode-held*)
                (type u8 *lcode-check*))
       ;; a fast table is the instance's own, so an epoch only has to be new
       ;; for its instance: values only grow
       (defparameter *lcode-epoch* (make-array ,instances :element-type '(unsigned-byte 64) :initial-element 0)
         "each instance's current epoch")
       (defparameter *lcode-pages* (make-array ,instances :element-type '(unsigned-byte 64) :initial-element 0)
         "each instance's code pages: bit p, a block checked in its current epoch lies in page p")
       (defparameter *lcode-touched* (make-array ,instances :element-type '(unsigned-byte 64) :initial-element 0)
         "each instance's pages written since its owner cleared them (place.lisp: since a program began)")
       (defparameter *lcode-ftag* (make-array ,nfast :element-type '(unsigned-byte 32) :initial-element 0)
         "the fast tables, an instance's after another: the address + 1 of the entry's block (0: none)")
       (defparameter *lcode-fepoch* (make-array ,nfast :element-type '(unsigned-byte 64) :initial-element 0)
         "the epoch the entry's block was checked in")
       (defparameter *lcode-fslot* (make-array ,nfast :element-type '(unsigned-byte 32) :initial-element 0)
         "the entry's block (a slot of the table)")
       (defparameter *lcode-tag* (make-array ,slots :element-type '(unsigned-byte 32) :initial-element 0)
         "the address + 1 of the block in each slot (0: none); blocks at one address follow each other")
       (defparameter *lcode-at* (make-array ,slots :element-type '(unsigned-byte 32) :initial-element 0)
         "where the block's words start in *lcode-pool*")
       (defparameter *lcode-len* (make-array ,slots :element-type '(unsigned-byte 8) :initial-element 0)
         "the block's guest instructions")
       (defparameter *lcode-entry* (make-array ,slots :element-type '(unsigned-byte 32) :initial-element 0)
         "the block's entry, an offset in the code region")
       (defparameter *lcode-mask* (make-array ,slots :element-type '(unsigned-byte 64) :initial-element 0)
         "which of the block's guest instructions are native (bit i: the i-th)")
       (defparameter *lcode-pool* (make-array ,pool :element-type '(unsigned-byte ,(* 8 (if (<= ib 4) 4 8)))
                                              :initial-element 0)
         "the words of every block, one block after another")
       (defparameter *lcode-used* 0 "words of *lcode-pool* in use")
       (defparameter *lcode-held* 0 "blocks in the table")
       (defparameter *lcode-check* 0 "1: compare a block's words on every entry (the lockstep harness; set
         before any thread runs)")
       (defparameter *lcode-blocks* 0 "blocks put in the table (translated, under the translation lock)")

       ;; a translated block's tag is stored after its fields and read before
       ;; them (block.lisp's rule, on this table's tags)
       (defhost host-lcode-tag ((tags (simple-array u32 (,slots))) (i u32)) u32
         (aref tags i))
       (defhost host-lcode-tag-set ((tags (simple-array u32 (,slots))) (i u32) (v u32)) nil
         (setf (aref tags i) v)
         nil)

       (defun lcode-bump (inst)
         "a new epoch for instance INST: its blocks are compared again"
         (declare (type u32 inst))
         (setf (aref *lcode-epoch* inst) (wrap 64 (+ (aref *lcode-epoch* inst) 1))
               (aref *lcode-pages* inst) 0)
         (host-rec-count-add +lcode-count-bumps+ 1)
         nil)

       (defun lcode-reset ()
         "drop every block (their code is gone with the region, or the table
          is full); every instance starts a new epoch. With rec-reset: no
          other thread runs or looks up a block"
         (dotimes (i +lcode-slots+) (setf (aref *lcode-tag* i) 0))
         (setq *lcode-used* 0 *lcode-held* 0)
         (dotimes (i +lcode-instances+)
           (setf (aref *lcode-epoch* i) (wrap 64 (+ (aref *lcode-epoch* i) 1)) (aref *lcode-pages* i) 0))
         nil)

       ;; a full region drops this table's blocks with block.lisp's
       (defun rec-reset-others () (lcode-reset))

       (defun lcode-range-pages (addr nbytes)
         "the code pages NBYTES (> 0) at ADDR cover, wrapping at the memory's end"
         (declare (type u32 addr nbytes))
         (if (> nbytes +lcode-addr-mask+)
             #xFFFFFFFFFFFFFFFF
             (let ((p0 (ash (logand addr +lcode-addr-mask+) (- +lcode-page-shift+)))
                   (p1 (ash (logand (+ addr (- nbytes 1)) +lcode-addr-mask+) (- +lcode-page-shift+))))
               (declare (type u8 p0 p1))
               (let ((from (wrap 64 (ash #xFFFFFFFFFFFFFFFF p0)))     ; pages p0 .. 63
                     (to (ash #xFFFFFFFFFFFFFFFF (- p1 63))))          ; pages 0 .. p1
                 (declare (type u64 from to))
                 (if (<= p0 p1) (logand from to) (logior from to))))))

       (defun lcode-wrote (inst addr nbytes)
         "NBYTES were written at ADDR of instance INST's memory -> t when
          they touched a code page (a new epoch began)"
         (declare (type u32 inst addr nbytes))
         (and (> nbytes 0)
              (let ((pages (lcode-range-pages addr nbytes)))
                (declare (type u64 pages))
                (setf (aref *lcode-touched* inst) (logior (aref *lcode-touched* inst) pages))
                (/= (logand (aref *lcode-pages* inst) pages) 0))
              (progn (lcode-bump inst) t)))

       (defun lcode-written (addr nbytes)
         "the guest's own write (a store, its DMA), for the instance armed by
          the run loop: a hit on a code page leaves the block after it ->
          t then (the ISA's write hook: a native store's block leaves on t)"
         (declare (type u32 addr nbytes))
         (let ((inst (host-lcode-unit)))
           (if (and (/= inst +lcode-none+) (lcode-wrote inst addr nbytes))
               (progn (host-lcode-leave-set 1) t)
               nil)))

       (defun lcode-same-p (slot mem pc)
         "does MEM hold block SLOT's words at PC?"
         (declare (type u32 slot pc) (type ,mem-type mem))
         (let ((at (aref *lcode-at* slot)) (same t))
           (declare (type u32 at))
           (dotimes (i (aref *lcode-len* slot))
             (unless (= (aref *lcode-pool* (+ at i))
                        (,fetch mem (logand (+ pc (* +lcode-insn-bytes+ i)) +lcode-addr-mask+)))
               (setq same nil)
               (return)))
           same))

       (defun lcode-home (pc)
         "the first slot the blocks at PC are probed from: a multiplicative
          hash of the word address, as block.lisp's"
         (declare (type u32 pc))
         (ash (wrap 64 (* (ash pc ,(- (integer-length (1- ib)))) #x9E3779B97F4A7C15)) (- +lcode-slot-bits+ 64)))

       (defun lcode-probe (mem pc)
         "the block whose words MEM holds at PC, or none"
         (declare (type ,mem-type mem) (type u32 pc))
         (let ((s (lcode-home pc)) (key (+ pc 1)))
           (declare (type u32 s key))
           (loop
             (let ((tag (host-lcode-tag *lcode-tag* s)))
               (when (= tag 0) (return +lcode-none+))
               (when (and (= tag key) (lcode-same-p s mem pc)) (return s)))
             (setq s (logand (+ s 1) (- +lcode-slots+ 1))))))

       (defun lcode-fast (inst pc)
         "INST's fast entry for PC"
         (declare (type u32 inst pc))
         (logior (ash inst +lcode-fast-bits+)
                 (logand (ash pc ,(- (integer-length (1- ib)))) (- (ash 1 +lcode-fast-bits+) 1))))

       (defun lcode-checked (inst pc slot)
         "block SLOT at PC is INST's in its current epoch: the fast entry, and
          its pages are code pages"
         (declare (type u32 inst pc slot))
         (let ((f (lcode-fast inst pc)))
           (setf (aref *lcode-ftag* f) (+ pc 1)
                 (aref *lcode-fepoch* f) (aref *lcode-epoch* inst)
                 (aref *lcode-fslot* f) slot
                 (aref *lcode-pages* inst)
                 (logior (aref *lcode-pages* inst)
                         (lcode-range-pages pc (* +lcode-insn-bytes+ (aref *lcode-len* slot))))))
         slot)

       (defun lcode-stale (inst pc)
         "check mode: the block at PC of INST changed with no write told"
         (declare (type u32 inst pc))
         (host-rec-count-add +lcode-count-stale+ 1)
         (host-write-string "local code: instance ") (host-write-udec inst)
         (host-write-string ", block at ") (host-write-hex pc 8)
         (host-write-string ": its memory changed and no write was told")
         (host-newline)
         nil)

       (defun lcode-find (inst mem pc)
         "the block of instance INST at PC (its memory MEM), or none: it is
          to be translated (lcode-commit)"
         (declare (type u32 inst pc) (type ,mem-type mem))
         (let* ((f (lcode-fast inst pc))
                (hit (and (= (aref *lcode-ftag* f) (+ pc 1)) (= (aref *lcode-fepoch* f) (aref *lcode-epoch* inst)))))
           (when (and hit (= *lcode-check* 1) (not (lcode-same-p (aref *lcode-fslot* f) mem pc)))
             (lcode-stale inst pc)
             (setq hit nil))
           (if hit
               (aref *lcode-fslot* f)
               (let ((s (lcode-probe mem pc)))
                 (if (= s +lcode-none+)
                     s
                     (progn (host-rec-count-add +lcode-count-found+ 1)
                            (lcode-checked inst pc s)))))))

       (defun lcode-room-p (n)
         "can a block of N words go in without dropping every block?"
         (declare (type u32 n))
         (and (< *lcode-held* +lcode-held-max+) (<= (+ *lcode-used* n) +lcode-pool-words+)))

       (defun lcode-insert (inst mem pc n entry mask)
         "the block of N words at PC of INST, its code at ENTRY in the region
          and MASK its native instructions -> its slot"
         (declare (type u32 inst pc n entry) (type u64 mask) (type ,mem-type mem))
         (let ((s (lcode-home pc)) (at *lcode-used*))
           (declare (type u32 s at))
           (loop (when (= (aref *lcode-tag* s) 0) (return))
                 (setq s (logand (+ s 1) (- +lcode-slots+ 1))))
           (dotimes (i n)
             (setf (aref *lcode-pool* (+ at i)) (,fetch mem (logand (+ pc (* +lcode-insn-bytes+ i)) +lcode-addr-mask+))))
           (setf (aref *lcode-at* s) at
                 (aref *lcode-len* s) n
                 (aref *lcode-entry* s) entry
                 (aref *lcode-mask* s) mask)
           (host-lcode-tag-set *lcode-tag* s (+ pc 1))
           (setq *lcode-used* (+ at n)
                 *lcode-held* (+ *lcode-held* 1)
                 *lcode-blocks* (wrap 64 (+ *lcode-blocks* 1)))
           (lcode-checked inst pc s)))

       (defun lcode-commit (inst mem pc n entry mask)
         "the block just written in *rec-code* (*rec-pos* bytes, ENTRY its
          entry in them) for the N words at PC of INST: copied to the
          region and put in the table -> its slot. A full region or table
          drops every block first (rec-reset). The translation lock held"
         (declare (type u32 inst pc n entry) (type u64 mask) (type ,mem-type mem))
         (let ((at (if (lcode-room-p n) (host-code-commit *rec-code* *rec-pos*) +code-full+)))
           (declare (type u32 at))
           (when (= at +code-full+)
             (rec-reset)
             (setq *rec-resets* (+ *rec-resets* 1))
             (setq at (host-code-commit *rec-code* *rec-pos*)))
           (lcode-insert inst mem pc n (+ at entry) mask)))

       (defun lcode-count-run (slot n)
         "count a run of block SLOT that ran N guest instructions (the first N)"
         (declare (type u32 slot n))
         (host-rec-count-add +lcode-count-entered+ 1)
         (host-rec-count-add +lcode-count-ran+ n)
         (host-rec-count-add +lcode-count-ran-native+
                             (logcount (if (>= n 64)
                                           (aref *lcode-mask* slot)
                                           (logand (aref *lcode-mask* slot) (- (ash 1 n) 1)))))
         n))))
