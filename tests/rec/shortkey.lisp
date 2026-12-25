;;;; shortkey.lisp - the shorter VEX words that the search cache keeps are the asking build's own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; X86-SHORT-WORDS (src/isa/x86/shortwords.lisp) proves its pairs from the tiles of the forms that the build's CPU runs, and
;;;; keeps the answer. A build for a CPU without AVX-512 proves fewer pairs than one for a CPU with every feature: each is asked
;;;; here as the emitter asks, from the search cache where one is kept, and has to be what the same build works out afresh.
(in-package :isel)

(defun short-pairs (kept)
  "the pairs of the build's CPU: KEPT true as the emitter has them, else worked out now"
  (if kept
      (progn (setq *x86-short-words* nil) (values (x86-short-words)))
      (first (x86-short-words-1 (isa.x86::x86-form-list)))))

(defun say-host (what)
  "are the kept pairs of the model HOST those worked out? -> how many there are"
  (setq *x86-tiles* nil)
  (let ((kept (short-pairs t)) (now (short-pairs nil)))
    (format t "~A: ~:[KEPT ~D PAIRS, WORKED OUT ~D~;the pairs kept are those worked out~]~%"
            what (equal kept now) (length kept) (length now))
    (length now)))

(defmodel isa.x86::host :family x86 :isa isa.x86::x86 :role :host :features (:sse :sse2 :sse3 :ssse3 :sse4-1 :sse4-2 :avx :avx2 :fma :f16c))
(defvar *without* (say-host "a CPU without AVX-512"))
(defmodel isa.x86::host :family x86 :isa isa.x86::x86 :role :host :features :all)
(defvar *with* (say-host "a CPU with every feature"))
(format t "more pairs with AVX-512: ~:[NO~;yes~]~%" (> *with* *without*))
