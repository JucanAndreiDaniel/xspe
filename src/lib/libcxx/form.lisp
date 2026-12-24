;;;; form.lisp - DEFCXX: the declarations of one header of the C++23 library, as data.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (defcxx "header" (:clause "[stable.name]" :uses ("header" ...)) declaration...) records what a header of
;;;; [N4950] declares and what each function does. It names no ISA, host, word size or representation, and no part
;;;; of a front end. Nothing is evaluated: the form is a constant, which the checker (check.lisp) reads now and a
;;;; compiler that is built with these files reads later. No file is read when that compiler runs.
;;;;
;;;; The grammar, the words of a body and the rules of the checker: README.md.

(in-package :libcxx)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *cxx-headers* '() "((\"header\" attributes declarations) ...), in the order they were made"))

(defmacro defcxx (header (&rest attributes) &body declarations)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *cxx-headers* (append *cxx-headers* (list (list ,header ',attributes ',declarations))))))

;; [headers], tables [tab:headers.cpp] and [tab:headers.cpp.c]: a header can use or promise one that no file here
;; declares yet, and no other name
(defparameter *cxx-standard-headers*
  '("algorithm" "any" "array" "atomic" "barrier" "bit" "bitset" "charconv" "chrono" "codecvt" "compare" "complex"
    "concepts" "condition_variable" "coroutine" "deque" "exception" "execution" "expected" "filesystem" "flat_map"
    "flat_set" "format" "forward_list" "fstream" "functional" "future" "generator" "initializer_list" "iomanip"
    "ios" "iosfwd" "iostream" "istream" "iterator" "latch" "limits" "list" "locale" "map" "mdspan" "memory"
    "memory_resource" "mutex" "new" "numbers" "numeric" "optional" "ostream" "print" "queue" "random" "ranges"
    "ratio" "regex" "scoped_allocator" "semaphore" "set" "shared_mutex" "source_location" "span" "spanstream"
    "sstream" "stack" "stacktrace" "stdexcept" "stdfloat" "stop_token" "streambuf" "string" "string_view"
    "strstream" "syncstream" "system_error" "thread" "tuple" "type_traits" "typeindex" "typeinfo" "unordered_map"
    "unordered_set" "utility" "valarray" "variant" "vector" "version"
    "cassert" "cctype" "cerrno" "cfenv" "cfloat" "cinttypes" "climits" "clocale" "cmath" "csetjmp" "csignal"
    "cstdarg" "cstddef" "cstdint" "cstdio" "cstdlib" "cstring" "ctime" "cuchar" "cwchar" "cwctype"))

;;; ---- the words of the form -------------------------------------------------------------------------------------

(defparameter *cxx-fundamental*
  '(:void :bool :char :signed-char :uchar :wchar :char8 :char16 :char32 :short :ushort :int :uint :long :ulong
    :llong :ullong :float :double :ldouble :nullptr :size :ptrdiff :auto :decltype-auto)
  "the types that are no library entity; :size, :int, :uint and :uchar are libc's")

;; the attributes that each kind of declaration can have
(defparameter *cxx-attributes*
  (let ((common '(:clause :template :requires))
        (function '(:mandates :constexpr :consteval :noexcept :throws :explicit :nodiscard :inline
                    :defaulted :deleted :intrinsic :unevaluated :refused)))
    (list :function (append common function '(:noreturn))
          :ctor (append common function)
          :dtor (append common function '(:virtual :override :pure))
          :method (append common function '(:noreturn :volatile :static :const :ref :virtual :override :pure))
          :class (append common '(:mandates :specializes :bases :key :final :refused))
          :concept (append common '(:refused))
          ;; a macro of the headers: no namespace, parameters with no types
          :macro '(:clause :refused)
          :variable (append common '(:constexpr :inline :static :specializes :intrinsic :refused))
          :alias (append common '(:refused))
          :enum (append common '(:scoped :base))
          :guide (append common '(:explicit :mandates :refused))
          :object (append common '(:adaptor))
          :using-c '(:clause)
          :needs '(:clause :header :arity))))

;; what an intrinsic answers cannot be written in the language: the compiler that is built with the library says
;; it. Each name is a debt of the front end, so the list is closed and short.
(defparameter *cxx-intrinsics*
  '(:is-class :is-union :is-enum :is-same :is-base-of :is-convertible :is-constructible :is-nothrow-constructible
    :is-assignable :is-trivially-constructible :is-trivially-destructible :is-trivially-copyable :is-empty
    :underlying-type :launder :addressof :constant-evaluated
    ;; [support.runtime]: the variable arguments and a member's offset, which the ABI defines; CHAR_BIT
    :va-start :va-arg :va-end :va-copy :offsetof :char-bits
    ;; <type_traits> ([meta]): properties of a class or a type that no expression of the language asks for
    :is-trivial :is-standard-layout :is-polymorphic :is-abstract :is-final :is-aggregate :is-scoped-enum
    :is-member-object-pointer :is-member-function-pointer :is-destructible :is-nothrow-destructible
    :is-trivially-assignable :is-nothrow-assignable :is-nothrow-convertible :has-virtual-destructor
    :has-unique-object-representations :reference-constructs-from-temporary :reference-converts-from-temporary
    :is-layout-compatible :is-pointer-interconvertible-base-of
    ;; make_signed and make_unsigned ([meta.trans.sign]): which type has the same size is the ABI's
    :signed-counterpart :unsigned-counterpart
    ;; what the language has no word for and more than one thread shares: counts and handlers
    :atomic-add :atomic-exchange :atomic-load
    ;; the unwinder's: the exception in flight, its handles ([propagation]); ending the program ([terminate])
    :current-exception :exception-ref :exception-unref :rethrow-exception :uncaught-exceptions :abort
    ;; [hardware.interference]: the target's cache facts
    :destructive-interference-size :constructive-interference-size
    ;; <cstdint>: which integer type has a width, the greatest width or a pointer's is the ABI's
    :signed-of-width :signed-least :signed-fast :signed-widest :signed-of-pointer
    ;; <limits>: what the ABI and the target say of an arithmetic type beyond its least and greatest value
    :integer-traps :float-limit
    ;; <compare>: IEEE 754 totalOrder, and the weak order that agrees with it ([cmp.alg])
    :total-order :weak-order
    ;; a coroutine's frame ([coroutine.handle]) and the one that does nothing
    :coroutine-resume :coroutine-destroy :coroutine-done :coroutine-promise :coroutine-from-promise :noop-coroutine
    ;; what only the compiler records: the run-time type's object and the place of a call
    :type-info-equal :type-info-before :type-info-hash :type-info-name :source-location
    ;; [defns.order.ptr]: (:pointer-precedes a b) is whether a comes before b in the implementation's strict total
    ;; order over pointers, which agrees with < where < says an order. (:builtin-pointer-comparison (op ...)) is
    ;; whether the operator of its unevaluated operand is a built-in one that compares pointers ([comparisons])
        :pointer-precedes :builtin-pointer-comparison
    ;; [bit.endian]: the value of endian::little, ::big or ::native, named by the text: the ABI's byte order says
    ;; which of them are equal
    :endian))

;; the intrinsics whose number of operands the checker knows
(defparameter *cxx-intrinsic-arity*
  '((:pointer-precedes . 2) (:builtin-pointer-comparison . 1) (:endian . 1)))

;; the operators that (op name ...) and (fold name ...) can name: C++'s own, and INVOKE ([func.require])
(defparameter *cxx-op-names*
  '("=" "+=" "-=" "*=" "/=" "%=" "&=" "|=" "^=" "<<=" ">>=" "==" "!=" "<" "<=" ">" ">=" "<=>" "+" "-" "*" "/" "%" "++" "--" "!" "&&" "||" "[]"
    "&" "|" "^" "~" "<<" ">>" "invoke"))

;; an operator of a body or a constraint, and the shape of its operands:
;;   :args all expressions    :type the first a type, the rest expressions    :special the checker's own rule
(defparameter *cxx-operators*
  '((progn :args) (ret :args) (when :args) (unless :args) (if :args) (if-constexpr :args)
    (and :args) (or :args) (not :args)
    (+ :args) (- :args) (* :args) (truncate :args) (rem :args)
    (< :args) (<= :args) (> :args) (>= :args) (= :args) (/= :args)
    ;; libc's words over bytes (form.lisp there)
    (uc :args) (set-uc :args) (to-uc :args) (p+ :args) (p- :args) (p= :args) (null-ptr :args) (nullp :args)
    (allocate :args)
    ;; storage of a stated alignment, which libc's ALLOCATE does not have
    (allocate-aligned :args)
    ;; C++'s own
    (deallocate :args) (deref :args) (addr :args) (destroy! :args) (rethrow :args) (throw :args) (expand :args)
    (noexcept-p :args) (on-unwind :args) (terminate-on-throw :args) (typeid :special) (unreachable :args)
    (try :special) (static :special) (scall :special) (draft :special) (decimal :special) (character :special) (call :args) (constant-evaluated-p :args)
    (make :type) (cast :type) (bit-cast :type) (dynamic-cast :type) (const-cast :type) (reinterpret-cast :type) (new-at :special)
    (sizeof :type) (alignof :type) (max-of :type) (min-of :type) (sizeof-pack :args)
    (let :special) (let* :special) (setq :special) (loop :special) (cond :special)
    (op :special) (adl :special) (fold :special) (field :special) (@ :special) (mcall :special) (mtcall :special) (tcall :special) (pack-element :special) (requires :special)
    (choice :special) (intrinsic :special) (text :special)))
