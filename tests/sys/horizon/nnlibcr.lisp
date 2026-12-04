;; The nn hooks' memory functions from A64 code: nnlibc.nro (nnlibc.s,
;; made by mkfix.cmake) loaded, its hooks installed, its main thread booted
;; and run to its ExitProcess, then the results it wrote and the bytes of
;; its buffer.
(in-package :sys.horizon.nn)

(defun show-word (what v)
  (format t "~44A ~10,'0X~%" what v))

(defun show-text (what a n)
  (format t "~44A " what)
  (dotimes (i n) (format t "~C" (code-char (wr8 (+ a i)))))
  (format t "~%"))

(ref-host-file-slurp (nnlibc-nro-path))
(stage-reset)
(kernel-reset)
(sys.horizon.ipc:ipc-reset)
(if (/= (program-load-nro (stage-nnlibc-nro) +nnlibc-nro-len+) fmt-ok)
    (format t "nnlibc.nro did not load~%")
    (let ((res (+ (aref *mod-base* 0) (aref *mod-data* 0))))
      (show-word "sites" (hook-install))
      (show-word "  no original" *hook-no-original*)
      (kernel-boot *program-entry* 0 +code-base+ 44 0)
      (kernel-run 10000000)
      (show-word "stop" *sched-stop*)
      (show-word "memcpy(buf, text, 16) - buf" (wr64 res))
      (show-word "memmove(buf + 2, buf, 8) - buf" (wr64 (+ res 8)))
      (show-word "memmove(buf, buf + 3, 6) - buf" (wr64 (+ res #x10)))
      (show-word "memcpy(0, 0, 0)" (wr64 (+ res #x18)))
      (show-word "memset(buf + 4, 0x141, 5) - buf" (wr64 (+ res #x20)))
      (show-word "memset(0, 0, 0)" (wr64 (+ res #x28)))
      (show-text "buf" (+ res #x40) 16)))
