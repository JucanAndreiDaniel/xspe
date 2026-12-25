;;;; fdc.lisp - tests of Intel 82077AA FDC TC short-write zero-padding and IRQ deassert after result read.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.storage.fdc)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun put-str (ea s)
  (let ((n (length s)))
    (dotimes (i n) (mem-write 8 (+ ea i) (char-code (char s i))))
    n))

(defun fdc-cmd (f &rest bytes)
  (dolist (b bytes) (fdc-write f 5 b)))

(defun run-fdc-tests ()
  (host-wmem-reserve 36)
  (let ((arr (make-array (* 80 2 18 512) :element-type '(unsigned-byte 8) :initial-element #xAA))
        (m (make-blk))
        (f (make-fdc)))
    (ref-host-file-put "fdc-disk.img" arr)
    (let* ((pa (stage-alloc 64)) (len (put-str pa "fdc-disk.img")))
      (blk-open m pa len 512)
      (blk-set-overlay m #x160000000))
    (fdc-reset f)
    (fdc-attach f 0 m 80 2 18)
    ;; Release reset with DMA/IRQ gate on (DOR = #x1C: motor 0 + DMA_GATE + nRESET)
    (fdc-write f 2 #x1C)
    ;; 4x Sense Interrupt Status clears reset-polling IRQ on the 4th sense
    (dotimes (k 4)
      (check (format nil "reset sense ~D IRQ high before sense" k) (dev-irq f) 1)
      (fdc-cmd f #x08)
      (fdc-read f 5) (fdc-read f 5))
    (check "IRQ drops after 4th reset Sense Interrupt Status" (dev-irq f) 0)
    ;; Read sector CHS (0,0,1) filled with #xAA so sec-buf holds stale #xAA bytes
    (fdc-cmd f #x46 0 0 0 1 2 1 #x1B #xFF)
    (let ((ok-aa 0))
      (dotimes (i 512) (when (= (fdc-dma-read f) #xAA) (incf ok-aa)))
      (check "initial read of sector 1 gets 512 bytes of 0xAA" ok-aa 512))
    (check "IRQ high after read enters result phase" (dev-irq f) 1)
    ;; Read all 7 result bytes -> IRQ MUST deassert
    (dotimes (i 7) (fdc-read f 5))
    (check "IRQ drops after reading result bytes" (dev-irq f) 0)
    ;; Write Data to CHS (0,0,2), send only 100 bytes of 0x55 then assert TC -> remainder MUST be 0x00!
    (fdc-cmd f #x45 0 0 0 2 2 2 #x1B #xFF)
    (dotimes (i 100) (fdc-dma-write f #x55))
    (fdc-tc f)
    (check "IRQ high after TC ends write" (dev-irq f) 1)
    (dotimes (i 7) (fdc-read f 5))
    (check "IRQ drops after reading write result bytes" (dev-irq f) 0)
    ;; Verify sector 2 (LBA 1) has 100 bytes of 0x55 followed by 412 bytes of 0x00 (NOT stale 0xAA!)
    (let ((ea (stage-alloc 512)) (bad-head 0) (bad-tail 0))
      (blk-read m 1 ea)
      (dotimes (i 100) (unless (= (mem-read 8 (+ ea i)) #x55) (incf bad-head)))
      (dotimes (i 412) (unless (= (mem-read 8 (+ ea 100 i)) 0) (incf bad-tail)))
      (check "TC short write kept first 100 bytes and zero-padded remaining 412"
             (list bad-head bad-tail) '(0 0)))))

(run-fdc-tests)
