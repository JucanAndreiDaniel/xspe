;;;; mtlevictgpu.lisp - live Apple GPU test: more targets in one frame than the presenter keeps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

;;; The presenter keeps (PRESENT-TARGETS) targets, and a new one past them takes the place of the one that was used
;;; longest ago. All of these are cleared in one frame, so the evicted ones are in the command buffer that is still
;;; recorded: they are freed when the next frame starts, and not before.

(in-package :present)

(declaim (type core:gfx *mtl-evict-gfx*))
(defvar *mtl-evict-gfx* (make-gfx))

(define-entry main "main" ()
  (when (< (the s32 (present-open 16 16 2)) 0)
    (host-write-string "FAIL: present-open") (host-newline)
    (return-from main 1))
  (let* ((p *present*) (g *mtl-evict-gfx*) (fmt (mtl-value MTLPixelFormatRGBA8Unorm)) (extra 8)
         (n (+ (present-targets) extra)) (during 0) (after 0) (px 0))
    (declare (type u32 extra n during after px))
    (setf (gfx-ref g color-target count) 1
          (gfx-ref g pass width) 16 (gfx-ref g pass height) 16
          (gfx-ref g color-target 0 format) fmt
          (gfx-ref g clear aspects) 1 (gfx-ref g clear write-mask) #xF
          (gfx-ref g clear g) 1.0 (gfx-ref g clear a) 1.0
          (gfx-ref g clear width) 16 (gfx-ref g clear height) 16)
    (dotimes (i n)
      (setf (gfx-ref g attachment 0 address) (+ #x20000000 (* i #x10000)))
      (present-clear p g))
    (setq during (pr-images-released p))
    (present-frame-end p (present-target p (+ #x20000000 (* (- n 1) #x10000)) 16 16 fmt))
    (setq px (host-mtlp-pixel 8 8))
    (present-frame p)
    (setq after (pr-images-released p))
    ;; when both the target table and the retirement list are full, a new target is refused and counted as skipped
    (setf (pr-img-retired-count p) (present-retired-images)
          (gfx-ref g attachment 0 address) (+ #x20000000 (* n #x10000)))
    (present-clear p g)
    (setf (pr-img-retired-count p) 0)
    (present-frame-end p 0)
    (host-write-string "clears past the table: ") (host-write-udec extra)
    (host-write-string ", freed in the frame: ") (host-write-udec during)
    (host-write-string ", after it: ") (host-write-udec after)
    (host-write-string ", overflow skipped: ") (host-write-udec (pr-skipped p))
    (host-write-string ", the last one: #x") (host-write-hex px 8) (host-newline)
    (present-close)
    (unless (and (= during 0) (= after extra) (= (pr-skipped p) 1) (= px #x00FF00FF))
      (host-write-string "FAIL: an evicted target is not freed after its frame") (host-newline)
      (return-from main 1)))
  0)
