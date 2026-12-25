;;;; sys.lisp - CDC Cyber 200 / Model 205 system-mode tests: APT/Space Table, Lock[11:4], vec-max-len & Exchange.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cy200)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun w64 (pa v) (with-isa (cy200) (set-mem 64 pa v)))
(defun r64 (pa) (with-isa (cy200) (mem 64 pa)))

(defun run-tests ()
  (let ((cpu (make-cy200)))
    (cy200-reset-sys cpu #x8000)
    ;; Set Job mode (mon=0) with MMU enabled, ASID=#x0025
    (setf (cy200-mon cpu) 0
          (cy200-mmu-en cpu) 1
          (cy200-ptb cpu) #x00010000
          (cy200-ptl cpu) 16
          (cy200-asid cpu) #x0025)
    ;; Space Table entry 0: VA #x00002000 -> PA #x00020000, Lock=#x25 (matches ASID low byte), RWX
    (w64 #x00010000 (cy200-make-apt-va 1 0 #x0025 #x00002000))
    (w64 #x00010008 (cy200-make-apt-pa #x00020000 #x25 1 1 1))
    ;; Space Table entry 1: VA #x00003000 -> PA #x00021000, Lock=#x99 (MISMATCHES ASID low byte #x25!)
    (w64 #x00010010 (cy200-make-apt-va 1 0 #x0025 #x00003000))
    (w64 #x00010018 (cy200-make-apt-pa #x00021000 #x99 1 1 1))

    ;; 1. Translated read/write with matching Lock=#x25
    (w64 #x00020000 #x1122334455667788)
    (chk "apt-read64" (cy200-sys-read64 cpu #x00002000) #x1122334455667788)
    (cy200-sys-write64 cpu #x00002008 #x99AABBCCDDEEFF00)
    (chk "apt-write64" (r64 #x00020008) #x99AABBCCDDEEFF00)

    ;; 2. Lock[11:4] mismatch raises +exc-prot-fault+
    (setf (cy200-exc cpu) +exc-none+)
    (cy200-sys-read64 cpu #x00003000)
    (chk "lock-mismatch-fault" (cy200-exc cpu) +exc-prot-fault+)

    ;; 3. Non-zero cy200-exc blocks subsequent sys-write64 (no corruption past fault)
    (cy200-sys-write64 cpu #x00002008 #x0000000000000000)
    (chk "fault-blocks-write" (r64 #x00020008) #x99AABBCCDDEEFF00)

    ;; 4. vec-max-len enforcement raises +exc-vec-bound+ when descriptor length exceeds cap
    (setf (cy200-exc cpu) +exc-none+
          (cy200-vec-max-len cpu) 4
          (aref (cy200-r cpu) 1) (cy200-make-desc 8 (* #x2000 8))
          (aref (cy200-r cpu) 2) (cy200-make-desc 8 (* #x2000 8))
          (aref (cy200-r cpu) 3) (cy200-make-desc 8 (* #x2000 8)))
    (cy200-vec-binop cpu 0 0 0 1 0 2 0 3)
    (chk "vec-max-len-fault" (cy200-exc cpu) +exc-vec-bound+)

    ;; 5. Invisible Exchange swaps R1 and toggles Monitor mode
    (setf (cy200-exc cpu) +exc-none+
          (aref (cy200-r cpu) 1) #x12345678)
    (w64 (+ #x00030000 (* 1 8)) #x87654321)
    (cy200-exchange cpu #x00030000 1)
    (chk "exchange-r1-in" (aref (cy200-r cpu) 1) #x87654321)
    (chk "exchange-r1-out" (r64 (+ #x00030000 (* 1 8))) #x12345678)
    (chk "exchange-mon" (cy200-mon cpu) 1))
  (format t "cy200_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cy200_sys failed")))

(run-tests)
