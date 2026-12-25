;;;; tpmtis.lisp - TCG PC Client TPM 2.0 TIS (FIFO) interface: 5 localities and PTP 1.05 state machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [TCGPTP] (TCG PC Client Platform TPM Profile (PTP) Specification,
;;;; Family 2.0, Version 1.05 Revision 14, Section 5):
;;;;   5 localities (0..4) at stride 1000h (0000h..4FFFh inside a 32 KiB window):
;;;;     000h  TPM_ACCESS_x           Locality arbitration (tpmRegValidSts 7, activeLocality 5,
;;;;                                  beenSeized 4, seize 3, pendingRequest 2, requestUse 1, est 0)
;;;;     008h  TPM_INT_ENABLE_x       Global IRQ enable (31), polarity (4:3), event enables (7,2,1,0)
;;;;     00Ch  TPM_INT_VECTOR_x       ISA IRQ vector (3:0)
;;;;     010h  TPM_INT_STATUS_x       W1C status (cmdReady 7, locChange 2, stsValid 1, dataAvail 0)
;;;;     014h  TPM_INTF_CAPABILITY_x  FIFO 1.3 + 32-bit transfer + static burst + IRQ caps
;;;;     018h  TPM_STS_x              tpmFamily (27:26 = 01b TPM 2.0), burstCount (23:8),
;;;;                                  stsValid 7, commandReady 6, tpmGo 5, dataAvail 4,
;;;;                                  expect 3, selfTestDone 2, responseRetry 1
;;;;     024h  TPM_DATA_FIFO_x        Command TX / Response RX FIFO (1, 2, or 4 bytes per access)
;;;;     030h  TPM_INTERFACE_ID_x     FIFO interface type 0, 5 localities supported
;;;;     080h  TPM_XDATA_FIFO_x       Alias of TPM_DATA_FIFO_x
;;;;     F00h  TPM_DID_VID_x          Device ID / Vendor ID
;;;;     F04h  TPM_RID_x              Revision ID
;;;;
;;;; State machine: IDLE -> READY (STS.commandReady=1) -> RECEPTION (first FIFO write) ->
;;;; EXECUTION (STS.tpmGo=1) -> COMPLETION (STS.dataAvail=1) -> READY/IDLE.

(in-package :dev.misc.tpmtis)

(defconstant +tpm-localities+ 5)
(defconstant +tpm-buf-size+ 4096)

;; State machine states ([TCGPTP] 5.5.4)
(defconstant +tpm-state-idle+ 0)
(defconstant +tpm-state-ready+ 1)
(defconstant +tpm-state-reception+ 2)
(defconstant +tpm-state-execution+ 3)
(defconstant +tpm-state-completion+ 4)

;; ACCESS bits
(defconstant +acc-est+ #x01)
(defconstant +acc-req-use+ #x02)
(defconstant +acc-pending+ #x04)
(defconstant +acc-seize+ #x08)
(defconstant +acc-been-seized+ #x10)
(defconstant +acc-active+ #x20)
(defconstant +acc-valid+ #x80)

;; STS bits
(defconstant +sts-resp-retry+ #x02)
(defconstant +sts-selftest-done+ #x04)
(defconstant +sts-expect+ #x08)
(defconstant +sts-data-avail+ #x10)
(defconstant +sts-go+ #x20)
(defconstant +sts-cmd-ready+ #x40)
(defconstant +sts-valid+ #x80)
(defconstant +sts-family-20+ #x04000000)    ; tpmFamily = 01b (TPM 2.0)

;; INT_STATUS / INT_ENABLE event bits
(defconstant +int-data-avail+ #x01)
(defconstant +int-sts-valid+ #x02)
(defconstant +int-loc-change+ #x04)
(defconstant +int-cmd-ready+ #x80)

;; Fixed capability / ID words ([TCGPTP] 5.5.2)
(defconstant +tpm-intf-cap+ #x30000695)     ; FIFO 1.3, 32-bit xfer, static burst, IRQ caps
(defconstant +tpm-intf-id+ #x00000100)      ; Type=0 (FIFO), CapLocality=1 (5 localities)
(defconstant +tpm-did-vid+ #x00011014)      ; Default DID/VID
(defconstant +tpm-rid+ #x01)

(defmacro tpm-arr (type n init)
  `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (tpmtis (:include dev))
  (active-loc #xFF :type u8)                ; 0..4, or #xFF when no locality is active
  (state +tpm-state-idle+ :type u8)
  ;; Per-locality registers (5 localities)
  (acc (tpm-arr u8 5 #x81) :type (simple-array u8 (5)))     ; valid=1, est=1
  (int-en (tpm-arr u32 5 0) :type (simple-array u32 (5)))
  (int-vec (tpm-arr u32 5 0) :type (simple-array u32 (5)))
  (int-sts (tpm-arr u32 5 0) :type (simple-array u32 (5)))
  ;; Command / response FIFO buffer
  (buf (tpm-arr u8 4096 0) :type (simple-array u8 (4096)))
  (tx-len 0 :type u32)                      ; bytes written by host in RECEPTION
  (cmd-expect 0 :type u32)                  ; expected TPM2 command paramSize from header
  (rx-pos 0 :type u32)                      ; read cursor in COMPLETION
  (rx-len 0 :type u32)                      ; response size in COMPLETION
  (prng #x123456789ABCDEF0 :type u64))      ; internal PRNG for minimal TPM2_GetRandom

(defun tpm-update-irq (tpm)
  (declare (type tpmtis tpm))
  (let ((up 0))
    (declare (type u32 up))
    (dotimes (l +tpm-localities+)
      (let ((en (aref (tpmtis-int-en tpm) l))
            (st (aref (tpmtis-int-sts tpm) l)))
        (declare (type u32 en st))
        (when (and (logbitp 31 en) (/= (logand en st #x87) 0))
          (setq up 1))))
    (setf (dev-irq tpm) up))
  nil)

(defun tpm-raise-int (tpm loc bits)
  (declare (type tpmtis tpm) (type u32 loc bits))
  (when (< loc +tpm-localities+)
    (setf (aref (tpmtis-int-sts tpm) loc)
          (logior (aref (tpmtis-int-sts tpm) loc) (logand bits #x87)))
    (tpm-update-irq tpm))
  nil)

(defun tpm-be16 (buf off)
  (declare (type (simple-array u8 (4096)) buf) (type u32 off))
  (logior (ash (aref buf off) 8) (aref buf (+ off 1))))

(defun tpm-be32 (buf off)
  (declare (type (simple-array u8 (4096)) buf) (type u32 off))
  (logior (ash (aref buf off) 24) (ash (aref buf (+ off 1)) 16)
          (ash (aref buf (+ off 2)) 8) (aref buf (+ off 3))))

(defun tpm-put-be16 (buf off v)
  (declare (type (simple-array u8 (4096)) buf) (type u32 off v))
  (setf (aref buf off) (ldb (byte 8 8) v)
        (aref buf (+ off 1)) (ldb (byte 8 0) v))
  nil)

(defun tpm-put-be32 (buf off v)
  (declare (type (simple-array u8 (4096)) buf) (type u32 off v))
  (setf (aref buf off) (ldb (byte 8 24) v)
        (aref buf (+ off 1)) (ldb (byte 8 16) v)
        (aref buf (+ off 2)) (ldb (byte 8 8) v)
        (aref buf (+ off 3)) (ldb (byte 8 0) v))
  nil)

(declaim (notinline tpmtis-execute-cmd))

(defun tpmtis-execute-cmd (tpm)
  "Execute TPM 2.0 command in BUF[0..TX-LEN-1] and populate response in BUF[0..RX-LEN-1].
   Declared NOTINLINE so a full TPM 2.0 backend can override this default responder."
  (declare (type tpmtis tpm))
  (let* ((buf (tpmtis-buf tpm))
         (len (tpmtis-tx-len tpm)))
    (declare (type u32 len))
    (if (< len 10)
        (progn
          (tpm-put-be16 buf 0 #x8001)                       ; TPM_ST_NO_SESSIONS
          (tpm-put-be32 buf 2 10)
          (tpm-put-be32 buf 6 #x00000100)                   ; TPM_RC_INITIALIZE / malformed
          (setf (tpmtis-rx-len tpm) 10))
        (let ((cc (tpm-be32 buf 6)))
          (declare (type u32 cc))
          (cond ((or (= cc #x00000144) (= cc #x00000143))   ; TPM2_CC_Startup / TPM2_CC_SelfTest
                 (tpm-put-be16 buf 0 #x8001)
                 (tpm-put-be32 buf 2 10)
                 (tpm-put-be32 buf 6 0)                     ; TPM_RC_SUCCESS
                 (setf (tpmtis-rx-len tpm) 10))
                ((= cc #x0000017C)                          ; TPM2_CC_GetTestResult
                 (tpm-put-be16 buf 0 #x8001)
                 (tpm-put-be32 buf 2 16)
                 (tpm-put-be32 buf 6 0)
                 (tpm-put-be16 buf 10 0)                    ; empty outData
                 (tpm-put-be32 buf 12 0)                    ; testResult = TPM_RC_SUCCESS
                 (setf (tpmtis-rx-len tpm) 16))
                ((= cc #x0000017B)                          ; TPM2_CC_GetRandom
                 (let ((req (if (>= len 12) (min 64 (tpm-be16 buf 10)) 0)))
                   (declare (type u32 req))
                   (tpm-put-be16 buf 0 #x8001)
                   (tpm-put-be32 buf 2 (+ 12 req))
                   (tpm-put-be32 buf 6 0)
                   (tpm-put-be16 buf 10 req)
                   (dotimes (k req)
                     (let ((s (wrap 64 (+ (tpmtis-prng tpm) #x9E3779B97F4A7C15))))
                       (declare (type u64 s))
                       (setf (tpmtis-prng tpm) s
                             (aref buf (+ 12 k)) (ldb (byte 8 24) s))))
                   (setf (tpmtis-rx-len tpm) (+ 12 req))))
                (t                                          ; TPM_RC_COMMAND_CODE (0x143)
                 (tpm-put-be16 buf 0 #x8001)
                 (tpm-put-be32 buf 2 10)
                 (tpm-put-be32 buf 6 #x00000143)
                 (setf (tpmtis-rx-len tpm) 10))))))
  (setf (tpmtis-rx-pos tpm) 0)
  nil)

;;; ---- Locality arbitration (TPM_ACCESS_x) --------------------------------------------------

(defun tpm-select-next-loc (tpm)
  "Grant active locality to the highest locality with requestUse pending, else none."
  (declare (type tpmtis tpm))
  (let ((next #xFF))
    (declare (type u32 next))
    (dotimes (l +tpm-localities+)
      (when (logbitp 1 (aref (tpmtis-acc tpm) l)) (setq next l)))
    (setf (tpmtis-active-loc tpm) (logand next #xFF))
    (when (< next +tpm-localities+)
      (setf (aref (tpmtis-acc tpm) next)
            (logior (logand (aref (tpmtis-acc tpm) next) (logxor #xFF +acc-req-use+)) +acc-active+))
      (setf (tpmtis-state tpm) +tpm-state-idle+
            (tpmtis-tx-len tpm) 0 (tpmtis-rx-len tpm) 0 (tpmtis-rx-pos tpm) 0)
      (tpm-raise-int tpm next +int-loc-change+)))
  nil)

(defun tpm-access-read (tpm loc)
  (declare (type tpmtis tpm) (type u32 loc))
  (let ((any-req 0))
    (declare (type u32 any-req))
    (dotimes (l +tpm-localities+)
      (when (and (/= l loc) (logbitp 1 (aref (tpmtis-acc tpm) l))) (setq any-req +acc-pending+)))
    (logior (logand (aref (tpmtis-acc tpm) loc) (logxor #xFF +acc-pending+)) any-req +acc-valid+)))

(defun tpm-access-write (tpm loc v)
  (declare (type tpmtis tpm) (type u32 loc v))
  (let ((b (logand v #xFF)) (cur (tpmtis-active-loc tpm)))
    (declare (type u32 b cur))
    ;; W1C beenSeized (bit 4)
    (when (logbitp 4 b)
      (setf (aref (tpmtis-acc tpm) loc) (logand (aref (tpmtis-acc tpm) loc) (logxor #xFF +acc-been-seized+))))
    ;; Seize (bit 3): higher locality forcibly takes over from lower active locality
    (when (and (logbitp 3 b) (or (= cur #xFF) (> loc cur)))
      (when (< cur +tpm-localities+)
        (setf (aref (tpmtis-acc tpm) cur)
              (logior (logand (aref (tpmtis-acc tpm) cur) (logxor #xFF +acc-active+)) +acc-been-seized+)))
      (setf (tpmtis-active-loc tpm) (logand loc #xFF)
            (aref (tpmtis-acc tpm) loc) (logior (logand (aref (tpmtis-acc tpm) loc) (logxor #xFF +acc-req-use+))
                                                +acc-active+)
            (tpmtis-state tpm) +tpm-state-idle+
            (tpmtis-tx-len tpm) 0 (tpmtis-rx-len tpm) 0 (tpmtis-rx-pos tpm) 0)
      (tpm-raise-int tpm loc +int-loc-change+))
    ;; requestUse (bit 1)
    (when (logbitp 1 b)
      (if (= (tpmtis-active-loc tpm) #xFF)
          (progn
            (setf (tpmtis-active-loc tpm) (logand loc #xFF)
                  (aref (tpmtis-acc tpm) loc) (logior (aref (tpmtis-acc tpm) loc) +acc-active+)
                  (tpmtis-state tpm) +tpm-state-idle+)
            (tpm-raise-int tpm loc +int-loc-change+))
          (when (/= (tpmtis-active-loc tpm) loc)
            (setf (aref (tpmtis-acc tpm) loc) (logior (aref (tpmtis-acc tpm) loc) +acc-req-use+)))))
    ;; Relinquish activeLocality (writing 1 to bit 5)
    (when (and (logbitp 5 b) (= (tpmtis-active-loc tpm) loc))
      (setf (aref (tpmtis-acc tpm) loc) (logand (aref (tpmtis-acc tpm) loc) (logxor #xFF +acc-active+))
            (tpmtis-active-loc tpm) #xFF
            (tpmtis-state tpm) +tpm-state-idle+)
      (tpm-select-next-loc tpm)))
  nil)

;;; ---- STS and DATA_FIFO state machine ------------------------------------------------------

(defun tpm-burst-count (tpm)
  (declare (type tpmtis tpm))
  (let ((st (tpmtis-state tpm)))
    (declare (type u32 st))
    (cond ((= st +tpm-state-ready+) 64)
          ((= st +tpm-state-reception+)
           (let ((rem (if (> +tpm-buf-size+ (tpmtis-tx-len tpm)) (- +tpm-buf-size+ (tpmtis-tx-len tpm)) 0)))
             (declare (type u32 rem))
             (min 64 rem)))
          ((= st +tpm-state-completion+)
           (let ((rem (if (> (tpmtis-rx-len tpm) (tpmtis-rx-pos tpm))
                          (- (tpmtis-rx-len tpm) (tpmtis-rx-pos tpm)) 0)))
             (declare (type u32 rem))
             (min 64 rem)))
          (t 0))))

(defun tpm-sts-read (tpm loc)
  (declare (type tpmtis tpm) (type u32 loc))
  (if (/= (tpmtis-active-loc tpm) loc)
      #xFFFFFFFF
      (let ((st (tpmtis-state tpm))
            (burst (tpm-burst-count tpm))
            (flags (logior +sts-family-20+ +sts-selftest-done+)))
        (declare (type u32 st burst flags))
        (setq flags (logior flags (ash burst 8)))
        (cond ((= st +tpm-state-ready+)
               (setq flags (logior flags +sts-cmd-ready+ +sts-valid+)))
              ((= st +tpm-state-reception+)
               (setq flags (logior flags +sts-valid+
                                   (if (or (< (tpmtis-tx-len tpm) 10)
                                           (< (tpmtis-tx-len tpm) (tpmtis-cmd-expect tpm)))
                                       +sts-expect+ 0))))
              ((= st +tpm-state-completion+)
               (setq flags (logior flags +sts-valid+
                                   (if (< (tpmtis-rx-pos tpm) (tpmtis-rx-len tpm))
                                       +sts-data-avail+ 0))))
              (t nil))
        flags)))

(defun tpm-sts-write (tpm loc written)
  (declare (type tpmtis tpm) (type u32 loc written))
  (when (= (tpmtis-active-loc tpm) loc)
    (let ((b (logand written #xFF)))
      (declare (type u32 b))
      (cond ((logbitp 6 b)                                  ; commandReady -> enter READY (or abort to IDLE)
             (if (= (tpmtis-state tpm) +tpm-state-idle+)
                 (progn
                   (setf (tpmtis-state tpm) +tpm-state-ready+
                         (tpmtis-tx-len tpm) 0 (tpmtis-cmd-expect tpm) 0
                         (tpmtis-rx-pos tpm) 0 (tpmtis-rx-len tpm) 0)
                   (tpm-raise-int tpm loc +int-cmd-ready+))
                 (setf (tpmtis-state tpm) +tpm-state-idle+
                       (tpmtis-tx-len tpm) 0 (tpmtis-cmd-expect tpm) 0
                       (tpmtis-rx-pos tpm) 0 (tpmtis-rx-len tpm) 0)))
            ((and (logbitp 5 b) (= (tpmtis-state tpm) +tpm-state-reception+)) ; tpmGo -> EXECUTE -> COMPLETION
             (setf (tpmtis-state tpm) +tpm-state-execution+)
             (tpmtis-execute-cmd tpm)
             (setf (tpmtis-state tpm) +tpm-state-completion+)
             (tpm-raise-int tpm loc (logior +int-data-avail+ +int-sts-valid+)))
            ((and (logbitp 1 b) (= (tpmtis-state tpm) +tpm-state-completion+)) ; responseRetry
             (setf (tpmtis-rx-pos tpm) 0)
             (tpm-raise-int tpm loc +int-data-avail+)))))
  nil)

(defun tpm-fifo-read (tpm loc)
  "Read up to 4 bytes from response FIFO (returns packed LE word; callers mask via bus lanes)."
  (declare (type tpmtis tpm) (type u32 loc))
  (if (or (/= (tpmtis-active-loc tpm) loc) (/= (tpmtis-state tpm) +tpm-state-completion+))
      #xFFFFFFFF
      (if (< (tpmtis-rx-pos tpm) (tpmtis-rx-len tpm))
          (let ((b (aref (tpmtis-buf tpm) (tpmtis-rx-pos tpm))))
            (declare (type u8 b))
            (setf (tpmtis-rx-pos tpm) (+ (tpmtis-rx-pos tpm) 1))
            b)
          #xFF)))

(defun tpm-fifo-write (tpm loc v mask)
  "Write byte(s) selected by MASK into command FIFO (supports 1-, 2-, and 4-byte writes)."
  (declare (type tpmtis tpm) (type u32 loc v mask))
  (when (= (tpmtis-active-loc tpm) loc)
    (when (= (tpmtis-state tpm) +tpm-state-ready+)
      (setf (tpmtis-state tpm) +tpm-state-reception+ (tpmtis-tx-len tpm) 0 (tpmtis-cmd-expect tpm) 0))
    (when (= (tpmtis-state tpm) +tpm-state-reception+)
      (dotimes (lane 4)
        (when (/= (logand mask (ash #xFF (* lane 8))) 0)
          (when (< (tpmtis-tx-len tpm) +tpm-buf-size+)
            (setf (aref (tpmtis-buf tpm) (tpmtis-tx-len tpm)) (ldb (byte 8 (* lane 8)) v)
                  (tpmtis-tx-len tpm) (+ (tpmtis-tx-len tpm) 1))
            (when (= (tpmtis-tx-len tpm) 6)
              (setf (tpmtis-cmd-expect tpm) (min +tpm-buf-size+ (tpm-be32 (tpmtis-buf tpm) 2)))))))))
  nil)

;;; ---- Declarative 5-locality register map (0000h..4FFFh in 32 KiB window) ------------------

(defdevice tpmtis :size #x8000 :width 32 :order :le :lanes t :state (tpmtis tpm :declared t)
  :rest #xFFFFFFFF)

(defdevreg tpmtis access     (#x000 :count 5 :stride #x1000) :keep 0 :read-acts t
  :read (tpm-access-read tpm i)
  :write ((tpm-access-write tpm i written)))
(defdevreg tpmtis int-en     (#x008 :count 5 :stride #x1000) :keep #x8000009F
  :write ((tpm-update-irq tpm)))
(defdevreg tpmtis int-vec    (#x00C :count 5 :stride #x1000) :keep #x0F)
(defdevreg tpmtis int-sts    (#x010 :count 5 :stride #x1000)
  :fields ((data-avail 0 1 :w1c) (sts-valid 1 1 :w1c) (loc-change 2 1 :w1c) (cmd-ready 7 1 :w1c))
  :write ((tpm-update-irq tpm)))
(defdevreg tpmtis intf-cap   (#x014 :count 5 :stride #x1000) :access :ro :read +tpm-intf-cap+)
(defdevreg tpmtis sts        (#x018 :count 5 :stride #x1000) :keep 0
  :read (tpm-sts-read tpm i)
  :write ((tpm-sts-write tpm i written)))
(defdevreg tpmtis data-fifo  (#x024 :count 5 :stride #x1000) :keep 0 :read-acts t
  :read (tpm-fifo-read tpm i)
  :write ((tpm-fifo-write tpm i v mask)))
(defdevreg tpmtis intf-id    (#x030 :count 5 :stride #x1000) :access :ro :read +tpm-intf-id+)
(defdevreg tpmtis xdata-fifo (#x080 :count 5 :stride #x1000) :keep 0 :read-acts t
  :read (tpm-fifo-read tpm i)
  :write ((tpm-fifo-write tpm i v mask)))
(defdevreg tpmtis did-vid    (#xF00 :count 5 :stride #x1000) :access :ro :read +tpm-did-vid+)
(defdevreg tpmtis rid        (#xF04 :count 5 :stride #x1000) :access :ro :read +tpm-rid+)

(define-device-access tpmtis)

(defun tpmtis-reset (tpm)
  (declare (type tpmtis tpm))
  (dev-reset tpm)
  (tpmtis-registers-reset tpm)
  (setf (tpmtis-active-loc tpm) #xFF
        (tpmtis-state tpm) +tpm-state-idle+
        (tpmtis-tx-len tpm) 0 (tpmtis-cmd-expect tpm) 0
        (tpmtis-rx-pos tpm) 0 (tpmtis-rx-len tpm) 0)
  (dotimes (l +tpm-localities+)
    (setf (aref (tpmtis-acc tpm) l) (logior +acc-valid+ +acc-est+)))
  (tpm-update-irq tpm)
  nil)
