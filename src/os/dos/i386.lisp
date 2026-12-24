;;;; i386.lisp - DOS on IA-32 in real-address mode (isa.i386 with its system level).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The vectors of DOS point into the trap segment. A CPU that gets there, by INT or by a far call or jump of a
;;;; program that took the vector over, is served: its registers go to DOS-INT and come back. The board's memory map
;;;; gives DOS's megabyte as core's MEM.

(in-package :os.dos)

(defconstant +trap-seg+ #xF100)         ; in the ROM's space, above every program

;; isa.i386's registers in the order of DOS's: AX BX CX DX SI DI BP, and ES CS SS DS
(defun i386-gpr-of (r)
  (declare (type u8 r))
  (case r (0 0) (1 3) (2 1) (3 2) (4 6) (5 7) (t 5)))

(defun set-gpr16 (cpu n v)
  (declare (type isa.i386:i386 cpu) (type u8 n) (type u16 v))
  (setf (aref (isa.i386:i386-gprs cpu) n)
        (logior (logand (aref (isa.i386:i386-gprs cpu) n) #xFFFF0000) v))
  nil)

(defun i386-to-dos (cpu)
  (declare (type isa.i386:i386 cpu))
  (dotimes (r 7)
    (dos-set-reg r (logand (aref (isa.i386:i386-gprs cpu) (i386-gpr-of r)) #xFFFF)))
  (dos-set-reg +es+ (aref (isa.i386:i386-sel cpu) 0))
  (dos-set-reg +cs+ (aref (isa.i386:i386-sel cpu) 1))
  (dos-set-reg +ss+ (aref (isa.i386:i386-sel cpu) 2))
  (dos-set-reg +ds+ (aref (isa.i386:i386-sel cpu) 3))
  (dos-set-reg +sp+ (aref (isa.i386:i386-gprs cpu) 4))
  (dos-set-reg +ip+ (isa.i386:i386-eip cpu))
  nil)

;; segment register N (ES CS SS DS) in real-address mode: the base is the selector times 16
(defun i386-real-seg (cpu n sel)
  (declare (type isa.i386:i386 cpu) (type u8 n) (type u16 sel))
  (setf (aref (isa.i386:i386-sel cpu) n) sel
        (aref (isa.i386:i386-sbase cpu) n) (ash sel 4))
  nil)

(defun i386-far-go (cpu cs ip)
  (declare (type isa.i386:i386 cpu) (type u16 cs ip))
  (i386-real-seg cpu 1 cs)
  (setf (isa.i386:i386-eip cpu) ip
        (isa.i386:i386-neip cpu) ip)
  nil)

(defun i386-from-dos (cpu)
  (declare (type isa.i386:i386 cpu))
  (dotimes (r 7) (set-gpr16 cpu (i386-gpr-of r) (dos-reg r)))
  (set-gpr16 cpu 4 (dos-reg +sp+))
  (i386-real-seg cpu 0 (dos-reg +es+))
  (i386-real-seg cpu 2 (dos-reg +ss+))
  (i386-real-seg cpu 3 (dos-reg +ds+))
  (i386-far-go cpu (dos-reg +cs+) (dos-reg +ip+))
  (setf (isa.i386:i386-eflags cpu)
        (logior (logand (isa.i386:i386-eflags cpu) #xFFFF0000) (logand (dos-reg +flags+) #x0FD5) 2))
  ;; DOS wrote the program's memory past the CPU's accesses
  (isa.i386:i386-cache-flush)
  nil)

(defun dos-i386-int (cpu vec)
  "serve the CPU that reached vector VEC's trap -> 0 it runs on, 1 the first program ended, 2 it waits for input"
  (declare (type isa.i386:i386 cpu) (type u32 vec))
  (i386-to-dos cpu)
  (let ((sp (dos-lin (dos-reg +ss+) (dos-reg +sp+))))
    (declare (type u32 sp))
    (dos-set-reg +flags+ (dos-peek16 (+ sp 4)))
    (case (dos-int vec)
      (0 ;; IRET, with the flags as DOS left them
       (dos-set-reg +ip+ (dos-peek16 sp))
       (dos-set-reg +cs+ (dos-peek16 (+ sp 2)))
       (dos-set-reg +sp+ (+ (dos-reg +sp+) 6))
       (i386-from-dos cpu)
       0)
      (1 (i386-from-dos cpu) 0)
      (2 1)
      (t 2))))

(defun dos-i386-step (cpu)
  "one instruction or one call of DOS -> 0 it runs, 1 the first program ended, 2 it waits for input, 3 the CPU
   stopped (a fault, or HLT)"
  (declare (type isa.i386:i386 cpu))
  (let ((at (- (+ (aref (isa.i386:i386-sbase cpu) 1) (isa.i386:i386-eip cpu)) (ash +trap-seg+ 4))))
    (declare (type s64 at))
    (cond ((and (>= at 0) (< at +dos-trap-bytes+)) (dos-i386-int cpu (wrap 32 at)))
          ((/= (isa.i386:i386-halted cpu) 0) 3)
          (t (let ((st (isa.i386:i386-step cpu)))
               (if (or (= st isa.i386:+i386-ok+) (= st isa.i386:+i386-delivered+)) 0 3))))))

(defun dos-i386-boot (cpu first top)
  "CPU reset to real-address mode, and DOS over the segments from FIRST to TOP"
  (declare (type isa.i386:i386 cpu) (type u16 first top))
  (isa.i386:i386-reset cpu)
  (dos-boot first top +trap-seg+))

(defun dos-i386-load (cpu path env tail-seg tail-off)
  "the first program (DOS-EXEC-ROOT) loaded and CPU at its start -> 0, or DOS's error"
  (declare (type isa.i386:i386 cpu) (type u32 path) (type u16 env tail-seg tail-off))
  (if (= (dos-exec-root path env tail-seg tail-off) +dos-go+)
      (progn (i386-from-dos cpu) 0)
      (dos-reg +ax+)))
