;;;; driver.lisp - the Rust parser's test driver: a string to *SRC*, then the tree or the refusal
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :xcc.rust)

(defun put-byte (b)
  (setf (aref *src* *nsrc*) b)
  (incf *nsrc*))

(defun load-source (text)
  "TEXT's characters into *SRC*; a code above 255 goes in as UTF-8"
  (setq *nsrc* 0)
  (loop for c across text
        for u = (char-code c)
        do (cond ((< u 256) (put-byte u))
                 ((< u 2048)
                  (put-byte (logior 192 (ash u -6)))
                  (put-byte (logior 128 (logand u 63))))
                 (t (put-byte (logior 224 (ash u -12)))
                    (put-byte (logior 128 (logand (ash u -6) 63)))
                    (put-byte (logior 128 (logand u 63)))))))

(defun parse (text)
  "parse TEXT: its items' trees, or the line, the column and why not"
  (load-source text)
  (let ((s (rs-parse)))
    (format t "~A~%" text)
    (if (= s +rs-ok+)
        (progn
          (dotimes (k (aref *nd-n* *root*))
            (host-write-string "  ")
            (rs-dump (child *root* k))
            (host-newline)))
        (progn (host-write-string "  ! ") (rs-report s)))))
