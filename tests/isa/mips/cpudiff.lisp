;; The R3000A (MIPS I, the load delay, coprocessor 0's exception entry, the
;; GTE's moves and commands) against an independent interpreter, xps1emu's
;; cpu.c: the random programs cpudiff.c generated and ran (loaded before
;; this file as cpucases.lisp) run by r3000a-sys-step for the same number of
;; steps, and the results compared (mips_cpudiff: ctil --eval with run.lisp
;; calling main; lower_mips_cpudiff: the same as C).
;;
;; A case is +cpu-words+ words: the inputs (0-31 the registers, 32 hi, 33
;; lo, 34-97 the code at 10000h, 98-161 the data at 20000h, 162-225 the GTE
;; registers, written IRGB first) and psxe's results (226-257 the registers
;; with the load in flight applied, 258 hi, 259 lo, 260 pc, 261 SR, 262
;; Cause.ExcCode, 263 EPC, 264-327 the data, 328-391 the GTE registers).
(in-package :isa.mips)

(defvar *ccpu* (make-mips))
(declaim (type mips *ccpu*))

(defvar *cshown* 0)
(declaim (type (unsigned-byte 32) *cshown*))

(defun cpudiff-check (c what got want)
  "1 if GOT is not the reference's WANT (the first 30 printed), else 0"
  (declare (type (unsigned-byte 32) c got want))
  (if (= got want)
      0
      (progn
        (when (< *cshown* 30)
          (setq *cshown* (+ *cshown* 1))
          (cpudiff-show c what got want))
        1)))

(defun cpudiff-show (c what got want)
  (declare (type (unsigned-byte 32) c got want))
  (host-write-string "case ")
  (host-write-dec c)
  (host-write-string " ")
  (host-write-string what)
  (host-write-string ": ")
  (host-write-hex got 8)
  (host-write-string ", the reference ")
  (host-write-hex want 8)
  (host-newline))

(define-entry main "main" ()
  (let ((cpu *ccpu*) (bad 0) (excs 0))
    (dotimes (c +cpu-ncases+)
      (let ((b (* c +cpu-words+)) (diff 0))
        (dotimes (r 32)
          (setf (aref (mips-gpr cpu) r) (aref *cpu-cases* (+ b r))
                (aref (mips-cop0 cpu) r) 0
                (aref (mips-cop2d cpu) r) 0
                (aref (mips-cop2c cpu) r) 0))
        (setf (mips-hi cpu) (aref *cpu-cases* (+ b 32))
              (mips-lo cpu) (aref *cpu-cases* (+ b 33))
              (aref (mips-cop0 cpu) 12) #x40000000)
        (dotimes (i 64)
          (mips-store 32 (+ #x10000 (* 4 i)) (aref *cpu-cases* (+ b 34 i)))
          (mips-store 32 (+ #x20000 (* 4 i)) (aref *cpu-cases* (+ b 98 i))))
        (gte-write cpu 28 (aref *cpu-cases* (+ b 162 28)))
        (dotimes (r 64)
          (unless (= r 28)
            (gte-write cpu r (aref *cpu-cases* (+ b 162 r)))))
        (mips-reset cpu #x10000)
        (dotimes (s +cpu-steps+)
          (r3000a-sys-step cpu))
        ;; the load in flight applied, as the reference's registers are
        (unless (= (mips-ldr cpu) 0)
          (setf (aref (mips-gpr cpu) (mips-ldr cpu)) (mips-ldv cpu) (mips-ldr cpu) 0))
        (unless (= (aref (mips-cop0 cpu) 14) 0) (setq excs (+ excs 1)))
        (dotimes (r 32)
          (setq diff (logior diff (cpudiff-check c "a register" (aref (mips-gpr cpu) r) (aref *cpu-cases* (+ b 226 r))))))
        (setq diff (logior diff (cpudiff-check c "hi" (mips-hi cpu) (aref *cpu-cases* (+ b 258)))
                           (cpudiff-check c "lo" (mips-lo cpu) (aref *cpu-cases* (+ b 259)))
                           (cpudiff-check c "pc" (mips-pc cpu) (aref *cpu-cases* (+ b 260)))
                           (cpudiff-check c "SR" (aref (mips-cop0 cpu) 12) (aref *cpu-cases* (+ b 261)))
                           (cpudiff-check c "Cause.ExcCode" (logand (aref (mips-cop0 cpu) 13) #x7C)
                                          (aref *cpu-cases* (+ b 262)))
                           (cpudiff-check c "EPC" (aref (mips-cop0 cpu) 14) (aref *cpu-cases* (+ b 263)))))
        (dotimes (i 64)
          (setq diff (logior diff (cpudiff-check c "a data word" (mips-load 32 (+ #x20000 (* 4 i)))
                                                 (aref *cpu-cases* (+ b 264 i))))))
        (dotimes (r 64)
          (setq diff (logior diff (cpudiff-check c "a GTE register" (gte-read cpu r) (aref *cpu-cases* (+ b 328 r))))))
        (setq bad (+ bad diff))))
    (host-write-dec +cpu-ncases+)
    (host-write-string " programs of ")
    (host-write-dec +cpu-steps+)
    (host-write-string " steps (")
    (host-write-dec excs)
    (host-write-string " took an exception), ")
    (host-write-dec bad)
    (host-write-string " differ")
    (host-newline)))

#-ctil (main)
