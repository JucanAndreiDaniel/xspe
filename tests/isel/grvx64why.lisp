;;;; grvx64why.lisp - why the AVX2 back end (src/isel/grvx64.lisp) refused a graph: the limit and the size that met it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isel)

(defmacro gx-write-over (what size limit)
  "WHAT, SIZE and LIMIT written when SIZE is over it -> 1, else 0"
  `(if (> ,size ,limit)
       (progn (host-write-string ,what) (host-write-udec ,size) (host-write-string " of ") (host-write-udec ,limit) 1)
       0))

(defun grvx64-why-say ()
  "why the last GRVX64-COMPILE refused, written: the limits that the kernel is over, with its own numbers"
  (case *grvx64-why*
    (0 (host-write-string " not refused"))
    (1 (host-write-string " no plan or call out for ") (grv-write-kind *gx-why-kind*))
    (2 (host-write-string " no register free"))
    (3 (when (= (+ (gx-write-over " bytes " (+ (logand (+ *gx-pc* 31) (lognot 31)) (* 4 *gx-npool*)) +gx-code-end+)
                   (gx-write-over " jumps and loads of constants " *gx-nfix* +gx-fix-max+)
                   (gx-write-over " constants " *gx-npool* +gx-pool-max+))
                0)
         (host-write-string " the code region is full")))
    (4 (host-write-string " more slots than the frame's ") (host-write-udec +gx-slots+))
    (5 (host-write-string " regions deeper than ") (host-write-udec +gx-depth-max+))
    (6 (gx-write-over " call outs " *gx-ncall* +gx-calls-max+))
    (otherwise (host-write-string " the graph is full")))
  nil)
