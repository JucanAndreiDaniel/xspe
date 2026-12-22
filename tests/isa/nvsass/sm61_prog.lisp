;;;; sm61_prog.lisp - what Pascal needs of SM53's warp and what SM61 adds to it, as one program on four lanes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SHFL between lanes, a 64-bit difference with and without a borrow, a predicate of three operands, and IDP. The
;;;; same file is evaluated (sm61_prog) and lowered to C (lower_sm61). It prints a line for each lane, and what
;;;; differs from the formulas below it.
(in-package :isa.nvsass)

(defconstant +org+ #x10000)
(defparameter *prog*
  (sm53-program
   '((s2r :rd 1 :sr 0)                                              ; the lane
     (mov32i :rd 2 :imm32 100)
     (iadd-r :rd 2 :ra 2 :rb 1)                                     ; r2 = 100 + lane
     (shfl :rd 3 :ra 2 :f30w2 3 :b28 1 :rb 1 :b29 1 :f34w13 #x1F :f48w3 0)  ; .BFLY 1: the neighbour's r2
     (shfl :rd 4 :ra 2 :f30w2 2 :b28 1 :rb 1 :b29 1 :f34w13 #x1F :f48w3 1)  ; .UP 1: the next lane's, or its own
     ;; 5:1 - 2:lane, a borrow from lane 2 on
     (mov32i :rd 5 :imm32 1)
     (mov32i :rd 6 :imm32 5)
     (mov32i :rd 7 :imm32 2)
     (iadd-r :rd 8 :ra 5 :rb 1 :avg 1 :cc 1)
     (iadd-r :rd 9 :ra 6 :rb 7 :avg 1 :x 1)
     ;; p2 = (lane < 2 or lane < 1) and lane < 3
     (isetp-i :pred-d 0 :pred-dn 7 :cmp 1 :ra 1 :imm 2 :pred-s 7)
     (isetp-i :pred-d 1 :pred-dn 7 :cmp 1 :ra 1 :imm 1 :pred-s 7)
     (isetp-i :pred-d 3 :pred-dn 7 :cmp 1 :ra 1 :imm 3 :pred-s 7)
     (psetp :pred-d 2 :pred-dn 7 :pred-a 1 :bop-ab 1 :pred-b 0 :bop 0 :pred-c 3)
     (sel-r :rd 10 :ra 5 :rb 255 :pred-s 2)
     ;; IDP of FF 02 80 01 and 03 7F 81 lane: .4A.S8.S8, .4A.U8.U8 and .2A.H1.S16.S8, plus 1000
     (mov32i :rd 11 :imm32 #xFF028001)
     (mov32i :rd 12 :imm32 #x037F8100)
     (iadd-r :rd 12 :ra 12 :rb 1)
     (mov32i :rd 13 :imm32 1000)
     (idp-r :rd 14 :ra 11 :rb 12 :rc 13 :a-signed 1 :b-signed 1)
     (idp-r :rd 15 :ra 11 :rb 12 :rc 13)
     (idp-r :rd 16 :ra 11 :rb 12 :rc 13 :a-signed 1 :b-signed 1 :mode-hi 1 :mode-lo 1)
     (exit))
   :code +org+ :sched t))
(declaim (type (simple-array (unsigned-byte 64) (32)) *prog*))
(defvar *warp* (make-sm53-warp))
(declaim (type sm53-warp *warp*))

(defun reg-of (lane r)
  (declare (type (unsigned-byte 8) lane r))
  (aref (sm53-r (aref (sm53-warp-lanes *warp*) lane)) r))

(defvar *wrong* 0)
(declaim (type (unsigned-byte 32) *wrong*))
(defun want (lane r v)
  (declare (type (unsigned-byte 8) lane r) (type (unsigned-byte 32) v))
  (host-write-string " r") (host-write-dec r) (host-write-string "=") (host-write-hex (reg-of lane r) 8)
  (unless (= (reg-of lane r) v)
    (incf *wrong*)
    (host-write-string "(want ") (host-write-hex v 8) (host-write-string ")"))
  nil)

(define-entry main "main" ()
  (let ((w *warp*))
    (dotimes (i (length *prog*))
      (with-isa (sm53) (set-mem 64 (+ +org+ (* 8 i)) (aref *prog* i))))
    (sm53-warp-start w #xF +org+ 0)
    (sm53-warp-run w 100)
    (host-write-string "exc ") (host-write-dec (sm53-warp-exc w)) (host-newline)
    (dotimes (lane 4)
      (host-write-string "lane ") (host-write-dec lane)
      (want lane 3 (+ 100 (logxor lane 1)))
      (want lane 4 (+ 100 (if (< lane 3) (+ lane 1) lane)))
      (want lane 8 (wrap 32 (- 1 lane)))
      (want lane 9 (if (< lane 2) 3 2))
      (want lane 10 (if (< lane 2) 1 0))
      ;; bytes 01 80 02 FF by lane 81 7F 03: 1 lane + -128 -127 + 2 127 + -1 3; unsigned 128 129 + 254 + 255 3
      (want lane 14 (+ 1000 lane 16256 254 -3))
      (want lane 15 (+ 1000 lane 16512 254 765))
      ;; halves 8001 and FF02 (-32767, -254) by 7F and 03
      (want lane 16 (wrap 32 (+ 1000 (* -32767 127) (* -254 3))))
      (host-newline))
    (host-write-string (if (= *wrong* 0) "sm61_prog: PASS" "sm61_prog: FAIL"))
    (host-newline)))

#-ctil (main)
