;;;; sys.lisp - CDC 60-bit CP system-mode tests: Exchange Package, error-exit P preservation, refused XJ, ECS & PP reqs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cdc60)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun put-pkg (base p ra fl ma x0)
  (dotimes (i 16) (mem-write 64 (* 8 (+ base i)) 0 :be))
  (mem-write 64 (* 8 (+ base 0)) (ash (wrap 18 p) 36) :be)
  (mem-write 64 (* 8 (+ base 1)) (ash (wrap 21 ra) 36) :be)
  (mem-write 64 (* 8 (+ base 2)) (ash (wrap 21 fl) 36) :be)
  (mem-write 64 (* 8 (+ base 6)) (ash (wrap 18 ma) 36) :be)
  (mem-write 64 (* 8 (+ base 8)) (wrap 60 x0) :be))

(defun run-tests ()
  (let ((cpu (make-cdc60)))
    ;; Reset Cyber 175 in Job mode (MF=0): P=#o10, RA=#o1000, FL=#o400, MA=#o200
    (cdc60-reset-sys cpu #o10 #o1000 #o400 #o200 0)
    ;; Set up Monitor Exchange Package at #o200: P=#o50, RA=0, FL=#o2000, X0=#o777
    (put-pkg #o200 #o50 0 #o2000 #o200 #o777)

    ;; 1. Job-mode error exit (PS 00 on Cyber 175 at P=#o10) traps to Monitor and saves P+1 (#o11, NOT 0!)
    (mem-write 64 (* 8 #o1010) 0 :be) ; 00 = PS (error-exit in Job mode on Cyber 175)
    (cyber175-step-sys cpu)
    (chk "errexit-mon-flag" (cdc60-mf cpu) 1)
    (chk "errexit-mon-pc" (ash (cdc60-pc cpu) -2) #o50)
    (chk "errexit-saved-p" (ldb (byte 18 36) (mem-read 64 (* 8 #o200) :be)) #o11)

    ;; 2. Refused XJ (cej-en = 0 in Job mode at P=#o20) records P+1 (#o21, NOT P+2!) in RA+0 and Monitor pkg
    (cdc60-reset-sys cpu #o20 #o1000 #o400 #o200 0)
    (setf (cdc60-cej-en cpu) 0)
    (put-pkg #o200 #o60 0 #o2000 #o200 #o555)
    ;; 01300 000000 in upper 30 bits = XJ 0
    (mem-write 64 (* 8 #o1020) (ash #o0130000000 30) :be)
    (cyber175-step-sys cpu)
    (chk "refused-xj-ra0-p" (ldb (byte 18 30) (mem-read 64 (* 8 #o1000) :be)) #o21)
    (chk "refused-xj-pkg-p" (ldb (byte 18 36) (mem-read 64 (* 8 #o200) :be)) #o21)

    ;; 3. ECS block transfer + cmwords=0 guard (no divide-by-zero!)
    (cdc60-reset-sys cpu #o10 #o1000 #o400 #o200 1)
    (setf (cdc60-rae cpu) 0 (cdc60-fle cpu) #o100)
    (mem-write 64 (* 8 #o1020) #o1234567012345 :be)
    (chk "ecs-wl-ok" (cdc60-sys-ecs-block cpu 1 #o20 0 1 18) 1)
    (chk "ecs-word-rd" (cdc60-sys-ecs-word cpu 0 0 0) #o1234567012345)
    (setf (cdc60-cmwords cpu) 0)
    (chk "ecs-cmwords0-guard" (cdc60-sys-ecs-block cpu 0 #o20 0 1 18) 0)

    ;; 4. PP exchange request (MXN) ignored in Monitor mode (MF=1), delivered in Job mode (MF=0)
    (setf (cdc60-cmwords cpu) #o1000000)
    (put-pkg #o300 #o77 0 #o2000 #o200 #o321)
    (cdc60-pp-request cpu +pp-xj-mxn+ #o300)
    (chk "pp-mxn-deferred-in-mon" (cdc60-service-pp cpu) 0)
    (setf (cdc60-mf cpu) 0)
    (chk "pp-mxn-taken-in-job" (cdc60-service-pp cpu) 1)
    (chk "pp-mxn-pc" (ash (cdc60-pc cpu) -2) #o77))
  (format t "cdc60_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cdc60_sys failed")))

(run-tests)
