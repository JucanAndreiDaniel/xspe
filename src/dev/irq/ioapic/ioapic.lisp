;;;; ioapic.lisp - an I/O APIC: IOREGSEL and IOWIN, ID, version, 24 redirection entries, remote IRR, the EOI register.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [IOAPIC] (Intel's 82093AA I/O APIC datasheet, 290566-001) and
;;;; [ICH9] 13.5 *unverified* (ICH9's, version 20h with the EOI register at
;;;; offset 40h): IOREGSEL at offset 00h selects a register, IOWIN at 10h
;;;; reads and writes it. Register 00h is the ID (bits 27:24), 01h the
;;;; version (bits 23:16 the last entry, 17h, bits 7:0 the version), 02h
;;;; the arbitration ID, 10h + 2N and 11h + 2N redirection entry N: bits
;;;; 7:0 the vector, 10:8 the delivery mode, 11 the destination mode, 12
;;;; delivery status, 13 the polarity, 14 remote IRR, 15 the trigger mode
;;;; (1 level), 16 the mask, 63:56 the destination.
;;;;
;;;; An unmasked edge-triggered input sends a message on each rising edge; a
;;;; level-triggered one while its line is asserted and remote IRR is clear,
;;;; setting remote IRR, which the local APIC's EOI of the vector clears
;;;; (IOAPIC-EOI). An active-low input (polarity 1) is asserted when its
;;;; line is 0. The messages wait for the machine (IOAPIC-TAKE): it gives
;;;; them to the local APIC by their destination. Delivery modes other than
;;;; fixed and lowest priority go through as their vector (the machine's to
;;;; refuse).

(in-package :dev.irq.ioapic)

(defconstant +ioapic-pins+ 24)

(defstruct (ioapic (:include dev) (:conc-name ioapic-))
  (sel 0 :type u32)
  (id 0 :type u32)
  (lo (make-array 24 :element-type 'u32 :initial-element #x10000) :type (simple-array u32 (24)))
  (hi (make-array 24 :element-type 'u32 :initial-element 0) :type (simple-array u32 (24)))
  (lines 0 :type u32)
  (queue (make-array 32 :element-type 'u64 :initial-element 0) :type (simple-array u64 (32)))
  (qn 0 :type u32) (qh 0 :type u32)
  (sent 0 :type u64))

(defun ioapic-reset (a)
  (declare (type ioapic a))
  (setf (ioapic-sel a) 0 (ioapic-id a) 0 (ioapic-lines a) 0 (ioapic-qn a) 0 (ioapic-qh a) 0)
  (dotimes (k 24) (setf (aref (ioapic-lo a) k) #x10000 (aref (ioapic-hi a) k) 0))
  nil)

(defun asserted-p (a n)
  (declare (type ioapic a) (type u32 n))
  (let ((up (logbitp n (ioapic-lines a))))
    (if (logbitp 13 (aref (ioapic-lo a) n)) (not up) up)))

(defun send (a n)
  "entry N's message queued: its low word (vector, mode, trigger) and destination"
  (declare (type ioapic a) (type u32 n))
  (when (< (ioapic-qn a) 32)
    (setf (aref (ioapic-queue a) (logand (+ (ioapic-qh a) (ioapic-qn a)) 31))
          (logior (logand (aref (ioapic-lo a) n) #xFFFF) (ash (ldb (byte 8 24) (aref (ioapic-hi a) n)) 32))
          (ioapic-qn a) (+ (ioapic-qn a) 1) (ioapic-sent a) (+ (ioapic-sent a) 1)))
  nil)

(defun scan (a n)
  "a level-triggered entry N: sent while asserted with remote IRR clear"
  (declare (type ioapic a) (type u32 n))
  (let ((lo (aref (ioapic-lo a) n)))
    (declare (type u32 lo))
    (when (and (logbitp 15 lo) (not (logbitp 16 lo)) (not (logbitp 14 lo)) (asserted-p a n))
      (setf (aref (ioapic-lo a) n) (logior lo #x4000))
      (send a n)))
  nil)

(defun ioapic-set-line (a n level)
  "input N at LEVEL"
  (declare (type ioapic a) (type u32 n level))
  (when (< n 24)
    (let ((was (asserted-p a n)))
      (setf (ioapic-lines a) (if (= level 1) (logior (ioapic-lines a) (ash 1 n))
                                 (logand (ioapic-lines a) (wrap 32 (lognot (ash 1 n))))))
      (let ((lo (aref (ioapic-lo a) n)))
        (declare (type u32 lo))
        (if (logbitp 15 lo)
            (scan a n)
            (when (and (not was) (asserted-p a n) (not (logbitp 16 lo))) (send a n))))))
  nil)

(defun ioapic-eoi (a v)
  "the local APIC's EOI of level-triggered vector V: remote IRR cleared on the entries with it"
  (declare (type ioapic a) (type u32 v))
  (dotimes (n 24)
    (when (and (= (logand (aref (ioapic-lo a) n) #xFF) v) (logbitp 14 (aref (ioapic-lo a) n)))
      (setf (aref (ioapic-lo a) n) (logand (aref (ioapic-lo a) n) (wrap 32 (lognot #x4000))))
      (scan a n)))
  nil)

(defun ioapic-take (a)
  "the next message -> its entry's bits 15:0 + its destination << 32, + 1 << 48; 0 when none waits"
  (declare (type ioapic a))
  (if (= (ioapic-qn a) 0)
      0
      (prog1 (logior (aref (ioapic-queue a) (ioapic-qh a)) (ash 1 48))
        (setf (ioapic-qh a) (logand (+ (ioapic-qh a) 1) 31) (ioapic-qn a) (- (ioapic-qn a) 1)))))

;;; ---- the registers ---------------------------------------------------------------------------------

;; what IOREGSEL selects: register R of the datasheet at offset 4 R
(defdevice ioapic-selected :size #x400 :state (ioapic a :declared t))
(defdevreg ioapic-selected id #x00 :keep 0 :read (ash (ioapic-id a) 24) :write ((setf (ioapic-id a) (ldb (byte 4 24) v))))
(defdevreg ioapic-selected version #x04 :access :ro :read #x00170020)
(defdevreg ioapic-selected arbitration #x08 :access :ro :read (ash (ioapic-id a) 24))
(defdevreg ioapic-selected entry-low (#x40 :count 24 :stride 8) :place (aref (ioapic-lo a) i)
  :fields ((vector 0 8) (delivery 8 3) (logical 11) (delivery-status 12 1 :ro) (active-low 13) (remote-irr 14 1 :ro)
           (level 15) (masked 16) (reserved 17 15))
  :write ((unless (logbitp 15 v) (setf (aref (ioapic-lo a) i) (logand (aref (ioapic-lo a) i) (wrap 32 (lognot #x4000)))))
          (scan a i)))
(defdevreg ioapic-selected entry-high (#x44 :count 24 :stride 8) :place (aref (ioapic-hi a) i) :keep #xFF000000)
(define-device-access ioapic-selected :read ioapic-selected-read :write ioapic-selected-write)

;; the window: IOREGSEL, IOWIN and the EOI register, sixteen bytes each
(defdevice ioapic-window :size #x100 :state (ioapic a :declared t))
(defdevreg ioapic-window regsel #x00 :place (ioapic-sel a) :keep #xFF)
(defdevreg ioapic-window iowin #x10 :keep 0 :read (ioapic-selected-read a (* 4 (ioapic-sel a)))
  :write ((ioapic-selected-write a (* 4 (ioapic-sel a)) v)))
(defdevreg ioapic-window eoi #x40 :access :wo :keep 0 :write ((ioapic-eoi a (logand v #xFF))))
(define-device-access ioapic-window :read ioapic-window-read :write ioapic-window-write)

(defun ioapic-read (a off)
  "the word at byte offset OFF of the window"
  (declare (type ioapic a) (type u32 off))
  (ioapic-window-read a (logand off #xF0)))

(defun ioapic-write (a off v)
  (declare (type ioapic a) (type u32 off v))
  (ioapic-window-write a (logand off #xF0) v))
