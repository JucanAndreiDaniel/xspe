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
(when (isa.ppc::ppu-model-has :ppc64)
  (format t "hw-loads:~{ ~A~}~%" (only-memory-names 'isa.ppc::ppu '(isa.ppc::fpr isa.ppc::vr) nil)))
;; LFD and STFD only read MSR (a declared register) and access memory; PSQ_L also reads GQR from ppu-spr,
;; DCBZ is a function of the machine's, LWARX and STWCX. have the reservation, the last ones no access at all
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
;; the facts as DEFINE-REC-ACCESS-EMITTER binds them, on encoded instruction words: catches swapped value/base,
;; dropped signed/swap/update/base-zero/indexed/disp fields, or missing 64-bit accesses
(define-rec-access-emitter (onlymem-emit at i insn step-addr) isa.ppc::ppu
    (:decode isa.ppc:ppu-decode :temps 4)
  (format t "w=~D st=~D sgn=~D swp=~D upd=~D b0=~D idx=~D val=~D base=~D ix=~D disp=~X~%"
          width store signed swap update base-zero indexed value base index disp))

(defun onlymem-d (op r a d)
  (logior (ash op 26) (ash r 21) (ash a 16) (logand d #xFFFF)))
(defun onlymem-ds (op r a ds sub)
  (logior (ash op 26) (ash r 21) (ash a 16) (logand ds #xFFFC) sub))
(defun onlymem-x (op r a b xo)
  (logior (ash op 26) (ash r 21) (ash a 16) (ash b 11) (ash xo 1)))

(dolist (case (append
               (list (list "lbz"    (onlymem-d  34  3  5 -4))
                     (list "lbz0"   (onlymem-d  34  3  0 12))
                     (list "lbzu"   (onlymem-d  35  4  6 16))
                     (list "lwzx"   (onlymem-x  31  7  8  9  23))
                     (list "lha"    (onlymem-d  42 10 11 -8))
                     (list "lhbrx"  (onlymem-x  31 12 13 14 790))
                     (list "stw"    (onlymem-d  36 15 16 32))
                     (list "stwu"   (onlymem-d  37 17 18 -16))
                     (list "stwbrx" (onlymem-x  31 19 20 21 662))
                     (list "lmw"    (onlymem-d  46  3  4  0))
                     (list "add"    (onlymem-x  31  3  4  5 266)))
               (when (isa.ppc::ppu-model-has :ppc64)
                 (list (list "ld"     (onlymem-ds 58  3  5 24 0))
                       (list "ldu"    (onlymem-ds 58  4  6 -8 1))
                       (list "lwa"    (onlymem-ds 58  7  8 16 2))
                       (list "std"    (onlymem-ds 62  9 10 40 0))
                       (list "stdx"   (onlymem-x  31 11 12 13 149))
                       (list "ldbrx"  (onlymem-x  31 14 15 16 532))
                       (list "stdbrx" (onlymem-x  31 17 18 19 660))))))
  (format t "emit ~A: " (first case))
  (unless (onlymem-emit 0 0 (second case) 0 t)
    (format t "nil~%")))

;; register-count path (emit = nil): base-zero with r0 skips counting r0, indexed counts index too
(dolist (case (list (list "lbz0" (onlymem-d 34  3  0 12))
                    (list "lwzx" (onlymem-x 31  7  8  9 23))
                    (list "stw"  (onlymem-d 36 15 16 32))))
  (dotimes (g 32) (setf (aref *rec-uses* g) 0))
  (setq *rec-temps-max* 0)
  (let ((ok (onlymem-emit 0 0 (second case) 0 nil)))
    (format t "count ~A: ~A temps=~D regs=~{ r~D~}~%" (first case) ok *rec-temps-max*
            (loop for g below 32 when (> (aref *rec-uses* g) 0) collect g))))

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
;; synthetic narrowing-wrap bodies must come out as no access (REC-ACCESS-OF -> nil),
;; and incf / core::mem-cas beside a load must not pass REC-ONLY-MEMORY-P
(defppu onlymem-narrow-64 ((5 6) "rt:5 ra:5 d:16")
  (ppu-commit (set-reg gpr rt (wrap 32 (mem 64 (ea-d ra d))))))
(defppu onlymem-incf-load ((5 6) "rt:5 ra:5 d:16")
  (let ((ea (ea-d ra d)))
    (incf (ppu-ctr cpu))
    (ppu-commit (set-reg gpr rt (mem 32 ea)))))
(defppu onlymem-cas-load ((5 6) "rt:5 ra:5 d:16")
  (let ((ea (ea-d ra d)))
    (core::mem-cas 32 ea 0 1)
    (ppu-commit (set-reg gpr rt (mem 32 ea)))))
(in-package :rec)
(dolist (n '(cut-nothing cut-no-sign cut-loaded cut-stored cut-swapped cut-address cut-index cut-update cut-sign long-sign
             long-update))
  (format t "~A: ~:[no one access~;one access~]~%" n
          (rec-access-of (find-insn 'isa.ppc::ppu (intern (symbol-name n) :isa.ppc)) 'isa.ppc::ppu)))
(format t "ONLYMEM-NARROW-64: ~A~%" (rec-access-of (find-insn 'isa.ppc::ppu 'isa.ppc::onlymem-narrow-64) 'isa.ppc::ppu))
(dolist (n '(isa.ppc::onlymem-incf-load isa.ppc::onlymem-cas-load))
  (format t "~A: ~A~%" (symbol-name n) (rec-only-memory-p (find-insn 'isa.ppc::ppu n) 'isa.ppc::ppu nil :stores t)))
