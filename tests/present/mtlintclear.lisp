;;;; mtlintclear.lisp - clears of integer colour targets on the Metal 4 presenter, on defmtl's reference semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The register's bits are an integer; the clear quad's vertices carry it to the shader as a float, and the shader casts
;;;; it back. So here is read what the first vertex holds: a register past the channel's range gives the range's end, and
;;;; a 32-bit one past 2^24 no quad at all, because a float may not hold it (2^24 + 1 is the first that it does not).
;;;; A pass that clears an integer target and its depth keeps the depth's clear as its load action, for the quad draws the
;;;; colour alone. Every clear function made is released by the close, once, and a reset keeps none.

(in-package :present)

(defun clear-line (p g name code reds)
  "clears of the target of format NAME (CODE) with each register of REDS in R, G, B and A: vertex 0's colour, or skipped"
  (setf (gfx-ref g color-target 0 format) code)
  (format t "~A:" name)
  (dolist (red reds)
    (setf (gfx-ref g clear r) (bits-f32 red) (gfx-ref g clear g) (bits-f32 red)
          (gfx-ref g clear b) (bits-f32 red) (gfx-ref g clear a) (bits-f32 red))
    (let ((clears (pr-clears p)) (skipped (pr-skipped p)) (at 0))
      (present-frame p)
      (setq at (present-align p))
      (present-clear p g)
      (cond ((and (= (pr-clears p) (+ clears 1)) (= (pr-skipped p) skipped))
             (format t " ~8,'0X=~{~D~^/~}" red
                     (loop for k below 4 collect (round (bits-f32 (host-mtlp-get (+ at 16 (* 4 k)) 4))))))
            ((and (= (pr-clears p) clears) (= (pr-skipped p) (+ skipped 1)))
             (format t " ~8,'0X=skipped" red))
            (t (format t " ~8,'0X=~D clears, ~D skipped" red (- (pr-clears p) clears) (- (pr-skipped p) skipped))))))
  (terpri))

(defun depth-line (p g name code)
  "a clear of the whole pass, colour and depth, by the first use of a target of format NAME (CODE): what the pass got"
  (present-end-pass p)
  (setf (gfx-ref g color-target 0 format) code (gfx-ref g clear r) (bits-f32 7))
  (let* ((m (mtlm-gfx *mtl-reference-model*)) (draws (gfx-draw-serial m)) (clears (pr-clears p)) (skipped (pr-skipped p)))
    (setf (gfx-clear-aspects m) 0 (gfx-clear-depth m) 0.0)
    (present-clear p g)
    (format t "~A with depth: aspects ~D, depth ~F, ~D draw~:P; ~D clear~:P, ~D skipped~%" name (gfx-clear-aspects m)
            (gfx-clear-depth m) (- (gfx-draw-serial m) draws) (- (pr-clears p) clears) (- (pr-skipped p) skipped))))

(defun run-mtl-integer-clear-test ()
  (present-mtl-trace-reset t)
  (let* ((*mtl-reference-model* (make-mtl-model :arena *present-arena*))
         (*mtl-trace* nil)
         (rc (present-open 64 64 2))
         (p *present*)
         (g (make-gfx)))
    (format t "open ~D~%" rc)
    (setf (gfx-color-target-count g) 1
          (gfx-ref g pass width) 64 (gfx-ref g pass height) 64
          (gfx-ref g attachment 0 address) #x10000000
          (gfx-ref g clear aspects) 1 (gfx-ref g clear attachment) 0
          (gfx-ref g clear write-mask) #xF (gfx-ref g clear stencil-mask) #xFF
          (gfx-ref g clear width) 64 (gfx-ref g clear height) 64)
    (macrolet ((lines (&rest rows)
                 `(progn ,@(loop for (name . reds) in rows
                                 collect `(clear-line p g ,name (mtl-value ,(intern (format nil "MTLPixelFormat~A" name)))
                                                      ',reds)))))
      (lines ("R8Uint" 7 #xFF #x100 #xFFFFFFFF)
             ("R8Sint" #xFFFFFFFD #x7F #x80 #x80000000)
             ("RG16Uint" #xFFFF #x10000)
             ("RGB10A2Uint" 3 #xFFFFFFFF)
             ("R32Uint" 7 #x1000000 #x1000001 #xFFFFFFFF)
             ("R32Sint" #xFFFFFFFD #xFF000000 #xFEFFFFFF #x80000000)))
    ;; only a channel that is written counts: R of the four is masked out
    (setf (gfx-ref g clear write-mask) #xE (gfx-ref g color-target 0 format) (mtl-value MTLPixelFormatRGBA32Uint)
          (gfx-ref g clear r) (bits-f32 #xFFFFFFFF) (gfx-ref g clear g) (bits-f32 1)
          (gfx-ref g clear b) (bits-f32 2) (gfx-ref g clear a) (bits-f32 3))
    (let ((clears (pr-clears p)))
      (present-clear p g)
      (format t "RGBA32Uint without R: ~D clear~%" (- (pr-clears p) clears)))
    ;; depth cleared with the colour: a float target by the pass alone, an integer one by the pass (depth) and a quad
    (setf (gfx-ref g clear write-mask) #xF (gfx-ref g clear aspects) 3 (gfx-ref g clear depth) 0.5
          (gfx-ref g depth-attachment address) #x20000000
          (gfx-ref g depth-target format) (mtl-value MTLPixelFormatDepth32Float))
    (depth-line p g "RGBA8Unorm" (mtl-value MTLPixelFormatRGBA8Unorm))
    (depth-line p g "R8Uint" (mtl-value MTLPixelFormatR8Uint))
    ;; a clear function for each attachment and kind and one for each count, then the close
    (dotimes (att 4) (dotimes (kind 3) (present-clear-typed-fs p att kind)))
    (loop for n from 1 to 4 do (present-clear-fs p n))
    (let ((made (remove 0 (append (list (pr-vs-fn p) (pr-fs-fn p) (pr-vs-lib p) (pr-fs-lib p))
                                  (coerce (pr-cfs-fn p) 'list) (coerce (pr-cfs-lib p) 'list)))))
      (present-mtl-trace-reset t)
      (present-close)
      (format t "functions and libraries: ~D made, ~D released by the close, ~D kept~%" (length made)
              (count-if (lambda (e) (and (consp e) (equal (car e) "release") (member (cadr e) made))) *present-mtl-trace*)
              (+ (count 0 (pr-cfs-fn p) :test #'/=) (count 0 (pr-cfs-lib p) :test #'/=))))
    (fill (pr-cfs-fn p) 1) (fill (pr-cfs-lib p) 1)
    (present-reset p)
    (format t "after a reset: ~D kept~%"
            (+ (count 0 (pr-cfs-fn p) :test #'/=) (count 0 (pr-cfs-lib p) :test #'/=)))))

(run-mtl-integer-clear-test)
