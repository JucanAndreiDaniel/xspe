;;;; semaphor.lisp - <semaphore>: counting_semaphore; its counter is atomic and its wait blocks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the synchronisation wording; the preconditions are not written.

(in-package :libcxx)

(defcxx "semaphore" (:clause "[thread.sema]" :uses ("semaphore" "chrono"))
  (:namespace "std"
    (:class "counting_semaphore" (:clause "[thread.sema.cnt]"
                                  :template ((:value least_max_value :ptrdiff
                                              :default (max-of :ptrdiff))))
      (:method "max" () :ptrdiff (:static t :constexpr t :noexcept t) (ret least_max_value))
      (:ctor ((desired :ptrdiff)) (:constexpr t :explicit t :refused "atomics: an atomic counter"))
      (:dtor (:refused "atomics: an atomic counter"))
      (:ctor ((s (:ref (:const "counting_semaphore")))) (:deleted t))
      (:method "operator=" ((s (:ref (:const "counting_semaphore")))) (:ref "counting_semaphore") (:deleted t))
      (:method "release" ((update :ptrdiff :default 1)) :void (:refused "atomics: add, then wake"))
      (:method "acquire" () :void (:refused "atomics: subtract, blocking at 0"))
      (:method "try_acquire" () :bool (:noexcept t :refused "atomics: subtract unless 0"))
      (:method "try_acquire_for" ((rel_time (:ref (:const ("chrono::duration" Rep Period))))) :bool
        (:template ((:type Rep) (:type Period)) :refused "system: block for a duration"))
      (:method "try_acquire_until" ((abs_time (:ref (:const ("chrono::time_point" Clock Duration))))) :bool
        (:template ((:type Clock) (:type Duration)) :refused "system: block until a time")))
    (:alias "binary_semaphore" (:clause "[thread.sema.cnt]") ("counting_semaphore" 1))))
