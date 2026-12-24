;;;; future.lisp - <future>: the shared state is waited on, so its making and waiting are holes; the rest is bodies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "future" (:clause "[futures]" :uses ("future" "utility" "memory" "chrono" "exception" "stdexcept"
                                             "type_traits" "new"))
  (:namespace "std"
    (:needs :class "error_code" (:header "system_error" :clause "[syserr.errcode]"))
    (:needs :class "error_category" (:header "system_error" :clause "[syserr.errcat]"))
    (:needs :class "error_condition" (:header "system_error" :clause "[syserr.errcondition]"))
    (:needs :class "is_error_code_enum" (:header "system_error" :clause "[syserr]"))
    (:needs :class "exception_ptr" (:header "exception" :clause "[propagation]"))
    (:needs :class "uses_allocator" (:header "memory" :clause "[allocator.uses.trait]"))

    (:enum "future_errc" (:clause "[futures.errors]" :scoped t)
      "broken_promise" "future_already_retrieved" "promise_already_satisfied" "no_state")
    (:enum "launch" (:clause "[futures.overview]" :scoped t) "async" "deferred")
    (:enum "future_status" (:clause "[futures.overview]" :scoped t) "ready" "timeout" "deferred")
    (:class "is_error_code_enum" (:clause "[futures.errors]" :specializes ("future_errc")
             :bases ((:public "true_type"))
                                  :key :struct))
    (:function "future_category" () (:ref (:const "error_category"))
      (:clause "[futures.errors]" :noexcept t :refused "needs: a derived error_category object (group 2)"))
    (:function "make_error_code" ((e "future_errc")) "error_code" (:clause "[futures.errors]" :noexcept t)
      (ret (make "error_code" (cast :int e) ("future_category"))))
    (:function "make_error_condition" ((e "future_errc")) "error_condition" (:clause "[futures.errors]" :noexcept t)
      (ret (make "error_condition" (cast :int e) ("future_category"))))

    (:class "future_error" (:clause "[futures.future.error]" :bases ((:public "logic_error")))
      (:public
       (:ctor ((e "future_errc")) (:explicit t :refused "needs: the message of an error_code (group 2)"))
       (:method "code" () (:ref (:const "error_code")) (:const t :noexcept t) (ret (@ "code_")))
       (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t
                                                 :refused "needs: the message of an error_code (group 2)")))
      (:private
       (:field "code_" "error_code")))

    (:class "shared_state" (:clause "[futures.state]" :template ((:type R))
                            :refused "system: a result that threads wait on"))

    (:class "promise" (:clause "[futures.promise]" :template ((:type R)))
      (:public
       (:ctor () (:refused "system: a shared state"))
       (:ctor ((tag "allocator_arg_t") (a (:ref (:const Allocator))))
         (:template ((:type Allocator)) :refused "system: a shared state"))
       (:ctor ((rhs (:rref "promise"))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:ctor ((rhs (:ref (:const "promise")))) (:deleted t))
       (:dtor (:refused "system: abandon the shared state"))
       (:method "operator=" ((rhs (:rref "promise"))) (:ref "promise") (:noexcept t)
         (mcall (make "promise" ("move" rhs)) "swap" (deref this))
         (ret (deref this)))
       (:method "operator=" ((rhs (:ref (:const "promise")))) (:ref "promise") (:deleted t))
       (:method "swap" ((other (:ref "promise"))) :void (:noexcept t)
         ("std::swap" (@ "state_") (field other "state_")))
       (:method "get_future" () ("future" R) (:throws ("future_error")
                :refused "system: a second owner of the state"))
       (:method "set_value" ((r (:ref (:const R)))) :void (:refused "system: store and wake the waiters"))
       (:method "set_value" ((r (:rref R))) :void (:refused "system: store and wake the waiters"))
       (:method "set_exception" ((p "exception_ptr")) :void (:refused "system: store and wake the waiters"))
       (:method "set_value_at_thread_exit" ((r (:ref (:const R))))
                :void (:refused "system: act when the thread ends"))
       (:method "set_value_at_thread_exit" ((r (:rref R))) :void (:refused "system: act when the thread ends"))
       (:method "set_exception_at_thread_exit" ((p "exception_ptr")) :void
         (:refused "system: act when the thread ends")))
      (:private
       (:field "state_" (:ptr ("shared_state" R)) :default (null-ptr))))
    (:class "promise" (:clause "[futures.promise]" :template ((:type R)) :specializes ((:ref R))
                       :refused "not drafted: the reference specialisation"))
    (:class "promise" (:clause "[futures.promise]" :specializes (:void)
                       :refused "not drafted: the void specialisation"))
    (:function "swap" ((x (:ref ("promise" R))) (y (:ref ("promise" R)))) :void
      (:clause "[futures.promise]" :template ((:type R)) :noexcept t)
      (mcall x "swap" y))
    (:class "uses_allocator" (:clause "[futures.promise]" :template ((:type R) (:type Alloc))
                              :specializes (("promise" R) Alloc) :bases ((:public "true_type")) :key :struct))

    (:class "future" (:clause "[futures.unique.future]" :template ((:type R)))
      (:public
       (:ctor () (:noexcept t) (progn))
       (:ctor ((rhs (:rref "future"))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:ctor ((rhs (:ref (:const "future")))) (:deleted t))
       (:dtor (:refused "system: release the shared state"))
       (:method "operator=" ((rhs (:ref (:const "future")))) (:ref "future") (:deleted t))
       (:method "operator=" ((rhs (:rref "future"))) (:ref "future") (:noexcept t
                                                        :refused "system: release the shared state"))
       (:method "share" () ("shared_future" R) (:noexcept t)
         (ret (make ("shared_future" R) ("move" (deref this)))))
       (:method "get" () R (:refused "system: wait for the result"))
       (:method "valid" () :bool (:const t :noexcept t) (ret (not (nullp (@ "state_")))))
       (:method "wait" () :void (:const t :refused "system: wait for the result"))
       (:method "wait_for" ((rel_time (:ref (:const ("chrono::duration" Rep Period))))) "future_status"
         (:template ((:type Rep) (:type Period)) :const t :refused "system: wait for a duration"))
       (:method "wait_until" ((abs_time (:ref (:const ("chrono::time_point" Clock Duration))))) "future_status"
         (:template ((:type Clock) (:type Duration)) :const t :refused "system: wait until a time")))
      (:private
       (:field "state_" (:ptr ("shared_state" R)) :default (null-ptr))))
    (:class "future" (:clause "[futures.unique.future]" :template ((:type R)) :specializes ((:ref R))
                      :refused "not drafted: the reference specialisation"))
    (:class "future" (:clause "[futures.unique.future]" :specializes (:void)
                      :refused "not drafted: the void specialisation"))

    (:class "shared_future" (:clause "[futures.shared.future]" :template ((:type R)))
      (:public
       (:ctor () (:noexcept t) (progn))
       (:ctor ((rhs (:ref (:const "shared_future")))) (:noexcept t :refused "system: one more owner of the state"))
       (:ctor ((rhs (:rref ("future" R)))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:ctor ((rhs (:rref "shared_future"))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:dtor (:refused "system: release the shared state"))
       (:method "operator=" ((rhs (:ref (:const "shared_future")))) (:ref "shared_future")
         (:noexcept t :refused "system: one more owner of the state"))
       (:method "operator=" ((rhs (:rref "shared_future"))) (:ref "shared_future")
         (:noexcept t :refused "system: release the shared state"))
       (:method "get" () (:ref (:const R)) (:const t :refused "system: wait for the result"))
       (:method "valid" () :bool (:const t :noexcept t) (ret (not (nullp (@ "state_")))))
       (:method "wait" () :void (:const t :refused "system: wait for the result"))
       (:method "wait_for" ((rel_time (:ref (:const ("chrono::duration" Rep Period))))) "future_status"
         (:template ((:type Rep) (:type Period)) :const t :refused "system: wait for a duration"))
       (:method "wait_until" ((abs_time (:ref (:const ("chrono::time_point" Clock Duration))))) "future_status"
         (:template ((:type Clock) (:type Duration)) :const t :refused "system: wait until a time")))
      (:private
       (:field "state_" (:ptr ("shared_state" R)) :default (null-ptr))))

    (:class "packaged_task" (:clause "[futures.task]" :template ((:type F))
                             :refused "not drafted: the partial specialisation over R(ArgTypes...)"))

    (:function "async" ((f (:rref F)) (args (:pack (:rref Args))))
        ("future" ("invoke_result_t" ("decay_t" F) (:pack ("decay_t" Args))))
      (:clause "[futures.async]" :template ((:type F) (:pack Args)) :nodiscard t
       :refused "system: create a thread or a deferred state"))
    (:function "async" ((policy "launch") (f (:rref F)) (args (:pack (:rref Args))))
        ("future" ("invoke_result_t" ("decay_t" F) (:pack ("decay_t" Args))))
      (:clause "[futures.async]" :template ((:type F) (:pack Args)) :nodiscard t
       :refused "system: create a thread or a deferred state"))
    (:needs :alias "decay_t" (:header "type_traits" :arity 1 :clause "[meta.trans.other]"))
    (:needs :class "allocator_arg_t" (:header "memory" :clause "[allocator.tag]"))))
