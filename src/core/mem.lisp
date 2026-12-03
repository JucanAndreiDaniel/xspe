;;;; mem.lisp - the guest's main memory, as host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Main memory (the PS3's 32-bit effective address space as the PPU and the
;;;; MFC see it) is provided by the platform: a resolute maps it so that loads
;;;; and stores are plain host memory accesses. The reference implementation
;;;; below is a sparse byte store, enough for ECL to run tests.
;;;; The n-bit host accesses assemble bytes in *MEM-LAYOUT*'s order
;;;; (big-endian); an access says its own order (MEM-READ's ORDER, DEFMEM).
;;;;
;;;; A second memory, the wide space, is for guests whose addresses do not
;;;; fit in 32 bits (A64 on the Switch: a 39-bit space). It is sparse: a
;;;; resolute reserves 2^bits bytes of address space (HOST-WMEM-RESERVE) and
;;;; the host system gives a page its memory when it is first touched; the
;;;; reference is a table of 4 KiB pages. Its accesses assemble bytes
;;;; little-endian, *WMEM-LAYOUT*. An ISA's memory is the wide space when
;;;; its DEFMEM says :space BITS; the flat 4 GiB stays every other ISA's, as
;;;; it was: nothing of the wide space is in their expansions.

(in-package :core)

(defvar *guest-memory* (make-hash-table)
  "Reference implementation only: page number -> 4 KiB byte vector")

(defun guest-page (ea)
  (let ((pn (ash ea -12)))
    (or (gethash pn *guest-memory*)
        (setf (gethash pn *guest-memory*)
              (make-array 4096 :element-type '(unsigned-byte 8) :initial-element 0)))))

(defhost host-mem-read8 ((ea (unsigned-byte 32))) (unsigned-byte 8)
  (aref (guest-page ea) (logand ea 4095)))

(defhost host-mem-write8 ((ea (unsigned-byte 32)) (value (unsigned-byte 8))) nil
  (setf (aref (guest-page ea) (logand ea 4095)) value)
  nil)

(defhost host-mem-read16 ((ea (unsigned-byte 32))) (unsigned-byte 16)
  (logior (ash (host-mem-read8 ea) 8) (host-mem-read8 (ldb (byte 32 0) (+ ea 1)))))
(defhost host-mem-read32 ((ea (unsigned-byte 32))) (unsigned-byte 32)
  (logior (ash (host-mem-read16 ea) 16) (host-mem-read16 (ldb (byte 32 0) (+ ea 2)))))
(defhost host-mem-read64 ((ea (unsigned-byte 32))) (unsigned-byte 64)
  (logior (ash (host-mem-read32 ea) 32) (host-mem-read32 (ldb (byte 32 0) (+ ea 4)))))
(defhost host-mem-read128 ((ea (unsigned-byte 32))) (unsigned-byte 128)
  (logior (ash (host-mem-read64 ea) 64) (host-mem-read64 (ldb (byte 32 0) (+ ea 8)))))

(defhost host-mem-write16 ((ea (unsigned-byte 32)) (value (unsigned-byte 16))) nil
  (host-mem-write8 ea (ldb (byte 8 8) value))
  (host-mem-write8 (ldb (byte 32 0) (+ ea 1)) (ldb (byte 8 0) value)))
(defhost host-mem-write32 ((ea (unsigned-byte 32)) (value (unsigned-byte 32))) nil
  (host-mem-write16 ea (ldb (byte 16 16) value))
  (host-mem-write16 (ldb (byte 32 0) (+ ea 2)) (ldb (byte 16 0) value)))
(defhost host-mem-write64 ((ea (unsigned-byte 32)) (value (unsigned-byte 64))) nil
  (host-mem-write32 ea (ldb (byte 32 32) value))
  (host-mem-write32 (ldb (byte 32 0) (+ ea 4)) (ldb (byte 32 0) value)))
(defhost host-mem-write128 ((ea (unsigned-byte 32)) (value (unsigned-byte 128))) nil
  (host-mem-write64 ea (ldb (byte 64 64) value))
  (host-mem-write64 (ldb (byte 32 0) (+ ea 8)) (ldb (byte 64 0) value)))

;;; ---- the wide space ----------------------------------------------------------------
;;; Addresses of 64 bits, which the ISA's DEFMEM masks to its :space bits
;;; before the access (WMEM-READ's EA is in the space).

(defvar *guest-wide-memory* (make-hash-table)
  "Reference implementation only: page number -> 4 KiB byte vector, of the wide space")

(defun guest-wide-page (ea)
  (let ((pn (ash ea -12)))
    (or (gethash pn *guest-wide-memory*)
        (setf (gethash pn *guest-wide-memory*)
              (make-array 4096 :element-type '(unsigned-byte 8) :initial-element 0)))))

;; reserve the wide space, 2^BITS bytes: once, before its first access. The
;; reference needs nothing
(defhost host-wmem-reserve ((bits (unsigned-byte 8))) nil nil)

(defhost host-wmem-read8 ((ea (unsigned-byte 64))) (unsigned-byte 8)
  (aref (guest-wide-page ea) (logand ea 4095)))
(defhost host-wmem-write8 ((ea (unsigned-byte 64)) (value (unsigned-byte 8))) nil
  (setf (aref (guest-wide-page ea) (logand ea 4095)) value)
  nil)
(defhost host-wmem-read16 ((ea (unsigned-byte 64))) (unsigned-byte 16)
  (logior (host-wmem-read8 ea) (ash (host-wmem-read8 (ldb (byte 64 0) (+ ea 1))) 8)))
(defhost host-wmem-read32 ((ea (unsigned-byte 64))) (unsigned-byte 32)
  (logior (host-wmem-read16 ea) (ash (host-wmem-read16 (ldb (byte 64 0) (+ ea 2))) 16)))
(defhost host-wmem-read64 ((ea (unsigned-byte 64))) (unsigned-byte 64)
  (logior (host-wmem-read32 ea) (ash (host-wmem-read32 (ldb (byte 64 0) (+ ea 4))) 32)))
(defhost host-wmem-read128 ((ea (unsigned-byte 64))) (unsigned-byte 128)
  (logior (host-wmem-read64 ea) (ash (host-wmem-read64 (ldb (byte 64 0) (+ ea 8))) 64)))
(defhost host-wmem-write16 ((ea (unsigned-byte 64)) (value (unsigned-byte 16))) nil
  (host-wmem-write8 ea (ldb (byte 8 0) value))
  (host-wmem-write8 (ldb (byte 64 0) (+ ea 1)) (ldb (byte 8 8) value)))
(defhost host-wmem-write32 ((ea (unsigned-byte 64)) (value (unsigned-byte 32))) nil
  (host-wmem-write16 ea (ldb (byte 16 0) value))
  (host-wmem-write16 (ldb (byte 64 0) (+ ea 2)) (ldb (byte 16 16) value)))
(defhost host-wmem-write64 ((ea (unsigned-byte 64)) (value (unsigned-byte 64))) nil
  (host-wmem-write32 ea (ldb (byte 32 0) value))
  (host-wmem-write32 (ldb (byte 64 0) (+ ea 4)) (ldb (byte 32 32) value)))
(defhost host-wmem-write128 ((ea (unsigned-byte 64)) (value (unsigned-byte 128))) nil
  (host-wmem-write64 ea (ldb (byte 64 0) value))
  (host-wmem-write64 (ldb (byte 64 0) (+ ea 8)) (ldb (byte 64 64) value)))

;;; ---- byte order (docs/norm.md, topic 8) ----------------------------------------
;;;
;;; The order in which an n-bit HOST-MEM-READ assembles bytes is the core
;;; memory's layout, *MEM-LAYOUT*: the host's concern, a build constant
;;; (:be today). Every access says its own byte order, and the expansion
;;; swaps exactly when that order differs from the layout.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mem-layout* :be "the byte order of the core memory's n-bit accesses: :be or :le")

  (defun mem-order-key (order env)
    "ORDER (:be, :le, :big, :little, or a form that expands to one in ENV) as :be or :le"
    (let ((o (if (keywordp order) order (static-value order env))))
      (ecase o ((:be :big) :be) ((:le :little) :le))))

  (defun mem-swap-p (n order env)
    (and (> n 8) (not (eq (mem-order-key order env) *mem-layout*))))

  (defvar *wmem-layout* :le "the byte order of the wide space's n-bit accesses")

  (defun wmem-swap-p (n order env)
    (and (> n 8) (not (eq (mem-order-key order env) *wmem-layout*)))))

;; (mem-read n ea [order]) / (mem-write n ea value [order]): an n-bit access
;; in byte order ORDER (:be or :le; a model form; default :be, the
;; pre-norm spelling), n one of 8 16 32 64 128; ea is taken modulo 2^32
(defmacro mem-read (n ea &optional (order :be) &environment env)
  (let ((read `(,(ecase n (8 'host-mem-read8) (16 'host-mem-read16) (32 'host-mem-read32)
                         (64 'host-mem-read64) (128 'host-mem-read128))
                (ldb (byte 32 0) ,ea))))
    (if (mem-swap-p n order env) `(bswap ,n ,read) read)))

(defmacro mem-write (n ea value &optional (order :be) &environment env)
  `(,(ecase n (8 'host-mem-write8) (16 'host-mem-write16) (32 'host-mem-write32)
              (64 'host-mem-write64) (128 'host-mem-write128))
    (ldb (byte 32 0) ,ea)
    ,(if (mem-swap-p n order env) `(bswap ,n (ldb (byte ,n 0) ,value)) `(ldb (byte ,n 0) ,value))))

;; (wmem-read n ea [order]) / (wmem-write n ea value [order]): an n-bit
;; access of the wide space at EA (64 bits, already in the space), in byte
;; order ORDER (default :le, the space's own)
(defmacro wmem-read (n ea &optional (order :le) &environment env)
  (let ((read `(,(ecase n (8 'host-wmem-read8) (16 'host-wmem-read16) (32 'host-wmem-read32)
                         (64 'host-wmem-read64) (128 'host-wmem-read128))
                ,ea)))
    (if (wmem-swap-p n order env) `(bswap ,n ,read) read)))

(defmacro wmem-write (n ea value &optional (order :le) hook &environment env)
  (let ((a (gensym "A"))
        (fn (ecase n (8 'host-wmem-write8) (16 'host-wmem-write16) (32 'host-wmem-write32)
                     (64 'host-wmem-write64) (128 'host-wmem-write128)))
        (val (if (wmem-swap-p n order env) `(bswap ,n (ldb (byte ,n 0) ,value)) `(ldb (byte ,n 0) ,value))))
    (if hook
        `(let ((,a ,ea))
           (,fn ,a ,val)
           (,hook ,a ,(floor n 8))
           nil)
        `(,fn ,ea ,val))))

;; (smem-read slot bits n ea [order]) / (smem-write slot bits n ea value [order] [hook]):
;; an n-bit access of a per-state byte-array secondary space (SLOT cpu) of
;; size 2^BITS (e.g. the SPU's 256 KiB local store), wrapping modulo 2^BITS
(defmacro smem-read (slot bits n ea &optional (order :le) &environment env)
  (let ((mask (1- (ash 1 bits)))
        (k (floor n 8))
        (be (eq (mem-order-key order env) :be))
        (a (gensym "A")))
    (if (= k 1)
        `(aref (,slot cpu) (logand ,ea ,mask))
        `(let ((,a ,ea))
           (the (unsigned-byte ,n)
                (logior ,@(loop for i below k
                                for shift = (* 8 (if be (- k 1 i) i))
                                collect `(ash (the (unsigned-byte ,n)
                                                   (aref (,slot cpu) (logand (+ ,a ,i) ,mask)))
                                              ,shift))))))))

(defmacro smem-write (slot bits n ea value &optional (order :le) hook &environment env)
  (let ((mask (1- (ash 1 bits)))
        (k (floor n 8))
        (be (eq (mem-order-key order env) :be))
        (a (gensym "A"))
        (v (gensym "V")))
    (if (= k 1)
        `(let ((,a ,ea))
           (setf (aref (,slot cpu) (logand ,a ,mask)) (ldb (byte 8 0) ,value))
           ,@(when hook `((,hook cpu ,a 1)))
           nil)
        `(let ((,a ,ea) (,v (ldb (byte ,n 0) ,value)))
           (declare (type (unsigned-byte ,n) ,v))
           ,@(loop for i below k
                   for shift = (* 8 (if be (- k 1 i) i))
                   collect `(setf (aref (,slot cpu) (logand (+ ,a ,i) ,mask)) (ldb (byte 8 ,shift) ,v)))
           ,@(when hook `((,hook cpu ,a ,k)))
           nil))))

;;; ---- the ISA's memory ---------------------------------------------------------------
;;;
;;;   (defmem mips :order :le :addr-width 32 [:bus mips-bus] [:space bits] [:slot acc]
;;;                [:instances n] [:write-hook fn])
;;;   (mem n a) (set-mem n a v)   an access in the ISA's order at (ea a)
;;;   (ea x)                      (wrap addr-width x): the effective address
;;;   (mem-order)                 the ISA's order, :be or :le
;;; With :bus PREFIX, (mem 32 a) is (PREFIX-read32 (wrap 32 a)) and (set-mem
;;; 32 a v) (PREFIX-write32 (wrap 32 a) (wrap 32 v)): a machine's bus, whose
;;; functions read and write values in the ISA's order. With :space BITS,
;;; the accesses are in a declared secondary space of 2^BITS bytes: the
;;; global wide space (WMEM-READ / WMEM-WRITE) when :slot is absent, or a
;;; per-state wrapping byte array (SMEM-READ / SMEM-WRITE on (SLOT cpu))
;;; when :slot is given. A declared secondary space also defines a no-op
;;; write hook (<state>-mem-wrote cpu addr nbytes) that a recompiler may
;;; redefine to invalidate code pages, and optional :instances N declares
;;; per-instance local code memory (N instances of 2^BITS bytes).

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mems* (make-hash-table :test 'eq) "state type -> its memory plist")

  (defun find-mem (key &optional (errorp t))
    (or (gethash (isa-key key) *mems*)
        (and errorp (error "no memory is declared for ~S (DEFMEM)" key))))

  (defun env-mem (env form) (find-mem (isa-in-scope env form)))

  (defun bus-fn (prefix dir n)
    (intern (format nil "~A-~A~D" (symbol-name prefix) dir n) (symbol-package prefix))))

(defmacro defmem (state &key (order :be) (addr-width 32) bus space slot instances write-hook)
  "declare the memory of the ISA of state type STATE: its byte ORDER (a
   keyword or a model form), ADDR-WIDTH, and optionally a machine's BUS,
   or a secondary SPACE of 2^BITS bytes (global wide space, or per-state
   byte array SLOT, with optional per-instance count INSTANCES and
   WRITE-HOOK called on writes)"
  (let* ((hook (when space
                 (or write-hook
                     (intern (format nil "~A-MEM-WROTE" (symbol-name state)) (symbol-package state)))))
         (atype (if (> addr-width 32) 'u64 'u32)))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',state *mems*)
               '(:order ,order :addr-width ,addr-width :bus ,bus :space ,space :slot ,slot
                 :instances ,instances :write-hook ,hook)))
       ,@(when hook
           (if slot
               `((defun ,hook (cpu addr nbytes)
                   "the write hook of a space held in the state: NBYTES were written at ADDR -> true when
                    code was written over (recompiled code then leaves its block). Empty here; a
                    recompiler whose guest keeps code in the space redefines it"
                   (declare (type ,state cpu) (type ,atype addr) (type u32 nbytes) (ignore cpu addr nbytes))
                   (the boolean nil)))
               `((defun ,hook (addr nbytes)
                   "the write hook of the wide space, as the one of a space held in a state"
                   (declare (type ,atype addr) (type u32 nbytes) (ignore addr nbytes))
                   (the boolean nil)))))
       ',state)))

(defmacro ea (x &environment env)
  `(wrap ,(getf (env-mem env `(ea ,x)) :addr-width) ,x))

(defmacro mem-order (&environment env)
  (mem-order-key (getf (env-mem env '(mem-order)) :order) env))

(defmacro mem (n a &environment env)
  (let ((m (env-mem env `(mem ,n))))
    (cond ((getf m :bus) `(,(bus-fn (getf m :bus) "READ" n) (wrap 32 ,a)))
          ((and (getf m :space) (getf m :slot))
           `(smem-read ,(getf m :slot) ,(getf m :space) ,n (ldb (byte ,(getf m :space) 0) ,a)
                       ,(mem-order-key (getf m :order) env)))
          ((getf m :space)
           `(wmem-read ,n (ldb (byte ,(getf m :space) 0) ,a) ,(mem-order-key (getf m :order) env)))
          (t `(mem-read ,n (ea ,a) ,(mem-order-key (getf m :order) env))))))

(defmacro set-mem (n a v &environment env)
  (let ((m (env-mem env `(set-mem ,n))))
    (cond ((getf m :bus) `(,(bus-fn (getf m :bus) "WRITE" n) (wrap 32 ,a) (wrap ,n ,v)))
          ((and (getf m :space) (getf m :slot))
           `(smem-write ,(getf m :slot) ,(getf m :space) ,n (ldb (byte ,(getf m :space) 0) ,a) ,v
                        ,(mem-order-key (getf m :order) env) ,(getf m :write-hook)))
          ((getf m :space)
           `(wmem-write ,n (ldb (byte ,(getf m :space) 0) ,a) ,v
                        ,(mem-order-key (getf m :order) env) ,(getf m :write-hook)))
          (t `(mem-write ,n (ea ,a) ,v ,(mem-order-key (getf m :order) env))))))

;;; ---- compare-and-swap ------------------------------------------------------------
;;;
;;; (mem-cas n ea old new [order]), (wmem-cas n ea old new [order]): the
;;; n-bit word at EA (n one of 8 16 32 64), in byte order ORDER, is OLD:
;;; it becomes NEW -> 1; it is not -> 0, nothing written. One step that no
;;; other compare-and-swap or store of another host thread splits: the
;;; guest's exclusives and reservations in a build whose guest threads are
;;; host threads (XSPE_THREADS=host, src/sched/host.lisp, each ISA's CAS
;;; switch). (wmem-cas128 ea oldlo oldhi newlo newhi): the 16 bytes at EA,
;;; 16-aligned, the low doubleword first (A64's pair of doublewords).
;;; (cas-mem n a old new) and (cas-mem128 a oldlo oldhi newlo newhi) are
;;; the ISA's memory's, as MEM is (the 128-bit one the wide space's only).

(defhost host-mem-cas32 ((ea (unsigned-byte 32)) (old (unsigned-byte 32)) (new (unsigned-byte 32)))
    (unsigned-byte 8)
  (if (= (host-mem-read32 ea) old) (progn (host-mem-write32 ea new) 1) 0))
(defhost host-mem-cas64 ((ea (unsigned-byte 32)) (old (unsigned-byte 64)) (new (unsigned-byte 64)))
    (unsigned-byte 8)
  (if (= (host-mem-read64 ea) old) (progn (host-mem-write64 ea new) 1) 0))

(defhost host-wmem-cas8 ((ea (unsigned-byte 64)) (old (unsigned-byte 8)) (new (unsigned-byte 8)))
    (unsigned-byte 8)
  (if (= (host-wmem-read8 ea) old) (progn (host-wmem-write8 ea new) 1) 0))
(defhost host-wmem-cas16 ((ea (unsigned-byte 64)) (old (unsigned-byte 16)) (new (unsigned-byte 16)))
    (unsigned-byte 8)
  (if (= (host-wmem-read16 ea) old) (progn (host-wmem-write16 ea new) 1) 0))
(defhost host-wmem-cas32 ((ea (unsigned-byte 64)) (old (unsigned-byte 32)) (new (unsigned-byte 32)))
    (unsigned-byte 8)
  (if (= (host-wmem-read32 ea) old) (progn (host-wmem-write32 ea new) 1) 0))
(defhost host-wmem-cas64 ((ea (unsigned-byte 64)) (old (unsigned-byte 64)) (new (unsigned-byte 64)))
    (unsigned-byte 8)
  (if (= (host-wmem-read64 ea) old) (progn (host-wmem-write64 ea new) 1) 0))
(defhost host-wmem-cas128 ((ea (unsigned-byte 64)) (oldlo (unsigned-byte 64)) (oldhi (unsigned-byte 64))
                           (newlo (unsigned-byte 64)) (newhi (unsigned-byte 64)))
    (unsigned-byte 8)
  (if (and (= (host-wmem-read64 ea) oldlo) (= (host-wmem-read64 (ldb (byte 64 0) (+ ea 8))) oldhi))
      (progn (host-wmem-write64 ea newlo) (host-wmem-write64 (ldb (byte 64 0) (+ ea 8)) newhi) 1)
      0))

(defmacro mem-cas (n ea old new &optional (order :be) &environment env)
  (let ((swap (mem-swap-p n order env)))
    `(,(ecase n (32 'host-mem-cas32) (64 'host-mem-cas64))
      (ldb (byte 32 0) ,ea)
      ,(if swap `(bswap ,n (ldb (byte ,n 0) ,old)) `(ldb (byte ,n 0) ,old))
      ,(if swap `(bswap ,n (ldb (byte ,n 0) ,new)) `(ldb (byte ,n 0) ,new)))))

(defmacro wmem-cas (n ea old new &optional (order :le) &environment env)
  (let ((swap (wmem-swap-p n order env)))
    `(,(ecase n (8 'host-wmem-cas8) (16 'host-wmem-cas16) (32 'host-wmem-cas32) (64 'host-wmem-cas64))
      ,ea
      ,(if swap `(bswap ,n (ldb (byte ,n 0) ,old)) `(ldb (byte ,n 0) ,old))
      ,(if swap `(bswap ,n (ldb (byte ,n 0) ,new)) `(ldb (byte ,n 0) ,new)))))

(defmacro wmem-cas128 (ea oldlo oldhi newlo newhi)
  `(host-wmem-cas128 ,ea ,oldlo ,oldhi ,newlo ,newhi))

(defmacro cas-mem (n a old new &environment env)
  (let ((m (env-mem env `(cas-mem ,n))))
    (cond ((getf m :bus) (error "CAS-MEM: no compare-and-swap through a machine's bus"))
          ((getf m :space)
           `(wmem-cas ,n (ldb (byte ,(getf m :space) 0) ,a) ,old ,new ,(mem-order-key (getf m :order) env)))
          (t `(mem-cas ,n (ea ,a) ,old ,new ,(mem-order-key (getf m :order) env))))))

(defmacro cas-mem128 (a oldlo oldhi newlo newhi &environment env)
  (let ((m (env-mem env '(cas-mem128))))
    (unless (and (getf m :space) (eq (mem-order-key (getf m :order) env) *wmem-layout*))
      (error "CAS-MEM128: only in the wide space, in its order"))
    `(wmem-cas128 (ldb (byte ,(getf m :space) 0) ,a) ,oldlo ,oldhi ,newlo ,newhi)))

;;; ---- the lock of a 128-byte line ---------------------------------------------------
;;;
;;; (line-locked ea body...): BODY with the stripe of the 128-byte line that
;;; holds EA (either space) taken, -> BODY's value. In a build whose guest
;;; threads are host threads, each reservation store takes its line's
;;; stripe: the SPU's putllc (compare and copy of the 128 bytes, more than a
;;; host compare-and-swap does), its getllar and putlluc, and the PPU's and
;;; A64's store-exclusives (their compare-and-swap inside). So they are
;;; atomic with each other. A plain store of another thread takes no stripe:
;;; it can still fall between a putllc's compare and its copy, and be lost
;;; (the limit of this lock; a value-based monitor has the same).
;;; One thread has no other to wait for: the references take nothing.

(defhost host-line-lock ((ea (unsigned-byte 64))) nil
  nil)
(defhost host-line-unlock ((ea (unsigned-byte 64))) nil
  nil)

(defmacro line-locked (ea &body body)
  (let ((a (gensym "EA")) (r (gensym "R")))
    `(let ((,a ,ea))
       (host-line-lock ,a)
       (let ((,r (progn ,@body)))
         (host-line-unlock ,a)
         ,r))))

;; a 64-bit FNV-1a hash of BYTES of guest memory at EA: what a cache of
;; data derived from guest memory (textures) compares to see a change
(defhost host-mem-hash ((ea (unsigned-byte 32)) (bytes (unsigned-byte 32))) (unsigned-byte 64)
  (let ((h #xCBF29CE484222325))
    (dotimes (i bytes h)
      (setq h (ldb (byte 64 0) (* (logxor h (host-mem-read8 (ldb (byte 32 0) (+ ea i)))) #x100000001B3))))))
