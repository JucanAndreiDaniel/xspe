;;;; conc.lisp - wire hostisa platform, wait-mux, and host-CPU fiber switch tables into core:concplan.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Bridges src/hostisa/platform/*.lisp (helper-handoff, kernel-wait, mux-wait), src/hostisa/wait/*.lisp
;;;; (io_uring, epoll, kevent, poll, select, win32 mux-wait), src/hostisa/cpu.lisp (HOSTISA-SWITCH-PRICE),
;;;; and src/core/cputopo.lisp (*CPU-CLUSTERS*) into CORE:CONCPLAN-HOST-FROM-ENV with zero duplicated tables.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun hostisa-fiber-switch-ns (host-cpu &key (gpr-footprint 6) (vec-footprint 0))
    "Derive user-space fiber context-switch cost (ns) for HOST-CPU from src/hostisa/cpu.lisp."
    (let* ((cpu (cdr (assoc host-cpu *hostcpus*)))
           (mhz (or (and cpu (getf cpu :mhz)) 2400))
           (g (min gpr-footprint (or (and cpu (getf cpu :gpr)) 6)))
           (v (min vec-footprint (or (and cpu (getf cpu :vec)) 0)))
           (sr (max 1 (or (and cpu (getf cpu :save-regs)) 1)))
           (vsr (max 1 (or (and cpu (getf cpu :vsave-regs)) 1)))
           ;; Save + restore instructions (2x: save current fiber, restore target fiber) + cold line miss
           (ops (+ (* 2 (+ (ceiling g sr) (ceiling v vsr))) 2))
           (cycles (+ ops (or (and cpu (getf cpu :line-miss)) 12))))
      (max 1 (ceiling (* 1000 cycles) mhz))))

  (defun hostisa-prop-pair (isa key)
    "Return (T . VALUE) when KEY is declared on ISA or an :EXTENDS parent, else NIL."
    (let* ((props (cdr (assoc isa *hostisas*)))
           (tail (loop for tl on props by #'cddr when (eq (car tl) key) return tl))
           (parent (getf props :extends)))
      (cond (tail (cons t (second tail)))
            ((and parent (not (member key '(:row :choices :extends))))
             (hostisa-prop-pair parent key))
            (t nil))))

  (defun hostisa-register-conc-host (name platform-isa &key wait-isa ntsync-isa (host-cpu 'x86-64)
                                           clusters (affinity nil aff-p)
                                           spin-turn-ns mwait-turn-ns mwait-busy-permille weak-cas-ns)
    "Register a core:concplan host profile NAME directly from hostisa PLATFORM-ISA, optional WAIT-ISA,
     optional NTSYNC-ISA, HOST-CPU (src/hostisa/cpu.lisp), and CLUSTERS (defaulting to core:*cpu-clusters*)."
    (let* ((plat-api (hostisa-api platform-isa))
           (wait-api (and wait-isa (hostisa-api wait-isa)))
           (ntsync-api (and ntsync-isa (hostisa-api ntsync-isa)))
           (fsw (hostisa-fiber-switch-ns host-cpu))
           (eff-clusters (or clusters (hostisa-prop platform-isa :clusters)))
           (plat-aff (hostisa-prop-pair platform-isa :affinity))
           (use-aff-p (or aff-p (not (null plat-aff))))
           (eff-aff (if aff-p affinity (and plat-aff (cdr plat-aff)))))
      (if use-aff-p
          (concplan-host-from-env name
                                  :platform-api plat-api :wait-api wait-api :ntsync-api ntsync-api
                                  :clusters eff-clusters :affinity eff-aff
                                  :fiber-switch-ns fsw
                                  :spin-turn-ns spin-turn-ns
                                  :mwait-turn-ns mwait-turn-ns
                                  :mwait-busy-permille mwait-busy-permille
                                  :weak-cas-ns weak-cas-ns)
          (concplan-host-from-env name
                                  :platform-api plat-api :wait-api wait-api :ntsync-api ntsync-api
                                  :clusters eff-clusters
                                  :fiber-switch-ns fsw
                                  :spin-turn-ns spin-turn-ns
                                  :mwait-turn-ns mwait-turn-ns
                                  :mwait-busy-permille mwait-busy-permille
                                  :weak-cas-ns weak-cas-ns))))

  (defun hostisa-emit-conc-kit (platform-isa wait-isa host-cpu &optional ntsync-isa)
    "Register build profile KIT from hostisa tables and emit HOSTISA_CONC_* C constants to stdout
     (cmake/hostisa-kit.lisp -> <gen>/hostisa_kit.h)."
    (let* ((host (hostisa-register-conc-host 'kit platform-isa :wait-isa wait-isa :ntsync-isa ntsync-isa :host-cpu host-cpu))
           (tbl (concplan-make-rt-table host))
           (exec (cc-rt-pick-exec tbl 4 30000 4 0 0))
           (emode (cc-rt-exec-mode exec))
           (ework (cc-rt-exec-workers exec))
           (efpw (cc-rt-exec-fpw exec))
           (sbud (cc-rt-spin-budget tbl 15000 80000 1))
           (ename (cond ((= emode +cc-exec-fiber+) "fiber")
                        ((= emode +cc-exec-hybrid+) "hybrid")
                        (t "thread"))))
      (host-write-string
       (format nil "/* concplan (~A, wait ~A, cpu ~A): ~D cluster(s), ~D core(s), default ~A (~Dw x ~Df), handoff ~D ns, kernel_wait ~D ns, fiber_sw ~D ns, spin_budget ~D ns */"
               (string-downcase (symbol-name platform-isa))
               (if wait-isa (string-downcase (symbol-name wait-isa)) "none")
               (string-downcase (symbol-name host-cpu))
               (ccrt-nclusters tbl) (ccrt-total-cores tbl)
               ename ework efpw
               (ccrt-handoff-ns tbl) (ccrt-kernel-wait-ns tbl) (ccrt-fiber-switch-ns tbl) sbud))
      (host-newline)
      (dolist (row (list (list "HOSTISA_CONC_KIT" 1 nil)
                         (list "HOSTISA_CONC_CLUSTERS" (ccrt-nclusters tbl) nil)
                         (list "HOSTISA_CONC_CORES" (ccrt-total-cores tbl) nil)
                         (list "HOSTISA_CONC_AFFINITY" (ccrt-affinity tbl) nil)
                         (list "HOSTISA_CONC_HANDOFF_NS" (ccrt-handoff-ns tbl) t)
                         (list "HOSTISA_CONC_HANDOFF_P99_NS" (ccrt-handoff-p99-ns tbl) t)
                         (list "HOSTISA_CONC_KERNEL_WAIT_NS" (ccrt-kernel-wait-ns tbl) t)
                         (list "HOSTISA_CONC_MUX_LATE_NS" (ccrt-mux-late-ns tbl) t)
                         (list "HOSTISA_CONC_MUX_P99_NS" (ccrt-mux-p99-ns tbl) t)
                         (list "HOSTISA_CONC_NTSYNC_NOSLEEP_NS" (ccrt-ntsync-nosleep-ns tbl) t)
                         (list "HOSTISA_CONC_NTSYNC_WAIT_NS" (ccrt-ntsync-wait-ns tbl) t)
                         (list "HOSTISA_CONC_NTSYNC_P99_NS" (ccrt-ntsync-p99-ns tbl) t)
                         (list "HOSTISA_CONC_FIBER_SWITCH_NS" (ccrt-fiber-switch-ns tbl) nil)
                         (list "HOSTISA_CONC_SPIN_TURN_NS" (ccrt-spin-turn-ns tbl) nil)
                         (list "HOSTISA_CONC_MWAIT_TURN_NS" (ccrt-mwait-turn-ns tbl) nil)
                         (list "HOSTISA_CONC_MWAIT_BUSY" (ccrt-mwait-busy-permille tbl) nil)
                         (list "HOSTISA_CONC_WEAK_CAS_NS" (ccrt-weak-cas-ns tbl) nil)
                         (list "HOSTISA_CONC_FUTEX_WAKE_NS" (ccrt-futex-wake-ns tbl) nil)
                         (list "HOSTISA_CONC_OVERSUB_NS" (ccrt-oversub-penalty-ns tbl) nil)
                         (list "HOSTISA_CONC_DEFAULT_EXEC" emode nil)
                         (list "HOSTISA_CONC_DEFAULT_WORKERS" ework nil)
                         (list "HOSTISA_CONC_DEFAULT_FPW" efpw nil)
                         (list "HOSTISA_CONC_SPIN_BUDGET_NS" sbud t)))
        (host-write-string (format nil "#define ~A ~D~A" (first row) (second row) (if (third row) "ull" "u")))
        (host-newline))
      tbl)))
