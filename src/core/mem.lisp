;;;; mem.lisp - the guest's main memory, as host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Main memory (the PS3's 32-bit effective address space as the PPU and the
;;;; MFC see it) is provided by the platform: a resolute maps it so that loads
;;;; and stores are plain host memory accesses. The reference implementation
;;;; below is a sparse byte store, enough for ECL to run tests.
;;;; The n-bit host accesses assemble bytes in *MEM-LAYOUT*'s order
;;;; (big-endian); an access says its own order (MEM-READ's ORDER, DEFMEM).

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
    (and (> n 8) (not (eq (mem-order-key order env) *mem-layout*)))))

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

;;; ---- the ISA's memory ---------------------------------------------------------------
;;;
;;;   (defmem mips :order :le :addr-width 32 [:bus mips-bus])
;;;   (mem n a) (set-mem n a v)   an access in the ISA's order at (ea a)
;;;   (ea x)                      (wrap addr-width x): the effective address
;;;   (mem-order)                 the ISA's order, :be or :le
;;; With :bus PREFIX, (mem 32 a) is (PREFIX-read32 (wrap 32 a)) and (set-mem
;;; 32 a v) (PREFIX-write32 (wrap 32 a) (wrap 32 v)): a machine's bus, whose
;;; functions read and write values in the ISA's order.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mems* (make-hash-table :test 'eq) "state type -> its memory plist")

  (defun find-mem (key &optional (errorp t))
    (or (gethash (isa-key key) *mems*)
        (and errorp (error "no memory is declared for ~S (DEFMEM)" key))))

  (defun env-mem (env form) (find-mem (isa-in-scope env form)))

  (defun bus-fn (prefix dir n)
    (intern (format nil "~A-~A~D" (symbol-name prefix) dir n) (symbol-package prefix))))

(defmacro defmem (state &key (order :be) (addr-width 32) bus)
  "declare the memory of the ISA of state type STATE: its byte ORDER (a
   keyword or a model form), ADDR-WIDTH, and optionally a machine's BUS"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',state *mems*) '(:order ,order :addr-width ,addr-width :bus ,bus))
     ',state))

(defmacro ea (x &environment env)
  `(wrap ,(getf (env-mem env `(ea ,x)) :addr-width) ,x))

(defmacro mem-order (&environment env)
  (mem-order-key (getf (env-mem env '(mem-order)) :order) env))

(defmacro mem (n a &environment env)
  (let ((m (env-mem env `(mem ,n))))
    (if (getf m :bus)
        `(,(bus-fn (getf m :bus) "READ" n) (wrap 32 ,a))
        `(mem-read ,n (ea ,a) ,(mem-order-key (getf m :order) env)))))

(defmacro set-mem (n a v &environment env)
  (let ((m (env-mem env `(set-mem ,n))))
    (if (getf m :bus)
        `(,(bus-fn (getf m :bus) "WRITE" n) (wrap 32 ,a) (wrap ,n ,v))
        `(mem-write ,n (ea ,a) ,v ,(mem-order-key (getf m :order) env)))))

;; a 64-bit FNV-1a hash of BYTES of guest memory at EA: what a cache of
;; data derived from guest memory (textures) compares to see a change
(defhost host-mem-hash ((ea (unsigned-byte 32)) (bytes (unsigned-byte 32))) (unsigned-byte 64)
  (let ((h #xCBF29CE484222325))
    (dotimes (i bytes h)
      (setq h (ldb (byte 64 0) (* (logxor h (host-mem-read8 (ldb (byte 32 0) (+ ea i)))) #x100000001B3))))))
