;;;; uhci.lisp - tests of UHCI Queue Head element pointer preservation on inactive & timed-out TDs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.usb.uhci)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defconstant +mem+ #x200000)

(defun m32 (a) (mem-read 32 (+ +mem+ a) :le))
(defun w32 (a v) (mem-write 32 (+ +mem+ a) v :le))

(defun run-uhci-tests ()
  (let ((u (make-uhci)))
    (uhci-set-memory u +mem+ #xFFFF #x10000)
    (uhci-attach-hid-kbd u 0)
    (uhci-reset u)
    ;; Enable port 0 (keyboard at addr 0)
    (uhci-write-part u #x10 2 #x0004)
    ;; Frame list at 0x1000: all entries point to QH at 0x2000 (Q=1 -> #x2002)
    (dotimes (i 1024) (w32 (+ #x1000 (* 4 i)) #x2002))
    (uhci-write u #x08 #x1000 #xFFFFFFFF)
    ;; ---- 1. Inactive TD inside QH must NOT advance QH element pointer ----
    ;; QH at 0x2000: horiz = T (1), elem = TD1 (0x2100)
    ;; TD1 at 0x2100: link = TD2 (0x2120), CS = 0 (Active=0), token = SETUP addr 0
    ;; TD2 at 0x2120: link = T (1), CS = Active (bit 23), token = SETUP addr 9 (would time out if reached!)
    (w32 #x2000 1) (w32 #x2004 #x2100)
    (w32 #x2100 #x2120) (w32 #x2104 0) (w32 #x2108 #x00E0002D) (w32 #x210C #x3000)
    (w32 #x2120 1) (w32 #x2124 #x00800000) (w32 #x2128 #x00E0092D) (w32 #x212C #x3000)
    (uhci-write-part u #x00 2 #x0001) ; USBCMD.RS = 1
    (uhci-frame-step u)
    (check "QH does not advance past inactive TD" (m32 #x2004) #x2100)
    (check "TD2 after inactive TD stays untouched (still Active)" (logbitp 23 (m32 #x2124)) t)

    ;; ---- 2. Timed-out TD (CRC/TO) inside QH must NOT advance QH element pointer ----
    ;; TD1 at 0x2100: Active=1, addr=9 (non-existent -> CRC/TO), link=TD2 (0x2120)
    (w32 #x2004 #x2100)
    (w32 #x2100 #x2120) (w32 #x2104 #x00800000) (w32 #x2108 #x00E0092D) (w32 #x210C #x3000)
    (w32 #x2120 1) (w32 #x2124 #x00800000) (w32 #x2128 #x00E0002D) (w32 #x212C #x3000)
    (uhci-frame-step u)
    (check "timed-out TD clears Active and sets CRC/TO"
           (list (logbitp 23 (m32 #x2104)) (logbitp 18 (m32 #x2104))) '(nil t))
    (check "QH does not advance past timed-out TD" (m32 #x2004) #x2100)
    (check "TD2 after timed-out TD stays untouched (still Active)" (logbitp 23 (m32 #x2124)) t)

    ;; ---- 3. Healthy active TD to attached keyboard DOES advance QH element pointer ----
    ;; SETUP SET_ADDRESS(5) to addr 0 ep 0 (8 bytes at 0x3000)
    (w32 #x3000 #x00050500) (w32 #x3004 0)
    (w32 #x2004 #x2100)
    (w32 #x2100 1) (w32 #x2104 #x00800000) (w32 #x2108 #x00E0002D) (w32 #x210C #x3000)
    (uhci-frame-step u)
    (check "healthy active TD retires without error and advances QH to T"
           (list (logbitp 23 (m32 #x2104)) (logand (m32 #x2104) #x007E0000) (m32 #x2004))
           '(nil 0 1))))

(run-uhci-tests)
