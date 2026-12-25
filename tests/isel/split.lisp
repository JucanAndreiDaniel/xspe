;;;; split.lisp - host-neutral generic wide-value split: geometry, SAT proofs (64->2x32, 128->4x32, 32->2x16),
;;;;              and cross-ISA covering with no pair file (VR4300 -> CDC 6600 and VR4300 -> R3000A).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun check-limb-spec (gw hw)
    (multiple-value-bind (l n) (wide-limb-spec gw hw)
      (format t "spec ~D on ~D -> ~Dx~D~%" gw hw n l)))

  (defun check-split-group (title limb-width limbs cases &key fields)
    (let ((ok 0) (fail 0) (*field-widths* fields))
      (dolist (c cases)
        (destructuring-bind (name expr regs) c
          (let ((parts (wide-split expr :limb-width limb-width :limbs limbs)))
            (if (or (null parts) (wide-split-none-p parts))
                (progn (incf fail) (format t "  ~A ~A: not split~%" title name))
                (let ((r (wide-prove-split expr parts :limb-width limb-width
                                           :reg-fields regs :fields fields)))
                  (if (eq (car r) :proved)
                      (incf ok)
                      (progn (incf fail) (format t "  ~A ~A: ~S~%" title name r))))))))
      (format t "~A: ~D/~D proved, ~D failed~%" title ok (length cases) fail)))

  (defun check-wide-pair (title guest host host-isa)
    (let* ((rows (wide-pair-tilings guest host :host-isa host-isa))
           (cov (remove-if-not #'third rows))
           (proofs (prove-wide-pair guest host rows :host-isa host-isa))
           (proved (count :proved proofs :key (lambda (p) (car (second p)))))
           (*print-pretty* nil))
      (format t "~A: ~D one-result instructions, ~D covered~%" title (length rows) (length cov))
      (dolist (r cov)
        (format t "  ~(~A~) cost ~D (~D limbs)~%" (first r) (second r) (length (third r))))
      (dolist (p proofs)
        (unless (eq (car (second p)) :proved)
          (format t "  ~(~A~) ~S~%" (first p) (second p))))
      (format t "~A: ~D of ~D plans proved~%" title proved (length proofs))))

  ;; 1. Limb geometry derived from guest and host register widths
  (check-limb-spec 32 64)
  (check-limb-spec 64 64)
  (check-limb-spec 64 32)
  (check-limb-spec 64 60)
  (check-limb-spec 128 32)
  (check-limb-spec 128 64)
  (check-limb-spec 32 16)
  (check-limb-spec 64 16)

  ;; 2. 64 -> 2x32 exact identities proved by SAT
  (check-split-group
   "64->2x32" 32 2
   `((add64 (+ (:reg a) (:reg b)) (a b))
     (add64-3 (+ (:reg a) (:reg b) 1) (a b))
     (sub64 (- (:reg a) (:reg b)) (a b))
     (neg64 (- (:reg a)) (a))
     (and64 (logand (:reg a) (:reg b)) (a b))
     (or64 (logior (:reg a) (:reg b)) (a b))
     (xor64 (logxor (:reg a) (:reg b)) (a b))
     (not64 (lognot (:reg a)) (a))
     (sext32 (sext 32 (:reg a)) (a))
     (sext16 (sext 16 (:reg a)) (a))
     (wrap32 (wrap 32 (:reg a)) (a))
     (shl-13 (ash (:reg a) 13) (a))
     (shl-41 (ash (:reg a) 41) (a))
     (shr-u-13 (ash (wrap 64 (:reg a)) -13) (a))
     (shr-u-41 (ash (wrap 64 (:reg a)) -41) (a))
     (shr-s-13 (ash (sext 64 (:reg a)) -13) (a))
     (shr-s-41 (ash (sext 64 (:reg a)) -41) (a))
     (srawi (ash (sext 32 (:reg a)) -7) (a))
     (eq64 (b2i (= (:reg a) (:reg b))) (a b))
     (ne64 (b2i (/= (:reg a) (:reg b))) (a b))
     (ltu64 (b2i (< (:reg a) (:reg b))) (a b))
     (lts64 (b2i (< (sext 64 (:reg a)) (sext 64 (:reg b)))) (a b))
     (leu64 (b2i (<= (:reg a) (:reg b))) (a b))
     (ges64 (b2i (>= (sext 64 (:reg a)) (sext 64 (:reg b)))) (a b))
     (carry64 (carry-out 64 (:reg a) (:reg b) 0) (a b))
     (carry32-cin (carry-out 32 (:reg a) (:reg b) (bit-at (:reg c) 0)) (a b c))
     (ovf64 (add-overflow 64 (:reg a) (:reg b) 0) (a b))
     (bit-at-lo (bit-at (:reg a) 5) (a))
     (bit-at-hi (bit-at (:reg a) 47) (a))
     (bit-field-lo (bit-field (:reg a) 4 12) (a))
     (bit-field-hi (bit-field (:reg a) 36 12) (a))
     (dpb-hi (dpb (:reg b) (byte 8 40) (:reg a)) (a b))
     (mul-u32 (* (wrap 32 (:reg a)) (wrap 32 (:reg b))) (a b))
     (mul-s32 (* (sext 32 (:reg a)) (sext 32 (:reg b))) (a b))
     (bswap64 (bswap 64 (:reg a)) (a))
     (le-mem64 (le-mem 64 (:reg a)) (a))))

  ;; 3. WIDE-SEXT-P sign-extension predicate
  (format t "sext-p sext32: ~A, add64: ~A, sext32-128: ~A~%"
          (wide-sext-p '(sext 32 (+ (:reg a) (:reg b))) :limb-width 32 :limbs 2)
          (wide-sext-p '(wrap 64 (+ (:reg a) (:reg b))) :limb-width 32 :limbs 2)
          (wide-sext-p '(sext 32 (:reg a)) :limb-width 32 :limbs 4))

  ;; 4. 128 -> 4x32 multi-limb exact identities proved by SAT
  (check-split-group
   "128->4x32" 32 4
   `((add128 (+ (:reg a) (:reg b)) (a b))
     (sub128 (- (:reg a) (:reg b)) (a b))
     (and128 (logand (:reg a) (:reg b)) (a b))
     (or128 (logior (:reg a) (:reg b)) (a b))
     (xor128 (logxor (:reg a) (:reg b)) (a b))
     (not128 (lognot (:reg a)) (a))
     (sext32-128 (sext 32 (:reg a)) (a))
     (sext64-128 (sext 64 (:reg a)) (a))
     (wrap64-128 (wrap 64 (:reg a)) (a))
     (eq128 (b2i (= (:reg a) (:reg b))) (a b))
     (ne128 (b2i (/= (:reg a) (:reg b))) (a b))
     (ltu128 (b2i (< (:reg a) (:reg b))) (a b))
     (lts128 (b2i (< (sext 128 (:reg a)) (sext 128 (:reg b)))) (a b))
     (shl128-37 (ash (:reg a) 37) (a))
     (shr128-u-70 (ash (wrap 128 (:reg a)) -70) (a))
     (shr128-s-70 (ash (sext 128 (:reg a)) -70) (a))
     (bit-at-100 (bit-at (:reg a) 100) (a))
     (dpb-72 (dpb (:reg b) (byte 8 72) (:reg a)) (a b))
     (bswap128 (bswap 128 (:reg a)) (a))
     (vmap8 (vmap 8 (lambda (x y) (wrap 8 (+ x y))) (:reg a) (:reg b)) (a b))
     (vmap16 (vmap 16 (lambda (x y) (wrap 16 (+ x y))) (:reg a) (:reg b)) (a b))
     (vmap32 (vmap 32 (lambda (x y) (wrap 32 (+ x y))) (:reg a) (:reg b)) (a b))
     (vmap64 (vmap 64 (lambda (x y) (wrap 64 (+ x y))) (:reg a) (:reg b)) (a b))
     (vmap64-sext32 (vmap 64 (lambda (x) (wrap 64 (sext 32 x))) (:reg a)) (a))
     (vsplat8 (vsplat 8 (wrap 8 (:reg a))) (a))
     (vsplat16 (vsplat 16 (wrap 16 (:reg a))) (a))
     (vsplat32 (vsplat 32 (wrap 32 (:reg a))) (a))
     (lane-le-8 (lane-le 8 (:reg a) 11) (a))
     (lane-le-16 (lane-le 16 (:reg a) 5) (a))
     (lane-le-32 (lane-le 32 (:reg a) 3) (a))
     (set-lane-le-8 (set-lane-le 8 (:reg a) 11 (:reg b)) (a b))
     (set-lane-le-16 (set-lane-le 16 (:reg a) 5 (:reg b)) (a b))
     (set-lane-le-32 (set-lane-le 32 (:reg a) 3 (:reg b)) (a b))
     (bswap-smem128 (bswap 128 (smem-read 128 (:reg a) 18)) (a))))

  ;; 5. 32 -> 2x16 non-32-bit limb width proved by SAT
  (check-split-group
   "32->2x16" 16 2
   `((add32-16 (+ (:reg a) (:reg b)) (a b))
     (sub32-16 (- (:reg a) (:reg b)) (a b))
     (lts32-16 (b2i (< (sext 32 (:reg a)) (sext 32 (:reg b)))) (a b))
     (bswap32-16 (bswap 32 (:reg a)) (a))))

  ;; 6. Host-neutral cross-ISA covering and SAT proof with no pair file:
  ;;    64-bit VR4300 on 60-bit CDC 6600 (2x32 in X registers) and on 32-bit R3000A (2x32)
  (check-wide-pair "vr4300 -> cdc6600" 'isa.mips::vr4300 (c60-host 'isa.cdc60::cdc6600) 'isa.cdc60::cdc6600)
  (check-wide-pair "vr4300 -> r3000a" 'isa.mips::vr4300 (mips-host 'isa.mips::r3000a) 'isa.mips::r3000a)

  ;; 7. :gpr-seq sequential guards for limbs > 2 (keeping 2-limb 64->32 free of :gpr-seq)
  (let* ((dadd (find-insn 'isa.mips::vr4300 'isa.mips::dadd))
         (f4 '((isa.mips::rd . 5) (isa.mips::rs . 5) (isa.mips::rt . 5)))
         (g-none (multiple-value-list
                  (wide-sequential-guards 'rt (list '(:reg ra) '(:reg (+ 128 ra))
                                                    '(:reg (+ 256 ra)) '(:reg (+ 384 ra)))
                                          :reg-stride 128)))
         (g-diff (multiple-value-list
                  (wide-sequential-guards 'rt (list '(:reg ra) '(:reg (+ 128 ra))
                                                    '(:reg (+ 256 ra)) '(logior (:reg (+ 384 ra)) (:reg ra)))
                                          :reg-stride 128)))
         (g-self (wide-sequential-guards 'rt (list '(:reg rt) '(:reg (+ 128 ra))
                                                   '(:reg (+ 256 ra)) '(logior (:reg (+ 384 ra)) (:reg rt)))
                                         :reg-stride 128)))
    (multiple-value-bind (ws4 gs4)
        (wide-gpr-writes dadd 'isa.mips::rd '(+ (:reg isa.mips::rs) (:reg isa.mips::rt))
                         :limb-width 32 :limbs 4 :reg-stride 128 :fields f4 :isa 'isa.mips::vr4300)
      (multiple-value-bind (ws4-self gs4-self)
          (wide-gpr-writes dadd 'isa.mips::rs '(+ (:reg isa.mips::rs) (:reg isa.mips::rt))
                           :limb-width 32 :limbs 4 :reg-stride 128 :fields f4 :isa 'isa.mips::vr4300)
        (multiple-value-bind (ws4-sext gs4-sext)
            (wide-gpr-writes dadd 'isa.mips::rd '(sext 32 (:reg isa.mips::rs))
                             :limb-width 32 :limbs 4 :reg-stride 128 :fields f4 :isa 'isa.mips::vr4300)
          (multiple-value-bind (ws2 gs2)
              (wide-gpr-writes dadd 'isa.mips::rd '(+ (:reg isa.mips::rs) (:reg isa.mips::rt))
                               :limb-width 32 :limbs 2 :reg-stride 32 :fields f4 :isa 'isa.mips::vr4300)
            (format t "gpr-seq guards: lane=~S cross=~S self=~S~%" g-none g-diff g-self)
            (format t "gpr-seq writes: 4x32-add=~S/~S 4x32-self=~S/~S 4x32-sext=~S/~S 2x32-add=~S/~S~%"
                    (mapcar #'caar ws4) gs4
                    ws4-self gs4-self
                    (mapcar #'caar ws4-sext) gs4-sext
                    (mapcar #'caar ws2) gs2)))))))

;; a form that the splitter has no case for is split as another form that a rewrite says it is. Two such heads that
;; rewrite to each other, at once or below a form that has a case, end with nil and do not go round for ever
(let ((*rewrites* (append '((one (x) (head-one x) (logxor x 1))
                            (a-b (x) (head-a x) (head-b x)) (b-a (x) (head-b x) (head-a x))
                            (c-d (x) (head-c x) (head-d x)) (d-c (x) (head-d x) (logxor (head-c x) 1)))
                          *rewrites*)))
  (dolist (x '((head-one (:reg r)) (head-a (:reg r)) (head-c (:reg r)) (logxor (head-one (:reg r)) (head-one (:reg s)))))
    (format t "by a rewrite: ~(~S~) -> ~(~S~)~%" x (wide-split x))))
