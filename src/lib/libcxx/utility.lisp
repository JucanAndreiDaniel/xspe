;;;; utility.lisp - <utility>: swap, exchange, the forward and move helpers, pair, the in-place tags.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "utility" (:clause "[utility]" :uses ("type_traits" "concepts"))
  (:namespace "std"
    ;; declared by another header: a promise that its definition must keep
    (:needs :class "tuple" (:header "tuple" :clause "[tuple.tuple]"))

    (:function "forward" ((x (:ref ("remove_reference_t" T)))) (:rref T)
      (:clause "[forward]" :template ((:type T)) :constexpr t :noexcept t :nodiscard t)
      (ret (cast (:rref T) x)))
    (:function "forward" ((x (:rref ("remove_reference_t" T)))) (:rref T)
      (:clause "[forward]" :template ((:type T)) :constexpr t :noexcept t :nodiscard t
       :requires (not ("is_lvalue_reference_v" T)))
      (ret (cast (:rref T) x)))
    (:function "move" ((x (:rref T))) (:rref ("remove_reference_t" T))
      (:clause "[forward]" :template ((:type T)) :constexpr t :noexcept t :nodiscard t)
      (ret (cast (:rref ("remove_reference_t" T)) x)))
    (:function "move_if_noexcept" ((x (:ref T)))
        ("conditional_t" (and (not ("is_nothrow_move_constructible_v" T)) ("is_copy_constructible_v" T))
                         (:ref (:const T)) (:rref T))
      (:clause "[forward]" :template ((:type T)) :constexpr t :noexcept t)
      (ret ("move" x)))
    (:function "declval" () (:rref T)
      (:clause "[declval]" :template ((:type T)) :noexcept t :unevaluated t))

    (:function "swap" ((a (:ref T)) (b (:ref T))) :void
      (:clause "[utility.swap]" :template ((:type T)) :constexpr t
       :requires (and ("is_move_constructible_v" T) ("is_move_assignable_v" T))
       :noexcept (and ("is_nothrow_move_constructible_v" T)
                      ("is_assignable_v" (:ref T) (:rref T))))
      (let ((tmp ("move" a)))
        (declare (type T tmp))
        (op "=" a ("move" b))
        (op "=" b ("move" tmp))))
    (:function "exchange" ((obj (:ref T)) (new_val (:rref U))) T
      (:clause "[utility.exchange]" :template ((:type T) (:type U :default T)) :constexpr t)
      (let ((old ("move" obj)))
        (declare (type T old))
        (op "=" obj (tcall "forward" (U) new_val))
        (ret old)))

    (:class "in_place_t" (:clause "[utility.syn]")
      (:ctor () (:explicit t :defaulted t)))
    (:variable "in_place" "in_place_t" (:clause "[utility.syn]" :inline t :constexpr t) (make "in_place_t"))
    (:class "piecewise_construct_t" (:clause "[pair.piecewise]")
      (:ctor () (:explicit t :defaulted t)))
    (:variable "piecewise_construct" "piecewise_construct_t" (:clause "[pair.piecewise]" :inline t :constexpr t)
      (make "piecewise_construct_t"))

    (:class "pair" (:clause "[pairs.pair]" :template ((:type T1) (:type T2)) :key :struct)
      (:alias "first_type" () T1)
      (:alias "second_type" () T2)
      (:field "first" T1)
      (:field "second" T2)
      (:ctor ((p (:ref (:const "pair")))) (:defaulted t))
      (:ctor ((p (:rref "pair"))) (:defaulted t))
      (:ctor () (:constexpr t
                 :explicit (not (and (intrinsic :is-trivially-constructible T1)
                                     (intrinsic :is-trivially-constructible T2)))
                 :requires (and ("is_default_constructible_v" T1) ("is_default_constructible_v" T2)))
        (:init ("first") ("second")))
      (:ctor ((x (:ref (:const T1))) (y (:ref (:const T2))))
        (:constexpr t
         :explicit (or (not ("is_convertible_v" (:ref (:const T1)) T1))
                       (not ("is_convertible_v" (:ref (:const T2)) T2)))
         :requires (and ("is_copy_constructible_v" T1) ("is_copy_constructible_v" T2)))
        (:init ("first" x) ("second" y)))
      (:ctor ((x (:rref U1)) (y (:rref U2)))
        (:template ((:type U1 :default T1) (:type U2 :default T2)) :constexpr t
         :explicit (or (not ("is_convertible_v" U1 T1)) (not ("is_convertible_v" U2 T2)))
         :requires (and ("is_constructible_v" T1 U1) ("is_constructible_v" T2 U2)))
        (:init ("first" (tcall "forward" (U1) x)) ("second" (tcall "forward" (U2) y))))
      (:ctor ((p (:rref ("pair" U1 U2))))
        (:template ((:type U1) (:type U2)) :constexpr t
         :explicit (or (not ("is_convertible_v" U1 T1)) (not ("is_convertible_v" U2 T2)))
         :requires (and ("is_constructible_v" T1 U1) ("is_constructible_v" T2 U2)))
        (:init ("first" (tcall "forward" (U1) (field p "first")))
               ("second" (tcall "forward" (U2) (field p "second")))))
      (:ctor ((tag "piecewise_construct_t") (a ("tuple" (:pack A1))) (b ("tuple" (:pack A2))))
        (:template ((:pack A1) (:pack A2)) :constexpr t
         :refused "needs tuple and index_sequence"))

      (:method "operator=" ((p (:ref (:const "pair")))) (:ref "pair")
        (:constexpr t
         :requires (and ("is_copy_assignable_v" T1) ("is_copy_assignable_v" T2)))
        (op "=" (@ "first") (field p "first"))
        (op "=" (@ "second") (field p "second"))
        (ret (deref this)))
      (:method "operator=" ((p (:rref "pair"))) (:ref "pair")
        (:constexpr t
         :noexcept (and ("is_assignable_v" (:ref T1) (:rref T1)) ("is_assignable_v" (:ref T2) (:rref T2)))
         :requires (and ("is_move_assignable_v" T1) ("is_move_assignable_v" T2)))
        (op "=" (@ "first") (tcall "forward" (T1) (field p "first")))
        (op "=" (@ "second") (tcall "forward" (T2) (field p "second")))
        (ret (deref this)))
      (:method "swap" ((p (:ref "pair"))) :void
        (:constexpr t
         :noexcept (and (noexcept-p (adl "swap" (:using "std::swap") (@ "first") (field p "first")))
                        (noexcept-p (adl "swap" (:using "std::swap") (@ "second") (field p "second")))))
        (adl "swap" (:using "std::swap") (@ "first") (field p "first"))
        (adl "swap" (:using "std::swap") (@ "second") (field p "second"))))
    (:guide "pair" ((x T1) (y T2)) ("pair" T1 T2) (:clause "[pairs.pair]" :template ((:type T1) (:type T2))))

    (:function "operator==" ((x (:ref (:const ("pair" T1 T2)))) (y (:ref (:const ("pair" U1 U2))))) :bool
      (:clause "[pairs.spec]" :template ((:type T1) (:type T2) (:type U1) (:type U2)) :constexpr t)
      (ret (and (op "==" (field x "first") (field y "first"))
                (op "==" (field x "second") (field y "second")))))
    (:function "swap" ((x (:ref ("pair" T1 T2))) (y (:ref ("pair" T1 T2)))) :void
      (:clause "[pairs.spec]" :template ((:type T1) (:type T2)) :constexpr t
       :noexcept (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))
    (:function "make_pair" ((x (:rref T1)) (y (:rref T2)))
        ("pair" ("unwrap_ref_decay_t" T1) ("unwrap_ref_decay_t" T2))
      (:clause "[pairs.spec]" :template ((:type T1) (:type T2)) :constexpr t)
      (ret (make ("pair" ("unwrap_ref_decay_t" T1) ("unwrap_ref_decay_t" T2))
                 (tcall "forward" (T1) x) (tcall "forward" (T2) y))))))
