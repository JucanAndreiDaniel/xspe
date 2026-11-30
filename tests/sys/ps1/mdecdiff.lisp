;;;; mdecdiff.lisp - the MDEC against xps1emu's: random colour macroblocks decoded on both.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The command stream mdecdiff.c generated (loaded before this file as
;;;; mdeccases.lisp, with the output words xps1emu's mdec.c gave) is written
;;;; to the MDEC's command port; at each word 0 the decode's output is read
;;;; back and compared (ps1_mdecdiff, evaluated; lower_ps1_mdecdiff, as C).

(in-package :sys.ps1)

(define-entry main "main" ()
  (let ((o 0) (bad 0))
    (declare (type u32 o bad))
    (mdec-reset)
    (dotimes (i +md-nwords+)
      (let ((w (aref *md-words* i)))
        (if (= w 0)
            ;; the decode's output, as many words as the reference read
            (let ((n (- *mdec-out-n* *mdec-out-pos*)))
              (dotimes (k n)
                (let ((got (mdec-read #x820)))
                  (when (and (< o +md-nout+) (/= got (aref *md-out* o)))
                    (when (< bad 8)
                      (host-write-string "output word ")
                      (host-write-udec o)
                      (host-write-string " got ")
                      (host-write-hex got 8)
                      (host-write-string " want ")
                      (host-write-hex (aref *md-out* o) 8)
                      (host-newline))
                    (setq bad (+ bad 1)))
                  (setq o (+ o 1)))))
            (mdec-write #x820 w))))
    (host-write-string "output words ")
    (host-write-udec o)
    (host-write-string " of ")
    (host-write-udec +md-nout+)
    (host-write-string ", differing ")
    (host-write-udec bad)
    (host-newline)))

#-ctil (main)
