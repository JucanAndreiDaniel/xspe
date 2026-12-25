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
  ;;; 1. x86-64 DEFINSN fixed-operand derivation (CL/RCX, RAX, RDX), killed writes,
  ;;;    0-operand implicit-GPR forms, and default model consistency
  ;;; ============================================================================

  (multiple-value-bind (x86-exp-fixed x86-reg0) (derive-host-fixed-regs 'isa.x86::x86 :scan-body nil)
    (format t "x86-64 DEFINSN explicit :fixed GPRs: ~{~(~A~)~^ ~} (reg0=~A)~%" x86-exp-fixed x86-reg0)
    (assert-drc (equal x86-exp-fixed '(:rax :rcx))
                "expected x86-64 explicit :fixed GPRs (:rax :rcx), got ~S" x86-exp-fixed)
    (assert-drc (null x86-reg0) "x86-64 does not use reg0"))

  (multiple-value-bind (x86-form-fixed x86-form-reg0)
      (derive-host-fixed-regs 'isa.x86::x86
                              :forms '(isa.x86::mul.r/m64 isa.x86::div.r/m64 isa.x86::ror.r/m64.cl))
    (format t "x86-64 MUL/DIV/ROR(CL) fixed GPRs: ~{~(~A~)~^ ~} (reg0=~A)~%" x86-form-fixed x86-form-reg0)
    (assert-drc (equal x86-form-fixed '(:rax :rcx :rdx))
                "expected MUL/DIV/ROR fixed GPRs (:rax :rcx :rdx), got ~S" x86-form-fixed))

  ;; Default whole-ISA derive-regclass-model (no :forms) includes implicit fixed classes (:rdx)
  (let* ((x86-default-rc (derive-regclass-model 'isa.x86::x86 :name :x86-64 :abi 'core::sysv-x86-64))
         (i-mov1 (derive-rc-insn 'isa.x86::x86 'isa.x86::mov.r/m64.imm32 :dst :lhs :cost 1))
         (i-mov2 (derive-rc-insn 'isa.x86::x86 'isa.x86::mov.r/m64.imm32 :dst :cnt :cost 1))
         (i-mul  (derive-rc-insn 'isa.x86::x86 'isa.x86::mul.r/m64 :dsts '(:lo :hi) :srcs '(:lhs :rhs) :cost 3))
         (i-ror  (derive-rc-insn 'isa.x86::x86 'isa.x86::ror.r/m64.cl :dst :rot :srcs '(:lo :cnt) :cost 1))
         (i-shl  (derive-rc-insn 'isa.x86::x86 'isa.x86::shl.r/m64.cl :dst :res :srcs '(:rot :cnt) :cost 1))
         (i-add  (derive-rc-insn 'isa.x86::x86 'isa.x86::add.r/m64.r64 :dst :out :srcs '(:res :hi) :cost 1))
         (i-mul1 (derive-rc-insn 'isa.x86::x86 'isa.x86::mul.r/m64 :dst :lo :srcs '(:lhs :rhs) :cost 3))
         (i-div  (derive-rc-insn 'isa.x86::x86 'isa.x86::div.r/m64 :dsts '(:q :rem) :srcs '(:lo :hi :rhs) :cost 10))
         ;; Killed-write non-destructive forms (must NOT get false :tied-src 0)
         (i-andn  (derive-rc-insn 'isa.x86::x86 'isa.x86::andn.r64a.r64b.r/m64 :dst :d :srcs '(:a :b) :cost 1))
         (i-lzcnt (derive-rc-insn 'isa.x86::x86 'isa.x86::lzcnt.r64.r/m64 :dst :d :srcs '(:a) :cost 1))
         ;; 0-operand implicit-GPR forms
         (i-cqo   (derive-rc-insn 'isa.x86::x86 'isa.x86::cqo :dst :hi :srcs '(:lo) :cost 1))
         (i-cdqe  (derive-rc-insn 'isa.x86::x86 'isa.x86::cdqe :dst :ext :srcs '(:lo) :cost 1))
         (i-rdtsc (derive-rc-insn 'isa.x86::x86 'isa.x86::rdtsc :dsts '(:lo :hi) :cost 1)))

    (assert-drc (not (member :rsp (regclass-members x86-default-rc :gpr))) "sysv-x86-64 must exclude RSP")
    (assert-drc (= (length (regclass-members x86-default-rc :gpr)) 15) "x86-64 has 15 allocatable GPRs")
    (assert-drc (equal (regclass-members x86-default-rc :rax) '(:rax)) ":rax singleton derived")
    (assert-drc (equal (regclass-members x86-default-rc :rcx) '(:rcx)) ":rcx singleton derived")
    (assert-drc (equal (regclass-members x86-default-rc :rdx) '(:rdx)) ":rdx singleton derived by default")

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

    (assert-drc (and (equal (getf i-andn :reads-class) '(:gpr :gpr)) (null (getf i-andn :tied-src)))
                "andn kills dest before flag reads -> non-destructive, tied-src=nil")
    (assert-drc (and (equal (getf i-lzcnt :reads-class) '(:gpr)) (null (getf i-lzcnt :tied-src)))
                "lzcnt kills dest before flag reads -> non-destructive, tied-src=nil")
    (assert-drc (and (equal (getf i-cqo :reads-class) '(:rax)) (equal (getf i-cqo :writes-class) '(:rdx)))
                "0-operand cqo reads :rax and writes :rdx")
    (assert-drc (and (equal (getf i-cdqe :reads-class) '(:rax)) (equal (getf i-cdqe :writes-class) '(:rax)))
                "0-operand cdqe reads :rax and writes :rax")
    (assert-drc (and (null (getf i-rdtsc :reads-class)) (equal (getf i-rdtsc :writes-class) '(:rax :rdx)))
                "0-operand rdtsc writes (:rax :rdx)")
    (format t "x86-64 killed-write & 0-operand: andn/lzcnt tied=NIL cqo/cdqe/rdtsc=OK~%")

    (let* ((insns (list i-mov1 i-mov2 i-mul i-ror i-shl i-add))
           (fixed (allocate-regclasses x86-default-rc insns :live-in '((:rhs . :rbx)) :live-out '((:out . :any)) :rename-p nil))
           (ren   (allocate-regclasses x86-default-rc insns :live-in '((:rhs . :rbx)) :live-out '((:out . :any)) :rename-p t)))
      (multiple-value-bind (ok err) (verify-regclass-allocation x86-default-rc insns ren :live-in '((:rhs . :rbx)) :live-out '((:out . :any)))
        (assert-drc ok "x86-64 derived MUL+ROR+SHL+ADD verify failed: ~A" err))
      (format t "x86-64 derived MUL+ROR(CL)+SHL(CL)+ADD: fixed-copies=~D ren-copies=~D verified=OK~%"
              (getf fixed :copies) (getf ren :copies))
      (assert-drc (< (getf ren :copies) (getf fixed :copies)) "lookahead must cut fixed-reg copies")
      (assert-drc (= (getf ren :copies) 0) "lookahead targets RAX and RCX with 0 copies"))

    (let* ((div-insns (list i-mov1 i-cqo i-div))
           (ren (allocate-regclasses x86-default-rc div-insns :live-in '((:rhs . :rbx)) :live-out '((:q . :any) (:rem . :any)) :rename-p t)))
      (multiple-value-bind (ok err)
          (verify-regclass-allocation x86-default-rc div-insns ren :live-in '((:rhs . :rbx)) :live-out '((:q . :any) (:rem . :any)))
        (assert-drc ok "x86-64 derived MOV+CQO+DIV verify failed: ~A" err))
      (format t "x86-64 derived MOV+CQO+DIV: copies=~D verified=OK~%" (getf ren :copies))
      (assert-drc (= (getf ren :copies) 0) "RAX:RDX from MOV+CQO feeds DIV directly with 0 copies"))

    ;; Regression #8a: wider :gpr source sitting in :rcx on SHL r/m64, CL must NOT deadlock!
    (let* ((shl-only (list (derive-rc-insn 'isa.x86::x86 'isa.x86::shl.r/m64.cl :dst :res :srcs '(:v :cnt) :cost 1)))
           (li '((:v . :rcx) (:cnt . :r8)))
           (lo '((:res . :any)))
           (r-ren (allocate-regclasses x86-default-rc shl-only :live-in li :live-out lo :rename-p t))
           (r-fix (allocate-regclasses x86-default-rc shl-only :live-in li :live-out lo :rename-p nil)))
      (multiple-value-bind (ok1 err1) (verify-regclass-allocation x86-default-rc shl-only r-ren :live-in li :live-out lo)
        (assert-drc ok1 "SHL :v in :rcx rename verify failed: ~A" err1))
      (multiple-value-bind (ok2 err2) (verify-regclass-allocation x86-default-rc shl-only r-fix :live-in li :live-out lo)
        (assert-drc ok2 "SHL :v in :rcx fixed-home verify failed: ~A" err2))
      (format t "x86-64 SHL(CL) with :v in :rcx: ren=OK fixed=OK~%")))

  ;; Regression #8b & #8c: Step 5 eviction protects live/dead sources from relocation clobber;
  ;; fixed-home post-copy evicts any live occupant of to-home
  (let* ((tiny3 (make-regclass-model :name :tiny3 :classes '((:r :r1 :r2 :r3) (:hi :r2 :r3) (:only1 :r1))
                                     :same-file-copy-cost 1 :spill-cost 4 :reload-cost 4))
         ;; 8b: :a in :r1 dies at insn 0 (freed in Step 3), :b in :r2 and :x in :r3 are live-out;
         ;; insn 0 writes :c to :hi (:r2 :r3) -> evict-one MUST NOT relocate :x into :r1 before insn 0 reads :a!
         (ins8b (list (make-rc-insn :op 'op-hi :dst :c :writes-class :hi :srcs '(:a :b) :reads-class '(:r :r) :cost 1)
                      (make-rc-insn :op 'use-cx :dst :out :writes-class :r :srcs '(:c :x) :reads-class '(:r :r) :cost 1)))
         (li8b '((:a . :r1) (:b . :r2) (:x . :r3)))
         (lo8b '((:b . :any) (:out . :any)))
         (a8b-r (allocate-regclasses tiny3 ins8b :live-in li8b :live-out lo8b :rename-p t))
         (a8b-f (allocate-regclasses tiny3 ins8b :live-in li8b :live-out lo8b :rename-p nil))
         ;; 8c: fixed-home mode: :a has home :r2, :b occupies :r2; insn writes :a in :only1 (:r1) -> post-home copy to :r2 must evict :b
         (tiny2 (make-regclass-model :name :tiny2 :classes '((:r :r1 :r2) (:only1 :r1))
                                     :same-file-copy-cost 1 :spill-cost 4 :reload-cost 4))
         (ins8c (list (make-rc-insn :op 'def-b :dst :b :writes-class :r :cost 1)
                      (make-rc-insn :op 'def-a :dst :a :writes-class :only1 :cost 1)
                      (make-rc-insn :op 'use-ab :dst :out :writes-class :r :srcs '(:a :b) :reads-class '(:r :r) :cost 1)))
         (a8c-f (allocate-regclasses tiny2 ins8c :live-in '((:a . :r2)) :live-out '((:out . :any)) :rename-p nil)))
    (multiple-value-bind (ok err) (verify-regclass-allocation tiny3 ins8b a8b-r :live-in li8b :live-out lo8b)
      (assert-drc ok "8b rename verify failed: ~A" err))
    (multiple-value-bind (ok err) (verify-regclass-allocation tiny3 ins8b a8b-f :live-in li8b :live-out lo8b)
      (assert-drc ok "8b fixed verify failed: ~A" err))
    (multiple-value-bind (ok err) (verify-regclass-allocation tiny2 ins8c a8c-f :live-in '((:a . :r2)) :live-out '((:out . :any)))
      (assert-drc ok "8c fixed post-home eviction verify failed: ~A" err))
    (format t "allocate-regclasses eviction soundness (8b/8c): OK~%"))

  ;;; ============================================================================
  ;;; 2. regmap.lisp fixed-operand scratch preservation & host-loaded-isa
  ;;; ============================================================================

  (assert-drc (not (null (host-loaded-isa :ppc))) "host-loaded-isa :ppc must resolve isa.ppc::ppu")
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
  ;;; 3. Derived register classes & field-encoded walker on PPC64, A64, RV64
  ;;; ============================================================================

  ;; PowerPC / Cell PPU: reg0 on lwz/stw derives :gpr-base excluding R0 automatically
  (let* ((ppc-rc (derive-regclass-model 'isa.ppc::ppu :abi 'core::ppc64-elfv2
                                        :forms '(isa.ppc::add isa.ppc::lwz isa.ppc::stw)))
         (i-add (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::add :abi 'core::ppc64-elfv2 :dst :base :srcs '(:a :b) :cost 1))
         (i-lwz (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::lwz :abi 'core::ppc64-elfv2 :dst :val :srcs '(:base) :cost 4))
         (i-stw (derive-rc-insn 'isa.ppc::ppu 'isa.ppc::stw :abi 'core::ppc64-elfv2 :srcs '(:val :base) :cost 1))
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

  ;; A64: AAPCS64 excludes :sp (reg 31), :x18, :x30; let-alias propagation resolves rn/rm/rd; bl derives :x30
  (let* ((a64-gpr (find :gpr (find-regs 'isa.a64::a64) :key #'rf-role))
         (smulh-c (insn-gpr-operand-constraints (find-insn 'isa.a64::a64 'isa.a64::smulh) a64-gpr 'core::aapcs64))
         (bl-insn (derive-rc-insn 'isa.a64::a64 'isa.a64::bl :abi 'core::aapcs64 :dst :lr :cost 1))
         (a64-rc (derive-regclass-model 'isa.a64::a64 :abi 'core::aapcs64 :forms '(isa.a64::smulh isa.a64::rev-64 isa.a64::bl)))
         (i-mul (derive-rc-insn 'isa.a64::a64 'isa.a64::smulh :abi 'core::aapcs64 :dst :hi :srcs '(:x :y) :cost 2))
         (i-rev (derive-rc-insn 'isa.a64::a64 'isa.a64::rev-64 :abi 'core::aapcs64 :dst :out :srcs '(:hi) :cost 1))
         (insns (list i-mul i-rev))
         (ren   (allocate-regclasses a64-rc insns :live-in '((:x . :x1) (:y . :x2)) :live-out '((:out . :any)) :rename-p t)))
    (assert-drc (equal (getf smulh-c :reads) '((:gpr . "RN") (:gpr . "RM")))
                "A64 let-alias propagation must resolve smulh reads to RN/RM, got ~S" (getf smulh-c :reads))
    (assert-drc (equal (getf smulh-c :writes) '((:gpr . "RD")))
                "A64 let-alias propagation must resolve smulh write to RD, got ~S" (getf smulh-c :writes))
    (assert-drc (equal (getf bl-insn :writes-class) '(:x30))
                "A64 bl must derive constant fixed write :x30, got ~S" (getf bl-insn :writes-class))
    (assert-drc (equal (regclass-members a64-rc :x30) '(:x30)) "A64 model with bl includes :x30 singleton")
    (assert-drc (not (member :sp (regclass-members a64-rc :gpr))) "AAPCS64 excludes :SP (reg 31)")
    (assert-drc (not (member :x18 (regclass-members a64-rc :gpr))) "AAPCS64 excludes X18")
    (assert-drc (not (member :x30 (regclass-members a64-rc :gpr))) "AAPCS64 excludes X30 (link)")
    (multiple-value-bind (ok err)
        (verify-regclass-allocation a64-rc insns ren :live-in '((:x . :x1) (:y . :x2)) :live-out '((:out . :any)))
      (assert-drc ok "A64 derived SMULH+REV verify failed: ~A" err))
    (format t "A64 derived SMULH+REV+BL: gpr=~D bl-write=~(~S~) copies=~D verified=OK~%"
            (length (regclass-members a64-rc :gpr)) (getf bl-insn :writes-class) (getf ren :copies))
    (assert-drc (= (getf ren :copies) 0) "A64 3-address ops allocate with 0 copies"))

  ;; RV64: rf-zero (X0) + LP64D fixed regs excluded; sub reads (RS1, RS2) in architectural order (not reversed!)
  (let* ((rv-gpr (find :gpr (find-regs 'isa.rv64::rv64) :key #'rf-role))
         (sub-c (insn-gpr-operand-constraints (find-insn 'isa.rv64::rv64 'isa.rv64::sub) rv-gpr 'core::lp64d))
         (rv-rc (derive-regclass-model 'isa.rv64::rv64 :abi 'core::lp64d :forms '(isa.rv64::add isa.rv64::sub)))
         (i-add (derive-rc-insn 'isa.rv64::rv64 'isa.rv64::add :abi 'core::lp64d :dst :s :srcs '(:a :b) :cost 1))
         (i-sub (derive-rc-insn 'isa.rv64::rv64 'isa.rv64::sub :abi 'core::lp64d :dst :d :srcs '(:s :a) :cost 1))
         (insns (list i-add i-sub))
         (ren   (allocate-regclasses rv-rc insns :live-in '((:a . :x10) (:b . :x11)) :live-out '((:d . :any)) :rename-p t)))
    (assert-drc (equal (getf sub-c :reads) '((:gpr . "RS1") (:gpr . "RS2")))
                "RV64 sub must preserve (RS1, RS2) order, got ~S" (getf sub-c :reads))
    (assert-drc (not (member :x0 (regclass-members rv-rc :gpr))) "RV64 excludes X0 (zero)")
    (assert-drc (not (member :x2 (regclass-members rv-rc :gpr))) "LP64D excludes X2 (SP)")
    (assert-drc (not (member :x1 (regclass-members rv-rc :gpr))) "LP64D excludes X1 (link)")
    (multiple-value-bind (ok err)
        (verify-regclass-allocation rv-rc insns ren :live-in '((:a . :x10) (:b . :x11)) :live-out '((:d . :any)))
      (assert-drc ok "RV64 derived ADD+SUB verify failed: ~A" err))
    (format t "RV64 derived ADD+SUB: gpr=~D sub-reads=~{~A~^,~} copies=~D verified=OK~%"
            (length (regclass-members rv-rc :gpr)) (mapcar #'cdr (getf sub-c :reads)) (getf ren :copies))
    (assert-drc (= (getf ren :copies) 0) "RV64 3-address ops allocate with 0 copies"))

  ;;; ============================================================================
  ;;; 4. Least-cost guest-to-host register-file derivation (DEFREGS + regmap)
  ;;; ============================================================================

  ;; Regression #1 (rflags capacity = 1) & #10 (abi + prefixes excludes by index)
  (let* ((x86-fm (derive-host-file-model
                  'isa.x86::x86 :name :x86-64 :abi 'core::sysv-x86-64
                  :include-files '(:gpr :xmm :rflags)
                  :roles '((:gpr    (:load-dst . 4) (:store-src . 1) (:addr-base . 0) (:index . 0) (:alu . 1) (:alu-write . 1))
                           (:xmm    (:fp . 2) (:fp-write . 2) (:vec . 1) (:vec-write . 1))
                           (:rflags (:flag . 0) (:flag-write . 1) (:branch-cmp . 1)))
                  :moves '((:gpr :xmm 2) (:xmm :gpr 2) (:gpr :rflags 3) (:rflags :gpr 3))
                  :spill-cost 10))
         (rv-pfx-fm (derive-host-file-model
                     'isa.rv64::rv64 :abi 'core::lp64d :include-files '(:gpr) :prefixes '((:gpr . "R"))))
         (profs (list (make-guest-reg-profile :name :ptr :width 64  :uses '((:addr-base . 4) (:alu . 2)))
                      (make-guest-reg-profile :name :v0  :width 128 :uses '((:vec . 4) (:vec-write . 2)))
                      (make-guest-reg-profile :name :v1  :width 128 :uses '((:fp . 3) (:vec . 2)))
                      (make-guest-reg-profile :name :cc  :width 1   :uses '((:flag . 2) (:branch-cmp . 2)))))
         (base (evaluate-single-file-placement x86-fm profs :gpr))
         (opt  (solve-register-placement x86-fm profs)))
    (assert-drc (= (host-file-capacity x86-fm :gpr) 15) "x86-64 DEFREGS+ABI GPR cap must be 15")
    (assert-drc (= (host-file-capacity x86-fm :rflags) 1) "rflags capacity must be 1 (not 7 flag fields)")
    (assert-drc (equal (host-file-usable-regs x86-fm :rflags) '(:rflags)) "rflags usable regs must be (:rflags)")
    (assert-drc (= (host-file-capacity rv-pfx-fm :gpr) 27) "RV64 + :prefixes + :abi must exclude 5 regs by index (cap=27)")
    (assert-drc (not (member :r2 (host-file-usable-regs rv-pfx-fm :gpr))) "RV64 :prefixes must exclude :R2 (SP)")
    (assert-drc (eq (placement-file-of opt :ptr) :gpr) "ptr -> :gpr")
    (assert-drc (eq (placement-file-of opt :v0) :xmm) "v0 -> :xmm")
    (assert-drc (eq (placement-file-of opt :v1) :xmm) "v1 -> :xmm")
    (assert-drc (eq (placement-file-of opt :cc) :rflags) "cc -> :rflags")
    (assert-drc (< (getf opt :total-cost) (getf base :total-cost)) "multi-file beats single-file")
    (format t "x86-64 DEFREGS+ABI file placement: rflags-cap=~D rv-pfx-cap=~D base=~D opt=~D spills=~D~%"
            (host-file-capacity x86-fm :rflags) (host-file-capacity rv-pfx-fm :gpr)
            (getf base :total-cost) (getf opt :total-cost) (getf opt :spills)))

  ;; Regression #7: cross-host regmap-host-file-model & regmap-place-files (:x86-64 :i386 :a64 :ppc :rv64 :spu)
  (let* ((x86-rm (regmap-host-file-model :x86-64))
         (i386-rm (regmap-host-file-model :i386))
         (profs (list (make-guest-reg-profile :name :g0 :width 64 :uses '((:addr-base . 4) (:alu-write . 2)))
                      (make-guest-reg-profile :name :g1 :width 64 :uses '((:index . 3) (:cmp . 2)))
                      (make-guest-reg-profile :name :v0 :width 128 :uses '((:vec . 4) (:vec-write . 2)))
                      (make-guest-reg-profile :name :f0 :width 64 :uses '((:fp . 3) (:fp-write . 2))))))
    (assert-drc (= (host-file-capacity x86-rm :gpr) 5) "x86-64 guest-alias GPR cap must be 5 (r11..r15)")
    (assert-drc (= (host-file-capacity i386-rm :gpr) 2) "i386 guest-alias GPR cap must be 2 (esi edi, excl ebp)")
    (assert-drc (not (member :ebp (host-file-usable-regs i386-rm :gpr))) "i386 :gpr must exclude :context EBP")
    (when (host-file-spec x86-rm :wide)
      (assert-drc (eql (native-role-cost (host-file-spec x86-rm :vec) :vec-evex) 1)
                  "AVX-512 x86-64 :vec must natively support :vec-evex"))
    (dolist (host '(:x86-64 :a64 :ppc :rv64 :spu))
      (let* ((fm (regmap-host-file-model host))
             (base (evaluate-single-file-placement fm profs :gpr))
             (opt  (regmap-place-files host profs))
             (has-vec (not (null (host-file-spec fm :vec))))
             (has-fpr (not (null (host-file-spec fm :fpr)))))
        (format t "regmap-place-files ~(~A~): gpr-cap=~D base=~D opt=~D spills=~D f0->~(~A~) v0->~(~A~)~%"
                host (host-file-capacity fm :gpr) (getf base :total-cost) (getf opt :total-cost)
                (getf opt :spills) (placement-file-of opt :f0) (placement-file-of opt :v0))
        (assert-drc (eq (placement-file-of opt :g0) :gpr) "~S g0 -> :gpr" host)
        (assert-drc (eq (placement-file-of opt :g1) :gpr) "~S g1 -> :gpr" host)
        (cond
          ((eq host :spu)
           (assert-drc (= (getf opt :spills) 0) "SPU unified 128-bit file must have 0 spills")
           (assert-drc (eq (placement-file-of opt :v0) :gpr) "SPU v0 -> unified :gpr")
           (assert-drc (eq (placement-file-of opt :f0) :gpr) "SPU f0 -> unified :gpr"))
          (has-fpr
           (assert-drc (eq (placement-file-of opt :f0) :fpr) "~S scalar f0 -> :fpr (not :vec/:spill)" host)
           (when has-vec
             (assert-drc (eq (placement-file-of opt :v0) :vec) "~S v0 -> :vec" host)
             (assert-drc (= (getf opt :spills) 0) "~S has 0 spills" host)))
          (has-vec
           (assert-drc (eq (placement-file-of opt :v0) :vec) "~S v0 -> :vec" host)
           (assert-drc (eq (placement-file-of opt :f0) :vec) "~S f0 -> :vec" host)
           (assert-drc (= (getf opt :spills) 0) "~S has 0 spills" host))))))

  (format t "ALL REGCLASS/REGMAP DERIVATION CHECKS PASSED~%")

  ;; Final refusal check: pinning RCX out of :scratch on x86-64 must be refused by CHECK-REGMAP
  (let ((*rec-regmap*
          (regmap-derive :x86-64
                         :pins '((:gpr-alias (rcx r11 r12 r13 r14 r15) "test pin stealing RCX")
                                 (:scratch (rax rdx rsi rdi r8 rbx rbp) "test pin dropping RCX")))))
    (check-regmap)
    (format t "not reached~%")))
