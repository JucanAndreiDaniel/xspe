;;;; cross_matrix.lisp - arbitrary cross-ISA automatic isel with zero pair files and neutral host-core hook checks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies two properties:
;;;;   1. Generic src/isel/ core has zero hardcoded x86 symbols (*NEVER-STATIC*,
;;;;      REGISTER-HOST-SPACE-MEMORY, DEFINE-ISEL-HOST-ENTRY / :call-cost).
;;;;   2. Arbitrary cross-architecture DEFINSN pairs (with zero per-pair files
;;;;      and zero hand-written host tiles) derive coverings via INSN-HOST /
;;;;      SH-HOST, agree on concrete random samples (VERIFY-INSN-PAIR), and are
;;;;      100% SAT-proved equivalent (PROVE-INSN-PAIR).

(in-package :isel)

(let ((*print-pretty* nil))
  ;; 1. Neutral generic core invariants (no x86 loaded in this test)
  (let ((x86-leaks (remove-if-not (lambda (s) (search "X86" (symbol-name s))) *never-static*)))
    (when x86-leaks
      (error "generic *never-static* leaked x86 symbols: ~S" x86-leaks))
    (format t "core-neutral: never-static-x86-leaks=0~%"))

  ;; Custom host secondary-space memory registration works without any host-specific core code
  (register-host-space-memory 'custom-smem 'custom-sstore :address-width 64)
  (let* ((rb (host-space-read-bits "CUSTOM-SMEM"))
         (wb (host-space-write-bits "CUSTOM-SSTORE"))
         (in-ns (and (member 'custom-smem *never-static*) (member 'custom-sstore *never-static*) t))
         (in-sz (and (member 'custom-smem *sized-forms*) t))
         (reg-r (region-of-access '(custom-smem 32 (:reg a) :wide)))
         (reg-w (region-of-access '(custom-sstore 64 (:reg a) 0 18)))
         (pr-r (car (prove-same '(wmem-read 32 (wrap 64 (:reg a)))
                                '(custom-smem 32 (wrap 64 (:reg a)) :wide))))
         (pr-w (car (prove-store-same '(smem-write 16 (logand (:reg a) #x3FFFE) (:reg b) 18)
                                      '(custom-sstore 16 (wrap 18 (logand (:reg a) #x3FFFE)) (:reg b) 18))))
         (pr-w-unaligned (car (prove-store-same '(smem-write 16 (wrap 18 (:reg a)) (:reg b) 18)
                                                '(custom-sstore 16 (wrap 18 (:reg a)) (:reg b) 18)))))
    (unless (and (eql rb 64) (eql wb 64) in-ns in-sz reg-r reg-w
                 (eq pr-r :proved) (eq pr-w :proved) (eq pr-w-unaligned :refuted))
      (error "register-host-space-memory check failed: rb=~S wb=~S ns=~S sz=~S r=~S w=~S pr=~S/~S/~S"
             rb wb in-ns in-sz reg-r reg-w pr-r pr-w pr-w-unaligned))
    (format t "space-hook: bits=~D/~D sized=~A never-static=~A region=(~D,~S)/(~D,~S) sat=~(~A/~A/~A~)~%"
            rb wb in-sz in-ns
            (region-size reg-r) (region-space reg-r)
            (region-size reg-w) (region-space reg-w)
            pr-r pr-w pr-w-unaligned))

  ;; Host-table :call-cost hook via DEFINE-ISEL-HOST-ENTRY (neutral replacement for x86-call-cost)
  (let ((dummy-cost (lambda (fn) (declare (ignore fn)) 777)))
    (define-isel-host-entry :dummy-call-host :call-cost dummy-cost)
    (define-isel-host :dummy-call-host :tiles (lambda () nil))
    (let ((got (with-isel-host ((isel-host :dummy-call-host))
                 (and *call-cost* (funcall *call-cost* 'dummy-fn)))))
      (unless (eql got 777)
        (error "define-isel-host-entry :call-cost failed: got ~S" got))
      (format t "call-cost-hook: got=~D~%" got)))

  ;; 2. Cross-ISA automatic isel matrix (zero per-pair files, zero hand-written host tiles)
  (let ((matrix
          (list (list "r3000a -> rv64"       'isa.mips::r3000a          (insn-host 'isa.rv64::rv64)           16)
                (list "or1k -> rv64"         'isa.or1k::or1k            (insn-host 'isa.rv64::rv64)           12)
                (list "microblaze -> rv64"   'isa.microblaze::microblaze (insn-host 'isa.rv64::rv64)          17)
                (list "r3000a -> loongarch"  'isa.mips::r3000a          (insn-host 'isa.loongarch::loongarch) 16)
                (list "or1k -> loongarch"    'isa.or1k::or1k            (insn-host 'isa.loongarch::loongarch) 12)
                (list "r3000a -> sh4"        'isa.mips::r3000a          (sh-host 'isa.sh::sh4)                 8)
                (list "or1k -> r3000a"       'isa.or1k::or1k            (insn-host 'isa.mips::r3000a)         15)
                (list "microblaze -> r3000a" 'isa.microblaze::microblaze (insn-host 'isa.mips::r3000a)        17)
                (list "r3000a -> or1k"       'isa.mips::r3000a          (insn-host 'isa.or1k::or1k)           13)))
        (tot-cov 0) (tot-vok 0) (tot-vtot 0) (tot-proved 0))
    (dolist (entry matrix)
      (destructuring-bind (label guest host min-cov) entry
        (let* ((*guest-value-widths* t)
               (rows (insn-pair-tilings guest host :uwidth t))
               (cov (remove-if-not #'third rows))
               (vok 0) (vtot 0)
               (proofs (prove-insn-pair guest host rows))
               (proved (count :proved proofs :key (lambda (p) (car (second p))))))
          (dolist (r cov)
            (destructuring-bind (name cost plan dest guards traps) r
              (declare (ignore cost guards))
              (when (null traps)
                (incf vtot)
                (let ((n (verify-insn-pair guest host name plan dest traps 20)))
                  (if (= n 20)
                      (incf vok)
                      (error "~A ~A failed concrete verification: ~D/20" label name n))))))
          (unless (>= (length cov) min-cov)
            (error "~A coverage ~D below expected ~D" label (length cov) min-cov))
          (print-no-trap-report label proofs)
          (unless (= proved (length cov))
            (dolist (p proofs)
              (unless (eq (car (second p)) :proved)
                (format t "  UNPROVED ~A ~A: ~S~%" label (first p) (second p))))
            (error "~A only ~D of ~D plans SAT-proved" label proved (length cov)))
          (incf tot-cov (length cov))
          (incf tot-vok vok)
          (incf tot-vtot vtot)
          (incf tot-proved proved)
          (format t "~A: ~D/~D covered, ~D/~D verified, ~D/~D proved (~{~(~A~)~^ ~})~%"
                  label (length cov) (length rows) vok vtot proved (length cov)
                  (mapcar #'first cov)))))
    (format t "cross-matrix total: ~D covered, ~D/~D verified, ~D/~D SAT-proved across ~D pairs~%"
            tot-cov tot-vok tot-vtot tot-proved tot-cov (length matrix))))
