;;;; barrier.lisp - <barrier>: phases that a set of threads finishes together.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the synchronisation wording; the preconditions are not written.

(in-package :libcxx)

(defcxx "barrier" (:clause "[thread.barrier]" :uses ("barrier" "utility"))
  (:namespace "std"
    (:class "barrier_completion" (:clause "[thread.barrier.class]" :key :struct)
      (:method "operator()" () :void (:noexcept t) (progn)))
    (:class "barrier" (:clause "[thread.barrier.class]"
                       :template ((:type CompletionFunction :default "barrier_completion")))
      (:class "arrival_token" (:refused "atomics: the phase of an arrival"))
      (:method "max" () :ptrdiff (:static t :constexpr t :noexcept t) (ret (max-of :ptrdiff)))
      (:ctor ((expected :ptrdiff) (f CompletionFunction :default (make CompletionFunction)))
        (:constexpr t :explicit t :refused "atomics: atomic phase counters"))
      (:dtor (:refused "atomics: atomic phase counters"))
      (:ctor ((b (:ref (:const "barrier")))) (:deleted t))
      (:method "operator=" ((b (:ref (:const "barrier")))) (:ref "barrier") (:deleted t))
      (:method "arrive" ((update :ptrdiff :default 1)) "arrival_token"
        (:nodiscard t :refused "atomics: count an arrival and finish the phase"))
      (:method "wait" ((arrival (:rref "arrival_token"))) :void
        (:const t :refused "atomics: block until the phase ends"))
      (:method "arrive_and_wait" () :void () (mcall this "wait" (mcall this "arrive")))
      (:method "arrive_and_drop" () :void (:refused "atomics: lower the expected count and arrive")))))
