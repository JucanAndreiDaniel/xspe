;; The SPU on the x86-64 table through the generic front (src/isel/front.lisp,
;; spux86.lisp): its 128-bit registers as XMM operands, its local store as a
;; declared space (DEFMEM :space 18 :slot), every covering checked on samples
;; and proved by SAT.
(in-package :isel)

(defun show (what r)
  (let ((*print-pretty* nil))
    (format t "~A: ~(~A~)~%" what (car r))))

;; 1. The local store as a declared space. The guest's access wraps at the
;;    space's end byte by byte; the host's, [base + addr], does not: a host
;;    access is the guest's only where it provably stays inside the space,
;;    as the SPU's quadwords do (addresses masked to 16 bytes).
(show "an aligned quadword load is the host's, byte-swapped"
      (prove-same '(bswap 128 (smem-read 128 (logand (:reg a) #x3FFF0) 18))
                  '(bswap 128 (x86-smem 128 (wrap 18 (logand (:reg a) #x3FFF0)) 18))))
(show "a halfword load at any address (false: it wraps at the end)"
      (prove-same '(smem-read 16 (wrap 18 (:reg a)) 18) '(x86-smem 16 (wrap 18 (:reg a)) 18)))
(show "a halfword load below the last byte"
      (prove-same '(smem-read 16 (wrap 18 (:reg a)) 18) '(x86-smem 16 (wrap 18 (:reg a)) 18)
                  :assume '(< (wrap 18 (:reg a)) #x3FFFF)))
(show "a quadword load at any address (false)"
      (prove-same '(smem-read 128 (wrap 18 (:reg a)) 18) '(x86-smem 128 (wrap 18 (:reg a)) 18)))
(show "the local store is not the flat memory (false)"
      (prove-same '(smem-read 8 (wrap 18 (:reg a)) 18) '(x86-mem 8 (wrap 18 (:reg a)))))
(show "one space is not another (false)"
      (prove-same '(x86-smem 8 (wrap 18 (:reg a)) 18) '(x86-smem 8 (wrap 18 (:reg a)) :wide)))
(show "an aligned quadword store"
      (prove-store-same '(smem-write 128 (logand (:reg a) #x3FFF0) (:reg b) 18)
                        '(x86-sstore 128 (wrap 18 (logand (:reg a) #x3FFF0)) (:reg b) 18)
                        :reg-width 128))
(show "a halfword store at any address (false)"
      (prove-store-same '(smem-write 16 (wrap 18 (:reg a)) (:reg b) 18)
                        '(x86-sstore 16 (wrap 18 (:reg a)) (:reg b) 18)))
(show "a store into another space (false)"
      (prove-store-same '(smem-write 8 (wrap 18 (:reg a)) (:reg b) 18)
                        '(x86-sstore 8 (wrap 18 (:reg a)) (:reg b) :wide)))

;; 2. Every SPU instruction the tiles cover: its plan (128-bit values in XMM
;;    forms the cost model prices), 8 samples of the whole state, then the
;;    proof of each write.
(setq *spu-x86-tilings* (spu-x86-search))
(print-spu-x86 8)
(print-spu-x86-proofs)

;; 3. Mutants: one instruction's plan against another's meaning must be refuted.
(dolist (m '((isa.spu::a . isa.spu::sf) (isa.spu::ah . isa.spu::a) (isa.spu::and . isa.spu::or)
             (isa.spu::xor . isa.spu::andc) (isa.spu::ai . isa.spu::sfi) (isa.spu::andi . isa.spu::andhi)
             (isa.spu::brz . isa.spu::brnz) (isa.spu::il . isa.spu::ilh)))
  (let ((v (second (assoc (car m) *spu-x86-tilings*))))
    (format t "~(~A~)'s plan as ~(~A~): ~(~A~)~%" (car m) (cdr m) (car (prove-spu-variant (cdr m) v)))))
