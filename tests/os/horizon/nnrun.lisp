;; The nn hooks from A64 code: nn.nro (nn.s, made by mkfix.cmake) loaded,
;; its hooks installed, its main thread booted on core 2 and run to its
;; ExitProcess, then what the install found (the SDK version of the label,
;; the sites, the declared functions left to their own code, the sites with
;; no original), the trap word at each hooked entry, the results the program
;; wrote and the calls of each entry.
(in-package :os.horizon.nn)

(defun show-word (what v)
  (format t "~44A ~8,'0X~%" what v))

(defun entry-of (name)
  (let ((k (hook-find (hook-fnv name) (length name))))
    (if (< k 0) (error "no entry ~A" name) (hook-select k 0))))

(ref-host-file-slurp (nn-nro-path))
(stage-reset)
(kernel-reset)
(os.horizon.ipc:ipc-reset)
(if (/= (program-load-nro (stage-nn-nro) +nn-nro-len+) fmt-ok)
    (format t "nn.nro did not load~%")
    (let ((res (+ (aref *mod-base* 0) (aref *mod-data* 0)))
          (core "_ZN2nn2os20GetCurrentCoreNumberEv")
          (impl "_ZNK2nn2os6detail26ThreadManagerImplByHorizon20GetCurrentCoreNumberEv"))
      (show-word "sites" (hook-install))
      (show-word "  the module's SDK version" (aref *hook-mod-sdk* 0))
      (show-word "  declared, their own code" *hook-undescribed*)
      (show-word "  no original" *hook-no-original*)
      (show-word "  aliases" *hook-aliases*)
      (dotimes (s *hook-sites*)
        (format t "site ~D: ~A~%" s
                (if (= (wr32 (aref *hook-site-addr* s)) (hook-svc-word (+ +hook-trap+ 1 s))) "the trap" "no trap")))
      (kernel-boot *program-entry* 0 +code-base+ 44 2)
      (kernel-run 10000000)
      (show-word "stop" *sched-stop*)
      (show-word "GetCurrentCoreNumber" (wr32 res))
      (show-word "ThreadManagerImplByHorizon's" (wr32 (+ res 4)))
      (show-word "putchar" (wr32 (+ res 8)))
      (show-word "calls of GetCurrentCoreNumber" (aref *hook-calls* (entry-of core)))
      (show-word "calls of ThreadManagerImplByHorizon's" (aref *hook-calls* (entry-of impl)))))

;; What an SVC and a hook leave of the registers. A guest function that a hook calls gets the console's answer from an
;; SVC (x9 is 0 after each one, v1 after a yield), and a hooked function is no SVC: it keeps both.
(kernel-reset)
(os.horizon.kernel::vm-reset)
(os.horizon.kernel::vm-change #x10000000 #x1000 7 os.horizon.kernel::ms-normal os.horizon.kernel::perm-rx
                              os.horizon.kernel::ma-all 0)
(let ((cpu (aref os.horizon.kernel::*k-cpu* 0)))
  (defun guest-call (&rest words)
    "the answer of the guest function of WORDS, called as a hook calls one"
    (let ((pc #x10000000)) (dolist (w words) (ww32 pc w) (setq pc (+ pc 4))))
    (setq *thr-current* 0 *sched-switch* 0 *npdm-is64* 1 *hook-depth* 1 *hook-on-kcpu* 1)
    (setf (aref *thr-state* 0) thread-ready)
    (let ((ok (hook-call-guest #x10000000 0 0 0 0)))
      (setq *hook-depth* 0 *hook-on-kcpu* 0)
      (if (= ok 1) (aref (isa.a64:a64-x cpu) 0) "no return")))
  ;; movz x9, #0x5A ; svc #0x1E (GetSystemTick) ; mov x0, x9 ; ret
  (format t "a function that a hook calls: x9 after GetSystemTick ~X~%"
          (guest-call #xD2800B49 #xD40003C1 #xAA0903E0 #xD65F03C0))
  ;; movz x9, #0x5A ; fmov d1, x9 ; svc #0x1E, or #0x0B with x0 = 0 (SleepThread, a yield) ; fmov x0, d1 ; ret
  (format t "  v1 after GetSystemTick ~X, after a yield ~X~%"
          (guest-call #xD2800B49 #x9E670121 #xD40003C1 #x9E660020 #xD65F03C0)
          (guest-call #xD2800B49 #x9E670121 #xD4000161 #x9E660020 #xD65F03C0))
  (setf (isa.a64:a64-pc cpu) (aref *hook-site-addr* 0) (aref (isa.a64:a64-x cpu) 30) #x10000000
        (aref (isa.a64:a64-x cpu) 9) #x5A (aref (isa.a64:a64-v cpu) 1) #x5A *sched-switch* 1)
  (format t "a hooked function: stop ~D, at ~X, x9 ~X, v1 ~X~%" (os-call 0) (isa.a64:a64-pc cpu)
          (aref (isa.a64:a64-x cpu) 9) (aref (isa.a64:a64-v cpu) 1)))
