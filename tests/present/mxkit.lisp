;;;; mxkit.lisp - multi-entry Vulkan GPU test harness for the 14 pinned Switch/Maxwell present tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after all 14 tests/present/mx*.lisp files so one ctil --emit + C compile/link produces a single
;;;; present(.exe) binary, then each CTest runs `present <case>` with zero recompilation.

(defpackage :present-mx-kit
  (:use :cl :core))

(in-package :present-mx-kit)

;; host-arg-byte and host-exit-status, the command line's bytes and the status main() returns, are core's
;; (src/core/setting.lisp)

(defmacro arg-is (i literal)
  "true when command-line argument I equals string LITERAL"
  `(and ,@(loop for c across literal for k from 0
                collect `(= (host-arg-byte ,i ,k) ,(char-code c)))
        (= (host-arg-byte ,i ,(length literal)) -1)))

;; Each mx*.lisp file registers its own "main" entry for standalone runs; replace them with the dispatcher.
(setq core:*ctil-entries* (remove "main" core:*ctil-entries* :key #'cdr :test #'string=))

(define-entry main "main" ()
  (cond ((arg-is 0 "mxgpu") (present-mxgpu-test:main))
        ((arg-is 0 "mxvi") (present-mxvi-test:main))
        ((arg-is 0 "mxdraw") (present-mxdraw-test:main))
        ((arg-is 0 "mxzpass") (present-mxzpass-test:main))
        ((arg-is 0 "mxbindless") (present-mxbindless-test:main))
        ((arg-is 0 "mxdetile") (present-mxdetile-test:main))
        ((arg-is 0 "mxready") (present-mxready-test:main))
        ((arg-is 0 "mxresident") (present-mxresident-test:main))
        ((arg-is 0 "mxcont") (present-mxcont-test:main))
        ((arg-is 0 "mxclear") (present-mxclear-test:main))
        ((arg-is 0 "mxwriteback") (present-mxwriteback-test:main))
        ((arg-is 0 "mxdecgpu") (present-mxdecgpu-test:main))
        ((arg-is 0 "mxcorner") (present-mxcorner-test:main))
        ((arg-is 0 "mxtopo") (present-mxtopo-test:main))
        ((arg-is 0 "mxvid") (present-mxvid-test:main))
        ((arg-is 0 "mxldg") (present-mxldg-test:main))
        ((arg-is 0 "mxops") (present-mxops-test:main))
        ((arg-is 0 "mxunits") (present-mxunits-test:main))
        ((arg-is 0 "mxstaged") (present-mxdraw-test::staged-main))
        (t
         (host-write-string "mxkit: unknown or missing test case: ")
         (if (= (host-arg-byte 0 0) -2)
             (host-write-string "(none)")
             (let ((k 0))
               (declare (type (unsigned-byte 32) k))
               (loop (let ((b (host-arg-byte 0 k)))
                       (declare (type (signed-byte 32) b))
                       (when (< b 0) (return))
                       (host-write-char (logand b #xFF))
                       (setq k (+ k 1))))))
         (host-newline)
         (host-exit-status 1))))
