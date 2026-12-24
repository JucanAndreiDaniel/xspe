;;;; adpcmslips.lisp - what DEFADPCM and ADPCM-DECODE refuse, a form a line (devregslips.cmake runs each alone).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(defadpcm k (:stairs 1 2) (:moves -1 -1 -1 -1 2 4 6 8) (:delta :parts) (:sample -8 7))
(defadpcm k (:steps 1 2) (:moves -1 -1 2 4) (:delta :parts) (:sample -8 7))
(defadpcm k (:steps 1 2) (:moves -1 -1 -1 -1 2 4 6 8) (:step 1 9) (:delta :parts) (:sample -8 7))
(defadpcm k (:step 1 9) (:times 57 57 57 57 77 102 128 153) (:delta :whole) (:sample -8 7))
(defadpcm k (:steps 1 2) (:moves -1 -1 -1 -1 2 4 6 8) (:delta :halves) (:sample -8 7))
(defadpcm k (:steps 1 2) (:moves -1 -1 -1 -1 2 4 6 8) (:delta :parts) (:sample -8 7) (:wraps 4))
(defadpcm k (:steps 1 2) (:moves -1 -1 -1 -1 2 4 6 8) (:delta :parts))
(let ((v 0) (i 0)) (adpcm-decode nobody 1 v i))
