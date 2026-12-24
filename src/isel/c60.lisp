;;;; c60.lisp - CDC's 60-bit central processor as an isel host: tiles from any model's DEFC60 semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/cdc60 (pair name c60, XSPE_PAIR_NAME_cdc60),
;;;; built by the DEFINSN host builder every register host shares
;;;; (host.lisp: INSN-TILES, INSN-HOST), as the PDP-11's (p11.lisp). A tile
;;;; is an instruction whose one write is an X register (the field i) or a
;;;; word of central memory, its operands X registers (j, k) and fields:
;;;; the boolean, shift, mask, count and long-add units (10-23, 36, 37,
;;;; 43, 47) and the SX forms on B0 (an 18-bit constant extended). The
;;;; floating point units' bodies are calls (float.lisp): no tile; an
;;;; SA form writes A and X; a branch writes P. The 60-bit words and the
;;;; one's complement adder (IX: A - B - borrow) are the e-graph's to
;;;; connect with a guest's spelling (the axioms of host-cdc.lisp:
;;;; OC-SUB-BORROW, OC-XOR-ONES).
;;;;
;;;; For cross-ISA guests (outside *SX-STATE-VIEW*), the host declares a
;;;; 60-bit word-addressed memory model (*C60-MEMORY*: 4 guest bytes packed
;;;; little-endian in bits 31..0 of each 60-bit central-memory word; callers
;;;; may pass a pair-specific :memory to C60-HOST), with word-load/store tiles
;;;; derived directly from DEFC60 SA-* multi-result semantics (DERIVE-WORD-MEMORY-TILES:
;;;; SAi B0+K, SAi Bj+K, SAi Xj+K, SAi Xj+Bk, SAi Bj+Bk, SAi Bj-Bk, with Ai recorded
;;;; in :clobbers) and guarded shift/mask variants whose canonical DEFC60 bodies
;;;; remain first in the tile list so SAT proofs always check the real 6600 semantics.
;;;;
;;;; Prices: src/isa/cdc60/cost.lisp (the 6600's unit times, minor cycles).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(c60-host c60-tiles *c60-memory*))

  (defparameter *c60-memory*
    '(:order :le :word-bits 60 :word-bytes 4 :read word-mem :write word-store :address-width 32)
    "CDC 60-bit word-addressed memory model: 4 guest bytes packed little-endian per 60-bit word")

  (defvar *c60-tiles* (make-hash-table :test 'eq) "a model's ISA -> its tiles")
  (defvar *c60-cross-tiles* (make-hash-table :test 'equal) "(isa . memory) -> its cross-ISA tiles (with word memory)")

  (defun c60-tiles (isa)
    "the tiles of model ISA: each instruction with one result (INSN-TILE: an X, A or B register, or a store)"
    (or (gethash isa *c60-tiles*)
        (setf (gethash isa *c60-tiles*) (remove nil (mapcar #'insn-tile (isa-insn-list isa))))))

  (defun c60-cross-tiles (isa &optional (memory *c60-memory*))
    "the cross-ISA tiles of model ISA for word-memory model MEMORY: canonical DEFC60
     register/shift/mask/B-reg tiles (first, so SAT proves against unmodified DEFC60
     semantics), word-memory load/store tiles derived directly from DEFC60 SA-*
     multi-result semantics (DERIVE-WORD-MEMORY-TILES), concrete MX(k) mask constants
     derived from DEFC60 MX, and guarded shift/B-move matching variants"
    (let ((ckey (cons isa memory)))
      (or (gethash ckey *c60-cross-tiles*)
          (setf (gethash ckey *c60-cross-tiles*)
                (let* ((base (let ((*sx-state-view* t))
                               (remove-if-not (lambda (tl)
                                                (and tl
                                                     (or (eq (getf tl :rkind) :i64)
                                                         (equal (getf tl :rkind) '(:rf isa.cdc60::breg 18)))))
                                              (mapcar #'insn-tile (isa-insn-list isa)))))
                       (mx-tile (find 'isa.cdc60::mx base :key (lambda (x) (getf x :op))))
                       (sb-tile (find 'isa.cdc60::sb-xk base :key (lambda (x) (getf x :op))))
                       (m60 (1- (ash 1 60)))
                       (mx-consts
                         (when mx-tile
                           (loop for k from 1 below 60
                                 collect (list :op (list :mx-const 'isa.cdc60::mx k)
                                               :rkind :i64 :params nil :okinds nil
                                               :body (wrap 60 (ash (1- (ash 1 k)) (- 60 k)))))))
                       (sb-zero
                         (when sb-tile
                           (let ((real-body (subst 0 'isa.cdc60::q (getf sb-tile :body))))
                             ;; Canonical real SB-XK(j, 0) body first (for SAT proofs), guarded matcher second
                             (list (list :op '(:sb-xk0 isa.cdc60::sb-xk)
                                         :rkind '(:rf isa.cdc60::breg 18)
                                         :params '(isa.cdc60::j) :okinds '(:i64)
                                         :body real-body)
                                   (list :op '(:sb-xk0 isa.cdc60::sb-xk)
                                         :rkind '(:rf isa.cdc60::breg 18)
                                         :params '(isa.cdc60::j) :okinds '(:i64)
                                         :body '(if (or (< isa.cdc60::j 0) (>= isa.cdc60::j #x3FFFF))
                                                    (undefined 18)
                                                    (wrap 18 isa.cdc60::j)))))))
                       ;; Guarded matching variants sharing canonical :op (real DEFC60 body stays first in BASE)
                       (variants
                         (list
                          (list :op 'isa.cdc60::bxor :rkind :i64
                                :params '(isa.cdc60::j isa.cdc60::k) :okinds '(:i64 :i64)
                                :body '(wrap 60 (logior isa.cdc60::j isa.cdc60::k)))
                          (list :op 'isa.cdc60::bxand :rkind :i64
                                :params '(isa.cdc60::j isa.cdc60::k) :okinds '(:i64 :i64)
                                :body '(wrap 60 (logand isa.cdc60::j isa.cdc60::k)))
                          (list :op 'isa.cdc60::bxxor :rkind :i64
                                :params '(isa.cdc60::j isa.cdc60::k) :okinds '(:i64 :i64)
                                :body '(wrap 60 (logxor isa.cdc60::j isa.cdc60::k)))
                          (list :op 'isa.cdc60::bxnot :rkind :i64
                                :params '(isa.cdc60::k) :okinds '(:i64)
                                :body `(wrap 60 (logxor isa.cdc60::k ,m60)))
                          (list :op 'isa.cdc60::bxandn :rkind :i64
                                :params '(isa.cdc60::j isa.cdc60::k) :okinds '(:i64 :i64)
                                :body `(wrap 60 (logand isa.cdc60::j (logxor isa.cdc60::k ,m60))))
                          (list :op 'isa.cdc60::lx :rkind :i64
                                :params '(isa.cdc60::i isa.cdc60::jk) :okinds '(:i64 (:field 6))
                                :body '(if (or (< isa.cdc60::jk 0) (>= isa.cdc60::jk 60))
                                           (undefined 60)
                                           (rotl 60 isa.cdc60::i isa.cdc60::jk)))
                          (list :op 'isa.cdc60::ax :rkind :i64
                                :params '(isa.cdc60::i isa.cdc60::jk) :okinds '(:i64 (:field 6))
                                :body '(if (or (< isa.cdc60::jk 0) (>= isa.cdc60::jk 60))
                                           (undefined 60)
                                           (wrap 60 (ash (sext 60 isa.cdc60::i) (- isa.cdc60::jk)))))
                          (list :op 'isa.cdc60::lxb :rkind :i64
                                :params '(isa.cdc60::k isa.cdc60::j) :okinds '(:i64 (:rf isa.cdc60::breg 18))
                                :body '(if (or (< isa.cdc60::j 0) (>= isa.cdc60::j 60))
                                           (undefined 60)
                                           (rotl 60 isa.cdc60::k isa.cdc60::j)))
                          (list :op 'isa.cdc60::axb :rkind :i64
                                :params '(isa.cdc60::k isa.cdc60::j) :okinds '(:i64 (:rf isa.cdc60::breg 18))
                                :body '(if (or (< isa.cdc60::j 0) (>= isa.cdc60::j 60))
                                           (undefined 60)
                                           (wrap 60 (ash (sext 60 isa.cdc60::k) (- isa.cdc60::j))))))))
                  (append base
                          (derive-word-memory-tiles isa memory :allow-files '(isa.cdc60::breg))
                          mx-consts
                          sb-zero
                          variants
                          ;; B0 read as 0 (DEFREGS :zero, host.lisp's ZERO-ALIAS-TILES): SXi B0+K, SBi B0+K,
                          ;; SXi Xj+B0 ...; last, so a tie keeps the forms above
                          (let ((*sx-state-view* t)
                                (cost (c60-tile-cost isa)))
                            (loop for tl in (insn-zero-aliases isa base :cost (lambda (name) (funcall cost name nil)))
                                  for w = (cond ((eq (getf tl :rkind) :i64) 60)
                                                ((equal (getf tl :rkind) '(:rf isa.cdc60::breg 18)) 18))
                                  ;; the real body first (the proof's), then the sum read as K where exact
                                  when w collect tl
                                  when w append (let ((v (oc-zero-add-variant tl w))) (and v (list v)))))))))))

  (defun c60-tile-cost (isa)
    (let ((m (intern (symbol-name isa) :keyword)))
      (lambda (op kind)
        (declare (ignore kind))
        (let ((base (if (consp op) (second op) op)))
          (max 1 (or (isa.cdc60:cdc60-insn-cost-units m base) 1))))))

  (defun c60-host (isa &key (memory *c60-memory*))
    "the host table of CDC 60-bit model ISA (with optional cross-ISA word-memory model MEMORY)"
    (if *sx-state-view*
        (insn-host isa :tiles (lambda () (c60-tiles isa)) :cost (c60-tile-cost isa) :rewrites '(:cdc-adder))
        (insn-host isa
                   :rewrites '(:cdc-adder)
                   :tiles (lambda () (c60-cross-tiles isa memory))
                   :cost (c60-tile-cost isa)
                   :memory memory
                   :alternatives (word-host-alternatives 60))))

  ;; the 6600 by name: what carrysh.lisp and flagfuse.lisp read of a host
  (register-host-bytes :cdc6600 'isa.cdc60::cdc6600)
  (define-isel-host-entry :cdc6600 :table (lambda () (c60-host 'isa.cdc60::cdc6600))))
