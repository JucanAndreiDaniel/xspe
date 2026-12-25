;; the broadway model (src/isa/ppc/model/broadway.lisp): IBM PowerPC 750CL (Wii),
;; PVR #x00087102, 729 MHz / 60.75 MHz timebase, HID4[SBE] high BATs (IBAT4-7, DBAT4-7),
;; paired singles, GQR quantization, dcbz_l, and Espresso-only SPRs absent.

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

(format t "PVR read-only #x00087102, HID4 and high BAT SPRs~%")
(let ((cpu (run-oea '((li 3 -1) (mtspr 287 3) (mfspr 4 287)
                      (lis 5 #x0200) (mtspr 1011 5) (mfspr 6 1011)
                      (lis 7 #x9000) (ori 7 7 #x1FFF) (mtspr 568 7) (mfspr 8 568)
                      (lis 9 #x1000) (ori 9 9 #x0002) (mtspr 569 9) (mfspr 10 569))
                    nil)))
  (show-gprs cpu 4 6 8 10))

(format t "Espresso-only SPRs (HID5 944, UPIR 1007, PIR 1023) are illegal on broadway~%")
(let ((cpu (run-oea '((mfspr 3 944) (mfspr 4 1007) (mfspr 5 1023))
                    (list (list #x700 *skip-handler*)))))
  (show-gprs cpu 21 22))

(format t "high BAT translation gated by HID4[SBE]~%")
(let ((cpu (make-ppu)))
  ;; DBAT0: #x80000000 -> 0 (256 MiB, Vs+Vp)
  ;; DBAT4 (SPR 568/569): #x90000000 -> #x10000000 (256 MiB, Vs+Vp, MEM2)
  ;; IBAT5 (SPR 562/563): #x90000000 -> #x10000000 (256 MiB, Vs only)
  (setf (aref (ppu-spr cpu) 536) #x80001FFF (aref (ppu-spr cpu) 537) #x00000002
        (aref (ppu-spr cpu) 568) #x90001FFF (aref (ppu-spr cpu) 569) #x10000002
        (aref (ppu-spr cpu) 562) #x90001FFE (aref (ppu-spr cpu) 563) #x10000002
        (ppu-msr cpu) #x30)
  (format t " SBE=0: dbat0=~X dbat4=~X ibat5=~X~%"
          (ppc-translate cpu #x80001234 0)
          (ppc-translate cpu #x90001234 0)
          (ppc-translate cpu #x90004000 1))
  (setf (aref (ppu-spr cpu) +spr-hid4+) #x02000000)
  (format t " SBE=1 sup: dbat0=~X dbat4=~X ibat5=~X~%"
          (ppc-translate cpu #x80001234 0)
          (ppc-translate cpu #x90001234 0)
          (ppc-translate cpu #x90004000 1))
  (setf (ppu-msr cpu) #x4030)
  (format t " SBE=1 usr: dbat4=~X ibat5=~X~%"
          (ppc-translate cpu #x90001234 0)
          (ppc-translate cpu #x90004000 1)))

(format t "paired singles, GQR quantization, dcbz_l~%")
(let ((cpu (run-oea '((lis 3 2) (li 4 256) (sth 4 0 3) (li 4 -512) (sth 4 2 3)
                      (psq_l 1 0 3 0 1) (ps_add 2 1 1) (psq_st 2 8 3 0 1)
                      (lwz 5 8 3)
                      (addi 6 3 32) (li 7 -1) (stw 7 0 6) (dcbz_l 0 6) (lwz 8 0 6))
                    nil
                    (lambda (cpu)
                      (setf (aref (ppu-spr cpu) +spr-hid0+) #x00004000     ; DCE
                            (ppu-hid2 cpu) #xF0000000                      ; LSQE WPE PSE LCE
                            (aref (ppu-spr cpu) 913) #x08070807)))))       ; GQR1: s16 scale 8
  (format t " f1=(~16,'0X,~16,'0X) f2=(~16,'0X,~16,'0X)~%"
          (fpr 1) (aref (ppu-ps1 cpu) 1) (fpr 2) (aref (ppu-ps1 cpu) 2))
  (show-gprs cpu 5 8))

(format t "32-bit ISA gate (no ppc64/vmx/fsqrt)~%")
(let ((names (mapcar #'insn-name (isa-insn-list 'ppu))))
  (dolist (i '(ps_add psq_l dcbz_l mcrxr rfi ld vaddfp fsqrt))
    (format t " ~(~A~)=~A" i (if (member i names) "yes" "no"))))
(terpri)
