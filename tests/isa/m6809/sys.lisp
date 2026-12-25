;;;; sys.lisp - MC6809/HD6309 system-mode native stack frame, FIRQ FM, DIVD/DIV0, BITMD, and Page 2/3 illegal trap tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.m6809)

(defparameter *fails* 0)

(defun chk (what got want)
  (unless (eql got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got #x~X want #x~X~%" what got want)))

(defun put-bytes (addr bytes)
  (let ((a addr))
    (dolist (b bytes)
      (mem-write 8 a b)
      (setq a (logand (+ a 1) #xFFFF)))))

(defun set-vec (vec addr)
  (mem-write 8 vec (ash addr -8))
  (mem-write 8 (+ vec 1) (logand addr #xFF)))

(let ((cpu (make-m6809)))
  (dotimes (i #x1000) (mem-write 8 i 0))
  (set-vec +vec-reset+ #x0400)
  (set-vec +vec-firq+  #x0600)
  (set-vec +vec-trap+  #x0700)

  ;; 1. HD6309 LDMD #$03 (NM=1, FM=1) -> FIRQ pushes full 14-byte native frame (with E/F) and sets CC.E=1
  (put-bytes #x0400 '(#x10 #xCE #x03 #x00  ; LDS #$0300
                     #x11 #x3D #x03       ; LDMD #$03 (NM=1, FM=1)
                     #x1C #xAF            ; ANDCC #$AF (clear I & F)
                     #x12))               ; NOP
  (m6809-reset-sys cpu)
  (setf (m6809-e cpu) #x55 (m6809-f cpu) #xAA)
  (m6809-step cpu) ; LDS
  (m6809-step cpu) ; LDMD #$03
  (chk "ldmd-nm-fm" (logand (m6809-md cpu) #x03) #x03)
  (m6809-step cpu) ; ANDCC
  (m6809-raise-firq cpu)
  (m6809-step cpu) ; FIRQ taken with MD.FM=1 & MD.NM=1 -> 14-byte frame!
  (chk "firq-fm-pc" (m6809-pc cpu) #x0600)
  (chk "firq-native-frame-14" (- #x0300 (m6809-s cpu)) 14)
  (chk "firq-fm-pushed-e-flag" (logand (m6809-rd8 (m6809-s cpu)) +cc-e+) +cc-e+)
  (chk "firq-native-saved-e" (m6809-rd8 (+ (m6809-s cpu) 3)) #x55)
  (chk "firq-native-saved-f" (m6809-rd8 (+ (m6809-s cpu) 4)) #xAA)
  (m6809-clear-firq cpu)

  ;; 2. HD6309 DIVD #$00 traps to #xFFF0 with MD.DZ set; BITMD #$80 detects Z=0 and clears MD.DZ
  (m6809-reset-sys cpu)
  (setf (m6809-s cpu) #x0300 (m6809-pc cpu) #x0450 (m6809-a cpu) #x00 (m6809-b cpu) #x10)
  (put-bytes #x0450 '(#x11 #x8D #x00))    ; DIVD #$00
  (put-bytes #x0700 '(#x11 #x3C #x80))    ; BITMD #$80
  (m6809-step cpu)
  (chk "div0-trap-pc" (m6809-pc cpu) #x0700)
  (chk "div0-md-dz-set" (logand (m6809-md cpu) +md-dz+) +md-dz+)
  (m6809-step cpu) ; BITMD #$80 -> Z=0 (was set), clears MD.DZ
  (chk "bitmd-dz-z0" (logand (m6809-cc cpu) +cc-z+) 0)
  (chk "bitmd-dz-cleared" (logand (m6809-md cpu) +md-dz+) 0)

  ;; 3. Illegal Page-2 (#x10 #x00) and Page-3 (#x11 #x00) opcodes push prefix PC (PC - 2), not PC (#36 regression)
  (m6809-reset-sys cpu)
  (setf (m6809-s cpu) #x0300 (m6809-pc cpu) #x0500)
  (put-bytes #x0500 '(#x10 #x00))         ; illegal Page-2 opcode at #x0500
  (m6809-step cpu)
  (chk "page2-il-trap-pc" (m6809-pc cpu) #x0700)
  (chk "page2-il-md-set" (logand (m6809-md cpu) +md-il+) +md-il+)
  ;; 12-byte MC6809 frame: stacked PC is at S+10..S+11 (#x02FE..#x02FF)
  (chk "page2-il-stacked-pc" (m6809-rd16 (+ (m6809-s cpu) 10)) #x0500)

  (m6809-reset-sys cpu)
  (setf (m6809-s cpu) #x0300 (m6809-pc cpu) #x0520)
  (put-bytes #x0520 '(#x11 #x00))         ; illegal Page-3 opcode at #x0520
  (m6809-step cpu)
  (chk "page3-il-trap-pc" (m6809-pc cpu) #x0700)
  (chk "page3-il-md-set" (logand (m6809-md cpu) +md-il+) +md-il+)
  (chk "page3-il-stacked-pc" (m6809-rd16 (+ (m6809-s cpu) 10)) #x0520))

(format t "m6809_sys: ~D failures~%" *fails*)
(when (/= *fails* 0) (error "m6809_sys failed"))
