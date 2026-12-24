;;;; stacktrc.lisp - <stacktrace>: a sequence of entries; taking it and describing an entry are holes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [stacktrace]: the synopsis, the two classes' members, noexcept, explicit, constexpr and
;;;; the bodies. Refused, so their effects are not checked: current() without skip, the queries, to_string and the
;;;; formatters.

(in-package :libcxx)

(defcxx "stacktrace" (:clause "[stacktrace]" :uses ("stacktrace" "memory" "vector" "iosfwd" "utility" "compare"
    "iterator"
                                                "type_traits" "cstdint" "algorithm" "ostream" "memory_resource"
                                                "exception"))
  (:namespace "std"
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:needs :class "hash" (:header "functional" :arity 1 :clause "[unord.hash]"))
    (:needs :class "formatter" (:header "format" :clause "[format.formatter]"))
    (:needs :class "strong_ordering" (:header "compare" :clause "[cmp.strongord]"))
    (:needs :class "reverse_iterator" (:header "iterator" :clause "[reverse.iterator]"))
    (:needs :class "allocator_traits" (:header "memory" :clause "[allocator.traits]"))
    (:needs :variable "is_nothrow_default_constructible_v" (:header "type_traits" :clause "[meta.unary.prop]"))
    (:needs :alias "uint_least32_t" (:header "cstdint" :clause "[cstdint.syn]"))
    (:needs :function "equal" (:header "algorithm" :clause "[alg.equal]"))
    (:needs :function "lexicographical_compare_three_way" (:header "algorithm" :clause "[alg.three.way]"))
    (:needs :function "min" (:header "algorithm" :clause "[alg.min.max]"))
    (:class "stacktrace_entry" (:clause "[stacktrace.entry]")
      (:public
       (:alias "native_handle_type" () (:ptr :void))
       (:ctor () (:constexpr t :noexcept t) (:init ("frame_" (null-ptr))) (progn))
       (:ctor ((other (:ref (:const "stacktrace_entry")))) (:constexpr t :noexcept t :defaulted t))
       (:method "operator=" ((other (:ref (:const "stacktrace_entry")))) (:ref "stacktrace_entry")
         (:constexpr t :noexcept t :defaulted t))
       (:dtor (:defaulted t))
       (:method "native_handle" () "native_handle_type" (:constexpr t :const t :noexcept t) (ret (@ "frame_")))
       (:method "operator bool" () :bool (:constexpr t :explicit t :const t
                :noexcept t) (ret (not (nullp (@ "frame_")))))
       (:method "description" () "std::string" (:const t :refused "system: the symbols of the program"))
       (:method "source_file" () "std::string" (:const t :refused "system: the debugging information"))
       (:method "source_line" () "uint_least32_t" (:const t :refused "system: the debugging information"))
       (:friend (:function "operator==" ((x (:ref (:const "stacktrace_entry"))) (y
                (:ref (:const "stacktrace_entry")))) :bool
                  (:constexpr t :noexcept t) (ret (p= (field x "frame_") (field y "frame_")))))
       (:friend (:function "operator<=>" ((x (:ref (:const "stacktrace_entry")))
                                          (y (:ref (:const "stacktrace_entry")))) "strong_ordering"
                  (:constexpr t :noexcept t) (ret (op "<=>" (field x "frame_") (field y "frame_"))))))
      (:private
       (:field "frame_" "native_handle_type")))
    (:class "basic_stacktrace" (:clause "[stacktrace.basic]" :template ((:type Allocator)))
      (:public
       (:alias "value_type" () "stacktrace_entry")
       (:alias "const_reference" () (:ref (:const "value_type")))
       (:alias "reference" () (:ref "value_type"))
       (:alias "size_type" () :size)
       (:alias "difference_type" () :ptrdiff)
       (:alias "allocator_type" () Allocator)
       (:alias "const_iterator" () (:ptr (:const "value_type")))
       (:alias "iterator" () "const_iterator")
       (:alias "reverse_iterator" () ("std::reverse_iterator" "iterator"))
       (:alias "const_reverse_iterator" () ("std::reverse_iterator" "const_iterator"))
       (:method "current" ((alloc (:ref (:const "allocator_type")) :default (make "allocator_type")))
                "basic_stacktrace"
         (:static t :noexcept t :refused "system: walk the call stack"))
       (:method "current" ((skip "size_type") (alloc (:ref (:const "allocator_type")) :default (make
           "allocator_type"))) "basic_stacktrace"
         (:static t :noexcept t)
         (try
           (let ((t_ ("basic_stacktrace::current" alloc)))
             (declare (type "basic_stacktrace" t_))
             (let ((r (make "basic_stacktrace" alloc)) (n (mcall t_ "size")))
               (declare (type "basic_stacktrace" r) (type "size_type" n))
               (mcall (field r "frames_") "assign" (p+ (mcall t_ "begin") ("std::min" n skip)) (mcall t_ "end"))
               (ret r)))
           (:catch :all (ret (make "basic_stacktrace" alloc)))))
       (:method "current" ((skip "size_type") (max_depth "size_type") (alloc (:ref (:const "allocator_type"))
           :default (make "allocator_type"))) "basic_stacktrace"
         (:static t :noexcept t)
         (try
           (let ((t_ ("basic_stacktrace::current" alloc)))
             (declare (type "basic_stacktrace" t_))
             (let ((r (make "basic_stacktrace" alloc)) (n (mcall t_ "size")))
               (declare (type "basic_stacktrace" r) (type "size_type" n))
               (mcall (field r "frames_") "assign" (p+ (mcall t_ "begin") ("std::min" n skip)) (p+ (mcall t_
                   "begin") ("std::min" n (+ skip max_depth))))
               (ret r)))
           (:catch :all (ret (make "basic_stacktrace" alloc)))))
       (:ctor () (:noexcept ("is_nothrow_default_constructible_v" "allocator_type")) (progn))
       (:ctor ((alloc (:ref (:const "allocator_type")))) (:explicit t :noexcept t) (:init ("frames_" alloc))
                (progn))
       (:ctor ((other (:ref (:const "basic_stacktrace")))) (:defaulted t))
       (:ctor ((other (:rref "basic_stacktrace"))) (:noexcept t :defaulted t))
       (:ctor ((other (:ref (:const "basic_stacktrace"))) (alloc (:ref (:const "allocator_type")))) ()
         (:init ("frames_" (field other "frames_") alloc)) (progn))
       (:ctor ((other (:rref "basic_stacktrace")) (alloc (:ref (:const "allocator_type")))) ()
         (:init ("frames_" ("std::move" (field other "frames_")) alloc)) (progn))
       (:dtor (:defaulted t))
       (:method "operator=" ((other (:ref (:const "basic_stacktrace")))) (:ref "basic_stacktrace") (:defaulted t))
       (:method "operator=" ((other (:rref "basic_stacktrace"))) (:ref "basic_stacktrace")
         (:noexcept (or (static (:dep ("allocator_traits" Allocator) "propagate_on_container_move_assignment")
             "value") (static (:dep ("allocator_traits" Allocator) "is_always_equal") "value")) :defaulted t))
       (:method "get_allocator" () "allocator_type" (:const t :noexcept t) (ret (mcall (@ "frames_")
                "get_allocator")))
       (:method "begin" () "const_iterator" (:const t :noexcept t) (ret (mcall (@ "frames_") "data")))
       (:method "end" () "const_iterator" (:const t :noexcept t) (ret (p+ (mcall this "begin") (mcall this "size"))))
       (:method "rbegin" () "const_reverse_iterator" (:const t :noexcept t) (ret (make "const_reverse_iterator"
           (mcall this "cend"))))
       (:method "rend" () "const_reverse_iterator" (:const t :noexcept t) (ret (make "const_reverse_iterator" (mcall
           this "cbegin"))))
       (:method "cbegin" () "const_iterator" (:const t :noexcept t) (ret (mcall this "begin")))
       (:method "cend" () "const_iterator" (:const t :noexcept t) (ret (mcall this "end")))
       (:method "crbegin" () "const_reverse_iterator" (:const t :noexcept t) (ret (mcall this "rbegin")))
       (:method "crend" () "const_reverse_iterator" (:const t :noexcept t) (ret (mcall this "rend")))
       (:method "empty" () :bool (:const t :noexcept t :nodiscard t) (ret (mcall (@ "frames_") "empty")))
       (:method "size" () "size_type" (:const t :noexcept t) (ret (mcall (@ "frames_") "size")))
       (:method "max_size" () "size_type" (:const t :noexcept t) (ret (mcall (@ "frames_") "max_size")))
       (:method "operator[]" ((n "size_type")) "const_reference" (:const t) (ret (op "[]" (@ "frames_") n)))
       (:method "at" ((n "size_type")) "const_reference" (:const t) (ret (mcall (@ "frames_") "at" n)))
       (:friend (:function "operator==" ((x (:ref (:const "basic_stacktrace"))) (y (:ref (:const ("basic_stacktrace"
           Allocator2))))) :bool (:template ((:type Allocator2)) :noexcept t)
                  (ret ("std::equal" (mcall x "begin") (mcall x "end") (mcall y "begin") (mcall y "end")))))
       (:friend (:function "operator<=>" ((x (:ref (:const "basic_stacktrace"))) (y (:ref (:const
           ("basic_stacktrace" Allocator2))))) "strong_ordering" (:template ((:type Allocator2)) :noexcept t)
                  (if (op "!=" (mcall x "size") (mcall y "size"))
                      (ret (op "<=>" (mcall x "size") (mcall y "size")))
                      (ret ("std::lexicographical_compare_three_way" (mcall x "begin") (mcall x "end")
                                                                     (mcall y "begin") (mcall y "end"))))))
       (:method "swap" ((other (:ref "basic_stacktrace"))) :void (:noexcept (or (static (:dep ("allocator_traits"
           Allocator) "propagate_on_container_swap") "value") (static (:dep ("allocator_traits" Allocator)
           "is_always_equal") "value")))
         (mcall (@ "frames_") "swap" (field other "frames_"))))
      (:private
       (:field "frames_" ("vector" "value_type" "allocator_type"))))
    (:alias "stacktrace" (:clause "[stacktrace.syn]") ("basic_stacktrace" ("allocator" "stacktrace_entry")))
    (:function "swap" ((a (:ref ("basic_stacktrace" A))) (b (:ref ("basic_stacktrace" A)))) :void
      (:clause "[stacktrace.basic.nonmem]" :template ((:type A)) :noexcept (noexcept-p (mcall a "swap" b)))
      (mcall a "swap" b))
    (:function "to_string" ((f (:ref (:const "stacktrace_entry")))) "std::string"
             (:clause "[stacktrace.entry.nonmem]" :refused "system: the symbols of the program"))
    (:function "to_string" ((st (:ref (:const ("basic_stacktrace" A))))) "std::string"
      (:clause "[stacktrace.basic.nonmem]" :template ((:type A)) :refused "system: the symbols of the program"))
    (:function "operator<<" ((os (:ref "ostream")) (f (:ref (:const "stacktrace_entry")))) (:ref "ostream")
      (:clause "[stacktrace.entry.nonmem]")
      (ret (op "<<" os ("to_string" f))))
    (:function "operator<<" ((os (:ref "ostream")) (st (:ref (:const ("basic_stacktrace" A))))) (:ref "ostream")
      (:clause "[stacktrace.basic.nonmem]" :template ((:type A)))
      (ret (op "<<" os ("to_string" st))))
    (:class "formatter" (:clause "[stacktrace.format]" :key :struct :specializes ("stacktrace_entry")
             :refused "not drafted: the format specification of an entry"))
    (:class "formatter" (:clause "[stacktrace.format]" :key :struct :template ((:type A))
             :specializes (("basic_stacktrace" A)) :refused "not drafted: the format specification of a trace"))
    (:class "hash" (:clause "[stacktrace.basic.hash]" :key :struct :template ((:type A))
             :specializes (("basic_stacktrace" A)) :refused "not drafted: the hash of the entries"))
    (:class "hash" (:clause "[stacktrace.basic.hash]" :specializes ("stacktrace_entry") :key :struct)
      (:method "operator()" ((e (:ref (:const "stacktrace_entry")))) :size (:const t :noexcept t)
         (ret (op "invoke" (make ("hash" (:ptr :void))) (mcall e "native_handle")))))
    (:needs :alias "ostream" (:header "iosfwd" :clause "[iosfwd.syn]"))
    (:namespace "pmr"
      (:needs :class "polymorphic_allocator" (:header "memory_resource" :clause "[mem.poly.allocator.class]"))
      (:alias "stacktrace" (:clause "[stacktrace.syn]")
        ("std::basic_stacktrace" ("polymorphic_allocator" "std::stacktrace_entry"))))))
