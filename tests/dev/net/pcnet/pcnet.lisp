;;;; pcnet.lisp - tests of AMD Am79C970A PCnet-PCI II chip ID registers (CSR88/CSR89).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.net.pcnet)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun run-pcnet-tests ()
  (let ((p (make-pcnet)))
    (pcnet-reset p)
    ;; Read via CSR accessor and via I/O RAP/RDP window (16-bit mode: RAP=0x12, RDP=0x10)
    (check "PCnet Am79C970A CSR88/CSR89 direct"
           (list (pcnet-csr-read p 88) (pcnet-csr-read p 89))
           '(#x1003 #x0262))
    (pcnet-write p #x12 2 88)
    (let ((lo (pcnet-read p #x10 2)))
      (pcnet-write p #x12 2 89)
      (let ((hi (pcnet-read p #x10 2)))
        (check "PCnet Am79C970A chip ID via RAP/RDP is 0x02621003"
               (logior lo (ash hi 16)) #x02621003)))))

(run-pcnet-tests)
