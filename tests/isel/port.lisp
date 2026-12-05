;; Unified ported superoptimization engines in isel plan search
;; (src/isel/port.lisp, search.lisp, synth.lisp, pair.lisp):
;; 1. Switch control (ISEL-SUPEROPT-ENABLED-P, ISEL-STOKE-BACKEND).
;; 2. Engine wins with PROVE-SAME proof:
;;    - PPU x86-64: andc (NOT+AND -> ANDN, Piece 2 feg/Ruler)
;;    - PPU x86-64: bloated 4*ra (3x ADD -> 1x SHL, Piece 5 STOKE)
;;    - SPU -> SPIR-V: mpyu and addx (uncovered -> covered & proved, Piece 4)
;;      plus full SPU monotonicity check (0 dearer, all proved)
;;    - CEGIS synth-cover: (+ (+ ra 3) (+ 2 2)) -> 1-op ADD imm 7 (Piece 5 STOKE)
;; 3. Cost-loss gate: equivalent dearer candidate rejected by MCA cost model.
;; 4. Proof gate: cheaper unsound candidate rejected by PROVE-SAME.
(in-package :isel)
(setq *print-pretty* nil)

;; 1. Switch & backend contract
(let ((on-default (isel-superopt-enabled-p))
      (off-dyn (let ((*isel-superopt-enabled* nil)) (isel-superopt-enabled-p)))
      (bk (isel-stoke-backend)))
  (format t "port switch default=~A off=~A backend=~(~A~)~%" on-default off-dyn bk))

;; 2 & 3 & 4 on x86-64 (PPU host)
(x86-tiles)
(with-ppu-x86
  (let* ((host (isel-host :x86))
         (prove-fn (lambda (spec)
                     (lambda (plan)
                       (let ((h (catch 'unprovable (host-plan-expr plan host))))
                         (if (and (consp h) (eq (car h) :unsupported))
                             h
                             (prove-same spec `(wrap 64 ,h) :reg-width 64)))))))
    ;; Win 1: PPU andc (NOT+AND 504 -> ANDN 252)
    (let* ((spec '(wrap 64 (logand (:reg isa.ppc::rs) (wrap 64 (lognot (:reg isa.ppc::rb))))))
           (c-off (let ((*isel-superopt-enabled* nil))
                    (nth-value 0 (funcall (cover-strategy (make-hash-table :test 'equal))
                                          '(:gpr isa.ppc::ra) spec nil (lambda () nil))))))
      (multiple-value-bind (c-on p-on)
          (let ((*isel-superopt-enabled* t))
            (ensure-inferred-rules)
            (funcall (cover-strategy (make-hash-table :test 'equal))
                     '(:gpr isa.ppc::ra) spec nil (lambda () nil)))
        (format t "port win ppu-andc: cheaper=~A proved=~A~%"
                (and c-off c-on (< c-on c-off))
                (and p-on (eq (car (funcall (funcall prove-fn spec) p-on)) :proved)))))

    ;; Win 2: bloated 4*ra (3x ADD 756 -> 1x shift 252 via STOKE/feg)
    (let* ((spec '(wrap 64 (+ (+ (+ (:reg isa.ppc::ra) (:reg isa.ppc::ra))
                                 (:reg isa.ppc::ra))
                              (:reg isa.ppc::ra))))
           (c-off (let ((*isel-superopt-enabled* nil))
                    (nth-value 0 (funcall (cover-strategy (make-hash-table :test 'equal))
                                          '(:gpr isa.ppc::rt) spec nil (lambda () nil))))))
      (multiple-value-bind (c-on p-on)
          (let ((*isel-superopt-enabled* t) (*isel-stoke-steps* 6000))
            (funcall (cover-strategy (make-hash-table :test 'equal))
                     '(:gpr isa.ppc::rt) spec nil (lambda () nil)))
        (format t "port win ppu-4x: cheaper=~A proved=~A~%"
                (and c-off c-on (< c-on c-off))
                (and p-on (eq (car (funcall (funcall prove-fn spec) p-on)) :proved)))))

    ;; Win 4: STOKE inside SYNTH-COVER beats level-2 enumeration on hidden constant 7
    (let ((spec '(wrap 64 (+ (+ (:reg isa.ppc::ra) 3) (+ 2 2)))))
      (multiple-value-bind (c-st p-st)
          (let ((*isel-superopt-enabled* t)
                (*synth-holes-enabled* nil)
                (*synth-stoke-enabled* t)
                (*isel-stoke-steps* 6000))
            (synth-cover spec 64 :fields nil :widths nil :pins nil
                         :test (lambda (fs) (declare (ignore fs)) t)
                         :prove (funcall prove-fn spec)))
        (format t "port win synth-stoke (ra+7): 1-op=~A proved=~A~%"
                (and c-st (<= c-st 252))
                (and p-st (eq (car (funcall (funcall prove-fn spec) p-st)) :proved)))))

    ;; Cost-loss gate: equivalent dearer NEG+SUB (504) must lose to baseline ADD (252)
    (let ((spec '(wrap 64 (+ (:reg isa.ppc::ra) (:reg isa.ppc::rb)))))
      (multiple-value-bind (bc bp) (cover spec :i64 nil (make-hash-table :test 'equal))
        (multiple-value-bind (nc np won)
            (port-select-cheaper spec :i64 64 bc bp
                                 '(wrap 64 (- (:reg isa.ppc::ra) (- (:reg isa.ppc::rb))))
                                 :stoke :reg-width 64)
          (declare (ignore np))
          (format t "port cost-loss gate: rejected=~A cost-kept=~A~%"
                  (null won) (eql nc bc)))
        ;; Proof gate: cheaper unsound (:reg ra) must be rejected by PROVE-SAME
        (multiple-value-bind (nc2 np2 won2)
            (port-select-cheaper spec :i64 64 bc bp
                                 '(:reg isa.ppc::ra)
                                 :stoke :reg-width 64)
          (declare (ignore np2))
          (format t "port proof gate (unsound): rejected=~A cost-kept=~A~%"
                  (null won2) (eql nc2 bc)))))))

;; Win 3: SPU -> SPIR-V lane tilings OFF vs ON (mpyu/addx newly covered, 0 dearer, all proved)
(let* ((t-off (let ((*isel-superopt-enabled* nil)) (spu-tilings)))
       (t-on  (let ((*isel-superopt-enabled* t)) (spu-tilings)))
       (mpyu-off (second (assoc 'isa.spu::mpyu t-off)))
       (mpyu-on  (second (assoc 'isa.spu::mpyu t-on)))
       (addx-off (second (assoc 'isa.spu::addx t-off)))
       (addx-on  (second (assoc 'isa.spu::addx t-on)))
       (dearer 0) (gained 0) (unproved 0))
  (loop for a in t-off for b in t-on do
    (let ((ca (second a)) (cb (second b)))
      (cond
        ((and (null ca) cb) (incf gained))
        ((and ca cb (< cb ca)) (incf gained))
        ((and ca (or (null cb) (> cb ca))) (incf dearer)))))
  (dolist (p (prove-spu-spv))
    (unless (eq (car (second p)) :proved)
      (incf unproved)))
  (format t "port win spu-lanes: mpyu=~A->~A addx=~A->~A gained>=2=~A dearer=0=~A all-proved=~A~%"
          (null mpyu-off) (not (null mpyu-on))
          (null addx-off) (not (null addx-on))
          (>= gained 2) (= dearer 0) (= unproved 0)))

;; A test is no value of a width. The PPU's overflow writes are tests of two registers (mullwo's
;; product against its own 32 bits); the snippet search and STOKE evaluate (wrap W spec) on their
;; points, which a test has no value for, and the kit's plan search stopped there with "NIL is
;; not an integer". The engines that need a value are not asked; the search goes on.
(with-ppu-x86
  (let* ((ra '(:reg isa.ppc::ra)) (rb '(:reg isa.ppc::rb))
         (product `(* (sext 32 ,ra) (sext 32 ,rb)))
         (test `(/= ,product (sext 32 ,product))))
    (multiple-value-bind (c p)
        (let ((*isel-superopt-enabled* t))
          (port-improve-cover test :i64 64 nil nil :reg-width 64 :allow-stoke t))
      (format t "port test expression (an overflow test of two registers): searched=T cost=~A plan=~A~%"
              c (not (null p))))))

;; What the snippet search and STOKE may evaluate is an integer expression of its leaves alone.
;; A field in a byte specifier ((byte 4 (- 28 (* 4 bf))), a CR field's place) and a float form
;; (its format is an operand) were passed as such, and STOKE ran the first with the field
;; unbound: fcmpu's CR write, once an hle build reads it as a value, stopped the kit's plan
;; search with "unbound variable: BF". Neither is taken; the search goes on without a cover.
(let ((ra '(:reg isa.ppc::ra)) (fa '(:fpr isa.ppc::fra)) (fb '(:fpr isa.ppc::frb))
      (fields '((isa.ppc::bf . 3))))
  (flet ((pure (e) (multiple-value-bind (leaves ok) (port-pure-int-leaves e nil fields)
                     (if ok (format nil "pure, ~D lea~:*~[ves~;f~:;ves~]" (length leaves)) "not pure"))))
    (format t "port pure: a register's field at a constant place: ~A; at a field's place: ~A; a float order: ~A; a float sum: ~A~%"
            (pure `(dpb 5 (byte 4 8) ,ra))
            (pure `(dpb 5 (byte 4 (- 28 (* 4 isa.ppc::bf))) ,ra))
            (pure `(flt :f64 ,fa ,fb))
            (pure `(fadd :f64 :rne ,fa ,fb)))))
(with-ppu-x86
  (let* ((fa '(:fpr isa.ppc::fra)) (fb '(:fpr isa.ppc::frb))
         (order `(if (= (funord :f64 ,fa ,fb) 1) 1 (if (= (flt :f64 ,fa ,fb) 1) 8 (if (= (flt :f64 ,fb ,fa) 1) 4 2))))
         (write `(dpb ,order (byte 4 (- 28 (* 4 isa.ppc::bf))) (:slot isa.ppc::cr))))
    (multiple-value-bind (c p)
        (let ((*isel-superopt-enabled* t))
          (port-improve-cover write :i64 32 nil nil :reg-width 64 :allow-stoke t :fields '((isa.ppc::bf . 3))))
      (format t "port float compare into a CR field (no cover yet): searched=T cost=~A plan=~A~%" c (not (null p))))))
