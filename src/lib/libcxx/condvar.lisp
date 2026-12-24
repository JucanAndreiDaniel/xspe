;;;; condvar.lisp - <condition_variable>: blocking and waking are the system's; the predicate waits are bodies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the synchronisation wording.

(in-package :libcxx)

(defcxx "condition_variable" (:clause "[thread.condition]"
                              :uses ("condition_variable" "mutex" "chrono" "stop_token" "utility"))
  (:namespace "std"
    (:enum "cv_status" (:clause "[thread.condition]" :scoped t) "no_timeout" "timeout")
    (:function "notify_all_at_thread_exit" ((cond (:ref "condition_variable")) (lk ("unique_lock" "mutex"))) :void
      (:clause "[thread.condition.nonmember]" :refused "system: act when the thread ends"))

    (:class "condition_variable" (:clause "[thread.condition.condvar]")
      (:ctor () (:refused "system: a condition variable object"))
      (:dtor (:refused "system: a condition variable object"))
      (:ctor ((c (:ref (:const "condition_variable")))) (:deleted t))
      (:method "operator=" ((c (:ref (:const "condition_variable")))) (:ref "condition_variable") (:deleted t))
      (:method "notify_one" () :void (:noexcept t :refused "system: wake one waiter"))
      (:method "notify_all" () :void (:noexcept t :refused "system: wake all waiters"))
      (:method "wait" ((lock (:ref ("unique_lock" "mutex")))) :void
        (:refused "system: release the lock and block in one step"))
      (:method "wait" ((lock (:ref ("unique_lock" "mutex"))) (pred Predicate)) :void
        (:template ((:type Predicate)))
        (loop while (not (op "invoke" pred)) do (mcall this "wait" lock)))
      (:method "wait_until" ((lock (:ref ("unique_lock" "mutex")))
                             (abs_time (:ref (:const ("chrono::time_point" Clock Duration))))) "cv_status"
        (:template ((:type Clock) (:type Duration)) :refused "system: block until woken or a time"))
      (:method "wait_until" ((lock (:ref ("unique_lock" "mutex")))
                             (abs_time (:ref (:const ("chrono::time_point" Clock Duration)))) (pred Predicate))
                                      :bool
        (:template ((:type Clock) (:type Duration) (:type Predicate)))
        (loop while (not (op "invoke" pred)) do
          (when (op "==" (mcall this "wait_until" lock abs_time) "cv_status::timeout")
            (ret (op "invoke" pred))))
        (ret t))
      (:method "wait_for" ((lock (:ref ("unique_lock" "mutex")))
                           (rel_time (:ref (:const ("chrono::duration" Rep Period))))) "cv_status"
        (:template ((:type Rep) (:type Period)))
        (ret (mcall this "wait_until" lock (op "+" ("chrono::steady_clock::now") rel_time))))
      (:method "wait_for" ((lock (:ref ("unique_lock" "mutex")))
                           (rel_time (:ref (:const ("chrono::duration" Rep Period)))) (pred Predicate)) :bool
        (:template ((:type Rep) (:type Period) (:type Predicate)))
        (ret (mcall this "wait_until" lock (op "+" ("chrono::steady_clock::now") rel_time) ("move" pred))))
      (:alias "native_handle_type" () "thread::native_handle_type")
      (:method "native_handle" () "native_handle_type" (:refused "system: the object's handle")))

    (:needs :class "thread::native_handle_type" (:header "thread" :clause "[thread.req.native]"))

    (:class "condition_variable_any" (:clause "[thread.condition.condvarany]")
      (:ctor () (:refused "system: a condition variable object and its mutex"))
      (:dtor (:refused "system: a condition variable object and its mutex"))
      (:ctor ((c (:ref (:const "condition_variable_any")))) (:deleted t))
      (:method "operator=" ((c (:ref (:const "condition_variable_any")))) (:ref "condition_variable_any")
        (:deleted t))
      (:method "notify_one" () :void (:noexcept t :refused "system: wake one waiter"))
      (:method "notify_all" () :void (:noexcept t :refused "system: wake all waiters"))
      (:method "wait" ((lock (:ref Lock))) :void
        (:template ((:type Lock)) :refused "system: release the lock and block in one step"))
      (:method "wait" ((lock (:ref Lock)) (pred Predicate)) :void
        (:template ((:type Lock) (:type Predicate)))
        (loop while (not (op "invoke" pred)) do (mcall this "wait" lock)))
      (:method "wait_until" ((lock (:ref Lock)) (abs_time (:ref (:const ("chrono::time_point" Clock Duration)))))
          "cv_status"
        (:template ((:type Lock) (:type Clock) (:type Duration)) :refused "system: block until woken or a time"))
      (:method "wait_until" ((lock (:ref Lock)) (abs_time (:ref (:const ("chrono::time_point" Clock Duration))))
                             (pred Predicate)) :bool
        (:template ((:type Lock) (:type Clock) (:type Duration) (:type Predicate)))
        (loop while (not (op "invoke" pred)) do
          (when (op "==" (mcall this "wait_until" lock abs_time) "cv_status::timeout")
            (ret (op "invoke" pred))))
        (ret t))
      (:method "wait_for" ((lock (:ref Lock)) (rel_time (:ref (:const ("chrono::duration" Rep Period)))))
          "cv_status"
        (:template ((:type Lock) (:type Rep) (:type Period)))
        (ret (mcall this "wait_until" lock (op "+" ("chrono::steady_clock::now") rel_time))))
      (:method "wait_for" ((lock (:ref Lock)) (rel_time (:ref (:const ("chrono::duration" Rep Period))))
                           (pred Predicate)) :bool
        (:template ((:type Lock) (:type Rep) (:type Period) (:type Predicate)))
        (ret (mcall this "wait_until" lock (op "+" ("chrono::steady_clock::now") rel_time) ("move" pred))))
      (:method "wait" ((lock (:ref Lock)) (stoken "stop_token") (pred Predicate)) :bool
        (:template ((:type Lock) (:type Predicate)) :refused "system: a wait that a stop request wakes"))
      (:method "wait_until" ((lock (:ref Lock)) (stoken "stop_token")
                             (abs_time (:ref (:const ("chrono::time_point" Clock Duration)))) (pred Predicate))
                                      :bool
        (:template ((:type Lock) (:type Clock) (:type Duration) (:type Predicate))
         :refused "system: a wait that a stop request wakes"))
      (:method "wait_for" ((lock (:ref Lock)) (stoken "stop_token")
                           (rel_time (:ref (:const ("chrono::duration" Rep Period)))) (pred Predicate)) :bool
        (:template ((:type Lock) (:type Rep) (:type Period) (:type Predicate)))
        (ret (mcall this "wait_until" lock ("move" stoken) (op "+" ("chrono::steady_clock::now") rel_time)
                    ("move" pred)))))))
