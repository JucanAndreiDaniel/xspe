;;;; pl011.lisp - tests of ARM PrimeCell PL011 receive timeout interrupt (RTIS/RTIM).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.io.pl011)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun run-pl011-tests ()
  (let ((u (make-pl011)))
    (pl011-reset u)
    ;; Enable FIFO (LCR_H.FEN = bit 4, 8-bit WLEN = #x70), default IFLS = #x12 (RX trigger = 8)
    (pl011-write u #x02C #x70 #xFFFFFFFF)
    ;; Mask RXIM (bit 4) | RTIM (bit 6) = #x50
    (pl011-write u #x038 #x50 #xFFFFFFFF)
    (check "empty FIFO has no RX/RT IRQ" (list (logand (pl011-read u #x040) #x50) (dev-irq u)) '(0 0))
    ;; Receive 3 bytes (< trigger 8): RXIS must stay 0, RTIS must assert and raise IRQ!
    (pl011-receive u 65 0)
    (pl011-receive u 66 0)
    (pl011-receive u 67 0)
    (check "3 bytes (< trigger 8) raise RTIS (bit 6) and IRQ without RXIS"
           (list (logand (pl011-read u #x040) #x50) (dev-irq u))
           (list +pl011-int-rt+ 1))
    ;; UARTICR bit 6 clears RTIS; pl011-rx-timeout re-asserts it while unread bytes remain
    (pl011-write u #x044 +pl011-int-rt+ #xFFFFFFFF)
    (check "UARTICR RTIC clears RTIS and IRQ" (list (logand (pl011-read u #x040) #x50) (dev-irq u)) '(0 0))
    (pl011-rx-timeout u)
    (check "pl011-rx-timeout re-asserts RTIS while bytes remain"
           (list (logand (pl011-read u #x040) #x50) (dev-irq u))
           (list +pl011-int-rt+ 1))
    ;; Drain all 3 bytes -> RTIS clears automatically once FIFO empties
    (check "drain 3 bytes from UARTDR"
           (list (pl011-read u #x000) (pl011-read u #x000) (pl011-read u #x000))
           '(65 66 67))
    (check "draining RX FIFO clears RTIS and IRQ"
           (list (logand (pl011-read u #x03C) #x50) (dev-irq u)) '(0 0))))

(run-pl011-tests)
