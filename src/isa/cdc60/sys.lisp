;;;; sys.lisp - CDC 6600 / 7600 / Cyber 170 system mode: Exchange Package swap, CEJ/MEJ, PP exchange interface, and exit-mode traps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C6000HR], [C170HR] 4-9, 4-67, table 5-7, figure 5-7: 16x60-bit Exchange Package
;;;;     (P, RA, FL, EM, RAE, FLE, MA, SPARE, A0..A7, B1..B7, X0..X7), Central Exchange
;;;;     Jump (CEJ/MEJ, 013), PP-initiated exchanges (EXN/MXN/MAN), and Exit Mode error
;;;;     exits.
;;;;   - [C7600RM] *(unverified)*: CDC 7600 Normal Exit Address (NEA), Error Exit Address
;;;;     (EEA), and Program Status Designator (PSD).

(in-package :isa.cdc60)

;;; ---- Static-subset 16x60-bit Exchange Package Swap ([C170HR] 4-9) ----------

(defun cdc60-pkg-rd (base idx)
  "Read 60-bit word at absolute CM address BASE + IDX."
  (declare (type (unsigned-byte 32) base idx))
  (the (unsigned-byte 64) (wrap 60 (mem-read 64 (* 8 (+ base idx)) :be))))

(defun cdc60-pkg-wr (base idx val)
  "Write 60-bit word VAL at absolute CM address BASE + IDX."
  (declare (type (unsigned-byte 32) base idx) (type (unsigned-byte 64) val))
  (mem-write 64 (* 8 (+ base idx)) (wrap 60 val) :be)
  nil)

(defun cdc60-exchange-sys (cpu addr toggle)
  "Swap full 16x60-bit Exchange Package at absolute CM address ADDR (no closures/flet).
TOGGLE=1 flips monitor flag MF. Returns 1 on success, 0 if package exceeds cmwords."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) toggle))
  (let ((a (wrap 21 addr)))
    (declare (type (unsigned-byte 32) a))
    (when (>= (+ a #o20) (cdc60-cmwords cpu))
      (return-from cdc60-exchange-sys (the (unsigned-byte 8) 0)))
    (let ((xs (cdc60-x cpu))
          (as (cdc60-a cpu))
          (bs (cdc60-b cpu))
          (w0 (cdc60-pkg-rd a 0)) (w1 (cdc60-pkg-rd a 1))
          (w2 (cdc60-pkg-rd a 2)) (w3 (cdc60-pkg-rd a 3))
          (w4 (cdc60-pkg-rd a 4)) (w5 (cdc60-pkg-rd a 5))
          (w6 (cdc60-pkg-rd a 6)) (w7 (cdc60-pkg-rd a 7)))
      (declare (type (unsigned-byte 64) w0 w1 w2 w3 w4 w5 w6 w7))
      ;; Save outgoing processor state into 16-word exchange package
      (cdc60-pkg-wr a 0 (logior (ash (wrap 18 (ash (cdc60-pc cpu) -2)) 36) (ash (aref as 0) 18)))
      (cdc60-pkg-wr a 1 (logior (ash (cdc60-ra cpu) 36) (ash (aref as 1) 18) (aref bs 1)))
      (cdc60-pkg-wr a 2 (logior (ash (cdc60-fl cpu) 36) (ash (aref as 2) 18) (aref bs 2)))
      (cdc60-pkg-wr a 3 (logior (ash (cdc60-em cpu) 36) (ash (aref as 3) 18) (aref bs 3)))
      (cdc60-pkg-wr a 4 (logior (ash (cdc60-rae cpu) 36) (ash (aref as 4) 18) (aref bs 4)))
      (cdc60-pkg-wr a 5 (logior (ash (cdc60-fle cpu) 36) (ash (aref as 5) 18) (aref bs 5)))
      (cdc60-pkg-wr a 6 (logior (ash (cdc60-ma cpu) 36) (ash (aref as 6) 18) (aref bs 6)))
      (cdc60-pkg-wr a 7 (logior (ash (cdc60-spare cpu) 36) (ash (aref as 7) 18) (aref bs 7)))
      (dotimes (k 8)
        (let ((v (cdc60-pkg-rd a (+ 8 k))))
          (declare (type (unsigned-byte 64) v))
          (cdc60-pkg-wr a (+ 8 k) (aref xs k))
          (setf (aref xs k) v)))
      ;; Load incoming state from exchange package
      (let ((new-p (ash (ldb (byte 18 36) w0) 2)))
        (setf (cdc60-pc cpu) new-p
              (cdc60-npc cpu) new-p
              (aref as 0) (ldb (byte 18 18) w0) (aref bs 0) 0
              (cdc60-ra cpu) (ldb (byte 21 36) w1) (aref as 1) (ldb (byte 18 18) w1) (aref bs 1) (ldb (byte 18 0) w1)
              (cdc60-fl cpu) (ldb (byte 21 36) w2) (aref as 2) (ldb (byte 18 18) w2) (aref bs 2) (ldb (byte 18 0) w2)
              (cdc60-em cpu) (ldb (byte 24 36) w3) (aref as 3) (ldb (byte 18 18) w3) (aref bs 3) (ldb (byte 18 0) w3)
              (cdc60-rae cpu) (ldb (byte 21 36) w4) (aref as 4) (ldb (byte 18 18) w4) (aref bs 4) (ldb (byte 18 0) w4)
              (cdc60-fle cpu) (ldb (byte 24 36) w5) (aref as 5) (ldb (byte 18 18) w5) (aref bs 5) (ldb (byte 18 0) w5)
              (cdc60-ma cpu) (ldb (byte 18 36) w6) (aref as 6) (ldb (byte 18 18) w6) (aref bs 6) (ldb (byte 18 0) w6)
              (cdc60-spare cpu) (ldb (byte 24 36) w7) (aref as 7) (ldb (byte 18 18) w7) (aref bs 7) (ldb (byte 18 0) w7)
              (cdc60-exitc cpu) 0
              (cdc60-stop cpu) +stop-run+
              (cdc60-xj-count cpu) (wrap 32 (+ (cdc60-xj-count cpu) 1))))
      (when (/= toggle 0)
        (setf (cdc60-mf cpu) (- 1 (cdc60-mf cpu))))
      (the (unsigned-byte 8) 1))))

;;; ---- CEJ / MEJ Instruction Helper & PP Exchange Interface ------------------

(defun cdc60-cej-mej (cpu target)
  "Execute Central Exchange Jump (013):
- Monitor mode (MF=1): exchange with TARGET (Bj+K) and exit to Job mode (MF=0).
- Job mode (MF=0): if CEJ enabled, exchange with MA (or NEA if non-zero) and enter Monitor mode (MF=1).
Returns 1 on success, 0 if CEJ disabled or invalid package address."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) target))
  (if (/= (cdc60-mf cpu) 0)
      (cdc60-exchange-sys cpu target 1)
      (if (= (cdc60-cej-en cpu) 0)
          (the (unsigned-byte 8) 0)
          (let ((pkg (if (/= (cdc60-nea cpu) 0) (cdc60-nea cpu) (cdc60-ma cpu))))
            (declare (type (unsigned-byte 32) pkg))
            (cdc60-exchange-sys cpu pkg 1)))))

(defun cdc60-pp-request (cpu kind addr)
  "Latch a PP-initiated exchange jump request (KIND: 0=EXN, 1=MXN, 2=MAN) at CM address ADDR."
  (declare (type cdc60 cpu) (type (unsigned-byte 8) kind) (type (unsigned-byte 32) addr))
  (setf (cdc60-pp-req-pending cpu) 1
        (cdc60-pp-req-kind cpu) (logand kind 3)
        (cdc60-pp-req-addr cpu) (wrap 18 addr))
  nil)

(defun cdc60-service-pp (cpu)
  "Service pending PP exchange jump request before next CP instruction.
EXN (0): unconditional exchange at pp-req-addr.
MXN (1): if MF=0, exchange at pp-req-addr and set MF=1; if MF=1, stays pending.
MAN (2): if MF=0, exchange at MA and set MF=1; if MF=1, stays pending.
Returns 1 if exchange occurred, 0 otherwise."
  (declare (type cdc60 cpu))
  (when (= (cdc60-pp-req-pending cpu) 0)
    (return-from cdc60-service-pp (the (unsigned-byte 8) 0)))
  (let ((kind (cdc60-pp-req-kind cpu))
        (addr (cdc60-pp-req-addr cpu))
        (mf (cdc60-mf cpu)))
    (declare (type (unsigned-byte 8) kind mf) (type (unsigned-byte 32) addr))
    (cond
      ((= kind +pp-xj-exn+)
       (setf (cdc60-pp-req-pending cpu) 0)
       (cdc60-exchange-sys cpu addr 0))
      ((and (= kind +pp-xj-mxn+) (= mf 0))
       (setf (cdc60-pp-req-pending cpu) 0)
       (cdc60-exchange-sys cpu addr 1))
      ((and (= kind +pp-xj-man+) (= mf 0))
       (setf (cdc60-pp-req-pending cpu) 0)
       (cdc60-exchange-sys cpu (cdc60-ma cpu) 1))
      (t (the (unsigned-byte 8) 0)))))

;;; ---- Error-Exit Monitor Trap Delivery ([C170HR] table 5-7) -----------------

(defun cdc60-deliver-error-exit (cpu)
  "In system mode, trap a Job-mode (MF=0) error exit into Monitor mode via exchange at EEA/MA.
Restores preserved faulting/next P (err-pc) before swapping out the Job exchange package.
Returns 1 if monitor exchange occurred, 0 otherwise."
  (declare (type cdc60 cpu))
  (when (and (= (cdc60-stop cpu) +stop-error+)
             (= (cdc60-mf cpu) 0)
             (/= (cdc60-sys-mode cpu) 0))
    (let ((pkg (if (/= (cdc60-eea cpu) 0) (cdc60-eea cpu) (cdc60-ma cpu))))
      (declare (type (unsigned-byte 32) pkg))
      (when (and (= (cdc60-pc cpu) 0) (/= (cdc60-err-pc cpu) 0))
        (setf (cdc60-pc cpu) (cdc60-err-pc cpu)))
      (setf (cdc60-psd cpu)
            (logior (logand (cdc60-psd cpu) #xFFFFFFFFFFFFFF00) (cdc60-exitc cpu)))
      (when (/= (cdc60-exchange-sys cpu pkg 1) 0)
        (setf (cdc60-err-pc cpu) 0)
        (return-from cdc60-deliver-error-exit (the (unsigned-byte 8) 1)))))
  (the (unsigned-byte 8) 0))

;;; ---- System-Mode Reset -----------------------------------------------------

(defun cdc60-reset-sys (cpu p ra fl ma mf)
  "Reset CDC 60-bit CP into system mode with P, RA, FL, MA, and Monitor Flag MF (0 or 1)."
  (declare (type cdc60 cpu) (type (unsigned-byte 32) p ra fl ma) (type (unsigned-byte 8) mf))
  (dotimes (i 8)
    (setf (aref (cdc60-x cpu) i) 0
          (aref (cdc60-a cpu) i) 0
          (aref (cdc60-b cpu) i) 0))
  (let ((pc (ash (wrap 18 p) 2)))
    (setf (cdc60-pc cpu) pc
          (cdc60-npc cpu) pc
          (cdc60-word cpu) 0
          (cdc60-ra cpu) (wrap 21 ra)
          (cdc60-fl cpu) (wrap 21 fl)
          (cdc60-rae cpu) 0
          (cdc60-fle cpu) 0
          (cdc60-em cpu) #o70000          ; enable addr/operand/indefinite exit modes
          (cdc60-ma cpu) (wrap 18 ma)
          (cdc60-spare cpu) 0
          (cdc60-mf cpu) (logand mf 1)
          (cdc60-stop cpu) +stop-run+
          (cdc60-exitc cpu) 0
          (cdc60-exc cpu) 0
          (cdc60-refused cpu) 0
          (cdc60-sys-mode cpu) 1
          (cdc60-err-pc cpu) 0
          (cdc60-cej-en cpu) 1
          (cdc60-nea cpu) 0
          (cdc60-eea cpu) 0
          (cdc60-psd cpu) 0
          (cdc60-xj-count cpu) 0
          (cdc60-pp-req-pending cpu) 0
          (cdc60-pp-req-kind cpu) 0
          (cdc60-pp-req-addr cpu) 0))
  nil)
