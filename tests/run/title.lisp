;;;; title.lisp - tests of a window's title (src/run/machine.lisp): the build's words, the frames a second, the host.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; "ps3-cell-hle (50 FPS) - FreeBSD clang 22": the machine, its main CPU's
;;;; model where the machine names one and the mode, as the build model has
;;;; them (the words of a run's first line, with the CPU's); the frames shown
;;;; in the last second; after the hyphen the host's system and C compiler.
;;;; No "kit". A title bar often shows 32 characters or so, so the first
;;;; part, to its closing bracket, fits in 32 with three digits of frames.
;;;; The test runs in each machine's build with that build's words; what it
;;;; prints names none of them, so its golden output is every machine's.

(in-package :run)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun title-of (fps)
  "the title RUN-TITLE writes for FPS, as the window takes it"
  (run-title fps)
  present:*ref-title*)

(defun title-main ()
  (let* ((machine (string-downcase (symbol-name (build-value :machine :none))))
         (cpu (build-value :cpu nil))
         (mode (string-downcase (symbol-name (build-value :mode :none))))
         (words (if cpu (format nil "~A-~(~A~)-~A" machine cpu mode) (format nil "~A-~A" machine mode)))
         (host (build-value :host nil)))
    (check "the build model names the machine, the mode and the host" (list (string= machine "none") (string= mode "none") (stringp host))
           '(nil nil t))
    (check "the words: the machine, its CPU's model where it names one, the mode" (build-title-words) words)
    (check "the title at 50 frames a second" (title-of 50) (format nil "~A (50 FPS) - ~A" words host))
    (check "it does not say kit" (search "kit" (title-of 50)) nil)
    (check "the first part fits in 32 characters with three digits of frames"
           (<= (+ 1 (position #\) (title-of 999))) 32) t)
    (check "the frames: none, one digit, four, the largest"
           (list (subseq (title-of 0) (length words)) (subseq (title-of 7) (length words) (+ (length words) 8))
                 (subseq (title-of 1000) (length words) (+ (length words) 11))
                 (subseq (title-of 4294967295) (length words) (+ (length words) 17)))
           (list (format nil " (0 FPS) - ~A" host) " (7 FPS)" " (1000 FPS)" " (4294967295 FPS)"))
    (check "a title is whole each time: the one before leaves nothing in it" (title-of 50) (format nil "~A (50 FPS) - ~A" words host))
    ;; the frames shown in a stretch of real time, to the nearest frame a second
    (check "frames a second: 100 in 2 s, 59 in 1.0005 s, 30 in 0.9 s, none, no time"
           (list (title-fps 100 2000000) (title-fps 59 1000500) (title-fps 30 900000) (title-fps 0 1000000) (title-fps 5 0))
           '(50 59 33 0 0))
    ;; once a second of real time the title takes the frames shown in it
    (let ((p present:*present*))
      (setf (present:pr-open p) 1 (present:pr-frames p) 0)
      (setq *ref-real-usec* 5000000)
      (title-reset)
      (check "the window opened: no frame yet" present:*ref-title* (format nil "~A (0 FPS) - ~A" words host))
      (setf (present:pr-frames p) 30)
      (setq *ref-real-usec* 5500000)
      (title-step)
      (check "half a second later: the title as it was" present:*ref-title* (format nil "~A (0 FPS) - ~A" words host))
      (setf (present:pr-frames p) 60)
      (setq *ref-real-usec* 6000000)
      (title-step)
      (check "a second after it opened: 60 frames shown" present:*ref-title* (format nil "~A (60 FPS) - ~A" words host))
      (setf (present:pr-frames p) 85)
      (setq *ref-real-usec* 7000000)
      (title-step)
      (check "the second after: the 25 frames of that second" present:*ref-title* (format nil "~A (25 FPS) - ~A" words host))
      (setf (present:pr-open p) 0)
      (setq *ref-real-usec* 9000000)
      (title-step)
      (check "no window: nothing written" present:*ref-title* (format nil "~A (25 FPS) - ~A" words host))))
  nil)

(title-main)
