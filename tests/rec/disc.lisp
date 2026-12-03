;; boot a real disc in the compiled program (disc.cmake) and run its threads
;; with the HLE scheduler as tests/sys/ps3/loader/disc.lisp does, the ordinary
;; instructions interpreted ("interp") or in recompiled blocks ("rec": the
;; scheduler's sched-step, src/rec/run.lisp). Arguments: the image, the
;; mode, and the level to go on at: 0 stops at the first HLE function
;; without a body, 1 goes past those (stubs), 2 also past unknown imports
;; and system calls. disc.cmake runs both modes and requires the same end.
(in-package :sys.ps3.loader)

(declaim (type ppu *cpu*))
(defvar *cpu* (make-ppu))

(defun arg-char (i)
  "the first character of command-line argument I (after the image), or 0"
  (declare (type u32 i))
  (if (> (host-arg i #xFFFFF000 1) 0) (mem-read 8 #xFFFFF000) 0))

(defun go-on-p (stop level)
  (declare (type u8 stop level))
  (or (and (>= level 1) (or (= stop sched-stop-hle-todo) (= stop sched-stop-syscall-todo)))
      (and (>= level 2) (or (= stop sched-stop-hle-unknown) (= stop sched-stop-syscall-unknown)))))

(defun mix (h x)
  (declare (type u64 h x))
  (wrap 64 (+ (* h 31) (logxor x (ash h -17)))))

(defun state-hash (cpu)
  (declare (type ppu cpu))
  (let ((h 0))
    (declare (type u64 h))
    (dotimes (i 32)
      (setq h (mix h (aref (ppu-gpr cpu) i)))
      (setq h (mix h (aref (ppu-fpr cpu) i))))
    (setq h (mix h (ppu-cr cpu)))
    (setq h (mix h (ppu-xer cpu)))
    (setq h (mix h (ppu-ctr cpu)))
    (mix h (ppu-lr cpu))))

(define-entry main "main" ()
  (let* ((rec (= (arg-char 1) 114))                                    ; "rec"
         (level (let ((c (arg-char 2))) (if (and (>= c 48) (<= c 50)) (- c 48) 0)))   ; "0" .. "2"
         (max (if (= level 0) 10000000 200000000))
         (total 0)
         (r 0))
    (declare (type u64 total))
    (setq rec:*rec-enabled* (if rec 1 0))
    (setq r (ldr-boot-arg *cpu* 0))
    (host-write-string "boot ") (host-write-dec r) (host-newline)
    (when (= r 0)
      (let ((t0 (isa.ppc::host-timebase)) (t1 0))
        (loop
          (setq total (+ total (sched-run *cpu* (- max total))))
          (unless (and (go-on-p *sched-stop* level) (< total max)) (return)))
        (setq t1 (isa.ppc::host-timebase))
        (let ((c (sched-current-cpu)))
          (host-write-string "ran ") (host-write-udec total)
          (host-write-string " instructions, stop ") (host-write-dec *sched-stop*)
          (host-write-string ", threads ") (host-write-udec *thr-created*)
          (host-write-string ", pc ") (host-write-hex (ppu-pc c) 8)
          (host-write-string " lr ") (host-write-hex (ppu-lr c) 8)
          (host-write-string " state ") (host-write-hex (state-hash c) 16)
          (host-newline))
        (host-write-string "time ") (host-write-udec (floor (* (- t1 t0) 1000) 79800000))
        (host-write-string " ms") (host-newline)
        (when rec
          (host-write-string "blocks ") (host-write-udec rec:*rec-blocks*)
          (host-write-string ", run ") (host-write-udec (rec:rec-entered))
          (host-write-string "; instructions native ") (host-write-udec rec:*rec-native*)
          (host-write-string ", interpreted ") (host-write-udec rec:*rec-fallback*)
          (host-newline))))))
