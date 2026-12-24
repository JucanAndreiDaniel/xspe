;;;; stoptokn.lisp - <stop_token>: a shared stop state with callbacks; the state is atomic.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the synchronisation wording; no body of the shared state exists.

(in-package :libcxx)

(defcxx "stop_token" (:clause "[thread.stoptoken]" :uses ("stop_token" "utility" "type_traits" "concepts"))
  (:namespace "std"
    (:class "stop_state" (:clause "[thread.stoptoken.intro]" :refused "atomics: the shared stop state and its callbacks"))
    (:class "nostopstate_t" (:clause "[thread.stoptoken.syn]" :key :struct)
      (:ctor () (:explicit t :defaulted t)))
    (:variable "nostopstate" "nostopstate_t" (:clause "[thread.stoptoken.syn]" :inline t :constexpr t)
      (make "nostopstate_t"))

    (:class "stop_token" (:clause "[stoptoken]")
      (:public
       (:ctor () (:noexcept t :defaulted t))
       (:ctor ((rhs (:ref (:const "stop_token")))) (:noexcept t :refused "atomics: one more owner of the state"))
       (:ctor ((rhs (:rref "stop_token"))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:dtor (:refused "atomics: release the state"))
       (:method "operator=" ((rhs (:ref (:const "stop_token")))) (:ref "stop_token") (:noexcept t)
         (mcall (make "stop_token" rhs) "swap" (deref this))
         (ret (deref this)))
       (:method "operator=" ((rhs (:rref "stop_token"))) (:ref "stop_token") (:noexcept t)
         (mcall (make "stop_token" ("move" rhs)) "swap" (deref this))
         (ret (deref this)))
       (:method "swap" ((rhs (:ref "stop_token"))) :void (:noexcept t)
         ("std::swap" (@ "state_") (field rhs "state_")))
       (:method "stop_requested" () :bool (:const t :noexcept t :nodiscard t :refused "atomics: read the state"))
       (:method "stop_possible" () :bool (:const t :noexcept t :nodiscard t :refused "atomics: read the state"))
       (:friend (:function "operator==" ((lhs (:ref (:const "stop_token"))) (rhs (:ref (:const "stop_token"))))
                :bool
                  (:noexcept t :nodiscard t)
                  (ret (p= (field lhs "state_") (field rhs "state_")))))
       (:friend (:function "swap" ((lhs (:ref "stop_token")) (rhs (:ref "stop_token"))) :void
                  (:noexcept t)
                  (mcall lhs "swap" rhs))))
      (:private
       (:field "state_" (:ptr "stop_state") :default (null-ptr))))

    (:class "stop_source" (:clause "[stopsource]")
      (:public
       (:ctor () (:refused "atomics: a new stop state"))
       (:ctor ((tag "nostopstate_t")) (:explicit t :noexcept t) (progn))
       (:ctor ((rhs (:ref (:const "stop_source")))) (:noexcept t :refused "atomics: one more source of the state"))
       (:ctor ((rhs (:rref "stop_source"))) (:noexcept t)
         (:init ("state_" (field rhs "state_")))
         (op "=" (field rhs "state_") (null-ptr)))
       (:dtor (:refused "atomics: release the state"))
       (:method "operator=" ((rhs (:ref (:const "stop_source")))) (:ref "stop_source") (:noexcept t)
         (mcall (make "stop_source" rhs) "swap" (deref this))
         (ret (deref this)))
       (:method "operator=" ((rhs (:rref "stop_source"))) (:ref "stop_source") (:noexcept t)
         (mcall (make "stop_source" ("move" rhs)) "swap" (deref this))
         (ret (deref this)))
       (:method "swap" ((rhs (:ref "stop_source"))) :void (:noexcept t)
         ("std::swap" (@ "state_") (field rhs "state_")))
       (:method "get_token" () "stop_token" (:const t :noexcept t :nodiscard t
                                              :refused "atomics: one more owner of the state"))
       (:method "stop_possible" () :bool (:const t :noexcept t :nodiscard t) (ret (not (nullp (@ "state_")))))
       (:method "stop_requested" () :bool (:const t :noexcept t :nodiscard t :refused "atomics: read the state"))
       (:method "request_stop" () :bool (:noexcept t :refused "atomics: set the request and run the callbacks"))
       (:friend (:function "operator==" ((lhs (:ref (:const "stop_source"))) (rhs (:ref (:const "stop_source"))))
                :bool
                  (:noexcept t :nodiscard t)
                  (ret (p= (field lhs "state_") (field rhs "state_")))))
       (:friend (:function "swap" ((lhs (:ref "stop_source")) (rhs (:ref "stop_source"))) :void
                  (:noexcept t)
                  (mcall lhs "swap" rhs))))
      (:private
       (:field "state_" (:ptr "stop_state") :default (null-ptr))))

    (:class "stop_callback" (:clause "[stopcallback]" :template ((:type Callback)) :mandates (and ("invocable" Callback) ("destructible" Callback)))
      (:public
       (:alias "callback_type" () Callback)
       (:ctor ((st (:ref (:const "stop_token"))) (cb (:rref C)))
         (:template ((:type C)) :explicit t :requires ("constructible_from" Callback C)
          :noexcept ("is_nothrow_constructible_v" Callback C)
          :refused "atomics: register the callback or run it"))
       (:ctor ((st (:rref "stop_token")) (cb (:rref C)))
         (:template ((:type C)) :explicit t :requires ("constructible_from" Callback C)
          :noexcept ("is_nothrow_constructible_v" Callback C)
          :refused "atomics: register the callback or run it"))
       (:dtor (:refused "atomics: deregister, waiting for a running callback"))
       (:ctor ((c (:ref (:const "stop_callback")))) (:deleted t))
       (:ctor ((c (:rref "stop_callback"))) (:deleted t))
       (:method "operator=" ((c (:ref (:const "stop_callback")))) (:ref "stop_callback") (:deleted t))
       (:method "operator=" ((c (:rref "stop_callback"))) (:ref "stop_callback") (:deleted t)))
      (:private
       (:field "callback_" Callback)))
    (:guide "stop_callback" ((st "stop_token") (cb Callback)) ("stop_callback" Callback)
      (:clause "[stopcallback]" :template ((:type Callback))))))
