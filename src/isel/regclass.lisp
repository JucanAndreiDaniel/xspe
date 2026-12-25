;;;; regclass.lisp - declarative host register-file, register-class, and operand-constraint derivation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Host-neutral placement search, register-class allocation, zero-cost renaming, and
;;;; DEFREGS/DEFABI/DEFINSN constraint walkers live in src/core/regplace.lisp (inherited
;;;; via :core and re-exported here). This file wires them to host ISAs, DEFINSN forms,
;;;; host tiles, and the SAT placement backend (placesat.lisp).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(;; Multi-file placement model & solver (algebra + search in core:regplace)
            make-regfile-spec make-host-file-model derive-host-file-model
            host-file-spec host-file-usable-regs host-file-capacity
            host-move-cost host-role-cost host-pair-cost
            make-guest-reg-profile
            solve-register-placement evaluate-single-file-placement
            ;; Per-instruction register classes, zero-cost renaming & DEFINSN derivation
            make-regclass-model derive-regclass-model derive-host-fixed-regs
            make-rc-insn derive-rc-insn
            regclass-members regclass-member-p regclass-copy-cost
            allocate-regclasses verify-regclass-allocation)))

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun infer-tile-file-roles (tiles gpr-file)
    "Infer operation-role support per register file from host DEFINSN tiles.
     Returns alist ((file-key . (role ...)) ...)."
    (let ((table (make-hash-table :test 'eq)))
      (labels ((kind-file (k)
                 (cond ((eq k :i64) gpr-file)
                       ((eq k :fpr) :fpr)
                       ((eq k :v128) :vr)
                       ((and (consp k) (eq (car k) :rf))
                        (intern (symbol-name (second k)) :keyword))
                       (t nil)))
               (note (f role)
                 (when f
                   (pushnew role (gethash f table)))))
        (dolist (tl tiles)
          (let ((rk (getf tl :rkind))
                (oks (getf tl :okinds))
                (body (getf tl :body)))
            (let ((rf (kind-file rk)))
              (when rf
                (cond ((and (consp body) (member (car body) '(le-mem word-mem mem-read)))
                       (note rf :load-dst))
                      ((and (consp body) (member (car body) '(logand logior logxor lognot)))
                       (note rf :logic))
                      ((and (consp body) (member (car body) '(ash rotl rotr)))
                       (note rf :shift))
                      (t (note rf :alu)))))
            (when (and (eq rk :effect) (consp body) (member (car body) '(le-store word-store mem-write)))
              (dolist (ok oks)
                (let ((sf (kind-file ok)))
                  (when sf (note sf :store-src)))))
            (dolist (ok oks)
              (let ((of (kind-file ok)))
                (when of (note of :operand))))))
        (let ((out nil))
          (maphash (lambda (k v) (push (cons k (sort (copy-list v) #'string< :key #'symbol-name)) out)) table)
          (sort out #'string< :key (lambda (e) (symbol-name (car e))))))))

  (defun derive-host-file-model (isa &key name abi own include-files exclude-files
                                         prefixes reserved roles moves
                                         (spill-cost 10) (same-file-copy-cost 1)
                                         pair-costs subclasses classes tiles)
    "Introspect DEFREGS of ISA (plus optional DEFABI and host TILES) to construct a
     multi-file host model, automatically extracting register names (RF-NAMES / ABI),
     counts, bit widths, hard-wired zero registers, and ABI-reserved GPRs."
    (let* ((rfs (find-regs isa))
           (gpr-rf (find :gpr rfs :key #'rf-role))
           (gpr-key (if gpr-rf (intern (symbol-name (rf-name gpr-rf)) :keyword) :gpr))
           (abi-res-idxs (and abi (abi-reserved-indices abi own)))
           (inferred (and tiles (infer-tile-file-roles tiles gpr-key)))
           (specs nil))
      (dolist (rf rfs)
        (unless (rf-scratch rf)
          (let* ((key (intern (symbol-name (rf-name rf)) :keyword))
                 (w (rf-width rf))
                 (w-int (if (integerp w) w 64)))
            (when (and (or (null include-files) (member key include-files :test #'eq))
                       (not (member key exclude-files :test #'eq)))
              (let* ((pfx (cdr (assoc key prefixes)))
                     (regs (regfile-reg-keywords rf pfx abi))
                     (zero-idx (rf-zero rf))
                     (zero-sym (and (integerp zero-idx) (< zero-idx (length regs)) (nth zero-idx regs)))
                     (abi-res (when (and (eq key gpr-key) abi-res-idxs)
                                (loop for i in abi-res-idxs
                                      when (< i (length regs))
                                        collect (nth i regs))))
                     (res (remove-duplicates
                           (append (cdr (assoc key reserved)) abi-res)
                           :test #'eq))
                     (explicit-roles (cdr (assoc key roles)))
                     (inf-roles (cdr (assoc key inferred)))
                     (merged-roles
                       (append explicit-roles
                               (loop for r in inf-roles
                                     unless (assoc r explicit-roles)
                                       collect (cons r 1))))
                     (subs (cdr (assoc key subclasses))))
                (push (make-regfile-spec :name key :width w-int :regs regs
                                         :reserved res :zero zero-sym
                                         :roles merged-roles :subclasses subs)
                      specs))))))
      (make-host-file-model :name (or name (intern (symbol-name isa) :keyword))
                            :files (nreverse specs)
                            :moves moves
                            :spill-cost spill-cost
                            :same-file-copy-cost same-file-copy-cost
                            :pair-costs pair-costs
                            :classes classes)))

  (defun solve-register-placement (model profiles &key pair-ops reserve-temps (exact-limit 16) (backend :search))
    "Solve optimal host register-file placement for guest register PROFILES on MODEL.
     BACKEND :search uses core:solve-register-placement-search (branch-and-bound + 1/2-opt);
     :sat dispatches to the exact 0-1 SAT backend (placesat.lisp, SOLVE-PLACEMENT-SAT)."
    (setq pair-ops (active-pair-ops model pair-ops))
    (if (eq backend :sat)
        (solve-placement-sat model profiles :pair-ops pair-ops :reserve-temps reserve-temps)
        (solve-register-placement-search model profiles
                                         :pair-ops pair-ops
                                         :reserve-temps reserve-temps
                                         :exact-limit exact-limit))))
