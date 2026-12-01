;;;; fp.lisp - the RSX fragment program: encodings, fetch, listings, the interpreter (rsx_fp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rsx)

(defvar *seed* 12345)
(defun rnd (bits)
  "a deterministic pseudo-random integer of BITS bits"
  (let ((r 0))
    (loop for i below (ceiling bits 31)
          do (setq *seed* (mod (+ (* *seed* 1103515245) 12345) 2147483648)
                   r (logior (ash r 31) *seed*)))
    (ldb (byte bits 0) r)))

(defun check (what ok)
  (unless ok (error "FAILED: ~A" what)))

;; every operation decodes to itself, whatever its fields
(dolist (i (isa-insn-list 'rsx-fp))
  (dotimes (k 8)
    (let* ((fields (loop for (f nil w) in (insn-fields i)
                         append (list (intern (symbol-name f) :keyword) (rnd w))))
           (word (apply #'isa-encode 'rsx-fp (insn-name i) fields)))
      (check (insn-name i) (= (fp-decode word) (insn-index i))))))
(format t "decoder: ~D operations decode to themselves~%" (length (isa-insn-list 'rsx-fp)))

;; the halfword swap: a word as stored, as decoded
(mem-write 32 #x1000 #x9E023100)
(format t "fetch: #x9E023100 stored is ~8,'0X~%" (fp-fetch-word #x1000))

;; known encodings
(dolist (i (list (fp-assemble 'mul :dst 1 :src0 (fp-src-bits :input 0) :attr 4 :src1 (fp-src-bits :const 0))
                 (fp-assemble 'add :dst 0 :half t :mask "xyz" :src0 (fp-src-bits :temp 1 :half t)
                              :src1 (fp-src-bits :input 0 :swz "wzyx" :neg t) :attr 1 :sat t)
                 (fp-assemble 'tex :dst 2 :tex 3 :src0 (fp-src-bits :input 0) :attr 5 :prec 1)
                 (fp-assemble 'kil :cond "lt" :csw "w")
                 (fp-assemble 'ife :cond "gt" :ccr 1 :else 5 :endo 8)
                 (fp-assemble 'loop :count 4 :start 0 :step 1 :endo 12)))
  (format t "~32,'0X ~A~%" i (fp-disassemble i)))

;; GTA SA's fragment programs
(defun store-program (address words)
  (loop for w in words for a from address by 4 do (mem-write 32 a w)))

(dolist (p *gta-fps*)
  (destructuring-bind (name address &rest words) p
    (store-program address words)
    (format t "~A at ~8,'0X: ~D slots~%" name address (fp-length address 1024))
    (let ((s 0))
      (loop
        (let ((insn (fp-fetch address s)))
          (format t "  ~2D ~A~%" s (fp-disassemble insn))
          (when (= (fp-has-constant insn) 1)
            (let ((c (fp-fetch address (+ s 1))))
              (format t "     {~{~A~^ ~}}~%" (loop for k below 4 collect (vec4-float c k)))))
          (setq s (+ s 1 (fp-has-constant insn)))
          (when (logbitp 96 insn) (return)))))))

;; the interpreter: textures read their coordinates back (a harness's sampler)
(defun shade-sample (sh unit dim coords lod-kind lod dx dy flags)
  (declare (ignore sh dim lod-kind lod dx dy flags))
  (fmap (c) (fadd :f32 :rne c (fmul :f32 :rne (fconst :f32 0.125) (int-to-f :f32 :rne unit))) coords))

(defun show-regs (sh)
  (dotimes (r 8)
    (let ((v (shade-temp sh r)))
      (unless (= v 0)
        (format t "  R~D ~{~8,'0X~^ ~} (~{~A~^ ~})~%" r (loop for k below 4 collect (vec4-ref v k))
                (loop for k below 4 collect (vec4-float v k)))))))

(dolist (p *gta-fps*)
  (destructuring-bind (name address &rest words) p
    (store-program address words)
    (let ((sh (make-shade)))
      (shade-reset sh)
      (dotimes (i 15) (shade-set-in sh i (vec4 (* 0.25 i) 0.5 (- 1.0 (* 0.0625 i)) 1.0)))
      (format t "~A: ~D instructions~%" name (fp-run sh address 1000))
      (show-regs sh))))

;; halves alias R: H0 is R0's x and y words, H1 its z and w
(let ((sh (make-shade)) (a #x3000))
  (store-program a (fp-memory-words
                    (list (fp-assemble 'mov :dst 1 :half t :src0 (fp-src-bits :input 0) :attr 1)
                          (fp-assemble 'mov :dst 2 :src0 (fp-src-bits :temp 0) :end t))))
  (shade-reset sh)
  (shade-set-in sh 1 (vec4 0.5 0.25 1.0 0.75))
  (fp-run sh a 100)
  (format t "aliasing: H1 = (0.5 0.25 1 0.75) leaves R0 ~32,'0X~%" (shade-temp sh 0)))

;; structured control: a loop of 3 adds 2 each turn, an if picks a branch
(let ((sh (make-shade)) (a #x4000))
  (store-program a (fp-memory-words
                    (list (fp-assemble 'loop :count 3 :start 0 :step 1 :endo 3)
                          (fp-assemble 'add :dst 0 :src0 (fp-src-bits :temp 0) :src1 (fp-src-bits :const 0))
                          (fp-constant 2.0 2.0 2.0 2.0)
                          (fp-assemble 'mov :nodst t :setcc t :src0 (fp-src-bits :temp 0 :neg t))
                          (fp-assemble 'ife :cond "lt" :else 7 :endo 9)
                          (fp-assemble 'mov :dst 1 :src0 (fp-src-bits :const 0))
                          (fp-constant 1.0 1.0 1.0 1.0)
                          (fp-assemble 'mov :dst 1 :src0 (fp-src-bits :const 0))
                          (fp-constant -1.0 -1.0 -1.0 -1.0)
                          (fp-assemble 'kil :cond "gt" :end t))))
  (shade-reset sh)
  (format t "control: ~D instructions, killed ~D~%" (fp-run sh a 100) (sh-killed sh))
  (show-regs sh))
