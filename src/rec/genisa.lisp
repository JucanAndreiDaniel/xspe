;;;; genisa.lisp - generic emitters made from isel plans, at build time: any DEFINSN host ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of gen.lisp for any DEFINSN host ISA using emitisa.lisp.
;;;; Reads the host's tiles directly from isel:isel-host and packs every emitted
;;;; instruction from core:insn-match and core:insn-fields via rec-isa-pack-form.

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *isa-tile-table* nil "cached hash table: tile op -> tile plist")

  (defun tile-of (op)
    "the DEFINSN host tile OP (derived from isel:isel-host)"
    (unless *isa-tile-table*
      (let* ((ht (make-hash-table :test 'equal))
             (host (isel::isel-host (host-layer (rec-host-key) :isel-host)))
             (tiles (funcall (isel::host-entry host :tiles))))
        (dolist (tl tiles)
          (setf (gethash (getf tl :op) ht) tl))
        (setq *isa-tile-table* ht)))
    (gethash op *isa-tile-table*))

  (define-rec-gen-defaults :tied t)
  (defun copy-units (kind) (if (eq kind :i64) 1 0))

  (defun isa-tree-uses-mem-p (x)
    (cond ((atom x) nil)
          ((member (car x) '(mem-read mem-write)) t)
          (t (some #'isa-tree-uses-mem-p (cdr x)))))

  (defun host-tile-traps-p (op)
    "t when tile OP accesses guest memory or declares traps so gen.lisp tests guards before running it"
    (let ((tile (tile-of op)))
      (and tile (or (getf tile :traps) (isa-tree-uses-mem-p (getf tile :body))))))

  (defun isa-tile-insn-and-fixed (tile)
    "-> (values insn-name fixed-alist) for TILE, supporting both host.lisp tiles and a32-tile-form"
    (let* ((op (getf tile :op))
           (a32-fn (and (find-package :isel) (find-symbol "A32-TILE-FORM" :isel))))
      (if (and a32-fn (fboundp a32-fn) (funcall a32-fn op))
          (multiple-value-bind (insn fixed) (funcall a32-fn op)
            (values (insn-name insn) (append fixed (getf tile :fixed))))
          (values (or (getf tile :insn) op) (getf tile :fixed)))))

  (defun isa-tile-dest-field (tile)
    "the destination register field symbol of TILE, or nil for stores/effects"
    (let ((d (getf tile :dest)))
      (cond ((and (consp d) (eq (car d) :reg)) (second d))
            ((and (symbolp d) (not (keywordp d))) d)
            ((and (not (eq (getf tile :rkind) :effect)) (fboundp 'solv-tile-insn-fixed))
             (nth-value 2 (solv-tile-insn-fixed tile)))
            (t nil))))

  (defun isa-tied-index (tile)
    "0-based operand index when TILE's destination register field also appears in :params, else nil"
    (let ((dest (isa-tile-dest-field tile))
          (params (getf tile :params)))
      (when (and dest (not (eq (getf tile :rkind) :effect)))
        (position (symbol-name dest) params :key #'symbol-name :test #'string-equal))))

  (defun result-in-operand-p (plan)
    (and (eq (car plan) :op) (let ((tl (tile-of (second plan)))) (and tl (isa-tied-index tl) t))))

  (defun tied-operand (plan)
    (and (eq (car plan) :op) (let ((tl (tile-of (second plan)))) (and tl (isa-tied-index tl)))))

  (defun isa-emit-insn-form (tile rd vals &optional tied-copied-p)
    "build the runtime form(s) emitting host DEFINSN tile TILE into RD (nil for a store/effect) with VALS"
    (declare (ignore tied-copied-p))
    (multiple-value-bind (insn-name fixed) (isa-tile-insn-and-fixed tile)
      (let* ((dest (isa-tile-dest-field tile))
             (params (getf tile :params))
             (fields nil))
        (when (and rd dest)
          (setq fields (list (rec-field-key dest) rd)))
        (dolist (fv fixed)
          (unless (and dest rd (string-equal (symbol-name (car fv)) (symbol-name dest)))
            (setq fields (append fields (list (rec-field-key (car fv)) (cdr fv))))))
        (loop for p in params for v in vals
              do (unless (and dest rd (string-equal (symbol-name p) (symbol-name dest)))
                   (setq fields (append fields (list (rec-field-key p) v)))))
        `(rec-isa-word ,(apply #'rec-isa-pack-form insn-name fields)))))

  (defun gen-plan (plan kind want &optional share path)
    "-> (values forms result-var vars) emitting PLAN on the active DEFINSN host ISA"
    (gen-plan-core plan kind want share path
                   (lambda (p k w nv em ops nd cs)
                     (rec-gen-scalar-op 'rec-isa-mem 'rec-isa-space #'isa-emit-insn-form #'isa-tied-index
                                        p k w nv em ops nd cs))
                   :share-kinds '(:i64))))
