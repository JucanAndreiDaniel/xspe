;;;; typeidx.lisp - <typeindex>: type_index, a type_info as a key.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "typeindex" (:clause "[type.index]" :uses ("utility" "typeinfo" "compare" "functional"))
  (:namespace "std"
    (:class "type_index" (:clause "[type.index.overview]")
      (:private (:field "target" (:ptr (:const "type_info"))))
      (:public
       (:ctor ((rhs (:ref (:const "type_info")))) (:noexcept t) (:init ("target" (addr rhs))))
       (:method "operator==" ((rhs (:ref (:const "type_index")))) :bool (:const t :noexcept t)
         (ret (op "==" (deref (@ "target")) (deref (field rhs "target")))))
       (:method "operator<" ((rhs (:ref (:const "type_index")))) :bool (:const t :noexcept t)
         (ret (mcall (deref (@ "target")) "before" (deref (field rhs "target")))))
       (:method "operator>" ((rhs (:ref (:const "type_index")))) :bool (:const t :noexcept t)
         (ret (mcall (deref (field rhs "target")) "before" (deref (@ "target")))))
       (:method "operator<=" ((rhs (:ref (:const "type_index")))) :bool (:const t :noexcept t)
         (ret (not (mcall (deref (field rhs "target")) "before" (deref (@ "target"))))))
       (:method "operator>=" ((rhs (:ref (:const "type_index")))) :bool (:const t :noexcept t)
         (ret (not (mcall (deref (@ "target")) "before" (deref (field rhs "target"))))))
       (:method "operator<=>" ((rhs (:ref (:const "type_index")))) "strong_ordering" (:const t :noexcept t)
         (when (op "==" (deref (@ "target")) (deref (field rhs "target"))) (ret "strong_ordering::equal"))
         (when (mcall (deref (@ "target")) "before" (deref (field rhs "target"))) (ret "strong_ordering::less"))
         (ret "strong_ordering::greater"))
       (:method "hash_code" () :size (:const t :noexcept t) (ret (mcall (deref (@ "target")) "hash_code")))
       (:method "name" () (:ptr (:const :char)) (:const t :noexcept t) (ret (mcall (deref (@ "target")) "name")))))
    (:class "hash" (:clause "[type.index.hash]" :specializes ("type_index") :key :struct)
      (:method "operator()" ((index "type_index")) :size (:const t :noexcept t) (ret (mcall index "hash_code"))))))
