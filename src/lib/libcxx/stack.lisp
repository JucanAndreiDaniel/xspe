;;;; stack.lisp - <stack>: the adaptor over a sequence container.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "stack" (:clause "[container.adaptors]" :uses ("type_traits" "concepts" "utility" "memory" "initializer_list"
                                                    "iterator" "ranges" "compare" "deque"))
  (:namespace "std"
    (:needs :class "from_range_t" (:header "ranges" :clause "[range.utility.conv.general]"))
    (:needs :concept "__container_compatible_range" (:header "array" :clause "[container.intro.reqmts]"))

    (:class "stack" (:clause "[stack.defn]" :template ((:type T) (:type Container :default ("deque" T))))
      (:alias "value_type" () (:dep Container "value_type"))
      (:alias "reference" () (:dep Container "reference"))
      (:alias "const_reference" () (:dep Container "const_reference"))
      (:alias "size_type" () (:dep Container "size_type"))
      (:alias "container_type" () Container)
      (:protected
       (:field "c" Container))
      (:public
       (:ctor () (:constexpr t) (:init ("c")))
       (:ctor ((cont (:ref (:const Container)))) (:constexpr t :explicit t) (:init ("c" cont)))
       (:ctor ((cont (:rref Container))) (:constexpr t :explicit t) (:init ("c" ("move" cont))))
       (:ctor ((first I) (last I)) (:constexpr t :template ((:type I :is "input_iterator")))
         (:init ("c" first last)))
       (:ctor ((tag "from_range_t") (rg (:rref R)))
         (:constexpr t :template ((:type R :is ("__container_compatible_range" T))))
         (mcall this "push_range" (tcall "forward" (R) rg)))
       (:ctor ((a (:ref (:const Alloc)))) (:constexpr t :explicit t :template ((:type Alloc))
                                           :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" a)))
       (:method "empty" () :bool (:constexpr t :const t :nodiscard t) (ret (mcall (@ "c") "empty")))
       (:method "size" () "size_type" (:constexpr t :const t) (ret (mcall (@ "c") "size")))
       (:method "top" () "reference" (:constexpr t) (ret (mcall (@ "c") "back")))
       (:method "top" () "const_reference" (:constexpr t :const t) (ret (mcall (@ "c") "back")))
       (:method "push" ((x (:ref (:const "value_type")))) :void (:constexpr t) (mcall (@ "c") "push_back" x))
       (:method "push" ((x (:rref "value_type"))) :void (:constexpr t) (mcall (@ "c") "push_back" ("move" x)))
       (:method "push_range" ((rg (:rref R))) :void
         (:constexpr t :template ((:type R :is ("__container_compatible_range" T))))
         (mcall (@ "c") "append_range" (tcall "forward" (R) rg)))
       (:method "emplace" ((args (:pack (:rref Args)))) :decltype-auto (:constexpr t :template ((:pack Args)))
         (ret (mcall (@ "c") "emplace_back" (expand (tcall "forward" (Args) args)))))
       (:method "pop" () :void (:constexpr t) (mcall (@ "c") "pop_back"))
       (:method "swap" ((s (:ref "stack"))) :void
         (:constexpr t :noexcept (noexcept-p (adl "swap" (:using "std::swap") (@ "c") (field s "c"))))
         (adl "swap" (:using "std::swap") (@ "c") (field s "c")))))
    (:function "operator==" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "==" (field x "c") (field y "c"))))
    (:function "operator!=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "!=" (field x "c") (field y "c"))))
    (:function "operator<" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "<" (field x "c") (field y "c"))))
    (:function "operator>" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op ">" (field x "c") (field y "c"))))
    (:function "operator<=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "<=" (field x "c") (field y "c"))))
    (:function "operator>=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op ">=" (field x "c") (field y "c"))))
    (:function "operator<=>" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :auto
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :constexpr t :requires
       ("three_way_comparable" Container))
      (ret (op "<=>" (field x "c") (field y "c"))))
    (:function "swap" ((x (:ref ("stack" T Container))) (y (:ref ("stack" T Container)))) :void
      (:clause "[stack.special]" :template ((:type T) (:type Container)) :constexpr t :noexcept
       (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))
    (:class "uses_allocator" (:clause "[stack.syn]" :template ((:type T) (:type Container) (:type Alloc)) :specializes
                              (("stack" T Container) Alloc) :key :struct)
      (:variable "value" (:const :bool) (:static t :constexpr t) ("uses_allocator_v" Container Alloc)))
    (:guide "stack" ((c Container)) ("stack" (:dep Container "value_type") Container)
      (:clause "[stack.defn]" :template ((:type Container))))
    (:needs :concept "three_way_comparable" (:header "compare" :clause "[cmp.concept]"))
    (:needs :class "uses_allocator" (:header "memory" :clause "[allocator.uses.trait]"))
    (:needs :variable "uses_allocator_v" (:header "memory" :clause "[allocator.uses.trait]"))))
