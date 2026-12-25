;;;; regclassderive.lisp - declarative register-class, fixed-operand (CL/RAX/RDX),
;;;;                       and least-cost register-file derivation tests (Refs #919).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *print-pretty* nil)

  (defun assert-drc (cond msg &rest args)
    (unless cond
      (error "rec_regclass_derive FAILED: ~?" msg args)))

  (defun placement-file-of (res name)
    (getf (find name (getf res :assignments) :key (lambda (a) (getf a :name))) :file))

  ;;; ============================================================================
  ;;; 1. x86-64 DEFINSN fixed-operand derivation (CL/RCX, RAX, RDX) & allocation
  ;;; ============================================================================

  (multiple-value-bind (x86-fixed x86-reg0) (derive-host-fixed-regs 'isa.x86::x86)
    (format t "x86-64 DEFINSN explicit :fixed GPRs: ~{~(~A~)~^ ~} (reg0=~A)~%" x86-fixed x86-reg0)
    (assert-drc (equal x86-fixed '(:rax :rcx))
                "expected x86-64 explicit :fixed GPRs (:rax :rcx), got ~S" x86-fixed)
    (assert-drc (null x86-reg0) "x86-64 does not use reg0"))

  (multiple-value-bind (x86-form-fixed x86-form-reg0)
      (derive-host-fixed-regs 'isa.x86::x86
                              :forms '(isa.x86::mul.r/m64 isa.x86::div.r/m64 isa.x86::ror.r/m64.cl))
    (format t "x86-64 MUL/DIV/ROR(CL) fixed GPRs: ~{~(~A~)~^ ~} (reg0=~A)~%" x86-form-fixed x86-form-reg0)
    (assert-drc (equal x86-form-fixed '(:rax :rcx :rdx))
                "expected MUL/DIV/ROR fixed GPRs (:rax :rcx :rdx), got ~S" x86-form-fixed))

  (let* ((x86-rc (derive-regclass-model
                  'isa.x86::x86
                  :name :x86-64
                  :abi 'core::sysv-x86-64
                  :forms '(isa.x86::mov.r/m64.imm32 isa.x86::mul.r/m64 isa.x86::div.r/m64
                           isa.x86::ror.r/m64.cl isa.x86::shl.r/m64.cl isa.x86::add.r/m64.r64)))
         (i-mov1 (derive-rc-insn 'isa.x86::x86 'isa.x86::mov.r/m64.imm32 :dst :lhs :cost 1))
         (i-mov2 (derive-rc-insn 'isa.x86::x86 'isa.x86::mov.r/m64.imm32 :dst :cnt :cost 1))
         (i-mul  (derive-rc-insn 'isa.x86::x86 'isa.x86::mul.r/m64 :dsts '(:lo :hi) :srcs '(:lhs :rhs) :cost 3))
         (i-ror  (derive-rc-insn 'isa.x86::x86 'isa.x86::ror.r/m64.cl :dst :rot :srcs '(:lo :cnt) :cost 1))
         (i-shl  (derive-rc-insn 'isa.x86::x86 'isa.x86::shl.r/m64.cl :dst :res :srcs '(:rot :cnt) :cost 1))
         (i-add  (derive-rc-insn 'isa.x86::x86 'isa.x86::add.r/m64.r64 :dst :out :srcs '(:res :hi) :cost 1))
         (i-mul1 (derive-rc-insn 'isa.x86::x86 'isa.x86::mul.r/m64 :dst :lo :srcs '(:lhs :rhs) :cost 3))
         (i-div  (derive-rc-insn 'isa.x86::x86 'isa.x86::div.r/m64 :dsts '(:q :rem) :srcs '(:lo :hi :rhs) :cost 10)))

    (assert-drc (not (member :rsp (regclass-members x86-rc :gpr))) "sysv-x86-64 must exclude RSP")
    (assert-drc (= (length (regclass-members x86-rc :gpr)) 15) "x86-64 has 15 allocatable GPRs")
    (assert-drc (equal (regclass-members x86-rc :rax) '(:rax)) ":rax singleton derived")
    (assert-drc (equal (regclass-members x86-rc :rcx) '(:rcx)) ":rcx singleton derived")
    (assert-drc (equal (regclass-members x86-rc :rdx) '(:rdx)) ":rdx singleton derived")

    (assert-drc (equal (getf i-ror :reads-class) '(:gpr :rcx)) "ror.r/m64.cl reads (:gpr :rcx)")
    (assert-drc (equal (getf i-ror :writes-class) '(:gpr)) "ror.r/m64.cl writes (:gpr)")
    (assert-drc (eql (getf i-ror :tied-src) 0) "ror.r/m64.cl ties src 0")

    (assert-drc (equal (getf i-shl :reads-class) '(:gpr :rcx)) "shl.r/m64.cl reads (:gpr :rcx)")
    (assert-drc (eql (getf i-shl :tied-src) 0) "shl.r/m64.cl ties src 0")

    (assert-drc (equal (getf i-mul :reads-class) '(:rax :gpr)) "mul.r/m64 reads (:rax :gpr)")
    (assert-drc (equal (getf i-mul :writes-class) '(:rax :rdx)) "mul.r/m64 writes (:rax :rdx)")
    (assert-drc (null (getf i-mul :clobbers)) "2-dst mul has no extra clobbers")
    (assert-drc (equal (getf i-mul1 :clobbers) '(:rdx)) "1-dst mul implicitly clobbers RDX")

    (assert-drc (equal (getf i-div :reads-class) '(:rax :rdx :gpr)) "div.r/m64 reads (:rax :rdx :gpr)")
    (assert-drc (equal (getf i-div :writes-class) '(:rax :rdx)) "div.r/m64 writes (:rax :rdx)")
    (assert-drc (null (getf i-div :tied-src)) "div.r/m64 does not tie its divisor operand")

    (let* ((insns (list i-mov1 i-mov2 i-mul i-ror i-shl i-add))
           (fixed (allocate-regclasses x86-rc insns :live-in '((:rhs . :rbx)) :live-out '((:out . :any)) :rename-p nil))
           (ren   (allocate-regclasses x86-rc insns :live-in '((:rhs . :rbx)) :live-out '((:out . :any)) :rename-p t)))
      (multiple-value-bind (ok err) (verify-regclass-allocation x86-rc insns ren :live-in '((:rhs . :rbx)) :live-out '((:out . :any)))
        (assert-drc ok "x86-64 derived MUL+ROR+SHL+ADD verify failed: ~A" err))
      (format t "x86-64 derived MUL+ROR(CL)+SHL(CL)+ADD: fixed-copies=~D ren-copies=~D verified=OK~%"
              (getf fixed :copies) (getf ren :copies))
      (assert-drc (< (getf ren :copies) (getf fixed :copies)) "lookahead must cut fixed-reg copies")
      (assert-drc (= (getf ren :copies) 0) "lookahead targets RAX and RCX with 0 copies"))

    (let* ((div-insns (list i-mov1 i-mul i-div))
           (ren (allocate-regclasses x86-rc div-insns :live-in '((:rhs . :rbx)) :live-out '((:q . :any) (:rem . :any)) :rename-p t)))
      (multiple-value-bind (ok err)
          (verify-regclass-allocation x86-rc div-insns ren :live-in '((:rhs . :rbx)) :live-out '((:q . :any) (:rem . :any)))
        (assert-drc ok "x86-64 derived MUL+DIV verify failed: ~A" err))
      (format t "x86-64 derived MUL+DIV: copies=~D verified=OK~%" (getf ren :copies))
      (assert-drc (= (getf ren :copies) 0) "RAX:RDX from MUL feeds DIV directly with 0 copies")))

  ;;; ============================================================================
  ;;; 2. regmap.lisp fixed-operand scratch preservation (RCX kept free on x86-64)
  ;;; ============================================================================

  (let ((x86-fs (host-fixed-scratch-regs :x86-64))
        (x86-mfs (host-fixed-scratch-regs :x86-64 '(isa.x86::mul.r/m64 isa.x86::ror.r/m64.cl)))
        (a64-fs (host-fixed-scratch-regs :a64))
        (ppc-fs (host-fixed-scratch-regs :ppc))
        (rv64-fs (host-fixed-scratch-regs :rv64)))
    (format t "regmap fixed-scratch: x86-64=~(~{~A~^ ~}~) (mul+ror=~(~{~A~^ ~}~)) a64=~S ppc=~S rv64=~S~%"
            x86-fs x86-mfs a64-fs ppc-fs rv64-fs)
    (assert-drc (equal x86-fs '("RAX" "RCX")) "x86-64 explicit fixed scratch must derive RAX RCX")
    (assert-drc (equal x86-mfs '("RAX" "RCX" "RDX")) "x86-64 mul+ror fixed scratch must derive RAX RCX RDX")
    (assert-drc (null a64-fs) "A64 has no fixed GPR scratch constraints")
    (assert-drc (null ppc-fs) "PPC64 has no fixed GPR scratch constraints")
    (assert-drc (null rv64-fs) "RV64 has no fixed GPR scratch constraints"))

  ;; Derived x86-64 map keeps RCX in :scratch and passes CHECK-REGMAP
  (let ((derived (regmap-derive :x86-64)))
    (assert-drc (member 'rcx (cdr (assoc :scratch derived)) :key #'symbol-name :test #'string=)
                "derived x86-64 map must keep RCX in :scratch")
    (let ((*rec-regmap* derived)) (check-regmap)))

  ;;; ============================================================================
  ;;; 3. Derived register classes & operand constraints on PPC64, A64, RV64
  ;;; ============================================================================

  ;; PowerPC / Cell PPU: reg0 on lwz/stw derives :gpr-base excluding R0 automatically
  (let* ((ppc-rc (derive-regclass-model 'isa.ppc::ppu :abi 'core::ppc64-elfv2
                                        :forms '(isa.ppc::add isa.ppc::lwz isa.ppc::stw)))
         (i-add (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::add :dst :base :srcs '(:a :b) :cost 1))
         (i-lwz (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::lwz :dst :val :srcs '(:base) :cost 4))
         (i-stw (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::stw :srcs '(:val :base) :cost 1))
         (insns (list i-add i-lwz i-stw))
         (ren   (allocate-regclasses ppc-rc insns :live-in '((:a . :r0) (:b . :r4)) :live-out '((:val . :any)) :rename-p t)))
    (assert-drc (member :r0 (regclass-members ppc-rc :gpr)) "PPC :gpr includes R0")
    (assert-drc (not (member :r0 (regclass-members ppc-rc :gpr-base))) "PPC :gpr-base derived from reg0 excludes R0")
    (assert-drc (not (member :r1 (regclass-members ppc-rc :gpr))) "ppc64-elfv2 excludes R1 (SP)")
    (assert-drc (equal (getf i-lwz :reads-class) '(:gpr-base)) "PPC lwz derives :gpr-base")
    (assert-drc (equal (getf i-stw :reads-class) '(:gpr :gpr-base)) "PPC stw derives (:gpr :gpr-base)")
    (multiple-value-bind (ok err)
        (verify-regclass-allocation ppc-rc insns ren :live-in '((:a . :r0) (:b . :r4)) :live-out '((:val . :any)))
      (assert-drc ok "PPC derived ADD+LWZ+STW verify failed: ~A" err))
    (format t "PPC64 derived ADD+LWZ+STW: gpr=~D base=~D copies=~D verified=OK~%"
            (length (regclass-members ppc-rc :gpr))
            (length (regclass-members ppc-rc :gpr-base))
            (getf ren :copies))
    (assert-drc (= (getf ren :copies) 0) "PPC lookahead avoids R0 with 0 copies"))

  ;; A64: rf-zero (X31) + AAPCS64 fixed regs (X18, X30) excluded automatically
  (let* ((a64-rc (derive-regclass-model 'isa.a64::a64 :abi 'core::aapcs64 :forms '(isa.a64::smulh isa.a64::rev-64)))
         (i-mul (derive-rc-insn 'isa.a64::a64 'isa.a64::smulh :dst :hi :srcs '(:x :y) :cost 2))
         (i-rev (derive-rc-insn 'isa.a64::a64 'isa.a64::rev-64 :dst :out :srcs '(:hi) :cost 1))
         (insns (list i-mul i-rev))
         (ren   (allocate-regclasses a64-rc insns :live-in '((:x . :x1) (:y . :x2)) :live-out '((:out . :any)) :rename-p t)))
    (assert-drc (not (member :x31 (regclass-members a64-rc :gpr))) "A64 excludes X31/XZR")
    (assert-drc (not (member :x18 (regclass-members a64-rc :gpr))) "AAPCS64 excludes X18")
    (assert-drc (not (member :x30 (regclass-members a64-rc :gpr))) "AAPCS64 excludes X30 (link)")
    (multiple-value-bind (ok err)
        (verify-regclass-allocation a64-rc insns ren :live-in '((:x . :x1) (:y . :x2)) :live-out '((:out . :any)))
      (assert-drc ok "A64 derived SMULH+REV verify failed: ~A" err))
    (format t "A64 derived SMULH+REV: gpr=~D copies=~D verified=OK~%"
            (length (regclass-members a64-rc :gpr)) (getf ren :copies))
    (assert-drc (= (getf ren :copies) 0) "A64 3-address ops allocate with 0 copies"))

  ;; RV64: rf-zero (X0) + LP64D fixed regs (X1/ra, X2/sp, X3/gp, X4/tp) excluded automatically
  (let* ((rv-rc (derive-regclass-model 'isa.rv64::rv64 :abi 'core::lp64d :forms '(isa.rv64::add isa.rv64::sub)))
         (i-add (derive-rc-insn 'isa.rv64::rv64 'isa.rv64::add :dst :s :srcs '(:a :b) :cost 1))
         (i-sub (derive-rc-insn 'isa.rv64::rv64 'isa.rv64::sub :dst :d :srcs '(:s :a) :cost 1))
         (insns (list i-add i-sub))
         (ren   (allocate-regclasses rv-rc insns :live-in '((:a . :x10) (:b . :x11)) :live-out '((:d . :any)) :rename-p t)))
    (assert-drc (not (member :x0 (regclass-members rv-rc :gpr))) "RV64 excludes X0 (zero)")
    (assert-drc (not (member :x2 (regclass-members rv-rc :gpr))) "LP64D excludes X2 (SP)")
    (assert-drc (not (member :x1 (regclass-members rv-rc :gpr))) "LP64D excludes X1 (link)")
    (multiple-value-bind (ok err)
        (verify-regclass-allocation rv-rc insns ren :live-in '((:a . :x10) (:b . :x11)) :live-out '((:d . :any)))
      (assert-drc ok "RV64 derived ADD+SUB verify failed: ~A" err))
    (format t "RV64 derived ADD+SUB: gpr=~D copies=~D verified=OK~%"
            (length (regclass-members rv-rc :gpr)) (getf ren :copies))
    (assert-drc (= (getf ren :copies) 0) "RV64 3-address ops allocate with 0 copies"))

  ;;; ============================================================================
  ;;; 4. Least-cost guest-to-host register-file derivation (DEFREGS + regmap)
  ;;; ============================================================================

  ;; x86-64 file model derived purely from DEFREGS :names + DEFABI (no hardcoded reg list!)
  (let* ((x86-fm (derive-host-file-model
                  'isa.x86::x86 :name :x86-64 :abi 'core::sysv-x86-64
                  :include-files '(:gpr :xmm :rflags)
                  :roles '((:gpr    (:load-dst . 4) (:store-src . 1) (:addr-base . 0) (:index . 0) (:alu . 1) (:alu-write . 1))
                           (:xmm    (:fp . 2) (:fp-write . 2) (:vec . 1) (:vec-write . 1))
                           (:rflags (:flag . 0) (:flag-write . 1) (:branch-cmp . 1)))
                  :moves '((:gpr :xmm 2) (:xmm :gpr 2) (:gpr :rflags 3) (:rflags :gpr 3))
                  :spill-cost 10))
         (profs (list (make-guest-reg-profile :name :ptr :width 64  :uses '((:addr-base . 4) (:alu . 2)))
                      (make-guest-reg-profile :name :v0  :width 128 :uses '((:vec . 4) (:vec-write . 2)))
                      (make-guest-reg-profile :name :v1  :width 128 :uses '((:fp . 3) (:vec . 2)))
                      (make-guest-reg-profile :name :cc  :width 1   :uses '((:flag . 2) (:branch-cmp . 2)))))
         (base (evaluate-single-file-placement x86-fm profs :gpr))
         (opt  (solve-register-placement x86-fm profs)))
    (assert-drc (= (host-file-capacity x86-fm :gpr) 15) "x86-64 DEFREGS+ABI GPR cap must be 15")
    (assert-drc (member :rcx (host-file-usable-regs x86-fm :gpr)) "x86-64 DEFREGS :names yields :RCX")
    (assert-drc (not (member :rsp (host-file-usable-regs x86-fm :gpr))) "sysv-x86-64 excludes :RSP")
    (assert-drc (eq (placement-file-of opt :ptr) :gpr) "ptr -> :gpr")
    (assert-drc (eq (placement-file-of opt :v0) :xmm) "v0 -> :xmm")
    (assert-drc (eq (placement-file-of opt :v1) :xmm) "v1 -> :xmm")
    (assert-drc (eq (placement-file-of opt :cc) :rflags) "cc -> :rflags")
    (assert-drc (< (getf opt :total-cost) (getf base :total-cost)) "multi-file beats single-file")
    (format t "x86-64 DEFREGS+ABI file placement: base=~D opt=~D spills=~D~%"
            (getf base :total-cost) (getf opt :total-cost) (getf opt :spills)))

  ;; regmap-place-files across :x86-64, :a64, :ppc, :rv64
  (let ((profs (list (make-guest-reg-profile :name :g0 :width 64 :uses '((:addr-base . 4) (:alu-write . 2)))
                     (make-guest-reg-profile :name :g1 :width 64 :uses '((:index . 3) (:cmp . 2)))
                     (make-guest-reg-profile :name :v0 :width 128 :uses '((:vec . 4) (:vec-write . 2)))
                     (make-guest-reg-profile :name :f0 :width 64 :uses '((:fp . 3) (:fp-write . 2))))))
    (dolist (host '(:x86-64 :a64 :ppc :rv64))
      (let* ((fm (regmap-host-file-model host))
             (base (evaluate-single-file-placement fm profs :gpr))
             (opt  (regmap-place-files host profs))
             (has-vec (not (null (host-file-spec fm :vec)))))
        (format t "regmap-place-files ~(~A~): base=~D opt=~D spills=~D vec=~A~%"
                host (getf base :total-cost) (getf opt :total-cost) (getf opt :spills) has-vec)
        (assert-drc (eq (placement-file-of opt :g0) :gpr) "~S g0 -> :gpr" host)
        (assert-drc (eq (placement-file-of opt :g1) :gpr) "~S g1 -> :gpr" host)
        (when has-vec
          (assert-drc (eq (placement-file-of opt :v0) :vec) "~S v0 -> :vec" host)
          (assert-drc (eq (placement-file-of opt :f0) :vec) "~S f0 -> :vec" host)
          (assert-drc (= (getf opt :spills) 0) "~S has 0 spills" host)
          (assert-drc (< (getf opt :total-cost) (getf base :total-cost)) "~S multi-file beats baseline" host)))))

  (format t "ALL REGCLASS/REGMAP DERIVATION CHECKS PASSED~%")

  ;; Final refusal check: pinning RCX out of :scratch on x86-64 must be refused by CHECK-REGMAP
  (let ((*rec-regmap*
          (regmap-derive :x86-64
                         :pins '((:gpr-alias (rcx r11 r12 r13 r14 r15) "test pin stealing RCX")
                                 (:scratch (rax rdx rsi rdi r8 rbx rbp) "test pin dropping RCX")))))
    (check-regmap)
    (format t "not reached~%")))
