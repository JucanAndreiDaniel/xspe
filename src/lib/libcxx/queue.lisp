;;;; queue.lisp - <queue>: queue over a sequence container, priority_queue as a heap in one.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "queue" (:clause "[container.adaptors]" :uses ("type_traits" "concepts" "utility" "memory" "initializer_list"
                                                    "iterator" "ranges" "compare" "deque" "vector" "functional"
                                                      "algorithm"))
  (:namespace "std"
    (:needs :class "from_range_t" (:header "ranges" :clause "[range.utility.conv.general]"))
    (:needs :concept "__container_compatible_range" (:header "array" :clause "[container.intro.reqmts]"))
    (:needs :class "less" (:header "functional" :clause "[comparisons.less]"))
    (:needs :function "push_heap" (:header "algorithm" :clause "[push.heap]"))
    (:needs :function "pop_heap" (:header "algorithm" :clause "[pop.heap]"))
    (:needs :function "make_heap" (:header "algorithm" :clause "[make.heap]"))
    (:needs :concept "three_way_comparable" (:header "compare" :clause "[cmp.concept]"))
    (:needs :class "uses_allocator" (:header "memory" :clause "[allocator.uses.trait]"))
    (:needs :variable "uses_allocator_v" (:header "memory" :clause "[allocator.uses.trait]"))

    (:class "queue" (:clause "[queue.defn]" :template ((:type T) (:type Container :default ("deque" T))))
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
       (:method "empty" () :bool (:constexpr t :const t :nodiscard t) (ret (mcall (@ "c") "empty")))
       (:method "size" () "size_type" (:constexpr t :const t) (ret (mcall (@ "c") "size")))
       (:method "front" () "reference" (:constexpr t) (ret (mcall (@ "c") "front")))
       (:method "front" () "const_reference" (:constexpr t :const t) (ret (mcall (@ "c") "front")))
       (:method "back" () "reference" (:constexpr t) (ret (mcall (@ "c") "back")))
       (:method "back" () "const_reference" (:constexpr t :const t) (ret (mcall (@ "c") "back")))
       (:method "push" ((x (:ref (:const "value_type")))) :void (:constexpr t) (mcall (@ "c") "push_back" x))
       (:method "push" ((x (:rref "value_type"))) :void (:constexpr t) (mcall (@ "c") "push_back" ("move" x)))
       (:method "push_range" ((rg (:rref R))) :void
         (:constexpr t :template ((:type R :is ("__container_compatible_range" T))))
         (mcall (@ "c") "append_range" (tcall "forward" (R) rg)))
       (:method "emplace" ((args (:pack (:rref Args)))) :decltype-auto (:constexpr t :template ((:pack Args)))
         (ret (mcall (@ "c") "emplace_back" (expand (tcall "forward" (Args) args)))))
       (:method "pop" () :void (:constexpr t) (mcall (@ "c") "pop_front"))
       (:method "swap" ((q (:ref "queue"))) :void
         (:constexpr t :noexcept (noexcept-p (adl "swap" (:using "std::swap") (@ "c") (field q "c"))))
         (adl "swap" (:using "std::swap") (@ "c") (field q "c")))))
    (:function "operator==" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "==" (field x "c") (field y "c"))))
    (:function "operator!=" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "!=" (field x "c") (field y "c"))))
    (:function "operator<" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "<" (field x "c") (field y "c"))))
    (:function "operator>" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op ">" (field x "c") (field y "c"))))
    (:function "operator<=" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op "<=" (field x "c") (field y "c"))))
    (:function "operator>=" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :bool
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t)
      (ret (op ">=" (field x "c") (field y "c"))))
    (:function "operator<=>" ((x (:ref (:const ("queue" T Container)))) (y (:ref (:const ("queue" T Container))))) :auto
      (:clause "[queue.ops]" :template ((:type T) (:type Container)) :constexpr t :requires
       ("three_way_comparable" Container))
      (ret (op "<=>" (field x "c") (field y "c"))))
    (:function "swap" ((x (:ref ("queue" T Container))) (y (:ref ("queue" T Container)))) :void
      (:clause "[queue.special]" :template ((:type T) (:type Container)) :constexpr t :noexcept
       (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))
    (:class "uses_allocator" (:clause "[queue.syn]" :template ((:type T) (:type Container) (:type Alloc)) :specializes
                              (("queue" T Container) Alloc) :key :struct)
      (:variable "value" (:const :bool) (:static t :constexpr t) ("uses_allocator_v" Container Alloc)))

    (:class "priority_queue" (:clause "[priority.queue]" :template
                              ((:type T) (:type Container :default ("vector" T))
                               (:type Compare :default ("less" (:dep Container "value_type")))))
      (:alias "value_type" () (:dep Container "value_type"))
      (:alias "reference" () (:dep Container "reference"))
      (:alias "const_reference" () (:dep Container "const_reference"))
      (:alias "size_type" () (:dep Container "size_type"))
      (:alias "container_type" () Container)
      (:protected
       (:field "c" Container)
       (:field "comp" Compare))
      (:public
       (:alias "value_compare" () Compare)
       (:ctor () (:constexpr t) (:init ("c") ("comp")))
       (:ctor ((x (:ref (:const Compare)))) (:constexpr t :explicit t) (:init ("c") ("comp" x)))
       (:ctor ((x (:ref (:const Compare))) (cont (:ref (:const Container)))) (:constexpr t)
         (:init ("c" cont) ("comp" x))
         ("make_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp")))
       (:ctor ((x (:ref (:const Compare))) (cont (:rref Container))) (:constexpr t)
         (:init ("c" ("move" cont)) ("comp" x))
         ("make_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp")))
       (:ctor ((first I) (last I) (x (:ref (:const Compare)) :default (make Compare)))
         (:constexpr t :template ((:type I :is "input_iterator")))
         (:init ("c" first last) ("comp" x))
         ("make_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp")))
       (:ctor ((tag "from_range_t") (rg (:rref R)) (x (:ref (:const Compare)) :default (make Compare)))
         (:constexpr t :template ((:type R :is ("__container_compatible_range" T))))
         (:init ("comp" x))
         (mcall this "push_range" (tcall "forward" (R) rg)))
       (:method "empty" () :bool (:constexpr t :const t :nodiscard t) (ret (mcall (@ "c") "empty")))
       (:method "size" () "size_type" (:constexpr t :const t) (ret (mcall (@ "c") "size")))
       (:method "top" () "const_reference" (:constexpr t :const t) (ret (mcall (@ "c") "front")))
       (:method "push" ((x (:ref (:const "value_type")))) :void (:constexpr t) (mcall this "emplace" x))
       (:method "push" ((x (:rref "value_type"))) :void (:constexpr t) (mcall this "emplace" ("move" x)))
       (:method "push_range" ((rg (:rref R))) :void
         (:constexpr t :template ((:type R :is ("__container_compatible_range" T))))
         (mcall (@ "c") "append_range" (tcall "forward" (R) rg))
         ("make_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp")))
       (:method "emplace" ((args (:pack (:rref Args)))) :void (:constexpr t :template ((:pack Args)))
         (mcall (@ "c") "emplace_back" (expand (tcall "forward" (Args) args)))
         ("push_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp")))
       (:method "pop" () :void (:constexpr t)
         ("pop_heap" (mcall (@ "c") "begin") (mcall (@ "c") "end") (@ "comp"))
         (mcall (@ "c") "pop_back"))
       (:method "swap" ((q (:ref "priority_queue"))) :void
         (:constexpr t :noexcept (and (noexcept-p (adl "swap" (:using "std::swap") (@ "c") (field q "c")))
                                      (noexcept-p (adl "swap" (:using "std::swap") (@ "comp") (field q "comp")))))
         (adl "swap" (:using "std::swap") (@ "c") (field q "c"))
         (adl "swap" (:using "std::swap") (@ "comp") (field q "comp")))))
    (:function "swap" ((x (:ref ("priority_queue" T Container Compare)))
                       (y (:ref ("priority_queue" T Container Compare)))) :void
      (:clause "[priority_queue.special]" :template ((:type T) (:type Container)
                                                     (:type Compare)) :constexpr t :noexcept
                                                       (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))
    (:class "uses_allocator" (:clause "[priority_queue.syn]" :template
                              ((:type T) (:type Container) (:type Compare) (:type Alloc)) :specializes
                                (("priority_queue" T Container Compare) Alloc) :key :struct)
      (:variable "value" (:const :bool) (:static t :constexpr t) ("uses_allocator_v" Container Alloc)))
    (:guide "queue" ((c Container)) ("queue" (:dep Container "value_type") Container)
      (:clause "[queue.defn]" :template ((:type Container))))
    (:guide "priority_queue" ((comp Compare) (c Container))
        ("priority_queue" (:dep Container "value_type") Container Compare)
      (:clause "[priority.queue]" :template ((:type Compare) (:type Container))))))
