;; AArch32 as a guest: a program that llvm-mc assembled and ld.lld linked
;; at 0x10000 (LLVM 23.1.5), run by the interpreter (arm-run) from A32. The
;; same file is evaluated (a32_prog: ctil --eval, with run.lisp calling
;; main) and lowered to C (lower_a32): both must print the same. Its
;; halfwords are in memory order.
(in-package :isa.a32)

(defconstant +org+ #x10000)
(defparameter *prog*
  (coerce
   (list #x0000 #xE3A0   ;   0: mov r0, #0
         #x100A #xE3A0   ;   4: mov r1, #10
         #x0001 #xE080   ;   8: add r0, r0, r1
         #x1001 #xE251   ;   C: subs r1, r1, #1
         #xFFFC #x1AFF   ;  10: bne 0x10008 <start+0x8>
         #x0009 #xEB00   ;  14: bl 0x10040 <.Ltmp1>
         #x4000 #xE302   ;  18: movw r4, #0x2000
         #x4001 #xE340   ;  1C: movt r4, #0x1
         #x0005 #xE884   ;  20: stm r4, {r0, r2}
         #x0060 #xE894   ;  24: ldm r4, {r5, r6}
         #x7695 #xE0C8   ;  28: smull r7, r8, r5, r6
         #x9000 #xE3E0   ;  2C: mvn r9, #0
         #xA999 #xE08B   ;  30: umull r10, r11, r9, r9
         #xF119 #xE71C   ;  34: sdiv r12, r9, r1
         #x3019 #xE6E8   ;  38: usat r3, #0x8, r9
         #x0002 #xEA00   ;  3C: b 0x1004c <done>
         #x4010 #xE92D   ;  40: push {r4, lr}
         #x2080 #xE080   ;  44: add r2, r0, r0, lsl #1
         #x8010 #xE8BD)  ;  48: pop {r4, pc}
   'vector))
(declaim (type (simple-array (unsigned-byte 16) (38)) *prog*))
(defvar *cpu* (make-arm))
(declaim (type arm *cpu*))

(defun show (r)
  (declare (type (unsigned-byte 8) r))
  (host-write-string "r")
  (host-write-dec r)
  (host-write-string " ")
  (host-write-hex (aref (arm-r *cpu*) r) 8)
  (host-newline))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (dotimes (i (length *prog*))
      (with-isa (a32) (set-mem 16 (+ +org+ (* 2 i)) (aref *prog* i))))
    (dotimes (r 15)
      (setf (aref (arm-r cpu) r) (wrap 32 (* (+ r 1) #x01010101))))
    (setf (aref (arm-r cpu) 13) #x18000)
    (setf (arm-pc cpu) +org+)
    (let ((n (arm-run cpu (+ +org+ (* 2 (length *prog*))) 200)))
      (host-write-string "ran ")
      (host-write-dec n)
      (host-write-string " exc ")
      (host-write-dec (arm-exc cpu))
      (host-write-string " cpsr ")
      (host-write-hex (arm-cpsr cpu) 8)
      (host-newline))
    (dotimes (r 15) (show r))))

#-ctil (main)
