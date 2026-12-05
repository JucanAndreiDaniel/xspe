;;;; title.lisp - tests of a window's title (src/run/machine.lisp): the build's words, the frames a second, the host.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; "ps3-cell-hle (50 FPS) - paced, host threads, 954cab1, FreeBSD 15.0
;;;; clang 22.1.8, <the Vulkan device>, gpu ga104, cpu znver4": the machine,
;;;; its main CPU's model where the machine names one and the mode, as the
;;;; build model has them; the frames shown in the last second; after the
;;;; hyphen the run's time and its guest threads' scheduler (a run's first
;;;; line has them), the checkout's commit, the host's system and C compiler
;;;; with their versions, the Vulkan device's name, and the GPU and CPU cost
;;;; models the build selected. No "kit". A title bar often shows 32
;;;; characters or so, so the first part, to its closing bracket, fits in
;;;; 32 with three digits of frames.
;;;; The test runs in each machine's build with that build's words; what it
;;;; prints names none of them, so its golden output is every machine's. A
;;;; ps2 build's title and a ps3 build's are spelt out whole below, but for
;;;; what the build's host gives (its versions, its cost models). The
;;;; commit and the device are the reference platform's here.

(in-package :run)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

;; the guest threads' scheduler as a machine with host threads decides it (the PS3's main.lisp)
(defun machine-deterministic-p () (or (= *opt-deterministic* 1) (not (build-has :threads-host))))

(defun title-of (fps)
  "the title RUN-TITLE writes for FPS, as the window takes it"
  (run-title fps)
  present:*ref-title*)

(defun title-main ()
  (let* ((machine (string-downcase (symbol-name (build-value :machine :none))))
         (cpu (build-value :cpu nil))
         (mode (string-downcase (symbol-name (build-value :mode :none))))
         (words (if cpu (format nil "~A-~(~A~)-~A" machine cpu mode) (format nil "~A-~A" machine mode)))
         (host (build-value :host nil))
         (cost (build-cost-words))
         (threads (if (build-has :threads-host) "host threads" "deterministic scheduler"))
         (tail (format nil "paced, ~A, 0000000, ~A, the reference device~A" threads host cost)))
    (check "the build model names the machine, the mode and the host" (list (string= machine "none") (string= mode "none") (stringp host))
           '(nil nil t))
    (check "the words: the machine, its CPU's model where it names one, the mode" (build-title-words) words)
    (check "the title at 50 frames a second: the run's time and scheduler, the commit, the host, the device, the cost models"
           (title-of 50) (format nil "~A (50 FPS) - ~A" words tail))
    ;; whole, for the two machines the request names: what the host gives is the build's
    (check "a ps2 build's title and a ps3 build's, whole"
           (title-of 50)
           (cond ((string= machine "ps2")
                  (format nil "ps2-r5900-hle (50 FPS) - paced, deterministic scheduler, 0000000, ~A, the reference device~A" host cost))
                 ((string= machine "ps3")
                  (format nil "ps3-cell-hle (50 FPS) - paced, host threads, 0000000, ~A, the reference device~A" host cost))
                 (t (title-of 50))))
    (check "the cost models' words: none, or each after its comma"
           (or (string= cost "") (and (char= (char cost 0) #\,) (or (search "gpu " cost) (search "cpu " cost)) t)) t)
    (setq *opt-deterministic* 1)
    (check "a deterministic run says so, and its scheduler"
           (title-of 50) (format nil "~A (50 FPS) - deterministic, deterministic scheduler, 0000000, ~A, the reference device~A" words host cost))
    (setq *opt-deterministic* 0)
    (check "it does not say kit" (search "kit" (title-of 50)) nil)
    (check "the first part fits in 32 characters with three digits of frames"
           (<= (+ 1 (position #\) (title-of 999))) 32) t)
    (check "the frames: none, one digit, four, the largest"
           (list (subseq (title-of 0) (length words)) (subseq (title-of 7) (length words) (+ (length words) 8))
                 (subseq (title-of 1000) (length words) (+ (length words) 11))
                 (subseq (title-of 4294967295) (length words) (+ (length words) 17)))
           (list (format nil " (0 FPS) - ~A" tail) " (7 FPS)" " (1000 FPS)" " (4294967295 FPS)"))
    (check "a title is whole each time: the one before leaves nothing in it" (title-of 50) (format nil "~A (50 FPS) - ~A" words tail))
    ;; the frames shown in a stretch of real time, to the nearest frame a second
    (check "frames a second: 100 in 2 s, 59 in 1.0005 s, 30 in 0.9 s, none, no time"
           (list (title-fps 100 2000000) (title-fps 59 1000500) (title-fps 30 900000) (title-fps 0 1000000) (title-fps 5 0))
           '(50 59 33 0 0))
    ;; once a second of real time the title takes the frames shown in it
    (let ((p present:*present*))
      (setf (present:pr-open p) 1 (present:pr-frames p) 0)
      (setq *ref-real-usec* 5000000)
      (title-reset)
      (check "the window opened: no frame yet" present:*ref-title* (format nil "~A (0 FPS) - ~A" words tail))
      (setf (present:pr-frames p) 30)
      (setq *ref-real-usec* 5500000)
      (title-step)
      (check "half a second later: the title as it was" present:*ref-title* (format nil "~A (0 FPS) - ~A" words tail))
      (setf (present:pr-frames p) 60)
      (setq *ref-real-usec* 6000000)
      (title-step)
      (check "a second after it opened: 60 frames shown" present:*ref-title* (format nil "~A (60 FPS) - ~A" words tail))
      (setf (present:pr-frames p) 85)
      (setq *ref-real-usec* 7000000)
      (title-step)
      (check "the second after: the 25 frames of that second" present:*ref-title* (format nil "~A (25 FPS) - ~A" words tail))
      (setf (present:pr-open p) 0)
      (setq *ref-real-usec* 9000000)
      (title-step)
      (check "no window: nothing written" present:*ref-title* (format nil "~A (25 FPS) - ~A" words tail))))
  nil)

(title-main)
