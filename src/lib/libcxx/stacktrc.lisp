;;;; stacktrc.lisp - <stacktrace>: a sequence of entries; taking it and describing an entry are holes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "stacktrace" (:clause "[stacktrace]" :uses ("stacktrace" "memory" "vector" "iosfwd" "utility"))
  (:namespace "std"
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:needs :class "hash" (:header "functional" :arity 1 :clause "[unord.hash]"))
    (:class "stacktrace_entry" (:clause "[stacktrace.entry]")
      (:public
       (:alias "native_handle_type" () (:ptr :void))
       (:ctor () (:constexpr t :noexcept t) (:init ("frame_" (null-ptr))) (progn))
       (:method "native_handle" () "native_handle_type" (:constexpr t :const t :noexcept t) (ret (@ "frame_")))
       (:method "operator bool" () :bool (:constexpr t :explicit t :const t
                :noexcept t) (ret (not (nullp (@ "frame_")))))
       (:method "description" () "std::string" (:const t :refused "system: the symbols of the program"))
       (:method "source_file" () "std::string" (:const t :refused "system: the debugging information"))
       (:method "source_line" () :uint (:const t :refused "system: the debugging information"))
       (:friend (:function "operator==" ((x (:ref (:const "stacktrace_entry"))) (y
                (:ref (:const "stacktrace_entry")))) :bool
                  (:constexpr t :noexcept t) (ret (p= (field x "frame_") (field y "frame_"))))))
      (:private
       (:field "frame_" "native_handle_type")))
    (:class "basic_stacktrace" (:clause "[stacktrace.basic]" :template ((:type Allocator)))
      (:public
       (:alias "value_type" () "stacktrace_entry")
       (:alias "const_reference" () (:ref (:const "value_type")))
       (:alias "size_type" () :size)
       (:alias "allocator_type" () Allocator)
       (:alias "const_iterator" () (:ptr (:const "value_type")))
       (:method "current" ((alloc (:ref (:const "allocator_type")) :default (make "allocator_type")))
                "basic_stacktrace"
         (:static t :noexcept t :refused "system: walk the call stack"))
       (:method "current" ((skip "size_type") (alloc (:ref (:const "allocator_type"))
                :default (make "allocator_type"))) "basic_stacktrace"
         (:static t :noexcept t :refused "system: walk the call stack"))
       (:method "current" ((skip "size_type") (max_depth "size_type") (alloc (:ref (:const "allocator_type"))
                :default (make "allocator_type"))) "basic_stacktrace"
         (:static t :noexcept t :refused "system: walk the call stack"))
       (:ctor () () (progn))
       (:ctor ((alloc (:ref (:const "allocator_type")))) (:explicit t :noexcept t) (:init ("frames_" alloc))
                (progn))
       (:ctor ((other (:ref (:const "basic_stacktrace")))) (:defaulted t))
       (:ctor ((other (:rref "basic_stacktrace"))) (:noexcept t :defaulted t))
       (:dtor (:defaulted t))
       (:method "operator=" ((other (:ref (:const "basic_stacktrace")))) (:ref "basic_stacktrace") (:defaulted t))
       (:method "operator=" ((other (:rref "basic_stacktrace"))) (:ref "basic_stacktrace") (:defaulted t))
       (:method "get_allocator" () "allocator_type" (:const t :noexcept t) (ret (mcall (@ "frames_")
                "get_allocator")))
       (:method "begin" () "const_iterator" (:const t :noexcept t) (ret (mcall (@ "frames_") "data")))
       (:method "end" () "const_iterator" (:const t :noexcept t) (ret (p+ (mcall this "begin") (mcall this
                "size"))))
       (:method "empty" () :bool (:const t :noexcept t :nodiscard t) (ret (mcall (@ "frames_") "empty")))
       (:method "size" () "size_type" (:const t :noexcept t) (ret (mcall (@ "frames_") "size")))
       (:method "max_size" () "size_type" (:const t :noexcept t) (ret (mcall (@ "frames_") "max_size")))
       (:method "operator[]" ((n "size_type")) "const_reference" (:const t) (ret (op "[]" (@ "frames_") n)))
       (:method "at" ((n "size_type")) "const_reference" (:const t) (ret (mcall (@ "frames_") "at" n)))
       (:method "swap" ((other (:ref "basic_stacktrace"))) :void () (mcall (@ "frames_") "swap" (field other
                "frames_"))))
      (:private
       (:field "frames_" ("vector" "value_type" "allocator_type"))))
    (:alias "stacktrace" (:clause "[stacktrace.syn]") ("basic_stacktrace" ("allocator" "stacktrace_entry")))
    (:function "swap" ((a (:ref ("basic_stacktrace" A))) (b (:ref ("basic_stacktrace" A)))) :void
      (:clause "[stacktrace.basic.nonmem]" :template ((:type A)))
      (mcall a "swap" b))
    (:function "to_string" ((f (:ref (:const "stacktrace_entry")))) "std::string"
             (:clause "[stacktrace.entry.nonmem]" :refused "system: the symbols of the program"))
    (:function "to_string" ((st (:ref (:const ("basic_stacktrace" A))))) "std::string"
      (:clause "[stacktrace.basic.nonmem]" :template ((:type A)) :refused "system: the symbols of the program"))
    (:class "hash" (:clause "[stacktrace.basic.hash]" :specializes ("stacktrace_entry") :key :struct)
      (:method "operator()" ((e (:ref (:const "stacktrace_entry")))) :size (:const t :noexcept t
               :refused "not drafted: the hash of an address")))))
