;;;; winmode.lisp - one PRESENT-VIDEO-MODE above every presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each presenter that keeps display aspect or traces the mode defines
;;;; PRESENT-MODE-APPLY (default: nothing). PRESENT-VIDEO-MODE runs it and,
;;;; when the window layer (:lib) is loaded and the presenter is open, lets
;;;; the shared window rule (lib:window-video-mode, src/lib/window.lisp) size
;;;; a window that follows the mode.

(in-package :present)

(declaim (notinline present-mode-apply))

(defun present-mode-apply (width height aspect-w aspect-h)
  "presenter-specific hook for PRESENT-VIDEO-MODE (aspect rect / trace); overridden where needed"
  (declare (type u32 width height aspect-w aspect-h) (ignore width height aspect-w aspect-h))
  nil)

(defmacro maybe-window-video-mode (width height aspect-w aspect-h)
  (let ((fn (and (find-package :lib) (find-symbol "WINDOW-VIDEO-MODE" :lib))))
    ;; the name is there with src/lib/package.lisp alone, the function only with window.lisp
    (if (and fn (fboundp fn))
        `(,fn ,width ,height ,aspect-w ,aspect-h)
        nil)))

(defun present-video-mode (width height aspect-w aspect-h)
  "the console's output mode, as the machine sets it: update the active presenter's display aspect and,
   for a window that follows the mode, size the window once through src/lib/window.lisp"
  (declare (type u32 width height aspect-w aspect-h))
  (present-mode-apply width height aspect-w aspect-h)
  (when (= (pr-open *present*) 1)
    (maybe-window-video-mode width height aspect-w aspect-h))
  nil)
