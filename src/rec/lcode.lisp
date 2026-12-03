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
;;;;     epoch needs no compare. Epoch values come from one counter and only
;;;;     grow, so a value is never current twice;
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
;;;; instance the run loop armed (*lcode-current*) and sets *lcode-leave*
;;;; and returns true when it hit a code page: the block that made the
;;;; write leaves after it (an interpreter entry by *lcode-leave*, a native
;;;; store by the hook's result), so the rest of a block changed under it
;;;; never runs.
;;;;
;;;; With *lcode-check* 1 (the lockstep harness) every entry compares the
;;;; block's words, and a block whose memory changed with no write told is
;;;; said with its instance and address, counted in *lcode-stale*, and
;;;; found again by content: such a write is a writer the table was not
;;;; told of, which this mode exists to find.
;;;;
;;;; The code itself is in the region block.lisp shares (hosts.lisp): a
;;;; full region or a full table drops every block of every guest
;;;; (rec-reset), and this table follows block.lisp's *rec-generation*.

(in-package :rec)

(defconstant +lcode-none+ #xFFFFFFFF)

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
    (unless (and (integerp ib) (integerp aw) (>= aw 6))
      (error "define-local-code: ~S needs a fixed :insn-bytes and an :addr-width of 6 or more (64 code pages)" isa))
    `(progn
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

       (declaim (type (simple-array u64 (,instances)) *lcode-epoch* *lcode-pages*)
                (type (simple-array u32 (,nfast)) *lcode-ftag* *lcode-fslot*)
                (type (simple-array u64 (,nfast)) *lcode-fepoch*)
                (type (simple-array u32 (,slots)) *lcode-tag* *lcode-at* *lcode-entry*)
                (type (simple-array u8 (,slots)) *lcode-len*)
                (type (simple-array u64 (,slots)) *lcode-mask*)
                (type (simple-array ,word (,pool)) *lcode-pool*)
                (type u64 *lcode-next* *lcode-generation* *lcode-blocks* *lcode-found* *lcode-bumps*
                      *lcode-stale* *lcode-entered* *lcode-ran* *lcode-ran-native*)
                (type u32 *lcode-used* *lcode-held* *lcode-current*)
                (type u8 *lcode-leave* *lcode-check*))
       ;; a fast table is the instance's own, so an epoch only has to be new
       ;; for its instance: values only grow
       (defparameter *lcode-epoch* (make-array ,instances :element-type '(unsigned-byte 64) :initial-element 0)
         "each instance's current epoch")
       (defparameter *lcode-pages* (make-array ,instances :element-type '(unsigned-byte 64) :initial-element 0)
         "each instance's code pages: bit p, a block checked in its current epoch lies in page p")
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
       (defparameter *lcode-next* 1 "the next epoch value")
       (defparameter *lcode-generation* 0 "the *rec-generation* the table was made in")
       (defparameter *lcode-current* +lcode-none+ "the instance a run loop armed for lcode-written, or none")
       (defparameter *lcode-leave* 0 "1: a write of the armed instance hit one of its code pages")
       (defparameter *lcode-check* 0 "1: compare a block's words on every entry (the lockstep harness)")
       (defparameter *lcode-blocks* 0 "blocks put in the table (translated)")
       (defparameter *lcode-found* 0 "blocks found by content (compared and equal) where the fast table had none")
       (defparameter *lcode-bumps* 0 "new epochs: writes that hit a code page")
       (defparameter *lcode-stale* 0 "check mode: blocks whose memory changed with no write told")
       (defparameter *lcode-entered* 0 "blocks run")
       (defparameter *lcode-ran* 0 "guest instructions run by blocks")
       (defparameter *lcode-ran-native* 0 "of those, natively")

       (defun lcode-bump (inst)
         "a new epoch for instance INST: its blocks are compared again"
         (declare (type u32 inst))
         (setf (aref *lcode-epoch* inst) *lcode-next*
               (aref *lcode-pages* inst) 0)
         (setq *lcode-next* (wrap 64 (+ *lcode-next* 1))
               *lcode-bumps* (wrap 64 (+ *lcode-bumps* 1)))
         nil)

       (defun lcode-reset ()
         "drop every block (their code is gone with the region, or the table
          is full); every instance starts a new epoch"
         (dotimes (i +lcode-slots+) (setf (aref *lcode-tag* i) 0))
         (setq *lcode-used* 0 *lcode-held* 0 *lcode-generation* *rec-generation*)
         (dotimes (i +lcode-instances+)
           (setf (aref *lcode-epoch* i) *lcode-next* (aref *lcode-pages* i) 0)
           (setq *lcode-next* (wrap 64 (+ *lcode-next* 1))))
         nil)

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
              (/= (logand (aref *lcode-pages* inst) (lcode-range-pages addr nbytes)) 0)
              (progn (lcode-bump inst) t)))

       (defun lcode-written (addr nbytes)
         "the guest's own write (a store, its DMA), for the instance armed by
          the run loop: a hit on a code page leaves the block after it ->
          t then (the ISA's write hook: a native store's block leaves on t)"
         (declare (type u32 addr nbytes))
         (if (and (/= *lcode-current* +lcode-none+) (lcode-wrote *lcode-current* addr nbytes))
             (progn (setq *lcode-leave* 1) t)
             nil))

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
             (let ((tag (aref *lcode-tag* s)))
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
         (setq *lcode-stale* (wrap 64 (+ *lcode-stale* 1)))
         (host-write-string "local code: instance ") (host-write-udec inst)
         (host-write-string ", block at ") (host-write-hex pc 8)
         (host-write-string ": its memory changed and no write was told")
         (host-newline)
         nil)

       (defun lcode-find (inst mem pc)
         "the block of instance INST at PC (its memory MEM), or none: it is
          to be translated (lcode-commit)"
         (declare (type u32 inst pc) (type ,mem-type mem))
         (unless (= *lcode-generation* *rec-generation*) (lcode-reset))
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
                     (progn (setq *lcode-found* (wrap 64 (+ *lcode-found* 1)))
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
           (setf (aref *lcode-tag* s) (+ pc 1)
                 (aref *lcode-at* s) at
                 (aref *lcode-len* s) n
                 (aref *lcode-entry* s) entry
                 (aref *lcode-mask* s) mask)
           (setq *lcode-used* (+ at n)
                 *lcode-held* (+ *lcode-held* 1)
                 *lcode-blocks* (wrap 64 (+ *lcode-blocks* 1)))
           (lcode-checked inst pc s)))

       (defun lcode-commit (inst mem pc n entry mask)
         "the block just written in *rec-code* (*rec-pos* bytes, ENTRY its
          entry in them) for the N words at PC of INST: copied to the
          region and put in the table -> its slot. A full region or table
          drops every block first (rec-reset)"
         (declare (type u32 inst pc n entry) (type u64 mask) (type ,mem-type mem))
         (let ((at (if (lcode-room-p n) (host-code-commit *rec-code* *rec-pos*) +code-full+)))
           (declare (type u32 at))
           (when (= at +code-full+)
             (rec-reset)
             (setq *rec-resets* (+ *rec-resets* 1))
             (setq at (host-code-commit *rec-code* *rec-pos*)))
           (unless (= *lcode-generation* *rec-generation*) (lcode-reset))
           (lcode-insert inst mem pc n (+ at entry) mask)))

       (defun lcode-count-run (slot n)
         "count a run of block SLOT that ran N guest instructions (the first N)"
         (declare (type u32 slot n))
         (setq *lcode-entered* (wrap 64 (+ *lcode-entered* 1))
               *lcode-ran* (wrap 64 (+ *lcode-ran* n))
               *lcode-ran-native* (wrap 64 (+ *lcode-ran-native*
                                              (logcount (if (>= n 64)
                                                            (aref *lcode-mask* slot)
                                                            (logand (aref *lcode-mask* slot) (- (ash 1 n) 1)))))))
         n))))
