;; the espresso model (src/isa/ppc/model/espresso.lisp): IBM Espresso (Wii U, 3 cores),
;; PVR #x70010201, 1.243125 GHz / 62.15625 MHz timebase, PIR (0/1/2) & UPIR, HID4[SBE]
;; high BATs, HID5, paired singles, GQR quantization, dcbz_l.

(in-package :isa.ppc)

(defun run-oea (program handlers &optional init (max 400))
  (let ((cpu (make-ppu)) (end (ppu-load-program program *org*)) (n 0) (taken 0))
    (dolist (h handlers) (ppu-load-program (second h) (first h)))
    (setf (ppu-pc cpu) *org* (ppu-msr cpu) #x2000)
    (when init (funcall init cpu))
    (loop
      (when (or (= (ppu-pc cpu) end) (>= n max)) (return))
      (ppu-step cpu)
      (unless (= (ppu-exc cpu) 0)
        (setq taken (+ taken 1))
        (ppc-take-exception cpu))
      (setq n (+ n 1)))
    (format t " exceptions ~D msr=~8,'0X~%" taken (ppu-msr cpu))
    cpu))

(defparameter *skip-handler*
  '((mfspr 20 26) (mfspr 21 27) (addi 22 22 1) (addi 23 20 4) (mtspr 26 23) (rfi)))

(format t "model properties~%")
(let ((m (isa-model 'ppu)))
  (format t " ~(~A~): xlen=~D pvr=~8,'0X clock=~D tb=~D line=~D cores=~D features=~{~(~A~)~^ ~}~%"
          m (model-prop m :xlen) (model-prop m :pvr) (model-prop m :clock-hz)
          (model-prop m :timebase-hz) (model-prop m :cache-line) (model-prop m :cores)
          (model-features m)))

(format t "PVR #x70010201, HID4, HID5~%")
(let ((cpu (run-oea '((li 3 -1) (mtspr 287 3) (mfspr 4 287)
                      (lis 5 #x0200) (mtspr 1011 5) (mfspr 6 1011)
                      (lis 7 #x8000) (ori 7 7 #x0001) (mtspr 944 7) (mfspr 8 944))
                    nil)))
  (show-gprs cpu 4 6 8))

(format t "PIR (cores 0, 1, 2) and UPIR (user read-only mirror)~%")
(dolist (core '(0 1 2))
  (let ((cpu (run-oea '((li 3 99) (mtspr 1023 3)         ; PIR write ignored
                        (mfspr 4 1023)                   ; supervisor PIR read
                        (mfspr 5 1007)                   ; supervisor UPIR read
                        (li 6 #x4000) (mtmsr 6)          ; enter user mode
                        (mfspr 7 1007)                   ; user UPIR read: succeeds
                        (mfspr 8 1023)                   ; user PIR read: privileged
                        (mtspr 1007 3)                   ; user UPIR write: illegal
                        (mfspr 9 944))                   ; user HID5 read: privileged
                      (list (list #x700 *skip-handler*))
                      (lambda (cpu) (setf (aref (ppu-spr cpu) +spr-pir+) core)))))
    (format t " core ~D:" core)
    (show-gprs cpu 4 5 7 22)))

(format t "high BAT translation gated by HID4[SBE]~%")
(let ((cpu (make-ppu)))
  (setf (aref (ppu-spr cpu) 570) #xA0001FFF (aref (ppu-spr cpu) 571) #x20000002 ; DBAT5
        (aref (ppu-spr cpu) 564) #xA0001FFF (aref (ppu-spr cpu) 565) #x20000002 ; IBAT6
        (ppu-msr cpu) #x30)
  (format t " SBE=0: dbat5=~X ibat6=~X~%"
          (ppc-translate cpu #xA0005678 0) (ppc-translate cpu #xA0005678 1))
  (setf (aref (ppu-spr cpu) +spr-hid4+) #x02000000)
  (format t " SBE=1: dbat5=~X ibat6=~X~%"
          (ppc-translate cpu #xA0005678 0) (ppc-translate cpu #xA0005678 1)))

(format t "paired singles, GQR quantization, dcbz_l~%")
(let ((cpu (run-oea '((lis 3 2) (li 4 256) (sth 4 0 3) (li 4 -256) (sth 4 2 3)
                      (psq_l 1 0 3 0 1) (ps_mul 2 1 1) (ps_add 3 2 1)
                      (psq_st 3 8 3 0 1) (lwz 5 8 3)
                      (addi 6 3 32) (li 7 -1) (stw 7 0 6) (dcbz_l 0 6) (lwz 8 0 6))
                    nil
                    (lambda (cpu)
                      (setf (aref (ppu-spr cpu) +spr-hid0+) #x00004000
                            (ppu-hid2 cpu) #xF0000000
                            (aref (ppu-spr cpu) 913) #x08070807)))))
  (format t " f3=(~16,'0X,~16,'0X)~%" (fpr 3) (aref (ppu-ps1 cpu) 3))
  (show-gprs cpu 5 8))

(format t "32-bit ISA gate (no ppc64/vmx/fsqrt)~%")
(let ((names (mapcar #'insn-name (isa-insn-list 'ppu))))
  (dolist (i '(ps_add psq_l dcbz_l mcrxr rfi ld vaddfp fsqrt))
    (format t " ~(~A~)=~A" i (if (member i names) "yes" "no"))))
(terpri)
