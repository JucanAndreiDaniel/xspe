;;;; sys.lisp - UNIVAC 1219 system-mode tests: Worker protection, fault abort, IJPEI order, NDRO, ESI/ESA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.u1219)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun run-tests ()
  (let ((cpu (make-u1219)))
    (u1219-reset-sys cpu #o1000)
    ;; Configure Worker protection: logical [#o1000..#o1777] relocated by +#o2000 -> PA [#o3000..#o3777], NDRO protected
    (u1219-set-prot cpu 1 #o1000 #o1777 #o2000 1)

    ;; 1. NDRO write protection (00500..00537) raises +fault-ndro+ and leaves word intact
    (u1219-set-word cpu #o500 #o123456)
    (u1219-sys-write cpu #o500 #o777777)
    (chk "ndro-fault-cause" (u1219-fault-cause cpu) +fault-ndro+)
    (chk "ndro-intact" (u1219-word cpu #o500) #o123456)

    ;; 2. Mid-instruction protection fault must NOT escalate Worker to Executive before u1219-int-take,
    ;;    and must abort the faulting instruction before it can touch Executive memory!
    (u1219-reset-sys cpu #o1000)
    (u1219-set-prot cpu 1 #o1000 #o1777 #o2000 1)
    ;; Put sentinel in Executive address #o400 and Worker relocated data #o3100 (logical #o1100)
    (u1219-set-word cpu #o400 #o555555)
    (u1219-set-word cpu #o3100 #o111111)
    ;; Worker program at logical #o1000 (PA #o3000): ENTAL #o400 (out-of-bounds read -> +int-prot+)
    (multiple-value-bind (img labels) (u1219-assemble '((ental #o400)) #o3000)
      (declare (ignore labels))
      (u1219-load cpu img))
    ;; Place Executive fault handler vector at #o60 (u1219 fault interrupt entry)
    (u1219-enter-worker cpu #o1000)
    (setf (u1219-al cpu) #o222222)
    ;; Direct call to u1219-sys-read out of bounds must leave exec-mode = 1 (Worker) and assert +int-prot+
    (u1219-sys-read cpu #o400)
    (chk "fault-keeps-worker-mode" (u1219-exec-mode cpu) 1)
    (chk "fault-cause-prot" (u1219-fault-cause cpu) +fault-prot+)
    (chk "fault-int-prot-set" (if (/= (logand (u1219-intp cpu) +int-prot+) 0) 1 0) 1)
    ;; A subsequent u1219-sys-write while +int-prot+ is pending must be dropped (not write #o400!)
    (u1219-sys-write cpu #o400 #o666666)
    (chk "fault-subsequent-write-blocked" (u1219-word cpu #o400) #o555555)

    ;; 3. IJPEI with ret-worker armed reads Executive jump cell BEFORE switching to Worker mode
    (u1219-reset-sys cpu #o600)
    (u1219-set-prot cpu 1 #o1000 #o1777 #o2000 1)
    ;; Executive jump cell at #o450 (outside Worker bounds!) holds Worker target #o1234
    (u1219-set-word cpu #o450 #o1234)
    ;; Assemble IJPEI #o450 at Executive #o600
    (multiple-value-bind (img labels) (u1219-assemble '((ijpei #o450)) #o600)
      (declare (ignore labels))
      (u1219-load cpu img))
    (u1219-arm-worker-return cpu)
    (u1219-step cpu)
    (chk "ijpei-worker-mode" (u1219-exec-mode cpu) 1)
    (chk "ijpei-pc-target" (u1219-pc cpu) #o1234)
    (chk "ijpei-no-prot-fault" (logand (u1219-intp cpu) +int-prot+) 0)

    ;; 4. ESI / ESA channel transfers
    (u1219-set-chan-mode cpu 2 (logior +chm-esi+ +chm-esa+))
    (u1219-esa-transfer cpu 2 #o700 2 #o314152)
    (chk "esa-roundtrip" (u1219-esa-transfer cpu 2 #o700 0 0) #o314152)
    ;; ESI control words at #o710 (TAC=#o720) and #o711 (CUR=#o720 with monitor bit 16 set)
    (u1219-set-word cpu #o710 #o720)
    (u1219-set-word cpu #o711 (logior #o200000 #o720))
    (u1219-esi-transfer cpu 2 #o710 2 #o271625)
    (chk "esi-stored-word" (u1219-word cpu #o720) #o271625)
    (chk "esi-imp-bit" (logand (u1219-imp cpu) (ash 1 2)) (ash 1 2)))
  (format t "u1219_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "u1219_sys failed")))

(run-tests)
