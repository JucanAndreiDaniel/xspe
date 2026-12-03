;; A64 on the x86-64 table through the generic front (src/isel/front.lisp,
;; a64x86.lisp): its accesses in the wide space (DEFMEM :space 39), register
;; 31 as variants, NZCV written lazily. A sample of the instructions the tiles
;; cover today, each checked on samples and proved by SAT.
(in-package :isel)

(defun show (what r)
  (let ((*print-pretty* nil))
    (format t "~A: ~(~A~)~%" what (car r))))

;; 1. The wide space: the guest's address taken to the space's 39 bits, the
;;    host's access at the space's base; its bytes are not the flat memory's.
(show "a load in the wide space is the host's at the masked address"
      (prove-same '(wmem-read 64 (ldb (byte 39 0) (+ (:reg a) 8)))
                  '(x86-smem 64 (logand (wrap 64 (+ (:reg a) 8)) #x7FFFFFFFFF) :wide)))
(show "the same without the mask (false)"
      (prove-same '(wmem-read 64 (ldb (byte 39 0) (:reg a))) '(x86-smem 64 (wrap 64 (:reg a)) :wide)))
(show "the wide space is not the flat memory (false)"
      (prove-same '(wmem-read 8 (wrap 32 (:reg a))) '(x86-mem 8 (wrap 32 (:reg a)))))
(show "a store in the wide space"
      (prove-store-same '(wmem-write 32 (ldb (byte 39 0) (:reg a)) (:reg b))
                        '(x86-sstore 32 (wrap 39 (:reg a)) (wrap 32 (:reg b)) :wide)))

;; 2. The plans: loads and stores through the space, register 31 as its own
;;    variants (the zero register: no write, or a zero operand), branches as
;;    writes of npc; 8 samples each, then every write proved.
(defparameter *names*
  '(isa.a64::ldr-64-uimm isa.a64::ldrb-uimm isa.a64::ldrsw-uimm isa.a64::ldr-64-post
    isa.a64::str-64-uimm isa.a64::str-32-uimm isa.a64::strb-uimm
    isa.a64::add-addsub-imm-64 isa.a64::orr-log-shift-64 isa.a64::movz-64 isa.a64::movk-64
    isa.a64::ands-log-shift-64 isa.a64::cbz-64 isa.a64::tbz isa.a64::b-uncond isa.a64::b-cond isa.a64::csel-64))
(setq *a64-x86-tilings* (a64-x86-search *names*))
(print-a64-x86 8)
(print-a64-x86-proofs)

;; 3. NZCV stays lazy: a variant with its flags dead keeps only its other
;;    writes, and a block's liveness says where they are dead.
(let ((isa 'isa.a64::a64) (host (isel-host :x86)) (*print-pretty* nil))
  (dolist (v (cdr (assoc 'isa.a64::ands-log-shift-64 *a64-x86-tilings*)))
    (let ((dead (variant-for-live-flags isa host v nil)))
      (format t "ands when~{ ~S~}: cost ~D with NZCV live, ~D dead (writes left:~{ ~S~})~%"
              (subseq (second v) 0 (min 3 (length (second v)))) (first v) (first dead) (mapcar #'car (third dead)))))
  (let ((block (mapcar (lambda (n) (find-insn isa n))
                       '(isa.a64::ands-log-shift-64 isa.a64::orr-log-shift-64 isa.a64::ands-log-shift-64 isa.a64::b-cond))))
    (multiple-value-bind (reads writes clobbers) (guest-insn-flag-info isa (first block))
      (format t "ands: reads ~S, writes ~S, overwrites ~S~%" reads writes clobbers))
    (multiple-value-bind (reads writes clobbers) (guest-insn-flag-info isa (fourth block))
      (format t "b.cond: reads ~S, writes ~S, overwrites ~S~%" reads writes clobbers))
    (format t "ands orr ands b.cond, flags live after each: ~S~%" (block-live-flags isa block :exit-live nil))))

;; 4. Mutants: one instruction's plan against another's meaning must be refuted.
(dolist (m '((isa.a64::ldr-64-uimm . isa.a64::ldrsw-uimm) (isa.a64::str-64-uimm . isa.a64::str-32-uimm)
             (isa.a64::cbz-64 . isa.a64::cbnz-64) (isa.a64::movz-64 . isa.a64::movk-64)))
  (let ((v (second (assoc (car m) *a64-x86-tilings*))))
    (format t "~(~A~)'s plan as ~(~A~): ~(~A~)~%" (car m) (cdr m) (car (prove-a64-variant (cdr m) v)))))
