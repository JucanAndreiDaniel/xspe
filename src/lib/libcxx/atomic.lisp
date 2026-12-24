;;;; atomic.lisp - <atomic>: the atomic types. Every access is a hole (no intrinsic takes a memory order); what
;;;; the draft says in terms of those accesses is a body.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: the synopsis, member declarations, noexcept, explicit, constexpr, clauses and bodies.
;;;; Not checked: the order and consistency rules and the preconditions.
;;;; A member of atomic and atomic_flag is declared without and with volatile (:volatile :both); the volatile ones
;;;; take part even where the access is not always lock-free ([depr.atomics.volatile]). <memory> owes the
;;;; specialisations for shared_ptr and weak_ptr ([util.smartptr.atomic]); <stdatomic.h> is no header here.

(in-package :libcxx)

(defcxx "atomic" (:clause "[atomics]" :uses ("atomic" "type_traits"))
  (:macro "ATOMIC_BOOL_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_CHAR_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_CHAR8_T_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_CHAR16_T_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_CHAR32_T_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_WCHAR_T_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_SHORT_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_INT_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_LONG_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_LLONG_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_POINTER_LOCK_FREE" :constant (:clause "[atomics.lockfree]"
          :refused "atomics: a fact of the ABI"))
  (:macro "ATOMIC_FLAG_INIT" :constant (:clause "[atomics.flag]"
          :refused "form: a braced initialiser"))
  (:namespace "std"
    (:enum "memory_order" (:clause "[atomics.order]" :scoped t)
      "relaxed" "consume" "acquire" "release" "acq_rel" "seq_cst")
    (:variable "memory_order_relaxed" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::relaxed")
    (:variable "memory_order_consume" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::consume")
    (:variable "memory_order_acquire" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::acquire")
    (:variable "memory_order_release" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::release")
    (:variable "memory_order_acq_rel" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::acq_rel")
    (:variable "memory_order_seq_cst" "memory_order" (:clause "[atomics.order]" :inline t :constexpr t)
      "memory_order::seq_cst")
    ;; the failure order that a single order stands for
    (:function "failure_order" ((order "memory_order")) "memory_order"
      (:clause "[atomics.types.operations]" :constexpr t :noexcept t)
      (cond ((op "==" order "memory_order::acq_rel") (ret "memory_order::acquire"))
            ((op "==" order "memory_order::release") (ret "memory_order::relaxed"))
            (t (ret order))))
    (:function "kill_dependency" ((y T)) T
      (:clause "[atomics.order]" :template ((:type T)) :noexcept t)
      (ret y))
    (:class "atomic" (:clause "[atomics.types.generic]" :template ((:type T)) :key :struct)
      (:alias "value_type" () T)
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:volatile :both :const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:volatile :both :const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:volatile :both :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:volatile :both :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:volatile :both :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "operator=" ((x (:ref (:const "atomic")))) (:ref "atomic") (:volatile :both :deleted t))
      (:ctor () (:constexpr t :noexcept ("is_nothrow_default_constructible_v" T)
         :refused "atomics: an object of atomic accesses" :mandates ("is_default_constructible_v" T)))
      (:ctor ((desired T)) (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((x (:ref (:const "atomic")))) (:deleted t)))
    (:class "atomic" (:clause "[atomics.types.int]" :template ((:type T :is "integral"))
             :requires (not ("is_same_v" T :bool)) :key :struct :specializes (T))
      (:alias "value_type" () T)
      (:alias "difference_type" () "value_type")
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:volatile :both :const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:volatile :both :const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:volatile :both :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:volatile :both :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:volatile :both :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "operator=" ((x (:ref (:const "atomic")))) (:ref "atomic") (:volatile :both :deleted t))
      (:ctor () (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((desired T)) (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((x (:ref (:const "atomic")))) (:deleted t))
      (:method "fetch_add" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_sub" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_and" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_or" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_xor" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "operator+=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (cast T (op "+" (cast ("make_unsigned_t" T) (mcall this "fetch_add" operand)) (cast ("make_unsigned_t" T)
               operand)))))
      (:method "operator-=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (cast T (op "-" (cast ("make_unsigned_t" T) (mcall this "fetch_sub" operand)) (cast ("make_unsigned_t" T)
               operand)))))
      (:method "operator&=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (op "&" (mcall this "fetch_and" operand) operand)))
      (:method "operator|=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (op "|" (mcall this "fetch_or" operand) operand)))
      (:method "operator^=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (op "^" (mcall this "fetch_xor" operand) operand)))
      (:method "operator++" ((postfix :int)) T (:volatile :both :noexcept t) (ret (mcall this "fetch_add" 1)))
      (:method "operator++" () T (:volatile :both :noexcept t) (ret (cast T (op "+" (cast ("make_unsigned_t" T) (mcall this "fetch_add"
            1)) (cast ("make_unsigned_t" T) 1)))))
      (:method "operator--" ((postfix :int)) T (:volatile :both :noexcept t) (ret (mcall this "fetch_sub" 1)))
      (:method "operator--" () T (:volatile :both :noexcept t) (ret (cast T (op "-" (cast ("make_unsigned_t" T) (mcall this "fetch_sub"
            1)) (cast ("make_unsigned_t" T) 1))))))
    (:class "atomic" (:clause "[atomics.types.float]" :template ((:type T :is "floating_point"))
             :key :struct :specializes (T))
      (:alias "value_type" () T)
      (:alias "difference_type" () "value_type")
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:volatile :both :const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:volatile :both :const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:volatile :both :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:volatile :both :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:volatile :both :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "operator=" ((x (:ref (:const "atomic")))) (:ref "atomic") (:volatile :both :deleted t))
      (:ctor () (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((desired T)) (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((x (:ref (:const "atomic")))) (:deleted t))
      (:method "fetch_add" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_sub" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:volatile :both :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "operator+=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (op "+" (mcall this "fetch_add" operand) operand)))
      (:method "operator-=" ((operand T)) T (:volatile :both :noexcept t)
         (ret (op "-" (mcall this "fetch_sub" operand) operand))))
    (:class "atomic" (:clause "[atomics.types.pointer]" :template ((:type T)) :key :struct :specializes ((:ptr T)))
      (:alias "value_type" () (:ptr T))
      (:alias "difference_type" () :ptrdiff)
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:volatile :both :const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired (:ptr T)) (order "memory_order" :default "memory_order::seq_cst"))
               :void (:volatile :both :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) (:ptr T) (:volatile :both :const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T*" () (:ptr T) (:volatile :both :const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired (:ptr T)) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:volatile :both :noexcept t :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref (:ptr T))) (desired (:ptr T)) (success "memory_order")
               (failure "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref (:ptr T))) (desired (:ptr T)) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref (:ptr T))) (desired (:ptr T)) (success "memory_order")
               (failure "memory_order")) :bool
         (:volatile :both :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref (:ptr T))) (desired (:ptr T)) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old (:ptr T)) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :const t
               :noexcept t :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:volatile :both :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:volatile :both :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired (:ptr T))) (:ptr T) (:volatile :both :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "operator=" ((x (:ref (:const "atomic")))) (:ref "atomic") (:volatile :both :deleted t))
      (:ctor () (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((desired (:ptr T))) (:constexpr t :noexcept t :refused "atomics: an object of atomic accesses"))
      (:ctor ((x (:ref (:const "atomic")))) (:deleted t))
      (:method "fetch_add" ((operand :ptrdiff) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:volatile :both :noexcept t :refused "atomics: read, modify and write" :mandates (and ("is_object_v" T) (> (sizeof T) 0))))
      (:method "fetch_sub" ((operand :ptrdiff) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:volatile :both :noexcept t :refused "atomics: read, modify and write" :mandates (and ("is_object_v" T) (> (sizeof T) 0))))
      (:method "operator+=" ((operand :ptrdiff)) (:ptr T) (:volatile :both :noexcept t)
         (ret (op "+" (mcall this "fetch_add" operand) operand)))
      (:method "operator-=" ((operand :ptrdiff)) (:ptr T) (:volatile :both :noexcept t)
         (ret (op "-" (mcall this "fetch_sub" operand) operand)))
      (:method "operator++" ((postfix :int)) (:ptr T) (:volatile :both :noexcept t) (ret (mcall this "fetch_add" 1)))
      (:method "operator++" () (:ptr T) (:volatile :both :noexcept t) (ret (op "+" (mcall this "fetch_add" 1) 1)))
      (:method "operator--" ((postfix :int)) (:ptr T) (:volatile :both :noexcept t) (ret (mcall this "fetch_sub" 1)))
      (:method "operator--" () (:ptr T) (:volatile :both :noexcept t) (ret (op "-" (mcall this "fetch_sub" 1) 1))))
    (:class "atomic_ref" (:clause "[atomics.ref.generic]" :template ((:type T)) :key :struct)
      (:alias "value_type" () T)
      (:variable "required_alignment" :size (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:ctor ((obj (:ref T))) (:explicit t :refused "atomics: a reference that all accesses go through"))
      (:ctor ((x (:ref (:const "atomic_ref")))) (:noexcept t :refused "atomics: a second reference"))
      (:method "is_lock_free" () :bool (:const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t
               :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t
               :noexcept t :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:const t :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:const t :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:const t :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "operator=" ((x (:ref (:const "atomic_ref")))) (:ref "atomic_ref") (:deleted t)))
    (:class "atomic_ref" (:clause "[atomics.ref.int]" :template ((:type T :is "integral"))
             :requires (not ("is_same_v" T :bool)) :key :struct :specializes (T))
      (:alias "value_type" () T)
      (:alias "difference_type" () "value_type")
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:const t :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:const t :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:const t :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "fetch_add" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_sub" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_and" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_or" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_xor" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "operator+=" ((operand T)) T (:const t :noexcept t)
         (ret (cast T (op "+" (cast ("make_unsigned_t" T) (mcall this "fetch_add" operand)) (cast ("make_unsigned_t" T)
               operand)))))
      (:method "operator-=" ((operand T)) T (:const t :noexcept t)
         (ret (cast T (op "-" (cast ("make_unsigned_t" T) (mcall this "fetch_sub" operand)) (cast ("make_unsigned_t" T)
               operand)))))
      (:method "operator&=" ((operand T)) T (:const t :noexcept t)
         (ret (op "&" (mcall this "fetch_and" operand) operand)))
      (:method "operator|=" ((operand T)) T (:const t :noexcept t)
         (ret (op "|" (mcall this "fetch_or" operand) operand)))
      (:method "operator^=" ((operand T)) T (:const t :noexcept t)
         (ret (op "^" (mcall this "fetch_xor" operand) operand)))
      (:method "operator++" ((postfix :int)) T (:const t :noexcept t) (ret (mcall this "fetch_add" 1)))
      (:method "operator++" () T (:const t :noexcept t) (ret (cast T (op "+" (cast ("make_unsigned_t" T) (mcall this
            "fetch_add" 1)) (cast ("make_unsigned_t" T) 1)))))
      (:method "operator--" ((postfix :int)) T (:const t :noexcept t) (ret (mcall this "fetch_sub" 1)))
      (:method "operator--" () T (:const t :noexcept t) (ret (cast T (op "-" (cast ("make_unsigned_t" T) (mcall this
            "fetch_sub" 1)) (cast ("make_unsigned_t" T) 1)))))
      (:variable "required_alignment" :size (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:ctor ((obj (:ref T))) (:explicit t :refused "atomics: a reference that all accesses go through"))
      (:ctor ((x (:ref (:const "atomic_ref")))) (:noexcept t :refused "atomics: a second reference"))
      (:method "operator=" ((x (:ref (:const "atomic_ref")))) (:ref "atomic_ref") (:deleted t)))
    (:class "atomic_ref" (:clause "[atomics.ref.float]" :template ((:type T :is "floating_point"))
             :key :struct :specializes (T))
      (:alias "value_type" () T)
      (:alias "difference_type" () "value_type")
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T" () T (:const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (success "memory_order") (failure
               "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref T)) (desired T) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old T) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t :noexcept t
               :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:const t :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:const t :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired T)) T (:const t :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "fetch_add" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "fetch_sub" ((operand T) (order "memory_order" :default "memory_order::seq_cst")) T (:const t :noexcept t
               :refused "atomics: read, modify and write"))
      (:method "operator+=" ((operand T)) T (:const t :noexcept t)
         (ret (op "+" (mcall this "fetch_add" operand) operand)))
      (:method "operator-=" ((operand T)) T (:const t :noexcept t)
         (ret (op "-" (mcall this "fetch_sub" operand) operand)))
      (:variable "required_alignment" :size (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:ctor ((obj (:ref T))) (:explicit t :refused "atomics: a reference that all accesses go through"))
      (:ctor ((x (:ref (:const "atomic_ref")))) (:noexcept t :refused "atomics: a second reference"))
      (:method "operator=" ((x (:ref (:const "atomic_ref")))) (:ref "atomic_ref") (:deleted t)))
    (:class "atomic_ref" (:clause "[atomics.ref.pointer]" :template ((:type T)) :key :struct :specializes ((:ptr T)))
      (:alias "value_type" () (:ptr T))
      (:alias "difference_type" () :ptrdiff)
      (:variable "is_always_lock_free" :bool (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:method "is_lock_free" () :bool (:const t :noexcept t
         :refused "atomics: whether the ABI's operation takes no lock"))
      (:method "store" ((desired (:ptr T)) (order "memory_order" :default "memory_order::seq_cst"))
               :void (:const t :noexcept t
         :refused "atomics: one atomic operation"))
      (:method "load" ((order "memory_order" :default "memory_order::seq_cst")) (:ptr T) (:const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "operator T*" () (:ptr T) (:const t :noexcept t)
         (ret (mcall this "load")))
      (:method "exchange" ((desired (:ptr T)) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:const t :noexcept t :refused "atomics: one atomic swap"))
      (:method "compare_exchange_weak" ((expected (:ref (:ptr T))) (desired (:ptr T)) (success "memory_order")
               (failure "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_weak" ((expected (:ref (:ptr T))) (desired (:ptr T)) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_weak" expected desired order ("failure_order" order))))
      (:method "compare_exchange_strong" ((expected (:ref (:ptr T))) (desired (:ptr T)) (success "memory_order")
               (failure "memory_order")) :bool
         (:const t :noexcept t :refused "atomics: compare and swap"))
      (:method "compare_exchange_strong" ((expected (:ref (:ptr T))) (desired (:ptr T)) (order "memory_order"
               :default "memory_order::seq_cst")) :bool (:const t :noexcept t)
         (ret (mcall this "compare_exchange_strong" expected desired order ("failure_order" order))))
      (:method "wait" ((old (:ptr T)) (order "memory_order" :default "memory_order::seq_cst")) :void (:const t
               :noexcept t :refused "atomics: block while the value is OLD"))
      (:method "notify_one" () :void (:const t :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:const t :noexcept t :refused "atomics: wake all waiters"))
      (:method "operator=" ((desired (:ptr T))) (:ptr T) (:const t :noexcept t)
         (mcall this "store" desired)
         (ret desired))
      (:method "fetch_add" ((operand :ptrdiff) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:const t :noexcept t :refused "atomics: read, modify and write" :mandates (and ("is_object_v" T) (> (sizeof T) 0))))
      (:method "fetch_sub" ((operand :ptrdiff) (order "memory_order" :default "memory_order::seq_cst")) (:ptr T)
               (:const t :noexcept t :refused "atomics: read, modify and write" :mandates (and ("is_object_v" T) (> (sizeof T) 0))))
      (:method "operator+=" ((operand :ptrdiff)) (:ptr T) (:const t :noexcept t)
         (ret (op "+" (mcall this "fetch_add" operand) operand)))
      (:method "operator-=" ((operand :ptrdiff)) (:ptr T) (:const t :noexcept t)
         (ret (op "-" (mcall this "fetch_sub" operand) operand)))
      (:method "operator++" ((postfix :int)) (:ptr T) (:const t :noexcept t) (ret (mcall this "fetch_add" 1)))
      (:method "operator++" () (:ptr T) (:const t :noexcept t) (ret (op "+" (mcall this "fetch_add" 1) 1)))
      (:method "operator--" ((postfix :int)) (:ptr T) (:const t :noexcept t) (ret (mcall this "fetch_sub" 1)))
      (:method "operator--" () (:ptr T) (:const t :noexcept t) (ret (op "-" (mcall this "fetch_sub" 1) 1)))
      (:variable "required_alignment" :size (:static t :constexpr t :refused "atomics: a fact of the ABI"))
      (:ctor ((obj (:ref (:ptr T)))) (:explicit t :refused "atomics: a reference that all accesses go through"))
      (:ctor ((x (:ref (:const "atomic_ref")))) (:noexcept t :refused "atomics: a second reference"))
      (:method "operator=" ((x (:ref (:const "atomic_ref")))) (:ref "atomic_ref") (:deleted t)))
    (:class "atomic_flag" (:clause "[atomics.flag]" :key :struct)
      (:ctor () (:constexpr t :noexcept t :refused "atomics: a clear flag"))
      (:ctor ((x (:ref (:const "atomic_flag")))) (:deleted t))
      (:method "operator=" ((x (:ref (:const "atomic_flag")))) (:ref "atomic_flag") (:volatile :both :deleted t))
      (:method "test" ((order "memory_order" :default "memory_order::seq_cst")) :bool (:volatile :both :const t :noexcept t
               :refused "atomics: one atomic read"))
      (:method "wait" ((old :bool) (order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :const t
               :noexcept t :refused "atomics: block while the flag is OLD"))
      (:method "test_and_set" ((order "memory_order" :default "memory_order::seq_cst")) :bool (:volatile :both :noexcept t
               :refused "atomics: set and read"))
      (:method "clear" ((order "memory_order" :default "memory_order::seq_cst")) :void (:volatile :both :noexcept t
               :refused "atomics: one atomic write"))
      (:method "notify_one" () :void (:volatile :both :noexcept t :refused "atomics: wake one waiter"))
      (:method "notify_all" () :void (:volatile :both :noexcept t :refused "atomics: wake all waiters")))
    (:function "atomic_is_lock_free" ((obj (:ptr (:const ("atomic" T))))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "is_lock_free")))
    (:function "atomic_is_lock_free" ((obj (:ptr (:const (:volatile ("atomic" T)))))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "is_lock_free")))
    (:function "atomic_store" ((obj (:ptr ("atomic" T))) (desired (:dep ("atomic" T) "value_type"))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "store" desired))
    (:function "atomic_store" ((obj (:ptr (:volatile ("atomic" T)))) (desired (:dep ("atomic" T) "value_type"))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "store" desired))
    (:function "atomic_store_explicit" ((obj (:ptr ("atomic" T))) (desired (:dep ("atomic" T) "value_type")) (order
             "memory_order")) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "store" desired order))
    (:function "atomic_store_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (desired (:dep ("atomic" T) "value_type"))
          (order
             "memory_order")) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "store" desired order))
    (:function "atomic_load" ((obj (:ptr (:const ("atomic" T))))) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "load")))
    (:function "atomic_load" ((obj (:ptr (:const (:volatile ("atomic" T)))))) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "load")))
    (:function "atomic_load_explicit" ((obj (:ptr (:const ("atomic" T)))) (order "memory_order")) (:dep ("atomic" T)
             "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "load" order)))
    (:function "atomic_load_explicit" ((obj (:ptr (:const (:volatile ("atomic" T))))) (order "memory_order")) (:dep
          ("atomic" T)
             "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "load" order)))
    (:function "atomic_exchange" ((obj (:ptr ("atomic" T))) (desired (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "exchange" desired)))
    (:function "atomic_exchange" ((obj (:ptr (:volatile ("atomic" T)))) (desired (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "exchange" desired)))
    (:function "atomic_exchange_explicit" ((obj (:ptr ("atomic" T))) (desired (:dep ("atomic" T) "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "exchange" desired order)))
    (:function "atomic_exchange_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (desired (:dep ("atomic" T)
          "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "exchange" desired order)))
    (:function "atomic_compare_exchange_weak" ((obj (:ptr ("atomic" T))) (expected (:ptr (:dep ("atomic" T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type"))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_weak" (deref expected) desired)))
    (:function "atomic_compare_exchange_weak" ((obj (:ptr (:volatile ("atomic" T)))) (expected (:ptr (:dep ("atomic" T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type"))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_weak" (deref expected) desired)))
    (:function "atomic_compare_exchange_weak_explicit" ((obj (:ptr ("atomic" T))) (expected (:ptr (:dep ("atomic" T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type")) (success "memory_order") (failure
             "memory_order")) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_weak" (deref expected) desired success failure)))
    (:function "atomic_compare_exchange_weak_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (expected (:ptr (:dep
          ("atomic" T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type")) (success "memory_order") (failure
             "memory_order")) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_weak" (deref expected) desired success failure)))
    (:function "atomic_compare_exchange_strong" ((obj (:ptr ("atomic" T))) (expected (:ptr (:dep ("atomic" T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type"))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_strong" (deref expected) desired)))
    (:function "atomic_compare_exchange_strong" ((obj (:ptr (:volatile ("atomic" T)))) (expected (:ptr (:dep ("atomic"
          T)
             "value_type"))) (desired (:dep ("atomic" T) "value_type"))) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_strong" (deref expected) desired)))
    (:function "atomic_compare_exchange_strong_explicit" ((obj (:ptr ("atomic" T))) (expected
             (:ptr (:dep ("atomic" T) "value_type"))) (desired (:dep ("atomic" T) "value_type")) (success
             "memory_order") (failure "memory_order")) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_strong" (deref expected) desired success failure)))
    (:function "atomic_compare_exchange_strong_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (expected
             (:ptr (:dep ("atomic" T) "value_type"))) (desired (:dep ("atomic" T) "value_type")) (success
             "memory_order") (failure "memory_order")) :bool
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "compare_exchange_strong" (deref expected) desired success failure)))
    (:function "atomic_fetch_add" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "difference_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_add" operand)))
    (:function "atomic_fetch_add" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
          "difference_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_add" operand)))
    (:function "atomic_fetch_add_explicit" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T)
             "difference_type")) (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_add" operand order)))
    (:function "atomic_fetch_add_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
             "difference_type")) (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_add" operand order)))
    (:function "atomic_fetch_sub" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "difference_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_sub" operand)))
    (:function "atomic_fetch_sub" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
          "difference_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_sub" operand)))
    (:function "atomic_fetch_sub_explicit" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T)
             "difference_type")) (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_sub" operand order)))
    (:function "atomic_fetch_sub_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
             "difference_type")) (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_sub" operand order)))
    (:function "atomic_fetch_and" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_and" operand)))
    (:function "atomic_fetch_and" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_and" operand)))
    (:function "atomic_fetch_and_explicit" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_and" operand order)))
    (:function "atomic_fetch_and_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
          "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_and" operand order)))
    (:function "atomic_fetch_or" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_or" operand)))
    (:function "atomic_fetch_or" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_or" operand)))
    (:function "atomic_fetch_or_explicit" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_or" operand order)))
    (:function "atomic_fetch_or_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
          "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_or" operand order)))
    (:function "atomic_fetch_xor" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_xor" operand)))
    (:function "atomic_fetch_xor" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T) "value_type")))
             (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_xor" operand)))
    (:function "atomic_fetch_xor_explicit" ((obj (:ptr ("atomic" T))) (operand (:dep ("atomic" T) "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_xor" operand order)))
    (:function "atomic_fetch_xor_explicit" ((obj (:ptr (:volatile ("atomic" T)))) (operand (:dep ("atomic" T)
          "value_type"))
             (order "memory_order")) (:dep ("atomic" T) "value_type")
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (ret (mcall (deref obj) "fetch_xor" operand order)))
    (:function "atomic_wait" ((obj (:ptr (:const ("atomic" T)))) (old (:dep ("atomic" T) "value_type"))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "wait" old))
    (:function "atomic_wait" ((obj (:ptr (:const (:volatile ("atomic" T))))) (old (:dep ("atomic" T) "value_type")))
          :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "wait" old))
    (:function "atomic_wait_explicit" ((obj (:ptr (:const ("atomic" T)))) (old (:dep ("atomic" T) "value_type")) (order
             "memory_order")) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "wait" old order))
    (:function "atomic_wait_explicit" ((obj (:ptr (:const (:volatile ("atomic" T))))) (old (:dep ("atomic" T)
          "value_type")) (order
             "memory_order")) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "wait" old order))
    (:function "atomic_notify_one" ((obj (:ptr ("atomic" T)))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "notify_one"))
    (:function "atomic_notify_one" ((obj (:ptr (:volatile ("atomic" T))))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "notify_one"))
    (:function "atomic_notify_all" ((obj (:ptr ("atomic" T)))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "notify_all"))
    (:function "atomic_notify_all" ((obj (:ptr (:volatile ("atomic" T))))) :void
      (:clause "[atomics.types.operations]" :template ((:type T)) :noexcept t)
      (mcall (deref obj) "notify_all"))
    (:function "atomic_flag_test" ((obj (:ptr (:const "atomic_flag")))) :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test")))
    (:function "atomic_flag_test" ((obj (:ptr (:const (:volatile "atomic_flag"))))) :bool (:clause "[atomics.flag]"
          :noexcept t)
      (ret (mcall (deref obj) "test")))
    (:function "atomic_flag_test_explicit" ((obj (:ptr (:const "atomic_flag"))) (order "memory_order"))
             :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test" order)))
    (:function "atomic_flag_test_explicit" ((obj (:ptr (:const (:volatile "atomic_flag")))) (order "memory_order"))
             :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test" order)))
    (:function "atomic_flag_test_and_set" ((obj (:ptr "atomic_flag"))) :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test_and_set")))
    (:function "atomic_flag_test_and_set" ((obj (:ptr (:volatile "atomic_flag")))) :bool (:clause "[atomics.flag]"
          :noexcept t)
      (ret (mcall (deref obj) "test_and_set")))
    (:function "atomic_flag_test_and_set_explicit" ((obj (:ptr "atomic_flag")) (order "memory_order"))
             :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test_and_set" order)))
    (:function "atomic_flag_test_and_set_explicit" ((obj (:ptr (:volatile "atomic_flag"))) (order "memory_order"))
             :bool (:clause "[atomics.flag]" :noexcept t)
      (ret (mcall (deref obj) "test_and_set" order)))
    (:function "atomic_flag_clear" ((obj (:ptr "atomic_flag"))) :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "clear"))
    (:function "atomic_flag_clear" ((obj (:ptr (:volatile "atomic_flag")))) :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "clear"))
    (:function "atomic_flag_clear_explicit" ((obj (:ptr "atomic_flag")) (order "memory_order"))
             :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "clear" order))
    (:function "atomic_flag_clear_explicit" ((obj (:ptr (:volatile "atomic_flag"))) (order "memory_order"))
             :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "clear" order))
    (:function "atomic_flag_wait" ((obj (:ptr (:const "atomic_flag"))) (old :bool)) :void (:clause "[atomics.flag]"
             :noexcept t)
      (mcall (deref obj) "wait" old))
    (:function "atomic_flag_wait" ((obj (:ptr (:const (:volatile "atomic_flag")))) (old :bool)) :void (:clause
          "[atomics.flag]"
             :noexcept t)
      (mcall (deref obj) "wait" old))
    (:function "atomic_flag_wait_explicit" ((obj (:ptr (:const "atomic_flag"))) (old :bool) (order "memory_order"))
             :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "wait" old order))
    (:function "atomic_flag_wait_explicit" ((obj (:ptr (:const (:volatile "atomic_flag")))) (old :bool) (order
          "memory_order"))
             :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "wait" old order))
    (:function "atomic_flag_notify_one" ((obj (:ptr "atomic_flag"))) :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "notify_one"))
    (:function "atomic_flag_notify_one" ((obj (:ptr (:volatile "atomic_flag")))) :void (:clause "[atomics.flag]"
          :noexcept t)
      (mcall (deref obj) "notify_one"))
    (:function "atomic_flag_notify_all" ((obj (:ptr "atomic_flag"))) :void (:clause "[atomics.flag]" :noexcept t)
      (mcall (deref obj) "notify_all"))
    (:function "atomic_flag_notify_all" ((obj (:ptr (:volatile "atomic_flag")))) :void (:clause "[atomics.flag]"
          :noexcept t)
      (mcall (deref obj) "notify_all"))
    (:function "atomic_thread_fence" ((order "memory_order")) :void
      (:clause "[atomics.fences]" :noexcept t :refused "atomics: a fence"))
    (:function "atomic_signal_fence" ((order "memory_order")) :void
      (:clause "[atomics.fences]" :noexcept t :refused "atomics: a fence against signal handlers"))
    (:alias "atomic_bool" (:clause "[atomics.alias]") ("atomic" :bool))
    (:alias "atomic_char" (:clause "[atomics.alias]") ("atomic" :char))
    (:alias "atomic_schar" (:clause "[atomics.alias]") ("atomic" :signed-char))
    (:alias "atomic_uchar" (:clause "[atomics.alias]") ("atomic" :uchar))
    (:alias "atomic_short" (:clause "[atomics.alias]") ("atomic" :short))
    (:alias "atomic_ushort" (:clause "[atomics.alias]") ("atomic" :ushort))
    (:alias "atomic_int" (:clause "[atomics.alias]") ("atomic" :int))
    (:alias "atomic_uint" (:clause "[atomics.alias]") ("atomic" :uint))
    (:alias "atomic_long" (:clause "[atomics.alias]") ("atomic" :long))
    (:alias "atomic_ulong" (:clause "[atomics.alias]") ("atomic" :ulong))
    (:alias "atomic_llong" (:clause "[atomics.alias]") ("atomic" :llong))
    (:alias "atomic_ullong" (:clause "[atomics.alias]") ("atomic" :ullong))
    (:alias "atomic_char8_t" (:clause "[atomics.alias]") ("atomic" :char8))
    (:alias "atomic_char16_t" (:clause "[atomics.alias]") ("atomic" :char16))
    (:alias "atomic_char32_t" (:clause "[atomics.alias]") ("atomic" :char32))
    (:alias "atomic_wchar_t" (:clause "[atomics.alias]") ("atomic" :wchar))
    (:alias "atomic_size_t" (:clause "[atomics.alias]") ("atomic" :size))
    (:alias "atomic_ptrdiff_t" (:clause "[atomics.alias]") ("atomic" :ptrdiff))
    (:needs :alias "int8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int8_t" (:clause "[atomics.alias]") ("atomic" "int8_t"))
    (:needs :alias "uint8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint8_t" (:clause "[atomics.alias]") ("atomic" "uint8_t"))
    (:needs :alias "int16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int16_t" (:clause "[atomics.alias]") ("atomic" "int16_t"))
    (:needs :alias "uint16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint16_t" (:clause "[atomics.alias]") ("atomic" "uint16_t"))
    (:needs :alias "int32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int32_t" (:clause "[atomics.alias]") ("atomic" "int32_t"))
    (:needs :alias "uint32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint32_t" (:clause "[atomics.alias]") ("atomic" "uint32_t"))
    (:needs :alias "int64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int64_t" (:clause "[atomics.alias]") ("atomic" "int64_t"))
    (:needs :alias "uint64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint64_t" (:clause "[atomics.alias]") ("atomic" "uint64_t"))
    (:needs :alias "intptr_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_intptr_t" (:clause "[atomics.alias]") ("atomic" "intptr_t"))
    (:needs :alias "uintptr_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uintptr_t" (:clause "[atomics.alias]") ("atomic" "uintptr_t"))
    (:needs :alias "intmax_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_intmax_t" (:clause "[atomics.alias]") ("atomic" "intmax_t"))
    (:needs :alias "uintmax_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uintmax_t" (:clause "[atomics.alias]") ("atomic" "uintmax_t"))
    (:needs :alias "int_least8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_least8_t" (:clause "[atomics.alias]") ("atomic" "int_least8_t"))
    (:needs :alias "uint_least8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_least8_t" (:clause "[atomics.alias]") ("atomic" "uint_least8_t"))
    (:needs :alias "int_least16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_least16_t" (:clause "[atomics.alias]") ("atomic" "int_least16_t"))
    (:needs :alias "uint_least16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_least16_t" (:clause "[atomics.alias]") ("atomic" "uint_least16_t"))
    (:needs :alias "int_least32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_least32_t" (:clause "[atomics.alias]") ("atomic" "int_least32_t"))
    (:needs :alias "uint_least32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_least32_t" (:clause "[atomics.alias]") ("atomic" "uint_least32_t"))
    (:needs :alias "int_least64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_least64_t" (:clause "[atomics.alias]") ("atomic" "int_least64_t"))
    (:needs :alias "uint_least64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_least64_t" (:clause "[atomics.alias]") ("atomic" "uint_least64_t"))
    (:needs :alias "int_fast8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_fast8_t" (:clause "[atomics.alias]") ("atomic" "int_fast8_t"))
    (:needs :alias "uint_fast8_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_fast8_t" (:clause "[atomics.alias]") ("atomic" "uint_fast8_t"))
    (:needs :alias "int_fast16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_fast16_t" (:clause "[atomics.alias]") ("atomic" "int_fast16_t"))
    (:needs :alias "uint_fast16_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_fast16_t" (:clause "[atomics.alias]") ("atomic" "uint_fast16_t"))
    (:needs :alias "int_fast32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_fast32_t" (:clause "[atomics.alias]") ("atomic" "int_fast32_t"))
    (:needs :alias "uint_fast32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_fast32_t" (:clause "[atomics.alias]") ("atomic" "uint_fast32_t"))
    (:needs :alias "int_fast64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_int_fast64_t" (:clause "[atomics.alias]") ("atomic" "int_fast64_t"))
    (:needs :alias "uint_fast64_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:alias "atomic_uint_fast64_t" (:clause "[atomics.alias]") ("atomic" "uint_fast64_t"))
    (:alias "atomic_signed_lock_free" (:clause "[atomics.alias]" :refused "atomics: a fact of the ABI"))
    (:alias "atomic_unsigned_lock_free" (:clause "[atomics.alias]" :refused "atomics: a fact of the ABI"))
    (:needs :concept "integral" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))))
