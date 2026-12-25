;;;; sys.lisp - Intel iAPX 432 system-mode tests: OTD/OT, refinement rights, Port/Carrier bounds, cycle guard & IPC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.i432)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun w32 (a v) (with-isa (i432) (set-mem 32 a v)))
(defun r32 (a) (with-isa (i432) (mem 32 a)))

(defun run-tests ()
  (let ((cpu (make-gdp)))
    ;; OTD at #x1000 with 4 entries; OT[0] at #x2000 (256 bytes = 16 object descriptors)
    (i432-write-storage-desc #x1000 +stype-ot+ #x2000 256 0 0)
    ;; Seg 1: Parent storage object (#x3000, dlen=64, abase=#x3100, alen=32)
    (i432-write-storage-desc (+ #x2000 (* 1 16)) +stype-generic+ #x3000 64 #x3100 32)
    ;; Seg 2: Refinement descriptor whose parent AD only grants READ (no +ad-write+!)
    (let ((parent-ro (i432-make-ad 0 1 (logior +ad-valid+ +ad-read+))))
      (i432-write-refinement-desc (+ #x2000 (* 2 16)) +stype-generic+ parent-ro 8 16 0 0))
    ;; Seg 3: Undersized Port descriptor (dlen=8 < 24, alen=16 < 128)
    (i432-write-storage-desc (+ #x2000 (* 3 16)) +stype-port+ #x4000 8 #x4100 16)
    ;; Seg 4 & 5: Valid Ports P1 (#x5000/#x5100) and P2 (#x5200/#x5300) for 2-port cycle test
    (i432-write-storage-desc (+ #x2000 (* 4 16)) +stype-port+ #x5000 32 #x5100 128)
    (i432-write-storage-desc (+ #x2000 (* 5 16)) +stype-port+ #x5200 32 #x5300 128)
    ;; Seg 6 & 7: Carriers C1 (#x5400/#x5440) and C2 (#x5500/#x5540)
    (i432-write-storage-desc (+ #x2000 (* 6 16)) +stype-carrier+ #x5400 16 #x5440 16)
    (i432-write-storage-desc (+ #x2000 (* 7 16)) +stype-carrier+ #x5500 16 #x5540 16)
    ;; Seg 8: Processor object (#x6000, dlen=16, abase=#x6100, alen=16)
    (i432-write-storage-desc (+ #x2000 (* 8 16)) +stype-processor+ #x6000 16 #x6100 16)
    (w32 #x6004 3) ; Processor ID = 3

    (let ((proc-ad (i432-make-ad 0 8 (logior +ad-valid+ +ad-read+)))
          (ref-rw  (i432-make-ad 0 2 (logior +ad-valid+ +ad-read+ +ad-write+)))
          (bad-port (i432-make-ad 0 3 (logior +ad-valid+ +ad-read+ +ad-write+ +ad-tr-send+ +ad-tr-recv+)))
          (p1-ad   (i432-make-ad 0 4 (logior +ad-valid+ +ad-read+ +ad-write+ +ad-tr-send+ +ad-tr-recv+)))
          (p2-ad   (i432-make-ad 0 5 (logior +ad-valid+ +ad-read+ +ad-write+ +ad-tr-send+ +ad-tr-recv+)))
          (c1-ad   (i432-make-ad 0 6 (logior +ad-valid+ +ad-read+ +ad-write+)))
          (c2-ad   (i432-make-ad 0 7 (logior +ad-valid+ +ad-read+ +ad-write+))))
      (i432-reset-sys cpu #x1000 4 proc-ad)
      (chk "reset-proc-id" (gdp-proc-id cpu) 3)

      ;; 1. Refinement chaining rejects write privilege amplification when parent AD is read-only
      (chk "ref-read-ok" (i432-resolve-ad cpu ref-rw +ad-read+ #xFF) 1)
      (chk "ref-read-base" (gdp-res-dbase cpu) #x3008)
      (setf (gdp-exc cpu) +exc-none+)
      (chk "ref-write-denied" (i432-resolve-ad cpu ref-rw +ad-write+ #xFF) 0)
      (chk "ref-write-exc" (gdp-exc cpu) +exc-rights+)

      ;; 2. Undersized Port descriptor raises +exc-displacement+
      (setf (gdp-exc cpu) +exc-none+)
      (chk "small-port-send-fail" (i432-port-send cpu bad-port proc-ad) 0)
      (chk "small-port-exc" (gdp-exc cpu) +exc-displacement+)

      ;; 3. Normal Port send/receive FIFO
      (setf (gdp-exc cpu) +exc-none+)
      (w32 (+ #x5000 8) 4) ; mmax = 4
      (w32 (+ #x5200 8) 4)
      (chk "port-send-ok" (i432-port-send cpu p1-ad proc-ad) 1)
      (chk "port-recv-ok" (i432-port-receive cpu p1-ad 0) proc-ad)

      ;; 4. 2-port cycle (C1 waiting at P1 forwards to P2; C2 waiting at P2 forwards back to P1)
      ;;    Must terminate cleanly with bounded loop (no infinite recursion)!
      (w32 #x5440 proc-ad) (w32 (+ #x5440 8) p2-ad)
      (w32 #x5540 proc-ad) (w32 (+ #x5540 8) p1-ad)
      (dotimes (i 10)
        (i432-port-receive cpu p1-ad c1-ad)
        (i432-port-receive cpu p2-ad c2-ad))
      (setf (gdp-exc cpu) +exc-none+)
      (chk "port-cycle-bounded" (i432-port-send cpu p1-ad proc-ad) 0)
      (chk "port-cycle-exc" (gdp-exc cpu) +exc-port-fault+)

      ;; 5. IPC stop/wakeup queue
      (i432-ipc-send cpu +ipc-stop+ 0)
      (chk "ipc-stop-cmd" (i432-ipc-dispatch cpu) +ipc-stop+)
      (chk "ipc-halted" (gdp-halted cpu) 1)))
  (format t "i432_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "i432_sys failed")))

(run-tests)
