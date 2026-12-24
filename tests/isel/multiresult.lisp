;;;; multiresult.lisp - Gap 12 (derived multi-result host tiles) and Gap 17 (static guest pc).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies:
;;;;   1. DERIVE-WORD-MEMORY-TILES on CDC 6600: derives SAi B0+K, Bj+K, Bj+0, Xj+0, Xj+K,
;;;;      Xj+Bk, Bj+Bk, Bj-Bk word loads & stores directly from DEFC60 SA-* multi-result
;;;;      semantics (with Ai recorded in :clobbers), covering and SAT-proving real 6502
;;;;      and indexed word-memory accesses against real one's-complement 6600 semantics;
;;;;   2. General INSN-MULTI-RESULT-TILES on PowerPC PPU (add./addc./subfc., x86->Cell Gap 2):
;;;;      derives primary GPR tiles with :clobbers CR0/XER from multi-write DEFINSN semantics;
;;;;   3. Static guest PC support (Gap 17): GUEST-WRITES :static-pc t, GUEST-STATIC-PC,
;;;;      GUEST-STATIC-FIELD-WIDTHS, GUEST-UWIDTH-LEAF, and INSN-LEAF-P on static PC
;;;;      expressions (6502 JSR/BRK pc+2 pushes covered and SAT-proved);
;;;;   4. Exact 6502 -> CDC 6600 write coverage before (synthetic SA-XK only) vs after
;;;;      (derived SA-* multi-result tiles + static PC), every covered write SAT-proved.

(in-package :isel)

(let ((*print-pretty* nil))

  ;; ---- 1. Derived CDC 6600 SA-* word-memory tiles (Gap 12) -----------------------
  (format t "=== Gap 12: CDC 6600 derived SA-* word-memory tiles ===~%")
  (let* ((m65-mem '(:order :le :word-bits 60 :word-bytes 1 :read word-mem :write word-store :address-width 16))
         (derived (derive-word-memory-tiles 'isa.cdc60::cdc6600 m65-mem :allow-files '(isa.cdc60::breg)))
         (ops (remove-duplicates (mapcar (lambda (tl) (getf tl :op)) derived) :test #'equal))
         (all-clobber-a (every (lambda (tl) (equal (getf tl :clobbers) '((:rf isa.cdc60::areg isa.cdc60::i))))
                               derived)))
    (format t "derived tile entries: ~D (~D unique ops), all record Ai clobber: ~A~%"
            (length derived) (length ops) (if all-clobber-a "yes" "no"))
    (format t "derived ops:~{ ~S~}~%" ops)

    ;; Cover and SAT-prove real 6502 / indexed loads & stores on 60-bit 1-byte/word memory
    (let* ((host (c60-host 'isa.cdc60::cdc6600 :memory m65-mem))
           (cases
             (list
              (list 'lda-zp   :i64 '(:gpr isa.m6502:+ra+) '(word-mem 60 1 :le isa.m6502::zp)
                    '((isa.m6502::zp . 8)))
              (list 'lda-abs  :i64 '(:gpr isa.m6502:+ra+) '(word-mem 60 1 :le isa.m6502::addr)
                    '((isa.m6502::addr . 16)))
              (list 'sta-zp   :effect '(:store) '(word-store 60 1 :le isa.m6502::zp (wrap 8 (:reg isa.m6502:+ra+)))
                    '((isa.m6502::zp . 8)))
              (list 'sta-abs  :effect '(:store) '(word-store 60 1 :le isa.m6502::addr (wrap 8 (:reg isa.m6502:+ra+)))
                    '((isa.m6502::addr . 16)))
              (list 'lda-absx :i64 '(:gpr isa.m6502:+ra+) '(word-mem 60 1 :le (+ isa.m6502::addr (:reg isa.m6502:+rx+)))
                    '((isa.m6502::addr . 16)))
              (list 'sta-absx :effect '(:store)
                    '(word-store 60 1 :le (+ isa.m6502::addr (:reg isa.m6502:+rx+)) (wrap 8 (:reg isa.m6502:+ra+)))
                    '((isa.m6502::addr . 16)))
              (list 'sa-bk-ld :i64 '(:gpr isa.m6502:+ra+) '(word-mem 60 1 :le (+ (:rf isa.cdc60::breg bx) isa.m6502::addr))
                    '((isa.m6502::addr . 16)) 'isa.cdc60::cdc6600 '(< (:rf isa.cdc60::breg bx) 256))
              (list 'sa-xb-ld :i64 '(:gpr isa.m6502:+ra+) '(word-mem 60 1 :le (+ (:reg isa.m6502:+ra+) (:rf isa.cdc60::breg by)))
                    nil 'isa.cdc60::cdc6600 '(< (:rf isa.cdc60::breg by) 256))))
           (cov 0) (pr-ok 0))
      (with-isel-host (host)
        (let ((*prove-isa* 'isa.m6502::mos6502)
              (*uwidth-leaf* (lambda (x)
                               (cond ((and (consp x) (eq (car x) :reg)) 8)
                                     ((and (consp x) (eq (car x) :rf)) 8)
                                     ((symbolp x) (cdr (assoc x *field-widths*)))
                                     (t nil)))))
          (dolist (c cases)
            (destructuring-bind (label kind target expr fields &optional (pisa 'isa.m6502::mos6502) assume) c
              (declare (ignore target))
              (let ((*field-widths* fields))
                (multiple-value-bind (cost plan) (cover expr kind fields (make-hash-table :test 'equal))
                  (if plan
                      (let ((pr (if (eq kind :effect)
                                    (prove-store-same expr (host-plan-expr plan host)
                                                      :fields fields :reg-width 8 :isa pisa :assume assume)
                                    (prove-same expr (host-plan-expr plan host)
                                                :fields fields :reg-width 8 :isa pisa :assume assume))))
                        (incf cov)
                        (when (eq (car pr) :proved) (incf pr-ok))
                        (format t "  ~(~A~) cost ~D ~(~A~) op=~S~%" label cost (car pr) (second plan)))
                      (format t "  ~(~A~) not covered~%" label))))))))
      (format t "derived SA-* shapes: ~D/~D covered, ~D/~D SAT-proved~%" cov (length cases) pr-ok (length cases))

      ;; Soundness check: 18-bit one's-complement -0 (#x3FFFF) MUST NOT match guarded SAi B0+K
      (with-isel-host (host)
        (let ((*field-widths* nil)
              (*uwidth-leaf* (lambda (x) (declare (ignore x)) nil)))
          (multiple-value-bind (cost plan)
              (cover '(word-mem 60 1 :le #x3FFFF) :i64 nil (make-hash-table :test 'equal))
            (declare (ignore cost))
            (format t "soundness: #x3FFFF (-0) refused by guarded B0+K: ~A~%" (if plan "NO" "yes")))))))

  ;; ---- 2. General INSN-MULTI-RESULT-TILES on PowerPC PPU (x86->Cell Gap 2) -------
  (format t "=== Gap 12: General INSN-MULTI-RESULT-TILES on PowerPC PPU ===~%")
  (dolist (spec '((isa.ppc::addc nil)
                  (isa.ppc::subfc nil)
                  (isa.ppc::add ((isa.ppc::rt . 1) (isa.ppc::ra . 2) (isa.ppc::rb . 3)
                                 (isa.ppc::oe . 0) (isa.ppc::rc . 1)))
                  (isa.ppc::and ((isa.ppc::ra . 1) (isa.ppc::rs . 2) (isa.ppc::rb . 3)
                                 (isa.ppc::rc . 1)))))
    (let* ((insn (find-insn 'isa.ppc::ppu (first spec)))
           (tiles (insn-multi-result-tiles insn :assume (second spec))))
      (format t "  ppu ~(~A~): ~D derived tile(s), rkind=~S, clobbers=~S~%"
              (first spec) (length tiles)
              (and tiles (getf (first tiles) :rkind))
              (and tiles (getf (first tiles) :clobbers)))))

  ;; ---- 3. Static guest PC support (Gap 17) ---------------------------------------
  (format t "=== Gap 17: Static guest PC ===~%")
  (format t "guest-pc-width: mos6502=~D ppu=~D~%"
          (guest-pc-width 'isa.m6502::mos6502) (guest-pc-width 'isa.ppc::ppu))
  (let* ((jsr (find-insn 'isa.m6502::mos6502 'isa.m6502::jsr-abs))
         (brk (find-insn 'isa.m6502::mos6502 'isa.m6502::brk-imp))
         (w-raw (latest-writes (guest-writes jsr (guest-assumptions jsr))))
         (w-spc (let ((*pure-fns* (guest-readers 'isa.m6502::mos6502)))
                  (latest-writes (guest-writes jsr (guest-assumptions jsr) :static-pc t))))
         (raw-store (cdr (assoc '(:effect mem-write) w-raw :test #'equal)))
         (spc-store (cdr (assoc '(:effect mem-write) w-spc :test #'equal)))
         (uw (guest-uwidth-leaf jsr))
         (*field-widths* (guest-static-field-widths jsr :include-pc t))
         (*uwidth-leaf* uw))
    (format t "JSR raw store mentions m6502-pc: ~A~%"
            (if (tree-has '(isa.m6502:m6502-pc cpu) raw-store) "yes" "no"))
    (format t "JSR :static-pc store: ~S~%" (simp spc-store))
    (format t "JSR static-field-widths: ~S, uwidth(pc)=~D~%" *field-widths* (funcall uw 'pc))
    (format t "static-p: pc=~A (wrap 8 (+ pc 2))=~A (ash (wrap 16 (+ pc 2)) -8)=~A~%"
            (if (static-p 'pc) "yes" "no")
            (if (static-p '(wrap 8 (+ pc 2))) "yes" "no")
            (if (static-p '(ash (wrap 16 (+ pc 2)) -8)) "yes" "no"))
    (format t "insn-leaf-p (:field 18): pc=~A (wrap 8 (+ pc 2))=~A~%"
            (if (insn-leaf-p 'pc '(:field 18) *field-widths*) "yes" "no")
            (if (insn-leaf-p '(wrap 8 (+ pc 2)) '(:field 18) *field-widths*) "yes" "no") )
    (let* ((w-brk (let ((*pure-fns* (guest-readers 'isa.m6502::mos6502)))
                    (latest-writes (guest-writes brk (guest-assumptions brk) :static-pc t))))
           (brk-has-raw (some (lambda (p) (tree-has '(isa.m6502:m6502-pc cpu) (cdr p))) w-brk)))
      (format t "BRK :static-pc free of (m6502-pc cpu): ~A~%" (if brk-has-raw "no" "yes")))

    ;; Cover & SAT-prove storing static return address byte (wrap 8 (+ pc 2)) via derived SAi B0+zp!
    (let* ((m65-mem '(:order :le :word-bits 60 :word-bytes 1 :read word-mem :write word-store :address-width 16))
           (host (c60-host 'isa.cdc60::cdc6600 :memory m65-mem))
           (expr '(word-mem 60 1 :le (wrap 16 (+ pc 2))))
           (fields '((pc . 16))))
      (with-isel-host (host)
        (let ((*prove-isa* 'isa.m6502::mos6502)
              (*field-widths* fields)
              (*uwidth-leaf* (lambda (x) (and (symbolp x) (cdr (assoc x *field-widths*))))))
          (multiple-value-bind (cost plan) (cover expr :i64 fields (make-hash-table :test 'equal))
            (let ((pr (and plan (prove-same expr (host-plan-expr plan host)
                                            :fields fields :reg-width 8 :isa 'isa.m6502::mos6502))))
              (format t "static-pc load (word-mem (+ pc 2)): cost ~D ~(~A~) op=~S~%"
                      cost (and pr (car pr)) (and plan (second plan)))))))))

  ;; ---- 4. Exact 6502 -> CDC 6600 before/after write coverage measurement ---------
  (format t "=== 6502 -> CDC 6600 write coverage (before vs after Gap 12 + Gap 17) ===~%")
  (let* ((m65-mem '(:order :le :word-bits 60 :word-bytes 1 :read word-mem :write word-store :address-width 16))
         (isa 'isa.m6502::mos6502)
         (scratch (guest-scratch-registers isa))
         ;; Host AFTER: derived SA-* multi-result tiles
         (host-after (c60-host 'isa.cdc60::cdc6600 :memory m65-mem))
         ;; Host BEFORE: synthetic SA-XK word-memory-tiles only (previous c60.lisp behaviour)
         (tiles-before (append (remove-if (lambda (tl)
                                            (let ((op (getf tl :op)))
                                              (and (consp op)
                                                   (member (car op)
                                                           '(:word-load :word-store :word-load-addr :word-store-addr
                                                             :word-load-zero :word-store-zero :word-load-reg :word-store-reg)))))
                                          (c60-cross-tiles 'isa.cdc60::cdc6600 m65-mem))
                               (word-memory-tiles m65-mem 'isa.cdc60::sa-xk 'isa.cdc60::sa-xk)))
         (host-before (insn-host 'isa.cdc60::cdc6600
                                 :tiles (lambda () tiles-before)
                                 :cost (c60-tile-cost 'isa.cdc60::cdc6600)
                                 :memory m65-mem
                                 :rewrites '(:cdc-adder)
                                 :alternatives (word-host-alternatives 60)))
         (d0-sub '(((:flag isa.m6502::p isa.m6502::d) . 0))))
    (flet ((measure (label host use-static-pc)
             (let ((total-writes 0) (covered 0) (proved 0))
               (with-isel-host (host)
                 (let ((*prove-isa* isa))
                   (dolist (insn (isa-insn-list isa))
                     (let* ((*pure-fns* (guest-readers isa))
                            (fwidths (guest-static-field-widths insn :include-pc use-static-pc))
                            (*field-widths* fwidths)
                            (*uwidth-leaf*
                              (lambda (x)
                                (cond ((and (consp x) (eq (car x) :reg)) 8)
                                      ((and (consp x) (eq (car x) :flag)) 1)
                                      ((and (consp x) (eq (car x) :rf) (eq (second x) 'isa.m6502::s)) 8)
                                      ((symbolp x) (cdr (assoc x fwidths)))
                                      (t nil))))
                            (ws (remove-if
                                 (lambda (w)
                                   (let ((k (car w)))
                                     (or (and (consp k) (eq (car k) :place) (consp (second k))
                                              (eq (car (second k)) :rf)
                                              (member (second (second k)) scratch :test #'core::same-name-p))
                                         (and (consp k) (eq (car k) :effect)
                                              (not (eq (second k) 'mem-write)))
                                         (and (consp k) (eq (car k) :place)
                                              (equal (second k) '(isa.m6502:m6502-npc cpu))))))
                                 (latest-writes (guest-writes insn (guest-assumptions insn) :static-pc use-static-pc)))))
                       (dolist (w ws)
                         (let* ((k (car w))
                                (store-p (and (consp k) (eq (car k) :effect) (eq (second k) 'mem-write)))
                                (kind (if store-p :effect :i64))
                                (raw (simp (sublis d0-sub (cdr w) :test #'equal)))
                                (expr (if (or (eq raw :unknown) (mentions-p raw '(:unknown)))
                                          nil
                                          (simp (host-memory-model raw host isa)))))
                           (incf total-writes)
                           (when expr
                             ;; Replace (:flag P f) with (:reg f) as m65c60 models flags as registers
                             (let* ((e2 (labels ((rw (x)
                                                   (cond ((and (consp x) (eq (car x) :flag))
                                                          (list :reg (third x)))
                                                         ((and (consp x) (eq (car x) :rf) (eq (second x) 'isa.m6502::s))
                                                          '(:reg isa.m6502::s))
                                                         ((atom x) x)
                                                         ((eq (car x) 'quote) x)
                                                         (t (cons (rw (car x)) (mapcar #'rw (cdr x)))))))
                                          (rw expr)))
                                    (raw2 (labels ((rw (x)
                                                     (cond ((and (consp x) (eq (car x) :flag))
                                                            (list :reg (third x)))
                                                           ((and (consp x) (eq (car x) :rf) (eq (second x) 'isa.m6502::s))
                                                            '(:reg isa.m6502::s))
                                                           ((atom x) x)
                                                           ((eq (car x) 'quote) x)
                                                           (t (cons (rw (car x)) (mapcar #'rw (cdr x)))))))
                                            (rw raw))))
                               (multiple-value-bind (cost plan)
                                   (cover e2 kind fwidths (make-hash-table :test 'equal))
                                 (declare (ignore cost))
                                 (when plan
                                   (incf covered)
                                   (let ((pr (if store-p
                                                 (prove-store-same raw2 (host-plan-expr plan host)
                                                                   :fields fwidths :reg-width 8 :isa isa)
                                                 (prove-same raw2 (host-plan-expr plan host)
                                                             :fields fwidths :reg-width 8 :isa isa))))
                                     (when (eq (car pr) :proved) (incf proved)))))))))))))
               (format t "  ~A: ~D/~D writes covered, ~D/~D SAT-proved~%"
                       label covered total-writes proved covered))))
      (measure "before (synthetic SA-XK only)" host-before nil)
      (measure "after  (derived SA-* + static-pc)" host-after t))))
