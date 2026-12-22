;;;; pascal_sidl.lisp - SM60/SM61 Pascal SASS SIDL encodings against instructions ptxas made.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The words are from cubins that ptxas 12.9 (CUDA 12.9) made for probe.cu on sm_60 and sm_61, as
;;;; nvdisasm 12.9 shows them: the 64-bit instruction word only (the next 64 bits are its control word).
;;;; A Pascal instruction is 64 bits, so LO is the instruction and HI is the control word.
;;;;
;;;; Then SM53's encodings, which the model runs (files.cmake): each against NVIDIA's classes for this SM. A form
;;;; agrees with a class when no bit that both fix differs, the class fixes the bits 56-63 that the form fixes, and
;;;; the registers and the guard are in the same places. The forms with no class are printed.

(in-package :isa.nvsass)

(let ((fails 0) (checks 0) (arch (nvsass-sidl-arch)))
  (labels ((chk (label ok)
             (incf checks)
             (unless ok
               (incf fails)
               (format t "FAIL ~A~%" label)))
           (dec (w) (nvsass-sidl-decode w 0 arch))
           (fld (e name w) (nvsass-sidl-field e name w 0)))

    ;; 1. The active model is a Pascal one, and its table is the extracted one
    (chk "arch-pascal" (or (eq arch :sm60) (eq arch :sm61)))
    (chk "count" (= (nvsass-sidl-count) (if (eq arch :sm61) 552 548)))
    (chk "iadd3-class" (not (null (nvsass-sidl-by-mnemonic "IADD3"))))

    ;; 2. Words of probe.cu, the same on sm_60 and sm_61 here
    (let ((e (dec #x4c98078000870001)))                    ; MOV R1, c[0x0][0x20]
      (chk "mov-dec" (and e (string= (sidl-mnemonic e) "MOV")))
      (chk "mov-rd" (eql (fld e 'rd #x4c98078000870001) 1)))
    (let ((e (dec #xf0c8000002170003)))                    ; S2R R3, SR_TID.X
      (chk "s2r-dec" (and e (string= (sidl-mnemonic e) "S2R")))
      (chk "s2r-rd" (eql (fld e 'rd #xf0c8000002170003) 3))
      (chk "s2r-sr" (eql (fld e 'sr #xf0c8000002170003) #x21)))
    (let ((e (dec #x4c10000005270000)))                    ; IADD R0, R0, c[0x0][0x148]
      (chk "iadd-dec" (and e (string= (sidl-mnemonic e) "IADD")))
      (chk "iadd-rd" (eql (fld e 'rd #x4c10000005270000) 0))
      (chk "iadd-ra" (eql (fld e 'ra #x4c10000005270000) 0)))
    (let ((e (dec #x5b007f8000370005)))                    ; XMAD R5, R0, R3, RZ
      (chk "xmad-dec" (and e (string= (sidl-mnemonic e) "XMAD")))
      (chk "xmad-rd" (eql (fld e 'rd #x5b007f8000370005) 5)))
    (let ((e (dec #xeedc200000070200)))                    ; STG.E [R2], R0
      (chk "stg-dec" (and e (string= (sidl-mnemonic e) "STG")))
      (chk "stg-ra" (eql (fld e 'ra #xeedc200000070200) 2))
      (chk "stg-rb" (eql (fld e 'rb #xeedc200000070200) 0)))
    (let ((e (dec #x50b0000000070f00)))                    ; NOP
      (chk "nop-dec" (and e (string= (sidl-mnemonic e) "NOP"))))

    ;; 3. Every instruction word of the probe cubins decodes to a class, and its fields encode back
    (dolist (w '(#x4c98078000870001 #x4c98078005370000 #xf0c8000002170003 #x4c10000005270000
                 #x3829000001e70304 #x5b007f8000370005 #x4c18810005070302 #x5b007fa800370006
                 #x4c10080005170403 #x5b30029800670000 #xeedc200000070200 #x50b0000000070f00
                 #xe30000000007000f #xe2400fffff87000f #x50b0000000070f00))
      (let ((e (dec w)))
        (chk (format nil "sweep #x~8,'0X" w) (not (null e)))
        (when e
          (multiple-value-bind (word lo hi)
              (nvsass-encode (sidl-class-name e) (nvsass-sidl-extract e w 0) :arch arch)
            (declare (ignore word hi))
            (chk (format nil "roundtrip #x~8,'0X" w) (eql lo w))))))

    ;; 4. Encode back to nvdisasm's words
    (multiple-value-bind (word lo hi)
        (nvsass-encode "EXIT" '((pg . 7) (test . 15)) :arch arch)
      (declare (ignore word))
      (chk "exit-enc" (eql lo #xe30000000007000f))
      (chk "exit-hi" (eql hi 0)))
    (multiple-value-bind (word lo hi)
        (nvsass-encode "S2R" '((pg . 7) (sr . #x21) (rd . 3)) :arch arch)
      (declare (ignore word))
      (chk "s2r-enc" (eql lo #xf0c8000002170003))
      (chk "s2r-hi" (eql hi 0)))

    ;; 5. SM53's encodings against this SM's table; the words of 3 decode as SM53's too
    (let ((none nil) (n 0))
      (labels ((place (e name) (let ((f (find-if (lambda (f) (and (symbolp (car f)) (string= name (symbol-name (car f))))) (sidl-fields e))))
                                 (and f (list (third f) (1+ (- (second f) (third f)))))))
               (same-place (i e mine theirs)
                 (let ((f (find mine (insn-fields i) :key (lambda (f) (symbol-name (first f))) :test #'string=))
                       (p (place e theirs)))
                   (or (null f) (null p) (equal (list (second f) (third f)) p))))
               (agrees (i e)
                 (let ((both (logand (insn-mask i) (sidl-mask-lo e))) (top (logand (insn-mask i) (ash #xFF 56))))
                   (and (= (logand (insn-match i) both) (logand (sidl-val-lo e) both))
                        (= (logand top (sidl-mask-lo e)) top)
                        (same-place i e "RD" "RD") (same-place i e "RA" "RA") (same-place i e "RB" "RB")
                        (same-place i e "RC" "RC") (same-place i e "PRED" "PG")
                        (same-place i e "CBUF-BANK" "BCBANK") (same-place i e "CBUF-OFFSET" "BCADDR")))))
        (dolist (i (isa-insn-list 'sm53))
          (incf n)
          (unless (some (lambda (e) (agrees i e)) (nvsass-sidl-entries arch)) (push (insn-name i) none))))
      (format t "sm53 forms ~D, with no class here:~{ ~(~A~)~}~%" n (reverse none)))
    (dolist (w '(#x4c98078000870001 #xf0c8000002170003 #x4c10000005270000 #x3829000001e70304 #x5b007f8000370005
                 #x5b007fa800370006 #x4c10080005170403 #xeedc200000070200 #x50b0000000070f00 #xe30000000007000f
                 #xe2400fffff87000f))
      (chk (format nil "sm53 decodes #x~8,'0X" w) (>= (sm53-decode w) 0))))

  (format t "nvsass_pascal_sidl: ~D/~D passed~%" (- checks fails) checks)
  (format t "~:[FAIL~;PASS~]~%" (= fails 0)))
