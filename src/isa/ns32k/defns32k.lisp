;;;; defns32k.lisp - encoding registry and instruction definition macro for the NS32000 family.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ns32k)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defstruct (ns32k-enc (:conc-name ne-))
    name pattern models hbytes idbits seed ops im also)

  (defparameter *ns32k-encs* (make-hash-table :test #'eq)
    "generated NS32000 encodings keyed by instruction symbol")

  (defparameter *ns32k-enc-list* nil
    "generated NS32000 encodings in table order")

  (defun ns32k-enc-of (name)
    (or (gethash name *ns32k-encs*)
        (error "ns32k: unknown instruction encoding ~S" name)))

  (defun ns32k-encodings (model)
    "all generated encodings present on MODEL keyword"
    (remove-if-not (lambda (e) (member model (ne-models e))) (reverse *ns32k-enc-list*))))

(defmacro defns32kenc (name pattern &key in hbytes idbits seed ops im also)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (let ((e (make-ns32k-enc :name ',name :pattern ,pattern :models ',in
                              :hbytes ,hbytes :idbits ,idbits :seed ,seed
                              :ops ,ops :im ,im :also ',also)))
       (setf (gethash ',name *ns32k-encs*) e)
       (push e *ns32k-enc-list*))))

(defmacro with-ns32k-model-mem (m &body body)
  "Bind model-specialized memory, MMU and operand helpers for NS32000 model M at compile time."
  `(macrolet ((ns32k-lmr (c r v) `(,(ns32k-sym ,m 'lmr) ,c ,r ,v))
              (ns32k-mmu-validate (c va wp) `(,(ns32k-sym ,m 'mmu-validate) ,c ,va ,wp))
              (ns32k-r8-space (c a u) `(,(ns32k-sym ,m 'r8-space) ,c ,a ,u))
              (ns32k-w8-space (c a v u) `(,(ns32k-sym ,m 'w8-space) ,c ,a ,v ,u))
              (ns32k-r8 (c a) `(,(ns32k-sym ,m 'r8) ,c ,a))
              (ns32k-w8 (c a v) `(,(ns32k-sym ,m 'w8) ,c ,a ,v))
              (ns32k-r16 (c a) `(,(ns32k-sym ,m 'r16) ,c ,a))
              (ns32k-w16 (c a v) `(,(ns32k-sym ,m 'w16) ,c ,a ,v))
              (ns32k-r32 (c a) `(,(ns32k-sym ,m 'r32) ,c ,a))
              (ns32k-w32 (c a v) `(,(ns32k-sym ,m 'w32) ,c ,a ,v))
              (ns32k-r64 (c a) `(,(ns32k-sym ,m 'r64) ,c ,a))
              (ns32k-w64 (c a v) `(,(ns32k-sym ,m 'w64) ,c ,a ,v))
              (ns32k-rmem (c a b) `(,(ns32k-sym ,m 'rmem) ,c ,a ,b))
              (ns32k-wmem (c a b v) `(,(ns32k-sym ,m 'wmem) ,c ,a ,b ,v))
              (ns32k-rmem-space (c a b u) `(,(ns32k-sym ,m 'rmem-space) ,c ,a ,b ,u))
              (ns32k-wmem-space (c a b v u) `(,(ns32k-sym ,m 'wmem-space) ,c ,a ,b ,v ,u))
              (ns32k-push32 (c v) `(,(ns32k-sym ,m 'push32) ,c ,v))
              (ns32k-pop32 (c) `(,(ns32k-sym ,m 'pop32) ,c))
              (ns32k-push16 (c v) `(,(ns32k-sym ,m 'push16) ,c ,v))
              (ns32k-pop16 (c) `(,(ns32k-sym ,m 'pop16) ,c))
              (ns32k-stream-u8 (c) `(,(ns32k-sym ,m 'stream-u8) ,c))
              (ns32k-stream-be16 (c) `(,(ns32k-sym ,m 'stream-be16) ,c))
              (ns32k-stream-be32 (c) `(,(ns32k-sym ,m 'stream-be32) ,c))
              (ns32k-stream-be64 (c) `(,(ns32k-sym ,m 'stream-be64) ,c))
              (ns32k-stream-disp (c) `(,(ns32k-sym ,m 'stream-disp) ,c))
              (ns32k-prep1 (c g1 b1 f1) `(,(ns32k-sym ,m 'prep1) ,c ,g1 ,b1 ,f1))
              (ns32k-prep2 (c g1 b1 f1 g2 b2 f2) `(,(ns32k-sym ,m 'prep2) ,c ,g1 ,b1 ,f1 ,g2 ,b2 ,f2))
              (ns32k-op-read32 (c s b r) `(,(ns32k-sym ,m 'op-read32) ,c ,s ,b ,r))
              (ns32k-op-write32 (c s b v r) `(,(ns32k-sym ,m 'op-write32) ,c ,s ,b ,v ,r))
              (ns32k-op-read64 (c s b r) `(,(ns32k-sym ,m 'op-read64) ,c ,s ,b ,r))
              (ns32k-op-write64 (c s b v r) `(,(ns32k-sym ,m 'op-write64) ,c ,s ,b ,v ,r))
              (ns32k-bit-op (c g1 g2 b md) `(,(ns32k-sym ,m 'bit-op) ,c ,g1 ,g2 ,b ,md))
              (ns32k-bf-extract (c bs ds os l b) `(,(ns32k-sym ,m 'bf-extract) ,c ,bs ,ds ,os ,l ,b))
              (ns32k-bf-insert (c ss bs os l b) `(,(ns32k-sym ,m 'bf-insert) ,c ,ss ,bs ,os ,l ,b))
              (ns32k-do-movs (c o sz tr) `(,(ns32k-sym ,m 'do-movs) ,c ,o ,sz ,tr))
              (ns32k-do-cmps (c o sz tr) `(,(ns32k-sym ,m 'do-cmps) ,c ,o ,sz ,tr))
              (ns32k-do-skps (c o sz tr) `(,(ns32k-sym ,m 'do-skps) ,c ,o ,sz ,tr))
              (ns32k-do-cxp-desc (c d) `(,(ns32k-sym ,m 'do-cxp-desc) ,c ,d)))
     ,@body))

(defmacro defns32k (name (&key models) &body body)
  "attach semantics BODY to generated encoding NAME on every applicable model"
  (let* ((e (ns32k-enc-of name))
         (hb (ne-hbytes e))
         (active (ns32k-models))
         (target-models (remove-if-not
                         (lambda (m)
                           (and (member m (ne-models e))
                                (or (null models) (member m models))))
                         active)))
    `(progn
       ,@(mapcar (lambda (m)
                   `(definsn ,(ns32k-model-isa m) ,name ,(ne-pattern e)
                      (setf (ns32k-npc cpu) (n32 (+ (ns32k-pc cpu) ,hb)))
                      (with-ns32k-model-mem ,m
                        ,@body)
                      0))
                 target-models))))
