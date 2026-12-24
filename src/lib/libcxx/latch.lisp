;;;; latch.lisp - <latch>: a count that threads wait to reach 0.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the synchronisation wording; the preconditions are not written.

(in-package :libcxx)

(defcxx "latch" (:clause "[thread.latch]" :uses ("latch"))
  (:namespace "std"
    (:class "latch" (:clause "[thread.latch.class]")
      (:method "max" () :ptrdiff (:static t :constexpr t :noexcept t) (ret (max-of :ptrdiff)))
      (:ctor ((expected :ptrdiff)) (:constexpr t :explicit t :refused "atomics: an atomic counter"))
      (:dtor (:refused "atomics: an atomic counter"))
      (:ctor ((l (:ref (:const "latch")))) (:deleted t))
      (:method "operator=" ((l (:ref (:const "latch")))) (:ref "latch") (:deleted t))
      (:method "count_down" ((update :ptrdiff :default 1)) :void (:refused "atomics: subtract, waking at 0"))
      (:method "try_wait" () :bool (:const t :noexcept t :refused "atomics: read the counter"))
      (:method "wait" () :void (:const t :refused "atomics: block until the counter is 0"))
      (:method "arrive_and_wait" ((update :ptrdiff :default 1)) :void ()
        (mcall this "count_down" update)
        (mcall this "wait")))))
