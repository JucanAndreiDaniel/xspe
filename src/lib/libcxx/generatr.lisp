;;;; generatr.lisp - <generator>: the coroutine generator; what resumes the coroutine is the compiler's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "generator" (:clause "[coro.generator]" :uses ("type_traits" "utility" "iterator" "ranges"))
  (:namespace "std"
    (:needs :enum "byte" (:header "cstddef" :clause "[cstddef.syn]"))
    (:needs :variable "is_reference_v" (:header "type_traits" :arity 1 :clause "[meta.unary.comp]"))
    (:needs :class "coroutine_handle" (:header "coroutine" :clause "[coroutine.handle]"))
    (:needs :class "allocator" (:header "memory" :arity 1 :clause "[default.allocator]"))
    (:namespace "ranges"
      (:class "elements_of" (:clause "[ranges.elementsof]" :template
              ((:type R) (:type Allocator :default ("allocator" "byte")))
                             :key :struct)
        (:field "range" R)
        (:field "allocator" Allocator :default (make Allocator))))
    (:class "generator" (:clause "[coro.generator.class]"
                         :template ((:type Ref) (:type V :default :void) (:type Allocator :default :void))
                         :bases ((:public ("ranges::view_interface" ("generator" Ref V Allocator)))))
      (:alias "value" () ("conditional_t" ("is_same_v" V :void) ("remove_cvref_t" Ref) V))
      (:alias "reference" () ("conditional_t" ("is_same_v" V :void) (:rref Ref) Ref))
      (:alias "yielded" () ("conditional_t" ("is_reference_v" "reference") "reference" (:ref (:const "reference"))))
      (:class "promise_type" (:clause "[coro.generator.promise]" :refused "the form has no coroutine"))
      (:private
       (:field "coroutine_" ("coroutine_handle" "promise_type"))
       (:class "iterator" (:clause "[coro.generator.iterator]")
         (:alias "value_type" () "value")
         (:alias "difference_type" () :ptrdiff)
         (:private
          (:field "handle_" ("coroutine_handle" "promise_type")))
         (:public
          (:ctor ((other (:rref "iterator"))) (:noexcept t)
            (:init ("handle_" ("std::exchange" (field other "handle_") (make ("coroutine_handle" "promise_type"))))))
          (:method "operator=" ((other (:rref "iterator"))) (:ref "iterator") (:noexcept t)
            (op "=" (@ "handle_") ("std::exchange" (field other "handle_")
                                                   (make ("coroutine_handle" "promise_type"))))
            (ret (deref this)))
          (:method "operator*" () "reference" (:const t :refused "the form has no coroutine"))
          (:method "operator++" () (:ref "iterator") (:refused "the form has no coroutine"))
          (:method "operator++" ((post :int)) :void ()
            (op "++" (deref this)))
          (:friend
           (:function "operator==" ((i (:ref (:const "iterator"))) (s "default_sentinel_t")) :bool
             (:clause "[coro.generator.iterator]")
             (ret (mcall (field i "handle_") "done")))))))
      (:public
       (:ctor ((other (:ref (:const "generator")))) (:deleted t))
       (:ctor ((other (:rref "generator"))) (:noexcept t)
         (:init ("coroutine_" ("std::exchange" (field other "coroutine_")
                                               (make ("coroutine_handle" "promise_type"))))))
       (:dtor ()
         (when (mcall (@ "coroutine_") "operator bool") (mcall (@ "coroutine_") "destroy")))
       (:method "operator=" ((other "generator")) (:ref "generator") (:noexcept t)
         (adl "swap" (:using "std::swap") (@ "coroutine_") (field other "coroutine_"))
         (ret (deref this)))
       (:method "begin" () "iterator" (:refused "the form has no coroutine"))
       (:method "end" () "default_sentinel_t" (:const t :noexcept t)
         (ret "default_sentinel"))))))
