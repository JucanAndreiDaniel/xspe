;;;; onlymem.lisp - which instructions only load, and which only load or store (REC-ONLY-MEMORY-P, src/rec/guest.lisp),
;;;; and what access each of them is (REC-ACCESS-OF)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; After one of these a machine's block goes on, after any other instruction with an effect it is left. So a name too
;;;; many lets a block run past what the instruction changed, and a missing one only costs time. The Gekko's
;;;; instructions with the bus (DEFBUS PPC-BUS), then those that are neither, whatever files a machine names.

(in-package :rec)

(defun only-memory-names (state places stores)
  (loop for i in (isa-insn-list state)
        when (rec-only-memory-p i state places :stores stores) collect (insn-name i)))

(format t "loads:~{ ~A~}~%" (only-memory-names 'isa.ppc::ppu nil nil))
(format t "stores:~{ ~A~}~%" (set-difference (only-memory-names 'isa.ppc::ppu nil t) (only-memory-names 'isa.ppc::ppu nil nil)))
;; the FPU's loads read MSR by a function that is no reader of the state (GUEST-READERS), DCBZ is a function of the
;; machine's, LWARX and STWCX. have the reservation, the last ones no access at all
(dolist (n '("LFD" "PSQ_L" "STFD" "DCBZ" "DCBI" "ICBI" "SYNC" "LWARX" "STWCX." "MTMSR" "ADD" "B"))
  (let ((i (find n (isa-insn-list 'isa.ppc::ppu) :key (lambda (i) (symbol-name (insn-name i))) :test #'string=)))
    (format t "~A: ~A~%" n (if i (rec-only-memory-p i 'isa.ppc::ppu '(fpr ppu-ps1) :stores t) "no such instruction"))))

;; the access as an emitter gets it: a fact wrong here is a wrong address or a wrong register in native code. LMW is
;; many accesses, LFD's register is not of :gpr alone, ADD none
(dolist (i (isa-insn-list 'isa.ppc::ppu))
  (let ((a (rec-access-of i 'isa.ppc::ppu)))
    (cond (a (format t "~A:~{ ~(~A~)~}~%" (insn-name i)
                     (loop for (k v) on a by #'cddr when v append (if (eq v t) (list k) (list k v)))))
          ((member (symbol-name (insn-name i)) '("LMW" "LFD" "ADD") :test #'string=) (format t "~A: no one access~%" (insn-name i))))))
;; bodies that cut bits off an address or a value, or that keep more bits of one than an address has (the register is
;; wider): no fact says so, so none of them is one access, but the first two are, which do neither
(defmacro define-cuts (&rest bodies)
  `(progn ,@(loop for (name . body) in bodies for k from 0
                  collect `(isa.ppc::defppu ,name ((1 6) "rt:5 ra:5 rb:5" (,k 11)) (:asm ,(string-downcase (symbol-name name)) rt ra rb)
                             (:doc "a body of this test") ,@body))))
(in-package :isa.ppc)
(rec::define-cuts
  (cut-nothing (set-reg gpr rt (wrap 32 (mem 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))))
  (cut-no-sign (let ((ea (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))
                 (set-reg gpr rt (wrap 32 (sext 16 (mem 16 ea))))
                 (set-reg gpr ra ea)))
  (cut-loaded (set-reg gpr rt (wrap 8 (mem 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))))
  (cut-stored (set-mem 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (wrap 8 (reg gpr rt))))
  (cut-swapped (set-mem 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (bswap 32 (wrap 8 (reg gpr rt)))))
  (cut-address (set-reg gpr rt (mem 32 (wrap 16 (+ (reg gpr ra) (reg gpr rb))))))
  (cut-index (set-reg gpr rt (mem 32 (wrap 32 (+ (reg gpr ra) (wrap 16 (reg gpr rb)))))))
  (cut-update (let ((ea (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))
                (set-reg gpr rt (mem 32 ea))
                (set-reg gpr ra (wrap 16 ea))))
  (cut-sign (set-reg gpr rt (wrap 24 (sext 16 (mem 16 (wrap 32 (+ (reg gpr ra) (reg gpr rb))))))))
  (long-sign (set-reg gpr rt (sext 16 (mem 16 (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))))
  (long-update (set-reg gpr rt (mem 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb)))))
               (set-reg gpr ra (+ (reg gpr ra) (reg gpr rb)))))
(in-package :rec)
(dolist (n '(cut-nothing cut-no-sign cut-loaded cut-stored cut-swapped cut-address cut-index cut-update cut-sign long-sign
             long-update))
  (format t "~A: ~:[no one access~;one access~]~%" n
          (rec-access-of (find-insn 'isa.ppc::ppu (intern (symbol-name n) :isa.ppc)) 'isa.ppc::ppu)))
