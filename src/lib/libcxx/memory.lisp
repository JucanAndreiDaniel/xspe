;;;; memory.lisp - <memory>: what a container asks of it: construct_at, destroy, allocator, allocator_traits.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "memory" (:clause "[memory]" :uses ("type_traits" "utility" "new"))
  (:namespace "std"
    (:needs :alias "max_align_t" (:header "cstddef" :clause "[support.types.layout]"))
    (:function "addressof" ((r (:ref T))) (:ptr T)
      (:clause "[specialized.addressof]" :template ((:type T)) :constexpr t :noexcept t :intrinsic :addressof))
    (:function "construct_at" ((location (:ptr T)) (args (:pack (:rref Args)))) (:ptr T)
      (:clause "[specialized.construct]" :template ((:type T) (:pack Args)) :constexpr t)
      (ret (new-at location T (expand (tcall "forward" (Args) args)))))
    (:function "destroy_at" ((location (:ptr T))) :void
      (:clause "[specialized.destroy]" :template ((:type T)) :constexpr t)
      (destroy! location))
    ;; over pointers only; the iterator form needs <iterator>
    (:function "destroy" ((first (:ptr T)) (last (:ptr T))) :void
      (:clause "[specialized.destroy]" :template ((:type T)) :constexpr t)
      (loop while (not (p= first last)) do
        ("destroy_at" first)
        (setq first (p+ first 1))))

    (:class "allocator" (:clause "[default.allocator]" :template ((:type T)))
      (:alias "value_type" () T)
      (:alias "size_type" () :size)
      (:alias "difference_type" () :ptrdiff)
      (:alias "propagate_on_container_move_assignment" () "true_type")
      (:ctor () (:constexpr t :noexcept t) (progn))
      (:ctor ((a (:ref (:const "allocator")))) (:constexpr t :noexcept t :defaulted t))
      (:ctor ((a (:ref (:const ("allocator" U))))) (:template ((:type U)) :constexpr t :noexcept t) (progn))
      (:dtor (:constexpr t :defaulted t))
      (:method "allocate" ((n :size)) (:ptr T)
        (:constexpr t :nodiscard t :throws ("std::bad_array_new_length"))
        (when (> n (truncate (max-of :size) (sizeof T)))
          (throw (make "bad_array_new_length")))
        (if-constexpr (> (alignof T) (alignof "max_align_t"))
          (ret (cast (:ptr T) ("operator new" (* n (sizeof T)) (cast "align_val_t" (alignof T)))))
          (ret (cast (:ptr T) ("operator new" (* n (sizeof T)))))))
      (:method "deallocate" ((p (:ptr T)) (n :size)) :void (:constexpr t)
        ("operator delete" p)))
    (:function "operator==" ((a (:ref (:const ("allocator" T)))) (b (:ref (:const ("allocator" U))))) :bool
      (:clause "[allocator.globals]" :template ((:type T) (:type U)) :constexpr t :noexcept t)
      (ret t))

    ;; the member of an allocator if it has it, else the default: how a detected member type is said
    (:class "__pointer" (:clause "[allocator.traits.types]" :template ((:type A) (:type Dummy :default :void)))
      (:alias "type" () (:ptr (:dep A "value_type"))))
    (:class "__pointer" (:clause "[allocator.traits.types]" :template ((:type A)) :specializes (A :void)
                         :requires (requires () (:type (:dep A "pointer"))))
      (:alias "type" () (:dep A "pointer")))

    (:class "allocator_traits" (:clause "[allocator.traits]" :template ((:type Alloc)) :key :struct)
      (:alias "allocator_type" () Alloc)
      (:alias "value_type" () (:dep Alloc "value_type"))
      (:alias "pointer" () (:dep ("__pointer" Alloc) "type"))
      ;; the default; an allocator's own member of this name is not looked for yet
      (:variable "is_always_equal" :bool (:static t :constexpr t) (intrinsic :is-empty Alloc))
      (:method "allocate" ((a (:ref Alloc)) (n :size)) "pointer" (:static t :constexpr t :nodiscard t)
        (ret (mcall a "allocate" n)))
      (:method "deallocate" ((a (:ref Alloc)) (p "pointer") (n :size)) :void (:static t :constexpr t)
        (mcall a "deallocate" p n))
      (:method "construct" ((a (:ref Alloc)) (p (:ptr T)) (args (:pack (:rref Args)))) :void
        (:static t :constexpr t :template ((:type T) (:pack Args)))
        (if-constexpr (requires () (:expr (mcall a "construct" p (expand (tcall "forward" (Args) args)))))
          (mcall a "construct" p (expand (tcall "forward" (Args) args)))
          ("construct_at" p (expand (tcall "forward" (Args) args)))))
      (:method "destroy" ((a (:ref Alloc)) (p (:ptr T))) :void (:static t :constexpr t :template ((:type T)))
        (if-constexpr (requires () (:expr (mcall a "destroy" p)))
          (mcall a "destroy" p)
          ("destroy_at" p)))
      (:method "max_size" ((a (:ref (:const Alloc)))) :size (:static t :constexpr t :noexcept t)
        (if-constexpr (requires () (:expr (mcall a "max_size")))
          (ret (mcall a "max_size"))
          (ret (truncate (max-of :size) (sizeof "value_type"))))))))
