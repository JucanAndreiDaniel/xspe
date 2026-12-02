;; a 24-bit depth kept in a 32-bit float (a D32_SFLOAT image standing for a
;; D24 one): every value through the unorm-to-float conversion the format
;; plans make (x / (2^24 - 1)) and back (TEXFMT-F32-UNORM), lowered to C,
;; and the values outside [0, 1]

(in-package :core)

(defun to-f32 (x)
  (declare (type (unsigned-byte 24) x))
  (f32-bits (/ (float x 1.0) 16777215.0)))

(defun line (label x)
  (declare (type u32 x))
  (host-write-string label)
  (host-write-string " ")
  (host-write-hex x 6)
  (host-newline))

(define-entry main "main" ()
  (let ((wrong 0) (first-wrong 0))
    (declare (type u32 wrong first-wrong))
    (dotimes (x (ash 1 24))
      (unless (= (texfmt-f32-unorm (to-f32 x) 24) x)
        (when (= wrong 0) (setq first-wrong x))
        (setq wrong (+ wrong 1))))
    (host-write-string "24-bit values that do not come back: ")
    (host-write-udec wrong)
    (host-write-string " (first ")
    (host-write-hex first-wrong 6)
    (host-write-string ")")
    (host-newline))
  (line "-0.5 ->" (texfmt-f32-unorm (f32-bits -0.5) 24))
  (line "1.5 ->" (texfmt-f32-unorm (f32-bits 1.5) 24))
  (line "NaN ->" (texfmt-f32-unorm #x7FC00000 24))
  (line "0.5 ->" (texfmt-f32-unorm (f32-bits 0.5) 24))
  (line "16-bit 0.5 ->" (texfmt-f32-unorm (f32-bits 0.5) 16)))
