;;;; new.lisp - <new>: storage from the C library's allocator, placement, bad_alloc.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "new" (:clause "[support.dynamic]" :uses ("exception"))
  (:namespace "std"
    (:class "bad_alloc" (:clause "[bad.alloc]" :bases ((:public "exception")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_alloc"))))
    (:class "bad_array_new_length" (:clause "[new.badlength]" :bases ((:public "bad_alloc")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_array_new_length"))))
    (:enum "align_val_t" (:clause "[new.syn]" :scoped t :base :size))
    (:function "launder" ((p (:ptr T))) (:ptr T)
      (:clause "[ptr.launder]" :template ((:type T)) :constexpr t :noexcept t :intrinsic :launder)))
  (:function "operator new" ((n :size)) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :throws ("std::bad_alloc"))
    (let ((p (allocate n)))
      (declare (type (:ptr :void) p))
      (when (nullp p) (throw (make "std::bad_alloc")))
      (ret p)))
  (:function "operator new" ((n :size) (al "std::align_val_t")) (:ptr :void)
    (:clause "[new.delete.single]" :nodiscard t :throws ("std::bad_alloc"))
    (let ((p (allocate-aligned n (cast :size al))))
      (declare (type (:ptr :void) p))
      (when (nullp p) (throw (make "std::bad_alloc")))
      (ret p)))
  ;; the placement form stores nothing
  (:function "operator new" ((n :size) (p (:ptr :void))) (:ptr :void)
    (:clause "[new.delete.placement]" :nodiscard t :noexcept t)
    (ret p))
  (:function "operator delete" ((p (:ptr :void))) :void (:clause "[new.delete.single]" :noexcept t)
    (deallocate p)))
