;;;; rsxgpu.lisp - differential GPU tests: RSX programs through the reference interpreters and through SPIR-V (isel_rsxspv_gpu).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Prints, for rsxgpu.cmake to write (tests/isel/fileout.lisp), pseudo-random straight-line vertex and
;;;; fragment programs and structured fragment programs, each translated in
;;;; the harness mode (a compute shader on a storage buffer, set 2), with 64
;;;; invocations' inputs and what the reference interpreters (VP-RUN,
;;;; FP-RUN) compute for them. gpurun.c runs the modules on the device and
;;;; compares, within a tolerance for transcendentals and fused multiply-adds.
;;;; Random fragment programs keep halves (H6..H9, in R3 and R4) apart from
;;;; the R registers they compare (R0, R2): a half's packed bits read as an
;;;; f32 magnify the last bit of a rounding difference.

(in-package :isel)

;; *SEED* is tile.lisp's (isel, loaded first: a DEFVAR here never set it), so these samples continue its sequence
;; RND is tile.lisp's
(defun pick (list) (nth (mod (rnd 16) (length list)) list))
(defun chance (percent) (< (mod (rnd 16) 100) percent))
(defun rfloat (lo hi)
  "a float in [LO, HI) on a grid of 1/64, sometimes a whole number"
  (let ((x (+ lo (/ (float (mod (rnd 16) (round (* 64 (- hi lo))))) 64.0))))
    (if (chance 20) (float (round x)) x)))
(defun swz () (coerce (loop repeat 4 collect (char "xyzw" (rnd 2))) 'string))
(defun mask () (coerce (loop for c across "xyzw" when (chance 60) collect c) 'string))

(defconstant +n+ 64)
(defvar *rkey* (make-rsx-shade-key))
(defvar *rslots* (make-array 256 :element-type 'u32 :initial-element 0))
(defvar *cases* nil)

(defun write-words (name ext words)
  "WORDS (a list or vector of u32) as little-endian bytes"
  (file-out-words (format nil "~A.~A" name ext) words))

(defun vec4-words (v) (loop for k below 4 collect (vec4-ref v k)))

(defun write-case (name nwords inputs outputs mask u0 u1)
  "INPUTS and OUTPUTS: per invocation, alists slot -> vec4"
  (write-words name "spv" (loop for i below nwords collect (aref *gs-words* i)))
  (write-words name "u0" u0)
  (write-words name "u1" u1)
  (flet ((buffer (with-outputs)
           (loop for g below +n+
                 append (loop for s below 64
                              append (vec4-words
                                      (or (cdr (assoc s (nth g inputs)))
                                          (and with-outputs (cdr (assoc s (nth g outputs))))
                                          0))))))
    (write-words name "in" (buffer nil))
    (write-words name "want" (buffer t)))
  (push (format nil "~A ~D ~8,'0X 1e-4 2e-3" name +n+ mask) *cases*))

;;; ---- vertex programs -----------------------------------------------------------------------------

(defparameter *vec-ops* '(isa.rsx::vmov isa.rsx::vmul isa.rsx::vadd isa.rsx::vmad isa.rsx::vdp3 isa.rsx::vdph
                          isa.rsx::vdp4 isa.rsx::vdst isa.rsx::vmin isa.rsx::vmax isa.rsx::vslt isa.rsx::vsge
                          isa.rsx::vfrc isa.rsx::vflr isa.rsx::vseq isa.rsx::vsfl isa.rsx::vsgt isa.rsx::vsle
                          isa.rsx::vsne isa.rsx::vstr isa.rsx::vssg isa.rsx::vnop))
(defparameter *sca-ops* '(isa.rsx::snop isa.rsx::smov isa.rsx::srcp isa.rsx::srcc isa.rsx::srsq isa.rsx::sexp
                          isa.rsx::slog isa.rsx::slit isa.rsx::slg2 isa.rsx::sex2 isa.rsx::ssin isa.rsx::scos))

(defun vp-src ()
  (case (rnd 2)
    ((0 1) (isa.rsx::vp-src-bits :temp (rnd 2) :swz (swz) :neg (chance 25)))
    (2 (isa.rsx::vp-src-bits :input 0 :swz (swz) :neg (chance 25)))
    (t (isa.rsx::vp-src-bits :const 0 :swz (swz) :neg (chance 25)))))

(defun random-vp ()
  (append
   (loop for k below 4 collect (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :dtmp k :isrc k
                                                     :src0 (isa.rsx::vp-src-bits :input 0)))
   (loop repeat 8
         collect (let ((cc (chance 15)))
                   (isa.rsx::vp-assemble
                    :vec (pick *vec-ops*) :dtmp (if cc 63 (rnd 2)) :vmask (let ((m (mask))) (if (string= m "") "x" m))
                    :sca (pick *sca-ops*) :stmp (rnd 2) :smask (mask)
                    :src0 (vp-src) :src1 (vp-src) :src2 (vp-src) :isrc (rnd 3) :csrc (rnd 3)
                    :abs0 (chance 15) :abs1 (chance 15) :abs2 (chance 15) :sat (chance 15)
                    :cct (and (not cc) (chance 25)) :cond (+ 1 (mod (rnd 4) 6)) :csw (swz))))
   (loop for k below 4 collect (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst k
                                                     :src0 (isa.rsx::vp-src-bits :temp k) :end (= k 3)))))

(defun vp-case (name insns)
  (let ((prog (make-array 2176 :element-type '(unsigned-byte 32) :initial-element 0))
        (consts (loop for c below 8 collect (vec4 (rfloat -2.0 2.0) (rfloat -2.0 2.0) (rfloat -2.0 2.0) (rfloat -2.0 2.0))))
        (inputs nil) (outputs nil))
    (loop for i in insns for s from 0
          do (dotimes (k 4) (setf (aref prog (+ (* 4 s) k)) (ldb (byte 32 (* 32 (- 3 k))) i))))
    (setf (rsk-output-mask *rkey*) #xFFFFFFFF)
    (setq *gs-use-iface* 1 *gs-harness* 1 *gs-nan-preserve* 1 *gs-denorm-preserve* 0 *gs-allow-fpow* 1)
    (let* ((ok (rsxgrv-vp-stage-graph prog 0 1000 *rkey* *gs-iface* 1))
           (nw (if (= ok 1) (grvspv-compile-vs) 0)))
      (setq *gs-use-iface* 0 *gs-harness* 0)
      (when (= nw 0) (error "vp-case ~A failed: rsxgrv=~D grvspv=~D kind=~D" name *rsxgrv-why* *grvspv-why* *grvspv-why-kind*))
      (dotimes (g +n+)
        (let ((sh (make-shade))
              (in (loop for s below 16 collect (cons s (vec4 (rfloat -4.0 4.0) (rfloat -4.0 4.0) (rfloat -4.0 4.0)
                                                             (rfloat -4.0 4.0))))))
          (shade-reset sh)
          (dolist (x in) (shade-set-in sh (car x) (cdr x)))
          (loop for c in consts for i from 0 do (shade-set-const sh i c))
          (isa.rsx:vp-run sh prog 0 1000)
          (push in inputs)
          (push (loop for k below 16 collect (cons (+ 32 k) (shade-out sh k))) outputs)))
      (write-case name nw (reverse inputs) (reverse outputs) #xF
                  (append (loop for c in consts append (vec4-words c)) (make-list (* 4 (- 516 8)) :initial-element 0))
                  (make-list (* 4 256) :initial-element 0)))))

;;; ---- fragment programs ---------------------------------------------------------------------------

(defparameter *fp-ops* '(isa.rsx::mov isa.rsx::mul isa.rsx::add isa.rsx::mad isa.rsx::dp3 isa.rsx::dp4 isa.rsx::dst
                         isa.rsx::fmin isa.rsx::fmax isa.rsx::slt isa.rsx::sge isa.rsx::sle isa.rsx::sgt isa.rsx::sne
                         isa.rsx::seq isa.rsx::frc isa.rsx::flr isa.rsx::rcp isa.rsx::rsq isa.rsx::ex2 isa.rsx::lg2
                         isa.rsx::lrp isa.rsx::str isa.rsx::sfl isa.rsx::fcos isa.rsx::fsin isa.rsx::pow isa.rsx::dp2
                         isa.rsx::dp2a isa.rsx::nrm isa.rsx::div isa.rsx::divsq isa.rsx::refl isa.rsx::lit isa.rsx::bem))

(defun fp-src (const-p)
  (cond (const-p (isa.rsx::fp-src-bits :const 0 :swz (swz) :neg (chance 25)))
        ((chance 40) (isa.rsx::fp-src-bits :input 0 :swz (swz) :neg (chance 25)))
        ((chance 25) (isa.rsx::fp-src-bits :temp (+ 6 (rnd 2)) :half t :swz (swz) :neg (chance 25)))
        (t (isa.rsx::fp-src-bits :temp (rnd 2) :swz (swz) :neg (chance 25)))))

(defun random-fp ()
  (let ((slots nil))
    (dotimes (i 10)
      (let* ((c (chance 40)) (k (if c (mod (rnd 2) 3) 9))
             (half (chance 20)))
        (push (isa.rsx::fp-assemble
               (pick *fp-ops*) :dst (if half (+ 6 (rnd 2)) (rnd 2)) :half half :mask (let ((m (mask))) (if (string= m "") "w" m))
               :src0 (fp-src (= k 0)) :src1 (fp-src (= k 1)) :src2 (fp-src (= k 2)) :attr (+ 1 (mod (rnd 4) 13))
               :sat (chance 10) :prec (if (chance 15) (rnd 2) 0) :scale (if (chance 10) (pick '(1 2 5 6)) 0)
               :p0 (if (chance 10) (+ 1 (rnd 2)) 0) :p1 (if (chance 10) (+ 1 (rnd 2)) 0)
               :abs0 (chance 10) :abs1 (chance 10) :setcc (chance 20) :ccm 0
               :cond (if (chance 20) (pick '("lt" "eq" "gt" "lt eq" "gt eq" "lt gt")) "lt eq gt") :csw (swz)
               :end (= i 9))
              slots)
        (when c (push (isa.rsx::fp-constant (rfloat -2.0 2.0) (rfloat -2.0 2.0) (rfloat -2.0 2.0) (rfloat -2.0 2.0))
                      slots))))
    (reverse slots)))

(defun fp-case (name slots)
  (let ((address #x30000) (inputs nil) (outputs nil) (skips nil))
    (loop for w in (isa.rsx::fp-memory-words slots) for a from address by 4 do (mem-write 32 a w))
    (write-words name "fp" (isa.rsx::fp-memory-words slots))
    (file-out-text (format nil "~A.txt" name)
                   (with-output-to-string (f)
                     (let ((s 0))
                       (loop (let ((insn (isa.rsx:fp-fetch address s)))
                               (format f "~2D ~A~%" s (isa.rsx::fp-disassemble insn))
                               (setq s (+ s 1 (isa.rsx:fp-has-constant insn)))
                               (when (logbitp 96 insn) (return)))))))
    (setf (rsk-shader-control *rkey*) #x40 (rsk-targets *rkey*) 4)
    (setq *gs-use-iface* 1 *gs-harness* 1 *gs-nan-preserve* 1 *gs-denorm-preserve* 0 *gs-allow-fpow* 1)
    (let* ((nc (rsxgrv-fp-stage-graph address *rkey* *gs-iface* *rslots*))
           (nw (if (/= nc #xFFFFFFFF) (grvspv-compile-fs) 0)))
      (setq *gs-use-iface* 0 *gs-harness* 0)
      (when (= nw 0) (error "fp-case ~A failed: rsxgrv=~D grvspv=~D kind=~D" name *rsxgrv-why* *grvspv-why* *grvspv-why-kind*))
      (dotimes (g +n+)
        (let ((sh (make-shade))
              (in (append (list (cons 0 (vec4 (rfloat 0.0 64.0) (rfloat 0.0 64.0) (rfloat 0.0 1.0) (rfloat 0.25 2.0))))
                          (loop for s from 1 below 14 collect (cons s (vec4 (rfloat -2.0 2.0) (rfloat -2.0 2.0) (rfloat -2.0 2.0)
                                                                            (rfloat -2.0 2.0))))
                          (list (cons 14 (if (chance 50) (vec4 1.0 1.0 1.0 1.0) (vec4 -1.0 -1.0 -1.0 -1.0)))))))
          (shade-reset sh)
          (dolist (x in) (shade-set-in sh (car x) (cdr x)))
          (isa.rsx:fp-run sh address 1000)
          (push in inputs)
          (push (append (loop for k below 4 for r in '(0 2 3 4) collect (cons (+ 32 k) (shade-temp sh r)))
                        (list (cons 63 (if (= (sh-killed sh) 1) (vec4 1.0 1.0 1.0 1.0) 0))))
                outputs)
          ;; the output lanes that went through a NaN or an infinity (sh-taint): not compared
          (push (loop for s below 64
                      collect (let ((k (- s 32)))
                                (if (and (>= k 0) (< k 4)) (aref (sh-taint sh) (nth k '(0 2 3 4))) 0)))
                skips)))
      (write-words name "skip" (apply #'append (reverse skips)))
      (write-case name nw (reverse inputs) (reverse outputs) (if (string= (subseq name 0 2) "fp") #x80000003 #x8000000F)
                  (make-list (* 4 516) :initial-element 0)
                  (append (make-list (* 4 isel:+rsx-fp-params+) :initial-element 0)
                          (loop for i below nc
                                append (vec4-words (isa.rsx:fp-fetch address (aref *rslots* i))))
                          (make-list (* 4 (- 252 nc)) :initial-element 0))))))

(defun fp-flow-program ()
  "a loop over TEX0..2 (indexed input), a conditional break, nested ifs, a kill and a return"
  (list (isa.rsx::fp-assemble 'isa.rsx::loop :count 3 :start 0 :step 1 :endo 6)
        (isa.rsx::fp-assemble 'isa.rsx::add :dst 0 :src0 (isa.rsx::fp-src-bits :temp 0)
                              :src1 (isa.rsx::fp-src-bits :input 0) :idx t :areg 0)
        (isa.rsx::fp-assemble 'isa.rsx::mov :nodst t :setcc t :src0 (isa.rsx::fp-src-bits :temp 0 :swz "x"))
        (isa.rsx::fp-assemble 'isa.rsx::brk :cond "gt" :csw "x")
        (isa.rsx::fp-assemble 'isa.rsx::ife :cond "lt" :csw "y" :else 5 :endo 6)
        (isa.rsx::fp-assemble 'isa.rsx::mul :dst 2 :src0 (isa.rsx::fp-src-bits :temp 0) :src1 (isa.rsx::fp-src-bits :temp 0))
        (isa.rsx::fp-assemble 'isa.rsx::mov :nodst t :setcc t :src0 (isa.rsx::fp-src-bits :input 0 :swz "w") :attr 1)
        (isa.rsx::fp-assemble 'isa.rsx::kil :cond "lt" :csw "x")
        (isa.rsx::fp-assemble 'isa.rsx::ife :cond "gt" :csw "z" :else 10 :endo 12)
        (isa.rsx::fp-assemble 'isa.rsx::ret :cond "gt" :csw "y")
        (isa.rsx::fp-assemble 'isa.rsx::mov :dst 3 :src0 (isa.rsx::fp-src-bits :input 0) :attr 2)
        (isa.rsx::fp-assemble 'isa.rsx::mov :dst 4 :src0 (isa.rsx::fp-src-bits :input 0 :neg t) :attr 3)
        (isa.rsx::fp-assemble 'isa.rsx::add :dst 0 :src0 (isa.rsx::fp-src-bits :temp 0) :src1 (isa.rsx::fp-src-bits :temp 2)
                              :end t)))

(defun vp-lit-zero-case ()
  "LIT with base 0 (+0, -0, negative clamped) and exponents 0, positive, and negative; o[1]/o[2] check +-inf"
  (let* ((insns (list (isa.rsx::vp-assemble :sca 'isa.rsx::slit :stmp 0 :smask "xyzw"
                                            :src2 (isa.rsx::vp-src-bits :input 0) :isrc 0)
                      (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 0
                                            :src0 (isa.rsx::vp-src-bits :temp 0))
                      (isa.rsx::vp-assemble :vec 'isa.rsx::vsgt :vres t :dst 1
                                            :src0 (isa.rsx::vp-src-bits :temp 0)
                                            :src1 (isa.rsx::vp-src-bits :const 0) :csrc 0)
                      (isa.rsx::vp-assemble :vec 'isa.rsx::vslt :vres t :dst 2
                                            :src0 (isa.rsx::vp-src-bits :temp 0)
                                            :src1 (isa.rsx::vp-src-bits :const 0) :csrc 1 :end t)))
         (prog (make-array 2176 :element-type '(unsigned-byte 32) :initial-element 0))
         (consts (list (vec4 1000.0 1000.0 1000.0 1000.0) (vec4 -1000.0 -1000.0 -1000.0 -1000.0)))
         (vecs (vector (vec4-bits #x3F800000 #x00000000 0 #x00000000) ; +0 ^ +0 -> 1
                       (vec4-bits #x3F800000 #x00000000 0 #x80000000) ; +0 ^ -0 -> 1
                       (vec4-bits #x3F800000 #x80000000 0 #x00000000) ; -0 ^ +0 -> 1
                       (vec4-bits #x3F800000 #x80000000 0 #x80000000) ; -0 ^ -0 -> 1
                       (vec4-bits #x3F800000 #xBF800000 0 #x00000000) ; max(-1,0) ^ +0 -> 1
                       (vec4-bits #x3F800000 #x00000000 0 #x3F000000) ; +0 ^ +0.5 -> 0
                       (vec4-bits #x3F800000 #x00000000 0 #x3F800000) ; +0 ^ +1.0 -> 0
                       (vec4-bits #x3F800000 #x00000000 0 #x40000000) ; +0 ^ +2.0 -> 0
                       (vec4-bits #x3F800000 #x80000000 0 #x3F800000) ; -0 ^ +1.0 -> 0
                       (vec4-bits #x3F800000 #x00000000 0 #xBF000000) ; +0 ^ -0.5 -> +inf
                       (vec4-bits #x3F800000 #x00000000 0 #xBF800000) ; +0 ^ -1.0 -> +inf
                       (vec4-bits #x3F800000 #x00000000 0 #xC0000000) ; +0 ^ -2.0 -> +inf
                       (vec4-bits #x3F800000 #xBF800000 0 #xC0000000) ; max(-1,0) ^ -2.0 -> +inf
                       (vec4-bits #x3F800000 #x80000000 0 #xC0000000) ; -0 ^ -2.0 -> +inf
                       (vec4-bits #x3F800000 #x40000000 0 #x00000000) ; 2 ^ 0 -> 1
                       (vec4-bits #x3F800000 #x40000000 0 #x40400000) ; 2 ^ 3 -> 8
                       (vec4-bits #x3F800000 #x40000000 0 #xC0000000) ; 2 ^ -2 -> 0.25
                       (vec4-bits #x00000000 #x00000000 0 #x00000000))) ; x=0 -> 0
         (inputs nil) (outputs nil))
    (loop for i in insns for s from 0
          do (dotimes (k 4) (setf (aref prog (+ (* 4 s) k)) (ldb (byte 32 (* 32 (- 3 k))) i))))
    (setf (rsk-output-mask *rkey*) #xFFFFFFFF)
    (setq *gs-use-iface* 1 *gs-harness* 1 *gs-nan-preserve* 1 *gs-denorm-preserve* 0 *gs-allow-fpow* 1)
    (let* ((ok (rsxgrv-vp-stage-graph prog 0 1000 *rkey* *gs-iface* 1))
           (nw (if (= ok 1) (grvspv-compile-vs) 0)))
      (setq *gs-use-iface* 0 *gs-harness* 0)
      (when (= nw 0) (error "vp-lit-zero failed: rsxgrv=~D grvspv=~D kind=~D" *rsxgrv-why* *grvspv-why* *grvspv-why-kind*))
      (dotimes (g +n+)
        (let ((sh (make-shade))
              (in (list (cons 0 (aref vecs (mod g (length vecs)))))))
          (shade-reset sh)
          (dolist (x in) (shade-set-in sh (car x) (cdr x)))
          (loop for c in consts for i from 0 do (shade-set-const sh i c))
          (isa.rsx:vp-run sh prog 0 1000)
          (push in inputs)
          (push (loop for k below 16 collect (cons (+ 32 k) (shade-out sh k))) outputs)))
      (write-case "vplit0" nw (reverse inputs) (reverse outputs) #x7
                  (append (loop for c in consts append (vec4-words c)) (make-list (* 4 (- 516 (length consts))) :initial-element 0))
                  (make-list (* 4 256) :initial-element 0)))))

(dotimes (i 24) (vp-case (format nil "vp~2,'0D" i) (random-vp)))
(dotimes (i 24) (fp-case (format nil "fp~2,'0D" i) (random-fp)))
(dotimes (i 4) (fp-case (format nil "flow~D" i) (fp-flow-program)))
(vp-lit-zero-case)
(file-out-text "cases" (with-output-to-string (f) (dolist (c (reverse *cases*)) (format f "~A~%" c))))
(format t "~D cases written~%" (length *cases*))
