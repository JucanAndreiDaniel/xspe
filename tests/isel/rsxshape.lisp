;; Shapes of several fragment-program instructions as one expression
;; (src/isel/rsxspvshape.lisp), covered by the SPIR-V float tiles: FLR then
;; ADD of the negated floor is FRC, one GLSL.std.450 Fract where it took two
;; operations; the composed expressions agree with the interpreter on random
;; registers. Then the bilinear shape: a program's four nearest taps weighted
;; by hand for one linear sample, only with 8-bit weights, within 2^-8 of
;; the taps' range; and the draw conditions its unit must hold

(in-package :isel)

(setq *print-pretty* nil)

(defun shape-program (address slots)
  (loop for w in (isa.rsx::fp-memory-words slots) for a from address by 4 do (mem-write 32 a w)))

(defun shape-of (address slots)
  (shape-program address slots)
  (fp-shape address))

(defun shape-line (label shape reg lane)
  (let ((e (third (find-if (lambda (x) (and (= (first x) reg) (= (second x) lane))) shape))))
    (multiple-value-bind (cost plan) (fp-shape-cover e)
      (format t "~A: R~D.~C = ~S~%  cover cost ~A ops ~S~%" label reg (char "xyzw" lane) e cost (plan-ops plan))
      (plan-ops plan))))

(defparameter *flr-add*
  (list (isa.rsx::fp-assemble 'isa.rsx::flr :dst 1 :src0 (isa.rsx::fp-src-bits :temp 0))
        (isa.rsx::fp-assemble 'isa.rsx::add :dst 2 :src0 (isa.rsx::fp-src-bits :temp 0)
                              :src1 (isa.rsx::fp-src-bits :temp 1 :neg t) :end t)))
(defparameter *frc*
  (list (isa.rsx::fp-assemble 'isa.rsx::frc :dst 2 :src0 (isa.rsx::fp-src-bits :temp 0) :end t)))

(let ((a (shape-line "flr, add" (shape-of #x30000 *flr-add*) 2 0))
      (b (shape-line "frc" (shape-of #x31000 *frc*) 2 0)))
  (format t "the same host operations: ~A~%" (if (equal a b) "yes" "no")))

;; the composition against the interpreter: R0 random, every written lane
(defvar *seed* 20261203)
(defun rnd-f32 ()
  (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
  (f32-bits (/ (float (- (ldb (byte 16 40) *seed*) 32768) 1.0) 997.0)))

(let ((shape (shape-of #x30000 *flr-add*)) (bad 0))
  (dotimes (k 64)
    (let ((r0 (list (rnd-f32) (rnd-f32) (rnd-f32) (rnd-f32))) (sh (make-shade)))
      (shade-reset sh)
      (shade-set-temp sh 0 (vec4-bits (first r0) (second r0) (third r0) (fourth r0)))
      (isa.rsx:fp-run sh #x30000 100)
      (dolist (w shape)
        (let ((want (vec4-ref (shade-temp sh (first w)) (second w)))
              (got (eval `(let ,(loop for l below 4 collect (list (intern (format nil "R0.~C" (char "XYZW" l)) :isel) (nth l r0)))
                            (declare (ignorable ,@(loop for l below 4 collect (intern (format nil "R0.~C" (char "XYZW" l)) :isel))))
                            ,(third w)))))
          (unless (= want got) (incf bad))))))
  (format t "64 random R0: ~D lanes differ from the interpreter~%" bad))

;; what the check refuses: a pattern that is not its replacement (x - floor(x) for x + floor(x))
(let ((bad (shape-check 'wrong '(x) '(fadd :f32 :rne x (fround-int :f32 :rdn x)) '(fsub :f32 :rne x (fround-int :f32 :rdn x)))))
  (format t "x + floor(x) as x - floor(x): ~:[proved~;refused, at ~:*~{~(~A~) ~8,'0X~^, ~}~]~%"
          (and bad (loop for (v x) in (second bad) append (list v x)))))
;; and the first shape's own check: for any a and b, not only b = floor(a)
(format t "a + -b = a - b for any a, b (every pair of special values): ~:[holds~;fails~]~%"
        (shape-check 'general '(a b) '(fadd :f32 :rne a (logxor b 2147483648)) '(fsub :f32 :rne a b)))

;; ---- the bilinear shape: a hand-filtering program's four taps for one linear sample -----------
;; (synthetic: no real program filtering this way is known yet)
(format t "~%subTexelPrecisionBits of this build: ~D, so its bilinear shape: ~A~%"
        (isa.vk::vk-limit isa.vk::sub-texel-precision-bits)
        (if (assoc 'bilinear *shapes*) "defined" "none (taken from 8 bits only)"))

(defun bilinear-cover (shape lane)
  "(cost samples other-operations) of the cover of lane LANE of R0 in SHAPE"
  (multiple-value-bind (cost plan)
      (fp-shape-cover (third (find-if (lambda (x) (and (= (first x) 0) (= (second x) lane))) shape)))
    (let* ((ops (plan-ops plan)) (samples (count "OpImageSampleExplicitLod" ops :test #'equal)))
      (list cost samples (- (length ops) samples)))))

(defun bilinear-line (label slots)
  "LABEL, then the cover of R0's lanes: cost, samples and other operations, once when the four
   lanes' are the same"
  (let* ((shape (shape-of #x32000 slots)) (covers (loop for lane below 4 collect (bilinear-cover shape lane))))
    (if (every (lambda (c) (equal c (first covers))) covers)
        (format t "~A: R0.x to R0.w each cost ~{~A, samples ~D, other operations ~D~}~%" label (first covers))
        (format t "~A:~{ R0.~{~C cost ~A, samples ~D, other operations ~D~}~^;~}~%" label
                (loop for c in covers for lane from 0 collect (cons (char "xyzw" lane) c))))))

(bilinear-line "the hand-filtering program without the shape" (bilinear-program))
;; the shape as a device with 8-bit weights has it, its check run (300 random cases)
(eval (bilinear-defshape 8 300))
(bilinear-line "with the 8-bit shape" (bilinear-program))
;; what it must not match: taps on the texels' corners, an inverse size that is not the size's
(bilinear-line "taps on corners" (bilinear-program :centre nil))
(bilinear-line "a step of 1/12 on a 13-texel row" (bilinear-program :inverse-width 12))
;; that one is its guard's: the pattern matches, the inverse 1/12 is not 13's
(let ((s (assoc 'bilinear *shapes*))
      (e (third (find-if (lambda (x) (and (= (first x) 0) (= (second x) 0)))
                         (shape-of #x32000 (bilinear-program :inverse-width 12))))))
  (format t "  its pattern ~:[does not match~;matches~]; the shape is ~:[taken~;refused~]~%"
          (not (eq (unify (third s) e (second s) nil) :fail)) (null (shape-alternatives e :f32))))

;; how far the linear sample is from the hand's (hundredths of an 8-bit UNORM step), and whether
;; every case is within 2^-8 of its taps' range: 8-bit weights are, the spec's 4-bit ones are not
(dolist (bits '(8 4))
  (multiple-value-bind (worst bad) (bilinear-error bits 1000 8)
    (format t "~D-bit weights, 1000 cases: the largest difference ~D.~2,'0D steps; " bits (floor worst 100) (mod worst 100))
    (if bad
        (progn
          (format t "beyond 2^-8 of its taps' range first on ~Dx~D texels at u ~8,'0X v ~8,'0X, lane ~D: "
                  (getf bad :width) (getf bad :height) (getf bad :u) (getf bad :v) (getf bad :lane))
          (format t "by hand ~8,'0X, linear ~8,'0X~%" (getf bad :hand) (getf bad :linear)))
        (format t "every case within 2^-8 of its taps' range~%"))))

;; ---- a draw's unit as the bilinear shape assumes it (GFX-BILINEAR-REFUSAL) ----------------------
(defun bilinear-unit ()
  "a state whose unit 3 is what the shape's program assumes: a 13 x 7 A8R8G8B8 texture, one
   level, nearest, repeated"
  (let ((g (make-gfx)))
    (setf (gfx-ref g texture 3 enable) 1 (gfx-ref g texture 3 kind) (gfx-code texture-kind d2)
          (gfx-ref g texture 3 format) (core::texfmt-code isa.rsx::rsx-tex-a8r8g8b8)
          (gfx-ref g texture 3 width) 13 (gfx-ref g texture 3 height) 7 (gfx-ref g texture 3 levels) 1
          (gfx-ref g sampler 3 min-filter) (gfx-code filter nearest)
          (gfx-ref g sampler 3 mag-filter) (gfx-code filter nearest)
          (gfx-ref g sampler 3 address-u) (gfx-code address-mode repeat)
          (gfx-ref g sampler 3 address-v) (gfx-code address-mode repeat))
    g))

(defmacro bilinear-case (label &rest changes)
  "LABEL and a function making CHANGES (SETF pairs on unit 3 of G)"
  `(list ,label (lambda (g) (setf ,@changes) g)))

(dolist (c (list (bilinear-case "as the program assumes")
                 (bilinear-case "remapped B G R A (a swizzle: affine)"
                                (gfx-ref g texture 3 swizzle-r) (gfx-code component-swizzle b)
                                (gfx-ref g texture 3 swizzle-b) (gfx-code component-swizzle r))
                 (bilinear-case "with BX2 on every channel (affine)" (gfx-ref g texture 3 control) #xF)
                 (bilinear-case "four levels, the mipmap mode none"
                                (gfx-ref g texture 3 levels) 4 (gfx-ref g sampler 3 mipmap-mode) (gfx-code mipmap-mode none))
                 (bilinear-case "a cube texture" (gfx-ref g texture 3 kind) (gfx-code texture-kind cube))
                 (bilinear-case "disabled" (gfx-ref g texture 3 enable) 0)
                 (bilinear-case "a W32Z32Y32X32 float texture"
                                (gfx-ref g texture 3 format) (core::texfmt-code isa.rsx::rsx-tex-w32-z32-y32-x32-float))
                 (bilinear-case "a DEPTH24_D8 texture"
                                (gfx-ref g texture 3 format) (core::texfmt-code isa.rsx::rsx-tex-depth24-d8))
                 (bilinear-case "a DXT1 texture" (gfx-ref g texture 3 format) (core::texfmt-code isa.rsx::rsx-tex-dxt1))
                 (bilinear-case "a HILO_S8 texture" (gfx-ref g texture 3 format) (core::texfmt-code isa.rsx::rsx-tex-hilo-s8))
                 (bilinear-case "16 texels wide" (gfx-ref g texture 3 width) 16)
                 (bilinear-case "four levels, the mipmap mode nearest"
                                (gfx-ref g texture 3 levels) 4 (gfx-ref g sampler 3 mipmap-mode) (gfx-code mipmap-mode nearest))
                 (bilinear-case "a linear magnification filter" (gfx-ref g sampler 3 mag-filter) (gfx-code filter linear))
                 (bilinear-case "a linear minification filter" (gfx-ref g sampler 3 min-filter) (gfx-code filter linear))
                 (bilinear-case "clamped to the edge across"
                                (gfx-ref g sampler 3 address-u) (gfx-code address-mode clamp-to-edge))
                 (bilinear-case "with border texels" (gfx-ref g texture 3 border) 1)
                 (bilinear-case "with a depth compare" (gfx-ref g sampler 3 compare-enable) 1)
                 (bilinear-case "unnormalized" (gfx-ref g texture 3 unnormalized) 1)
                 (bilinear-case "its red read as signed" (gfx-ref g texture 3 control) #x10)
                 (bilinear-case "sRGB" (gfx-ref g texture 3 srgb) 7)
                 (bilinear-case "sRGB converted by the shader" (gfx-ref g texture 3 control) #x700)
                 (bilinear-case "with alpha kill" (gfx-ref g texture 3 control) #x2000)
                 (bilinear-case "with texels stored as 0 discarded" (gfx-ref g texture 3 zero-discard) 1)))
  (let* ((g (funcall (second c) (bilinear-unit)))
         (r (isa.vk::gfx-bilinear-refusal g 3 (int-to-f :f32 :rne 13) (int-to-f :f32 :rne 7))))
    (format t "unit 3 ~A: ~:[taken~;refused, ~A~]~%" (first c) (/= r 0)
            (and (/= r 0) (second (nth (- r 1) isa.vk::*bilinear-refusals*))))))
