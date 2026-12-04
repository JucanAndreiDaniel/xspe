;; The nn hooks' allocator from A64 code: nnalloc.nro (nnalloc.s, made by
;; mkfix.cmake) loaded, its hooks installed, its main thread booted and run
;; to its ExitProcess, then what it wrote (each block as its offset in the
;; allocator's window) and the allocator's counts.
(in-package :sys.horizon.nn)

(defun show-word (what v)
  (format t "~44A ~10,'0X~%" what v))

(defun show-block (what p)
  (if (and (>= p +alloc-lo+) (< p +alloc-hi+))
      (format t "~44A window + ~X~%" what (- p +alloc-lo+))
      (format t "~44A ~X: not in the window~%" what p)))

(ref-host-file-slurp (nnalloc-nro-path))
(stage-reset)
(kernel-reset)
(sys.horizon.ipc:ipc-reset)
(if (/= (program-load-nro (stage-nnalloc-nro) +nnalloc-nro-len+) fmt-ok)
    (format t "nnalloc.nro did not load~%")
    (let ((res (+ (aref *mod-base* 0) (aref *mod-data* 0))))
      (show-word "sites" (hook-install))
      (show-word "  no original" *hook-no-original*)
      (kernel-boot *program-entry* 0 +code-base+ 44 0)
      (kernel-run 10000000)
      (show-word "stop" *sched-stop*)
      (show-block "malloc(100)" (wr64 res))
      (show-block "realloc of it to 5000" (wr64 (+ res 8)))
      (show-word "  its byte 3" (wr64 (+ res #x10)))
      (show-block "calloc(10, 8)" (wr64 (+ res #x18)))
      (show-word "  its first 8 bytes" (wr64 (+ res #x20)))
      (show-block "posix_memalign(64, 100)" (wr64 (+ res #x28)))
      (show-word "  its result" (wr32 (+ res #x30)))
      (show-block "strdup(\"hook\")" (wr64 (+ res #x38)))
      (show-word "  its byte 3" (wr64 (+ res #x40)))
      (show-block "malloc(80) after the calloc block's free" (wr64 (+ res #x48)))
      (show-word "free's own code ran for a foreign pointer" (wr32 (+ res #x50)))
      (show-word "blocks freed twice" *alloc-twice*)
      (show-word "pointers in the window of no block" *alloc-foreign*)))
