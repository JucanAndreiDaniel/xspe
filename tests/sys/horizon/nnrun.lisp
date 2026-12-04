;; The nn hooks from A64 code: nn.nro (nn.s, made by mkfix.cmake) loaded,
;; its hooks installed, its main thread booted on core 2 and run to its
;; ExitProcess, then what the install found (the SDK version of the label,
;; the sites, the declared functions left to their own code, the sites with
;; no original), the trap word at each hooked entry, the results the program
;; wrote and the calls of each entry.
(in-package :sys.horizon.nn)

(defun show-word (what v)
  (format t "~44A ~8,'0X~%" what v))

(defun entry-of (name)
  (let ((k (hook-find (hook-fnv name) (length name))))
    (if (< k 0) (error "no entry ~A" name) (hook-select k 0))))

(ref-host-file-slurp (nn-nro-path))
(stage-reset)
(kernel-reset)
(sys.horizon.ipc:ipc-reset)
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
