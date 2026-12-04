;;;; pair.lisp - what a pair is when it declares nothing: a DEFINSN guest on a host table, a lane guest on the SPIR-V host.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Liz's choice 9: a pair declares only what it needs. Everything else is
;;;; here, the same for every pair of its kind:
;;;;
;;;;   - a DEFINSN guest (RV64, a MIPS model) on a host table: each
;;;;     instruction with one GPR result or one store (INSN-PAIR-RESULT, or
;;;;     the pair's own front) is covered with the host's tiles, only those
;;;;     that cannot trap when the guest instruction cannot
;;;;     (INSN-PAIR-TILINGS), checked on samples (VERIFY-INSN-PAIR) and
;;;;     proved (PROVE-INSN-PAIR);
;;;;   - a guest whose vector instructions are lane maps (LANE-MAP, guest.lisp)
;;;;     on a SPIR-V host table: each lane body covered (LANE-TILINGS).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(insn-pair-result insn-pair-guards insn-pair-tilings verify-insn-pair prove-insn-pair
            lane-tilings))

  ;; ---- a DEFINSN guest -------------------------------------------------------------

  (defun insn-pair-result (insn)
    "-> the register field INSN writes (nil for a store), its value in normal
     form (WIDTH-NORMAL), its trap conditions likewise; nil when it writes
     anything else (INSN-RESULT)"
    (multiple-value-bind (key e traps) (insn-result insn)
      (when key
        (values (and (eq (car key) :reg) (second key)) (width-normal e insn)
                (mapcar (lambda (tr) (width-normal `(b2i ,tr) insn)) traps)))))

  (defun insn-pair-guards (insn)
    "GUEST-GUARDS of what INSN writes when no trap condition holds"
    (guest-guards insn (lambda (i a) (guest-writes i a :traps t))))

  (defun insn-pair-tilings (guest host &key (result #'insn-pair-result) uwidth static-fields)
    "for each GUEST instruction RESULT gives a value of (-> dest, value and
     trap conditions in HOST's terms): (name cost plan dest guards
     traps), cost and plan nil when no covering exists. HOST: a host table;
     its tiles that can trap are left out for an instruction that cannot;
     with UWIDTH t, a leaf's width is the guest's (GUEST-UWIDTH-LEAF), with
     a function, what it gives for the instruction (the pair's view of the
     guest's registers); with STATIC-FIELDS, the instruction's fields are
     known when it is translated (*FIELD-WIDTHS*: a recompiler's host takes
     them as immediates or constants)"
    (let* ((all (funcall (host-entry host :tiles)))
           (safe (remove-if (lambda (tl) (getf tl :traps)) all))
           (out nil))
      (with-isel-host (host)
        (let ((*prove-isa* guest)
              (*port-cover-memo* (or *port-cover-memo* (make-hash-table :test 'equal))))
          (dolist (insn (isa-insn-list guest) (nreverse out))
            (multiple-value-bind (dest e traps) (funcall result insn)
              (when e
                (let ((*tile-source* (if traps (lambda () all) (lambda () safe)))
                      (*uwidth-leaf* (cond ((functionp uwidth) (funcall uwidth insn))
                                           (uwidth (guest-uwidth-leaf insn))
                                           (t *uwidth-leaf*)))
                      (*field-widths* (if static-fields
                                          (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))
                                          *field-widths*)))
                  (multiple-value-bind (cost plan guards)
                      (one-write-result insn
                                        (lambda (i) (list (list (guest-assumptions i)
                                                                (list (cons (if dest (list :gpr dest) '(:store)) e))
                                                                (lambda () (insn-pair-guards i)))))
                                        (normal-cover-strategy
                                         (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))))
                    (push (list (insn-name insn) cost plan dest guards traps) out))))))))))

  (defun verify-insn-pair (guest host name plan dest traps samples &key (image #'identity))
    "how many of SAMPLES random runs of GUEST instruction NAME agree with
     PLAN on HOST (a host table) (VERIFY-PLANS): the trap conditions TRAPS
     hold exactly when the guest raises, and when it does not, the plan
     traps nowhere and gives the same value of register field DEST (IMAGE:
     a guest register's value as the host holds it) or (DEST nil) the same
     bytes in memory"
    (let ((insn (find-insn guest name)))
      (values (verify-plans insn (list (cons (if dest (list :gpr dest) '(:store)) plan)) samples
                            :guards (insn-pair-guards insn) :assume (guest-assumptions insn) :traps traps
                            :host host :image image))))

  (defun prove-insn-pair (guest host tilings)
    "((name status microseconds) ...) for every covering of TILINGS
     (INSN-PAIR-TILINGS of GUEST on HOST, a host table), proved against what
     the guest instruction writes as symexec finds it (not its normal form:
     WIDTH-NORMAL is checked too)"
    (loop for (name cost plan dest) in tilings
          when plan
            collect (multiple-value-bind (r us)
                        (timed
                          (let ((insn (find-insn guest name)))
                            (prove-write (if dest (list :gpr dest) '(:store))
                                         (cdr (first (guest-writes insn (guest-assumptions insn))))
                                         plan :host host
                                         :fields (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))
                                         :isa guest)))
                      (list name r us))))

  ;; ---- a lane guest -------------------------------------------------------------------

  (defun lane-tilings (insns lane-map host kind)
    "for each of INSNS: (insn cost plan params args), PLAN covering the lane
     body LANE-MAP (insn -> lane variables, lane body, operands, or nil)
     gives with HOST's (a table) tiles as a result of lane KIND, its leaves
     the lane variables; nothing for an instruction LANE-MAP gives none.
     When ISEL-SUPEROPT-ENABLED-P and KIND is :u32, also invokes the ported
     superoptimization engines (Pieces 2, 4, 5) with PROVE-SAME proof gating."
    (let ((out nil) (*port-cover-memo* (or *port-cover-memo* (make-hash-table :test 'equal))))
      (with-isel-host (host)
        (let ((*alternatives* nil) (*uwidth-leaf* nil))
          (dolist (insn insns (nreverse out))
            (multiple-value-bind (params body args) (funcall lane-map insn)
              (when params
                (let ((expr (explicit-conditions body))
                      (memo (make-hash-table :test 'equal)))
                  (multiple-value-bind (cost plan)
                      (cover expr kind params memo)
                    (when (and (eq kind :u32) (isel-superopt-enabled-p))
                      (multiple-value-bind (pc pp)
                          (port-improve-cover expr kind 32 cost plan
                                              :memo memo :cover-leaves params
                                              :fields (mapcar (lambda (p) (cons p 32)) params)
                                              :reg-width 32 :allow-stoke t)
                        (setq cost pc plan pp)))
                    (push (list insn cost plan params args) out)))))))))))
