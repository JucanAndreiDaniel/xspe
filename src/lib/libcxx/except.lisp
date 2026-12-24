;;;; except.lisp - <exception> and <stdexcept>: the classes that the other headers here throw.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "exception" (:clause "[support.exception]")
  (:namespace "std"
    (:class "exception" (:clause "[exception]")
      (:ctor () (:noexcept t :defaulted t))
      (:ctor ((e (:ref (:const "exception")))) (:noexcept t :defaulted t))
      (:method "operator=" ((e (:ref (:const "exception")))) (:ref "exception") (:noexcept t :defaulted t))
      (:dtor (:virtual t :defaulted t))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :noexcept t) (ret (text "std::exception"))))
    (:class "bad_exception" (:clause "[bad.exception]" :bases ((:public "exception")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_exception"))))))

(defcxx "stdexcept" (:clause "[std.exceptions]" :uses ("exception"))
  (:namespace "std"
    (:class "logic_error" (:clause "[logic.error]" :bases ((:public "exception")))
      (:private
       (:field "text_" (:ptr :char)))
      (:public
       ;; a copy of the argument, as libc's strdup makes one, but failure is bad_alloc's
       (:ctor ((what_arg (:ptr (:const :char)))) (:explicit t :throws ("bad_alloc"))
         (let ((n (+ (lc-strlen what_arg) 1)))
           (declare (type :size n))
           (op "=" (@ "text_") (cast (:ptr :char) (allocate n)))
           (when (nullp (@ "text_")) (throw (make "bad_alloc")))
           (lc-memcpy (@ "text_") what_arg n)))
       (:ctor ((e (:ref (:const "logic_error")))) (:noexcept t :refused "the text needs shared storage"))
       (:dtor (:virtual t :override t) (deallocate (@ "text_")))
       (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
         (ret (@ "text_")))))
    (:class "out_of_range" (:clause "[out.of.range]" :bases ((:public "logic_error")))
      (:ctor ((what_arg (:ptr (:const :char)))) (:explicit t)
        (:init (:base "logic_error" what_arg))))
    (:class "length_error" (:clause "[length.error]" :bases ((:public "logic_error")))
      (:ctor ((what_arg (:ptr (:const :char)))) (:explicit t)
        (:init (:base "logic_error" what_arg))))
    (:needs :class "bad_alloc" (:header "new" :clause "[bad.alloc]"))))
