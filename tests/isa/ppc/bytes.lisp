;; the PowerPC's byte order is its model's (defmem ppu, :endian): the same
;; program under the cell model (ppu_bytes, big-endian) and ppc64le
;; (ppu_bytes_le): stores, narrower and byte-reversed loads, and the
;; program's own first word as the fetch reads it

(in-package :isa.ppc)

(defun show-bytes (what a n)
  (format t "~A:" what)
  (dotimes (i n) (format t " ~2,'0X" (host-mem-read8 (+ a i))))
  (terpri))

(format t "model ~(~A~), ~(~A~)-endian~%" (isa-model 'ppu) (model-prop (isa-model 'ppu) :endian))
(let ((cpu (run-prog '((lis 3 #x1122) (ori 3 3 #x3344)       ; r3 = 0x11223344
                       (rldicr 4 3 32 31) (oris 4 4 #x5566) (ori 4 4 #x7788) ; r4 = 0x1122334455667788
                       (lis 9 2)                               ; r9 = 0x20000
                       (stw 3 0 9) (std 4 8 9)
                       (lbz 5 0 9) (lhz 6 2 9) (lwz 7 0 9) (lwbrx 8 0 9)
                       (lbz 10 8 9) (lwz 11 12 9) (ld 12 8 9)
                       (sthbrx 3 0 9) (lwz 13 0 9)))))
  (show-gprs cpu 5 6 7 8)
  (show-gprs cpu 10 11 12 13)
  (show-bytes "memory at 0x20000" #x20000 16)
  (show-bytes "the program's first word" *org* 4))
