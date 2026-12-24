;;;; corout.lisp - <coroutine>: coroutine_traits, coroutine_handle and the trivial awaitables.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): each member, its noexcept,
;;;; constexpr and explicit, the operators, the hash and the no-op handle. The draft's constructor of the no-op
;;;; handle is private and noop_coroutine reaches it; it is public here, since the form declares no friend without
;;;; defining it.
;;;;
;;;; The frame and the transfer of control are the compiler's: each operation on a frame is an intrinsic.

(in-package :libcxx)

(defcxx "coroutine" (:clause "[support.coroutine]" :uses ("type_traits" "compare"))
  (:namespace "std"
    (:class "coroutine_traits" (:clause "[coroutine.traits]" :template ((:type R) (:pack Args))))
    (:class "coroutine_traits" (:clause "[coroutine.traits]" :template ((:type R) (:pack Args))
                                :specializes (R (:pack Args))
                                :requires (requires () (:type (:dep R "promise_type"))))
      (:alias "promise_type" () (:dep R "promise_type")))
    (:class "coroutine_handle" (:clause "[coroutine.handle]" :template ((:type Promise :default :void)) :key :struct)
      (:private
       (:field "ptr_" (:ptr :void)))
      (:public
       (:ctor () (:constexpr t :noexcept t) (:init ("ptr_" (null-ptr))))
       (:ctor ((n :nullptr)) (:constexpr t :noexcept t) (:init ("ptr_" (null-ptr))))
       (:method "operator=" ((n :nullptr)) (:ref "coroutine_handle") (:noexcept t)
         (op "=" (@ "ptr_") (null-ptr))
         (ret (deref this)))
       (:method "address" () (:ptr :void) (:const t :constexpr t :noexcept t) (ret (@ "ptr_")))
       (:method "from_address" ((a (:ptr :void))) "coroutine_handle" (:static t :constexpr t)
         (let ((h (make "coroutine_handle")))
           (declare (type "coroutine_handle" h))
           (op "=" (field h "ptr_") a)
           (ret h)))
       (:method "operator bool" () :bool (:explicit t :const t :constexpr t :noexcept t)
         (ret (not (nullp (@ "ptr_")))))
       (:method "done" () :bool (:const t) (ret (intrinsic :coroutine-done (@ "ptr_"))))
       (:method "resume" () :void (:const t) (intrinsic :coroutine-resume (@ "ptr_")))
       (:method "operator()" () :void (:const t) (mcall this "resume"))
       (:method "destroy" () :void (:const t) (intrinsic :coroutine-destroy (@ "ptr_")))
       (:method "from_promise" ((p (:ref Promise))) "coroutine_handle" (:static t)
         (ret ("from_address" (intrinsic :coroutine-from-promise (intrinsic :addressof p)))))
       (:method "promise" () (:ref Promise) (:const t)
         (ret (deref (cast (:ptr Promise) (intrinsic :coroutine-promise (@ "ptr_"))))))
       (:method "operator coroutine_handle<>" () ("coroutine_handle" :void) (:const t :constexpr t :noexcept t)
         (ret (scall ("coroutine_handle" :void) "from_address" (@ "ptr_"))))))
    (:class "coroutine_handle" (:clause "[coroutine.handle]" :template () :specializes (:void) :key :struct)
      (:private
       (:field "ptr_" (:ptr :void)))
      (:public
       (:ctor () (:constexpr t :noexcept t) (:init ("ptr_" (null-ptr))))
       (:ctor ((n :nullptr)) (:constexpr t :noexcept t) (:init ("ptr_" (null-ptr))))
       (:method "operator=" ((n :nullptr)) (:ref "coroutine_handle") (:noexcept t)
         (op "=" (@ "ptr_") (null-ptr))
         (ret (deref this)))
       (:method "address" () (:ptr :void) (:const t :constexpr t :noexcept t) (ret (@ "ptr_")))
       (:method "from_address" ((a (:ptr :void))) "coroutine_handle" (:static t :constexpr t)
         (let ((h (make "coroutine_handle")))
           (declare (type "coroutine_handle" h))
           (op "=" (field h "ptr_") a)
           (ret h)))
       (:method "operator bool" () :bool (:explicit t :const t :constexpr t :noexcept t)
         (ret (not (nullp (@ "ptr_")))))
       (:method "done" () :bool (:const t) (ret (intrinsic :coroutine-done (@ "ptr_"))))
       (:method "resume" () :void (:const t) (intrinsic :coroutine-resume (@ "ptr_")))
       (:method "operator()" () :void (:const t) (mcall this "resume"))
       (:method "destroy" () :void (:const t) (intrinsic :coroutine-destroy (@ "ptr_")))))
    (:function "operator==" ((x ("coroutine_handle" :void)) (y ("coroutine_handle" :void))) :bool
      (:clause "[coroutine.handle.compare]" :constexpr t :noexcept t)
      (ret (p= (mcall x "address") (mcall y "address"))))
    (:function "operator<=>" ((x ("coroutine_handle" :void)) (y ("coroutine_handle" :void))) "strong_ordering"
      (:clause "[coroutine.handle.compare]" :constexpr t :noexcept t)
      (ret (mcall (make "compare_three_way") "operator()" (mcall x "address") (mcall y "address"))))
    (:needs :class "hash" (:header "functional" :clause "[unord.hash]" :arity 1))
    (:class "hash" (:clause "[coroutine.handle.hash]" :template ((:type P)) :specializes (("coroutine_handle" P))
                    :key :struct)
      (:method "operator()" ((h (:ref (:const ("coroutine_handle" P))))) :size (:const t)
        (ret (mcall (make ("hash" (:ptr :void))) "operator()" (mcall h "address")))))

    (:class "noop_coroutine_promise" (:clause "[coroutine.promise.noop]" :key :struct))
    (:class "coroutine_handle" (:clause "[coroutine.handle.noop]" :template ()
                                :specializes ("noop_coroutine_promise") :key :struct)
      (:private
       (:field "ptr_" (:ptr :void)))
      (:public
       ;; only noop_coroutine makes one
       (:ctor ((from_library :int)) (:explicit t :noexcept t) (:init ("ptr_" (intrinsic :noop-coroutine))))
       (:method "operator coroutine_handle<>" () ("coroutine_handle" :void) (:const t :constexpr t :noexcept t)
         (ret (scall ("coroutine_handle" :void) "from_address" (@ "ptr_"))))
       (:method "operator bool" () :bool (:explicit t :const t :constexpr t :noexcept t) (ret t))
       (:method "done" () :bool (:const t :constexpr t :noexcept t) (ret nil))
       (:method "operator()" () :void (:const t :constexpr t :noexcept t) (progn))
       (:method "resume" () :void (:const t :constexpr t :noexcept t) (progn))
       (:method "destroy" () :void (:const t :constexpr t :noexcept t) (progn))
       (:method "promise" () (:ref "noop_coroutine_promise") (:const t :noexcept t)
         (ret (deref (cast (:ptr "noop_coroutine_promise") (intrinsic :coroutine-promise (@ "ptr_"))))))
       (:method "address" () (:ptr :void) (:const t :constexpr t :noexcept t) (ret (@ "ptr_")))))
    (:alias "noop_coroutine_handle" (:clause "[coroutine.noop]") ("coroutine_handle" "noop_coroutine_promise"))
    (:function "noop_coroutine" () "noop_coroutine_handle" (:clause "[coroutine.noop.coroutine]" :noexcept t)
      (ret (make "noop_coroutine_handle" 0)))
    (:class "suspend_never" (:clause "[coroutine.trivial.awaitables]" :key :struct)
      (:method "await_ready" () :bool (:const t :constexpr t :noexcept t) (ret t))
      (:method "await_suspend" ((h ("coroutine_handle" :void))) :void (:const t :constexpr t :noexcept t) (progn))
      (:method "await_resume" () :void (:const t :constexpr t :noexcept t) (progn)))
    (:class "suspend_always" (:clause "[coroutine.trivial.awaitables]" :key :struct)
      (:method "await_ready" () :bool (:const t :constexpr t :noexcept t) (ret nil))
      (:method "await_suspend" ((h ("coroutine_handle" :void))) :void (:const t :constexpr t :noexcept t) (progn))
      (:method "await_resume" () :void (:const t :constexpr t :noexcept t) (progn)))))
