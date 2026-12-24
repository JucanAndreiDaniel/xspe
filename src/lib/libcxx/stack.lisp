;;;; stack.lisp - <stack>: the adaptor over a sequence container.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "stack" (:clause "[container.adaptors]" :uses ("type_traits" "concepts" "utility" "memory" "initializer_list"
                                                    "iterator" "ranges" "compare" "deque"))
  (:namespace "std"
    (:needs :class "from_range_t" (:header "ranges" :clause "[range.utility.conv.general]"))
    (:needs :concept "__container_compatible_range" (:header "array" :clause "[container.requirements.general]"))

    (:class "stack" (:clause "[stack.defn]" :template ((:type T) (:type Container :default ("deque" T))))
      (:alias "value_type" () (:dep Container "value_type"))
      (:alias "reference" () (:dep Container "reference"))
      (:alias "const_reference" () (:dep Container "const_reference"))
      (:alias "size_type" () (:dep Container "size_type"))
      (:alias "container_type" () Container)
      (:protected
       (:field "c" Container))
      (:public
       (:ctor () () (:init ("c")))
       (:ctor ((cont (:ref (:const Container)))) (:explicit t) (:init ("c" cont)))
       (:ctor ((cont (:rref Container))) (:explicit t) (:init ("c" ("move" cont))))
       (:ctor ((first I) (last I)) (:template ((:type I :is "input_iterator")))
         (:init ("c" first last)))
       (:ctor ((tag "from_range_t") (rg (:rref R))) (:template ((:type R :is ("__container_compatible_range" T))))
         (:init ("c" (tcall "ranges::to" (Container R) (tcall "forward" (R) rg)))))
       (:ctor ((a (:ref (:const Alloc))))
         (:template ((:type Alloc)) :requires ("uses_allocator_v" Container Alloc) :explicit t)
         (:init ("c" a)))
       (:ctor ((cont (:ref (:const Container))) (a (:ref (:const Alloc))))
         (:template ((:type Alloc)) :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" cont a)))
       (:ctor ((cont (:rref Container)) (a (:ref (:const Alloc))))
         (:template ((:type Alloc)) :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" ("move" cont) a)))
       (:ctor ((s (:ref (:const "stack"))) (a (:ref (:const Alloc))))
         (:template ((:type Alloc)) :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" (field s "c") a)))
       (:ctor ((s (:rref "stack")) (a (:ref (:const Alloc))))
         (:template ((:type Alloc)) :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" ("move" (field s "c")) a)))
       (:ctor ((first I) (last I) (a (:ref (:const Alloc))))
         (:template ((:type I :is "input_iterator") (:type Alloc)) :requires ("uses_allocator_v" Container Alloc))
         (:init ("c" first last a)))
       (:ctor ((tag "from_range_t") (rg (:rref R)) (a (:ref (:const Alloc))))
         (:template ((:type R :is ("__container_compatible_range" T)) (:type Alloc)) :requires
          ("uses_allocator_v" Container Alloc))
         (:init ("c" (tcall "ranges::to" (Container R) (tcall "forward" (R) rg) a))))
       (:method "empty" () :bool (:const t :nodiscard t) (ret (mcall (@ "c") "empty")))
       (:method "size" () "size_type" (:const t) (ret (mcall (@ "c") "size")))
       (:method "top" () "reference" () (ret (mcall (@ "c") "back")))
       (:method "top" () "const_reference" (:const t) (ret (mcall (@ "c") "back")))
       (:method "push" ((x (:ref (:const "value_type")))) :void () (mcall (@ "c") "push_back" x))
       (:method "push" ((x (:rref "value_type"))) :void () (mcall (@ "c") "push_back" ("move" x)))
       (:method "push_range" ((rg (:rref R))) :void (:template ((:type R :is ("__container_compatible_range" T))))
         (if-constexpr (requires () (:expr (mcall (@ "c") "append_range" (tcall "forward" (R) rg))))
           (mcall (@ "c") "append_range" (tcall "forward" (R) rg))
           ("ranges::copy" (tcall "forward" (R) rg) ("back_inserter" (@ "c")))))
       (:method "emplace" ((args (:pack (:rref Args)))) :decltype-auto (:template ((:pack Args)))
         (ret (mcall (@ "c") "emplace_back" (expand (tcall "forward" (Args) args)))))
       (:method "pop" () :void () (mcall (@ "c") "pop_back"))
       (:method "swap" ((s (:ref "stack"))) :void
         (:noexcept ("is_nothrow_swappable_v" Container))
         (adl "swap" (:using "std::swap") (@ "c") (field s "c")))))
    (:function "operator==" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op "==" (field x "c") (field y "c"))))
    (:function "operator!=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op "!=" (field x "c") (field y "c"))))
    (:function "operator<" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op "<" (field x "c") (field y "c"))))
    (:function "operator>" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op ">" (field x "c") (field y "c"))))
    (:function "operator<=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op "<=" (field x "c") (field y "c"))))
    (:function "operator>=" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container))))) :bool
      (:clause "[stack.ops]" :template ((:type T) (:type Container)))
      (ret (op ">=" (field x "c") (field y "c"))))
    (:function "operator<=>" ((x (:ref (:const ("stack" T Container)))) (y (:ref (:const ("stack" T Container)))))
     ("compare_three_way_result_t" Container)
      (:clause "[stack.ops]" :template ((:type T) (:type Container)) :requires
       ("three_way_comparable" Container))
      (ret (op "<=>" (field x "c") (field y "c"))))
    (:function "swap" ((x (:ref ("stack" T Container))) (y (:ref ("stack" T Container)))) :void
      (:clause "[stack.special]" :template ((:type T) (:type Container)) :requires ("is_swappable_v" Container)
       :noexcept
       (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))
    (:class "uses_allocator" (:clause "[stack.syn]" :template ((:type T) (:type Container) (:type Alloc)) :specializes
                              (("stack" T Container) Alloc) :key :struct)
      (:variable "value" (:const :bool) (:static t) ("uses_allocator_v" Container Alloc)))
    (:guide "stack" ((c Container)) ("stack" (:dep Container "value_type") Container)
      (:clause "[stack.defn]" :template ((:type Container))))
    (:guide "stack" ((first I) (last I)) ("stack" ("iter_value_t" I))
      (:clause "[stack.defn]" :template ((:type I :is "input_iterator"))))
    (:guide "stack" ((tag "from_range_t") (rg (:rref R))) ("stack" ("ranges::range_value_t" R))
      (:clause "[stack.defn]" :template ((:type R :is "ranges::input_range"))))
    (:guide "stack" ((c Container) (a Alloc)) ("stack" (:dep Container "value_type") Container)
      (:clause "[stack.defn]" :template ((:type Container) (:type Alloc)) :requires
       ("uses_allocator_v" Container Alloc)))
    (:guide "stack" ((first I) (last I) (a Alloc)) ("stack" ("iter_value_t" I) ("deque" ("iter_value_t" I) Alloc))
      (:clause "[stack.defn]" :template ((:type I :is "input_iterator") (:type Alloc))))
    (:guide "stack" ((tag "from_range_t") (rg (:rref R)) (a Alloc))
     ("stack" ("ranges::range_value_t" R) ("deque" ("ranges::range_value_t" R) Alloc))
      (:clause "[stack.defn]" :template ((:type R :is "ranges::input_range") (:type Alloc))))
    (:needs :concept "three_way_comparable" (:header "compare" :clause "[cmp.concept]"))
    (:needs :class "uses_allocator" (:header "memory" :clause "[allocator.uses.trait]"))
    (:needs :variable "uses_allocator_v" (:header "memory" :clause "[allocator.uses.trait]"))))
