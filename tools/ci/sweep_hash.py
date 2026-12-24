# SPDX-License-Identifier: GPL-3.0-or-later
"""sweep_hash.py: the hash by which the sweeps of tools/ci compare what an old and a new text did.

LISP is a text for the evaluator, that a sweep puts into its program: (sweep-mix H X) is the number H, 64 bits, with X after it, X as
wide as it is. A hash that loses a difference makes a sweep say "no difference" of two texts that differ, so test-sweep-hash.py asks of
it, for each of 128 bits: one difference counts, and two do not cancel, neither one after the other in H (events in their order) nor in
the sum of two hashes (events in any order). A product alone does not do: it moves a bit only upwards, the top one stays where it is,
and two of them are none. Not told apart: a negative X and the same number of 64 bits. Who wants fewer bits cuts them at the end.
"""
LISP = r"""
(defun sweep-mix (h x)
  "64 bits of X at a time, each through the last steps of splitmix64"
  (loop
    (let* ((z (logand (+ (logxor h (logand x #xFFFFFFFFFFFFFFFF)) #x9E3779B97F4A7C15) #xFFFFFFFFFFFFFFFF))
           (z (logand (* (logxor z (ash z -30)) #xBF58476D1CE4E5B9) #xFFFFFFFFFFFFFFFF))
           (z (logand (* (logxor z (ash z -27)) #x94D049BB133111EB) #xFFFFFFFFFFFFFFFF)))
      (setq h (logxor z (ash z -31)) x (ash x -64)))
    (when (or (= x 0) (= x -1)) (return h))))
(defun sweep-memory (x)
  "the number of the memory whose name has the number X, for SWEEP-AT"
  (sweep-mix 0 x))
(defun sweep-at (memory a)
  "the 64 bits that stand at the address, or the index, A of MEMORY: no distance after which they are the same again, and no two memories alike"
  (sweep-mix memory a))
"""
