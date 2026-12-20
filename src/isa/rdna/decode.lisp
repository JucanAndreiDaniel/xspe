;;;; decode.lisp - the RDNA decoder: an instruction's opcode and its length, from the tables (load after gen/).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (rdna-decode lo hi)        the instruction (its index in RDNA-ENCODINGS) whose first two
;;;;                              dwords are LO and HI (HI is read only by a two-dword family), or -1
;;;;   (rdna-insn-dwords lo hi)   its length in dwords, with the literal, DPP/SDWA and NSA dwords
;;;;   (rdna-say-op index)        prints its name
;;;;
;;;; All three are made from the descriptions: the families' fixed bits and
;;;; fields (gen/fmt-<table>.lisp), the opcode table of the build's model (gen/), the
;;;; VOP3 forms (DEFRDNAVOP3) and what follows a family's dwords
;;;; (DEFRDNATAIL). VOP3A and VOP3B share one encoding and one opcode space,
;;;; with the VOP3 forms of VOPC, VOP2, VOP1 and VINTRP in it: such a form
;;;; decodes to the instruction itself (v_add_f32's VOP3 form is v_add_f32;
;;;; RDNA-FORMAT-OF says which form it is). gfx11's VOPD word holds two:
;;;; RDNA-DECODE gives its Y half, (rdna-vopd-x lo hi) its X half.

(in-package :isa.rdna)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun rdna-op-form (fmt w)
    "a form of family FMT's opcode in the instruction W: OP, with OP-HI above it where the family has one"
    (let* ((fields (rdna-format-fields fmt))
           (op (assoc 'op fields :test #'string=))
           (hi (assoc 'op-hi fields :test #'string=)))
      (cond ((null op) 0)
            (hi `(logior (bit-field ,w ,(second op) ,(third op))
                         (ash (bit-field ,w ,(second hi) ,(third hi)) ,(third op))))
            (t `(bit-field ,w ,(second op) ,(third op))))))

  (defun rdna-opcode-space (fmt)
    "((opcode index) ...): the instructions family FMT's opcode field selects; VOP3A's holds VOP3B's and
     the VOP3 forms"
    (let* ((encs (rdna-encodings))
           (own (loop for e in encs for i from 0
                      when (or (string= (second e) fmt)
                               (and (string= fmt 'vop3a) (string= (second e) 'vop3b)))
                        collect (list (third e) i)))
           (forms (when (string= fmt 'vop3a)
                    (loop for (f off) in (rdna-vop3-forms)
                          append (loop for e in encs for i from 0
                                       when (string= (second e) f) collect (list (+ off (third e)) i)))))
           (all (append own forms)))
      (loop for (c . rest) on all
            for twice = (assoc (first c) rest)
            when twice
              do (error "RDNA ~A opcode ~D is ~A and ~A" fmt (first c) (first (nth (second c) encs))
                        (first (nth (second twice) encs))))
      all))

  (defun rdna-decoded-formats ()
    "the families an instruction starts with: not the dwords that follow one (:ext), not VOP3B (VOP3A's encoding)"
    (remove-if (lambda (f) (or (seventh f) (string= (first f) 'vop3b))) (rdna-formats)))

  (defun rdna-tail-form (fmt w)
    "a form of the dwords that follow family FMT's own in W (DEFRDNATAIL), 0 when none"
    (flet ((field (name) (let ((s (rdna-field-spec fmt name))) `(bit-field ,w ,(second s) ,(third s)))))
      (let* ((lit (mapcar (lambda (f) `(= ,(field f) +src-literal+)) (rdna-tail fmt :literal)))
             (ops (loop for name in (rdna-tail fmt :literal-ops)
                        for e = (assoc name (rdna-encodings) :test #'string=)
                        when (and e (string= (second e) fmt)) collect (third e)))
             ;; the opcode fields the literal-ops are read in: OP, and VOPD's OPX too (:op-fields)
             (opt (when ops
                    (loop for of in (or (rdna-tail fmt :op-fields) '(op))
                          for op = (if (string= of 'op) (rdna-op-form fmt w) (field of))
                          append (mapcar (lambda (o) `(= ,op ,o)) ops))))
             (ext (rdna-tail fmt :ext))
             (count (rdna-tail fmt :count))
             (terms (append (when (or lit opt) (list `(b2i (or ,@lit ,@opt))))
                            (when ext
                              ;; SRC0 249 is SDWA's only where the table has SDWA (gfx9/gfx10);
                              ;; SRC0 233/234 is DPP8's only where the table has DPP8 (gfx10+).
                              (let ((s (field ext)))
                                (list `(b2i (or (= ,s +src-dpp16+)
                                                ,@(when (assoc 'dpp8 *rdna-formats* :test #'string=)
                                                    `((= ,s +src-dpp8+) (= ,s +src-dpp8fi+)))
                                                ,@(when (assoc 'sdwa *rdna-formats* :test #'string=)
                                                    `((= ,s +src-sdwa+))))))))
                            (when count (list (field count))))))
        (cond ((null terms) 0) ((null (cdr terms)) (first terms)) (t `(+ ,@terms)))))))

(defmacro define-rdna-decoder ()
  (let ((fmts (rdna-decoded-formats)))
    `(progn
       (defun rdna-decode (lo hi)
         (declare (type u32 lo hi))
         (let ((w (logior lo (ash hi 32))))
           (declare (type u64 w) (ignorable w))
           (case (rdna-format-of lo)
             ,@(loop for f in fmts for name = (first f)
                     collect `(,(rdna-format-index name)
                               (case ,(rdna-op-form name 'w)
                                 ,@(mapcar (lambda (c) `(,(first c) ,(second c))) (rdna-opcode-space name))
                                 (otherwise -1))))
             (otherwise -1))))
       (defun rdna-insn-dwords (lo hi)
         (declare (type u32 lo hi))
         (let ((w (logior lo (ash hi 32))))
           (declare (type u64 w) (ignorable w))
           (case (rdna-format-of lo)
             ,@(loop for f in fmts for name = (first f)
                     collect `(,(rdna-format-index name)
                               (+ ,(floor (second f) 32) ,(rdna-tail-form name 'w))))
             (otherwise 1))))
       ;; gfx11's VOPD is two instructions in one: RDNA-DECODE names the Y half's (OPY, the family's op, selects
       ;; all 17), RDNA-VOPD-X the X half's (OPX: the first 14, the same opcodes), -1 for another family
       ,@(when (assoc 'vopd *rdna-formats* :test #'string=)
           (let ((opx (rdna-field-spec 'vopd 'opx)))
             `((defun rdna-vopd-x (lo hi)
                 (declare (type u32 lo hi))
                 (let ((w (logior lo (ash hi 32))))
                   (declare (type u64 w))
                   (if (= (rdna-format-of lo) ,(rdna-format-index 'vopd))
                       (case (bit-field w ,(second opx) ,(third opx))
                         ,@(loop for e in (rdna-encodings) for i from 0
                                 when (and (string= (second e) 'vopd) (< (third e) (ash 1 (third opx))))
                                   collect `(,(third e) ,i))
                         (otherwise -1))
                       -1))))))
       ;; the instruction's name (one string for each, as gcn-say-op)
       (defun rdna-say-op (index)
         (declare (type (signed-byte 32) index))
         (case index
           ,@(loop for e in (rdna-encodings) for i from 0
                   collect `(,i (host-write-string ,(string-downcase (symbol-name (first e))))))
           (otherwise (host-write-string "?")))
         nil))))

(declaim (notinline rdna-say-op))
(define-rdna-decoder)
