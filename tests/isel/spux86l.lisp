;; SPU -> x86-64 lane by lane (src/isel/x86vec.lisp, spux86l.lisp, spux86lp.lisp): the lane
;; tiles read off the SDM, every lane covering, its two SAT proofs, the core identities the
;; cover tries, and mutants the proofs must refute.
(in-package :isel)

;; 1. the lane tiles: each xmm form at each width where its result is a lane map
(let ((*print-pretty* nil))
  (dolist (w '(8 16 32 64))
    (format t "lane tiles of ~D bits: ~D~%" w (length (x86-vec-width-tiles w))))
  (dolist (n '("PADDD.XMM.XMM/M128" "PCMPGTD.XMM.XMM/M128" "PMULLD.XMM.XMM/M128" "PMADDWD.XMM.XMM/M128"
               "PSRAD.XMM.IMM8" "PAVGB.XMM.XMM/M128" "PANDN.XMM.XMM/M128"))
    (let ((tl (find-if (lambda (x) (string= (symbol-name (getf x :op)) n)) (x86-vec-tiles))))
      (format t "~(~A~) ~(~S~): ~S~%" n (getf tl :rkind) (getf tl :body))))
  ;; a form whose lane k reads another lane is no lane map
  (dolist (n '(isa.x86::pshufd.xmm.xmm/m128.imm8 isa.x86::psrldq.xmm.imm8 isa.x86::pmovsxwd.xmm.xmm/m64))
    (let ((f (isa.x86:find-x86-form n)))
      (format t "~(~A~) a lane map at:~{ ~D~}~%" n
              (remove-if-not (lambda (w) (and f (x86-lane-body f w))) '(8 16 32 64))))))

;; 2. the coverings
(print-spu-x86-lane-tilings)

;; 3. their proofs: the lane, and the register against the instruction's semantics
(print-spu-x86-lane-proofs)

;; 4. the identities X86-LANE-ALTERNATIVES uses, over 32-bit lanes (8 and 16 likewise), and
;;    a wrong one of each
(defun show-identity (what a b fields)
  (format t "~A: ~(~A~)~%" what (car (prove-same a b :fields fields))))
(let ((xy '((x . 32) (y . 32))) (xn '((x . 32) (n . 6))))
  (show-identity "unsigned > is signed > of the flipped operands"
                 '(if (> x y) 1 0) '(if (> (sext 32 (logxor x 2147483648)) (sext 32 (logxor y 2147483648))) 1 0) xy)
  (show-identity "  flipped by 2^30 (wrong)"
                 '(if (> x y) 1 0) '(if (> (sext 32 (logxor x 1073741824)) (sext 32 (logxor y 1073741824))) 1 0) xy)
  (show-identity "a shift left past the lane is 0"
                 '(wrap 32 (ash x n)) '(if (> n 31) 0 (wrap 32 (ash x n))) xn)
  (show-identity "an arithmetic shift past the lane is the sign"
                 '(wrap 32 (ash (sext 32 x) (- n))) '(wrap 32 (ash (sext 32 x) (- (if (> n 31) 32 n)))) xn)
  (show-identity "  clamped to 31 (also true)"
                 '(wrap 32 (ash (sext 32 x) (- n))) '(wrap 32 (ash (sext 32 x) (- (if (> n 31) 31 n)))) xn)
  (show-identity "  clamped to 30 (wrong)"
                 '(wrap 32 (ash (sext 32 x) (- n))) '(wrap 32 (ash (sext 32 x) (- (if (> n 31) 30 n)))) xn)
  (show-identity "a narrow sign extension is two shifts"
                 '(wrap 32 (sext 16 x)) '(wrap 32 (ash (sext 32 (wrap 32 (ash x 16))) (- 16))) '((x . 32)))
  (show-identity "the top half's sign extension is one arithmetic shift"
                 '(wrap 32 (sext 16 (bit-field x 16 16))) '(wrap 32 (ash (sext 32 x) (- 16))) '((x . 32)))
  ;; (the count 32 - n of 1 to 32 written (wrap 6 ...) for the prover, which bounds a variable
  ;; shift count by its width)
  (show-identity "a rotate is two shifts"
                 '(rotl 32 x n) '(logior (wrap 32 (ash x n)) (ash x (- (wrap 6 (- 32 n))))) '((x . 32) (n . 5)))
  (show-identity "  with the right shift one short (wrong)"
                 '(rotl 32 x n) '(logior (wrap 32 (ash x n)) (ash x (- (wrap 6 (- 31 n))))) '((x . 32) (n . 5)))
  (show-identity "a 0/1 lane is the all-ones lane shifted down"
                 '(b2i (< x y)) '(wrap 32 (ash (if (< x y) 4294967295 0) (- 31))) xy)
  (show-identity "a complement is an exclusive or with all ones"
                 '(wrap 32 (lognot x)) '(logxor x 4294967295) '((x . 32)))
  (show-identity "a bit field is a shift and a mask"
                 '(bit-field x 5 9) '(logand (wrap 32 (ash x (- 5))) 511) '((x . 32))))

;; 5. mutants: a covering proved with one tile's SDM body changed must be refuted
(defun mutant-proof (name op from to)
  (let* ((row (find name (spu-x86-lane-tilings) :key #'first))
         (w (third row)) (plan (fifth row)) (params (sixth row)) (body (seventh row))
         (tiles (mapcar (lambda (tl)
                          (if (string= (symbol-name (getf tl :op)) op)
                              (list :op (getf tl :op) :rkind (getf tl :rkind) :params (getf tl :params)
                                    :okinds (getf tl :okinds) :body (subst to from (getf tl :body)))
                              tl))
                        (x86-vec-width-tiles w)))
         (host (plan-expr plan tiles #'x86-vec-operand-value)))
    (format t "~(~A~) with ~(~A~)'s ~(~S~) as ~(~S~): ~(~A~)~%" name op from to
            (car (prove-same `(wrap ,w ,body) `(wrap ,w ,host)
                             :fields (append (mapcar (lambda (p) (cons p w)) params)
                                             (spu-x86-lane-fields (find-insn 'isa.spu::spu name))))))))
(mutant-proof 'isa.spu::ai "PADDD.XMM.XMM/M128" '+ '-)
(mutant-proof 'isa.spu::clgt "PCMPGTD.XMM.XMM/M128" '> '>=)
(mutant-proof 'isa.spu::rotmai "PSRAD.XMM.IMM8" 'sext 'wrap)
(mutant-proof 'isa.spu::selb "PANDN.XMM.XMM/M128" 'logand 'logior)
(mutant-proof 'isa.spu::mpyhhu "PSRLD.XMM.IMM8" '- '+)
