;; the time of the files the guest changes, on the deterministic scheduler
;; (src/sys/ps3/lv2/fsdir.lisp, fs_clock): the guest's date, from 2026-01-01
;; 00:00:00 UTC and the virtual clock, so the same in every run. The program
;; writes a file, sleeps 2 s (sys_timer_usleep), and makes a directory (after
;; removing it, as a run before may have left it); the host then reads both
;; times (host-fs-mtime).
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *ft-asm*
    `(main-f
      (lis 30 4)
      (addi 3 30 #x200) (li 4 #o1101) (addi 5 30 #x300) (li 6 #o666) (li 7 0) (li 8 0) ,@(syscall 801)
      (lwz 3 #x300 30) (addi 4 30 #x400) (li 5 8) (addi 6 30 #x308) ,@(syscall 803)
      (lwz 3 #x300 30) ,@(syscall 804)
      (lis 3 #x1E) (ori 3 3 #x8480) ,@(syscall 141)
      (addi 3 30 #x240) ,@(syscall 813)
      (addi 3 30 #x240) (li 4 #o777) ,@(syscall 811)
      (li 3 0) ,@(syscall 41))))

(defconstant ft-org #x30000)

(defmacro define-ft-program (name)
  `(define-words ,name ,(ppu-assemble *ft-asm* ft-org)))

(define-ft-program *ft-prog*)

(defmacro ft-label (label) (asm-label *ft-asm* label ft-org))

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defmacro ft-put-string (ea s)
  "the bytes of the literal S and a 0 at guest EA -> its length"
  `(progn ,@(loop for i from 0 below (length s) collect `(mem-write 8 (+ ,ea ,i) ,(char-code (char s i))))
          (mem-write 8 (+ ,ea ,(length s)) 0)
          ,(length s)))

(define-entry main "main" ()
  (sched-program *cpu* (ft-label main-f))
  (dotimes (i (length *ft-prog*))
    (mem-write 32 (+ ft-org (* 4 i)) (aref *ft-prog* i)))
  (let ((nf (ft-put-string (+ prog-data #x200) "/dev_hdd0/fstime.bin"))
        (nd (ft-put-string (+ prog-data #x240) "/dev_hdd0/fstimedir")))
    (declare (type (unsigned-byte 32) nf nd))
    (sched-run *cpu* 100000000)
    (let ((tf (host-fs-mtime (+ prog-data #x200) nf)) (td (host-fs-mtime (+ prog-data #x240) nd)))
      (declare (type (signed-byte 64) tf td))
      (host-write-string "the file's time ") (host-write-dec tf) (host-newline)
      (host-write-string "the directory's, 2 s later ") (host-write-dec td)
      (host-write-string ", after the file's by ") (host-write-dec (- td tf)) (host-write-string " s")
      (host-newline))))

#-ctil (main)
