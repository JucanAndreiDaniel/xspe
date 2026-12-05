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
;;; With :bus PREFIX (a symbol, or a model form giving one or nil), (mem 32
;;; a) is (PREFIX-read32 (wrap 32 a)) and (set-mem 32 a v)
;;; (PREFIX-write32 (wrap 32 a) (wrap 32 v)), the address wrapped to
;;; :addr-width when it is wider than 32 (A64's 64): a machine's bus, whose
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
    (intern (format nil "~A-~A~D" (symbol-name prefix) dir n) (symbol-package prefix)))

  (defun mem-bus (m env)
    "the bus prefix of the memory plist M in ENV: its :bus, a symbol or a
     model form that expands to one (or to nil, no bus)"
    (let ((b (getf m :bus)))
      (if (consp b) (static-value b env) b))))

(defmacro defmem (state &key (order :be) (addr-width 32) bus space slot instances write-hook host-map)
  "declare the memory of the ISA of state type STATE: its byte ORDER (a
   keyword or a model form), ADDR-WIDTH, and optionally a machine's BUS,
   or a secondary SPACE of 2^BITS bytes (global wide space, or per-state
   byte array SLOT, with optional per-instance count INSTANCES and
   WRITE-HOOK called on writes), and a machine's HOST-MAP (a macro: guest
   address -> 32-bit host offset) for a build whose host map is not :flat"
  (let* ((hook (when space
                 (or write-hook
                     (intern (format nil "~A-MEM-WROTE" (symbol-name state)) (symbol-package state)))))
         (atype (if (> addr-width 32) 'u64 'u32)))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',state *mems*)
               (list :order ',order :addr-width ,addr-width :bus ',bus :space ,space :slot ',slot
                     :instances ,instances :write-hook ',hook
                     ;; a machine's DEFMEM-HOST-MAP may come first
                     :host-map (or ',host-map (getf (gethash ',state *mems*) :host-map)))))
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

;;; ---- the host map: a guest address to an offset in the flat 4 GiB -------------------
;;;
;;; The flat memory's accesses (MEM-READ, MEM-WRITE, MEM-CAS) take a 32-bit
;;; offset. How a guest address becomes that offset is chosen at build time
;;; (the build model's :host-map, XSPE_HOST_MAP, cmake/switch.cmake) and is
;;; semantics: (host-ea a) expands in MEM, SET-MEM and CAS-MEM, so every
;;; tile that reads or writes memory computes it and every proof of a tile
;;; covers it (docs/design.md, "Guest addresses on a 32-bit host"):
;;;
;;;   :flat     the low 32 bits (every build before the i386 host; the PS3's
;;;             PPU, whose effective addresses are 32 bits, and every 32-bit
;;;             guest)
;;;   :r4o28    the generic map for a 64-bit guest with no translation of
;;;             its own on a 32-bit host, the user's {4:28}:
;;;               host = (guest >> 60) << 28 | (guest & #x0FFFFFFF)
;;;             16 regions of 256 MiB. Bits 59:28 are dropped: two addresses
;;;             that differ only there alias. A build with the switch
;;;             mem-alias-check (on in a Debug build) calls host-mem-alias for
;;;             such an address; a release build has no check and no cost.
;;;   (:xor K)  host = (guest XOR K) mod 2^32: relocation by one XOR, its own
;;;             inverse, no table; K a build-time constant
;;;
;;; A machine whose memory map is not the generic one gives its own: DEFMEM's
;;; :host-map NAME, a macro (NAME a) -> the 32-bit offset in core's
;;; vocabulary. It is used only in a build whose map is not :flat, so the
;;; machine's x86-64 builds are unchanged.

;; (defmem-host-map state name): the machine's own map for the memory of state type STATE (src/sys/<m>),
;; a macro NAME: (NAME a) -> the 32-bit offset; used in a build whose map is not :flat
(defmacro defmem-host-map (state name)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (getf (gethash ',state *mems*) :host-map) ',name)
     ',state))

(defhost host-mem-alias ((ea (unsigned-byte 64))) nil
  (error "guest address ~X: its bits 59:28 are dropped by the {4:28} host map (they alias)" ea))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun host-map-kind ()
    "the build's host map: :flat, :r4o28 or (:xor k)"
    (let ((v (getf (find-model 'build nil) :host-map :flat)))
      (cond ((member v '(:flat :r4o28)) v)
            ((and (consp v) (eq (car v) :xor) (integerp (second v))) v)
            (t (error "the build's :host-map ~S: :flat, :r4o28 or (:xor k)" v))))))

(defmacro host-ea-r4o28 (a)
  "the generic {4:28} map of a 64-bit guest address"
  `(logior (ash (ldb (byte 4 60) ,a) 28) (ldb (byte 28 0) ,a)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun host-ea-form (a env)
    "the offset form of MEM, SET-MEM and CAS-MEM: (ea A) as before in a :flat build, else (host-ea A)"
    (declare (ignore env))
    (if (eq (host-map-kind) :flat) `(ea ,a) `(host-ea ,a))))

(defmacro host-ea (a &environment env)
  "guest address A (wrapped to the ISA's address width) -> the 32-bit offset in the flat memory"
  (let* ((m (env-mem env '(host-ea))) (map (host-map-kind)) (aw (getf m :addr-width)))
    (cond ((eq map :flat) `(ea ,a))
          ((getf m :host-map) `(,(getf m :host-map) (wrap ,aw ,a)))
          ((consp map) `(ldb (byte 32 0) (logxor (wrap ,aw ,a) ,(second map))))
          ((<= aw 32) `(wrap 32 ,a))
          ((member :mem-alias-check (build-features))
           (let ((g (gensym "EA")))
             `(let ((,g (wrap ,aw ,a)))
                (unless (= (ldb (byte 32 28) ,g) 0) (host-mem-alias ,g))
                (host-ea-r4o28 ,g))))
          (t `(host-ea-r4o28 (wrap ,aw ,a))))))

(defmacro mem-order (&environment env)
  (mem-order-key (getf (env-mem env '(mem-order)) :order) env))

(defmacro mem (n a &environment env)
  (let* ((m (env-mem env `(mem ,n))) (bus (mem-bus m env)))
    (cond (bus `(,(bus-fn bus "READ" n) (wrap ,(max 32 (getf m :addr-width)) ,a)))
          ((and (getf m :space) (getf m :slot))
           `(smem-read ,(getf m :slot) ,(getf m :space) ,n (ldb (byte ,(getf m :space) 0) ,a)
                       ,(mem-order-key (getf m :order) env)))
          ((getf m :space)
           `(wmem-read ,n (ldb (byte ,(getf m :space) 0) ,a) ,(mem-order-key (getf m :order) env)))
          (t `(mem-read ,n ,(host-ea-form a env) ,(mem-order-key (getf m :order) env))))))

(defmacro set-mem (n a v &environment env)
  (let* ((m (env-mem env `(set-mem ,n))) (bus (mem-bus m env)))
    (cond (bus `(,(bus-fn bus "WRITE" n) (wrap ,(max 32 (getf m :addr-width)) ,a) (wrap ,n ,v)))
          ((and (getf m :space) (getf m :slot))
           `(smem-write ,(getf m :slot) ,(getf m :space) ,n (ldb (byte ,(getf m :space) 0) ,a) ,v
                        ,(mem-order-key (getf m :order) env) ,(getf m :write-hook)))
          ((getf m :space)
           `(wmem-write ,n (ldb (byte ,(getf m :space) 0) ,a) ,v
                        ,(mem-order-key (getf m :order) env) ,(getf m :write-hook)))
          (t `(mem-write ,n ,(host-ea-form a env) ,v ,(mem-order-key (getf m :order) env))))))

;;; ---- compare-and-swap ------------------------------------------------------------
;;;
;;; (mem-cas n ea old new [order]), (wmem-cas n ea old new [order]): the
;;; n-bit word at EA (n one of 8 16 32 64), in byte order ORDER, is OLD:
;;; it becomes NEW -> 1; it is not -> 0, nothing written. One step that no
;;; other compare-and-swap or store of another host thread splits: the
;;; guest's exclusives and reservations in a build whose guest threads are
;;; host threads (XSPE_THREADS_HOST, src/sched/host.lisp, each ISA's CAS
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
    (cond ((mem-bus m env) (error "CAS-MEM: no compare-and-swap through a machine's bus"))
          ((getf m :space)
           `(wmem-cas ,n (ldb (byte ,(getf m :space) 0) ,a) ,old ,new ,(mem-order-key (getf m :order) env)))
          (t `(mem-cas ,n ,(host-ea-form a env) ,old ,new ,(mem-order-key (getf m :order) env))))))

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

;; (line-stored ea): a reservation store has changed the 128-byte line that
;; holds EA, and its stripe is let go. The stores that take a stripe call it
;; in a build whose guest threads are host threads; a system where something
;; sleeps until a line changes (the PS3's SPUs waiting for a lost
;; reservation, src/sys/ps3/lv2/spu.lisp) defines it again to wake the
;; sleeper at the store. A plain store calls nothing.
(declaim (notinline line-stored))
(defun line-stored (ea)
  (declare (type (unsigned-byte 64) ea) (ignorable ea))
  nil)

;; a 64-bit FNV-1a hash of BYTES of guest memory at EA: what a cache of
;; data derived from guest memory (textures) compares to see a change
(defhost host-mem-hash ((ea (unsigned-byte 32)) (bytes (unsigned-byte 32))) (unsigned-byte 64)
  (let ((h #xCBF29CE484222325))
    (dotimes (i bytes h)
      (setq h (ldb (byte 64 0) (* (logxor h (host-mem-read8 (ldb (byte 32 0) (+ ea i)))) #x100000001B3))))))
;; BYTES of guest memory at EA become zero: what a machine's power on (or a
;; clear) gives. The host chooses how: a write of zeros, or pages that it
;; gives back and that come again as zeros when they are next touched (the
;; DOS loader). The reference drops the whole pages, as the latter.
(defhost host-mem-zero ((ea (unsigned-byte 32)) (bytes (unsigned-byte 32))) nil
  (let ((i 0))
    (loop while (< i bytes)
          do (let ((a (ldb (byte 32 0) (+ ea i))))
               (if (and (= (logand a 4095) 0) (<= (+ i 4096) bytes))
                   (progn (remhash (ash a -12) *guest-memory*) (setq i (+ i 4096)))
                   (progn (host-mem-write8 a 0) (setq i (+ i 1))))))
    nil))
