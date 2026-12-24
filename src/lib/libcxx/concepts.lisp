;;;; concepts.lisp - <concepts>: the part that the other headers here ask for.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "concepts" (:clause "[concepts]" :uses ("type_traits"))
  (:namespace "std"
    (:concept "same_as" (:clause "[concept.same]" :template ((:type T) (:type U)))
      (and ("is_same_v" T U) ("is_same_v" U T)))
    (:concept "derived_from" (:clause "[concept.derived]" :template ((:type D) (:type B)))
      (and (intrinsic :is-base-of B D)
           ("is_convertible_v" (:ptr (:const (:volatile D))) (:ptr (:const (:volatile B))))))
    (:concept "convertible_to" (:clause "[concept.convertible]" :template ((:type From) (:type To)))
      (and ("is_convertible_v" From To)
           (requires ((f (:fn (:rref From)))) (:expr (cast To (call f))))))
    (:concept "assignable_from" (:clause "[concept.assignable]" :template ((:type L) (:type R)))
      (and ("is_lvalue_reference_v" L)
           (requires ((lhs L) (rhs (:rref R)))
             (:expr (op "=" lhs (cast (:rref R) rhs)) :returns ("same_as" L)))))
    (:concept "constructible_from" (:clause "[concept.constructible]" :template ((:type T) (:pack Args)))
      ("is_constructible_v" T (:pack Args)))
    (:concept "default_initializable" (:clause "[concept.default.init]" :template ((:type T)))
      (and ("constructible_from" T) (requires () (:expr (make T)))))
    (:concept "move_constructible" (:clause "[concept.moveconstructible]" :template ((:type T)))
      (and ("constructible_from" T T) ("convertible_to" T T)))
    (:concept "copy_constructible" (:clause "[concept.copyconstructible]" :template ((:type T)))
      (and ("move_constructible" T) ("constructible_from" T (:ref T)) ("convertible_to" (:ref T) T)))
    (:concept "equality_comparable" (:clause "[concept.equalitycomparable]" :template ((:type T)))
      (requires ((a (:ref (:const T))) (b (:ref (:const T))))
        (:expr (op "==" a b))
        (:expr (op "!=" a b))))
    (:concept "invocable" (:clause "[concept.invocable]" :template ((:type F) (:pack Args)))
      (requires ((f (:rref F)) (args (:pack (:rref Args))))
        (:expr (op "invoke" f (expand args)))))
    (:concept "regular_invocable" (:clause "[concept.regularinvocable]" :template ((:type F) (:pack Args)))
      ("invocable" F (:pack Args)))
    (:namespace "ranges"
      ;; the draft's order of trials: each later call says in :requires that the earlier ones do not apply
      (:object "swap" (:clause "[concept.swappable]")
        ;; a swap of the arguments' namespaces, with a deleted std::swap-shaped declaration to hide any other
        (:call ((a (:rref T)) (b (:rref U))) :void
          (:template ((:type T) (:type U)) :constexpr t
           :requires (and (or (intrinsic :is-class ("remove_cvref_t" T)) (intrinsic :is-union ("remove_cvref_t" T))
                              (intrinsic :is-enum ("remove_cvref_t" T)) (intrinsic :is-class ("remove_cvref_t" U))
                              (intrinsic :is-union ("remove_cvref_t" U)) (intrinsic :is-enum ("remove_cvref_t" U)))
                          (requires ((a (:rref T)) (b (:rref U)))
                            (:expr (adl "swap" (:template ((:type X)) :deleted ((:ref X) (:ref X)))
                                        (cast (:rref T) a) (cast (:rref U) b)))))
           :noexcept (noexcept-p (adl "swap" (:template ((:type X)) :deleted ((:ref X) (:ref X)))
                                      (cast (:rref T) a) (cast (:rref U) b))))
          (adl "swap" (:template ((:type X)) :deleted ((:ref X) (:ref X))) (cast (:rref T) a) (cast (:rref U) b)))
        (:call ((a (:ref (:array T N))) (b (:ref (:array U N)))) :void
          (:template ((:type T) (:type U) (:value N :size)) :constexpr t
           :refused "needs ranges::swap_ranges"))
        (:call ((a (:ref T)) (b (:ref T))) :void
          (:template ((:type T)) :constexpr t
           :requires (and ("move_constructible" T) ("assignable_from" (:ref T) T)
                          (not (requires ((x (:ref T)) (y (:ref T)))
                                 (:expr (adl "swap" (:template ((:type X)) :deleted ((:ref X) (:ref X))) x y)))))
           :noexcept (and (noexcept-p (make T (cast (:rref T) a)))
                          (noexcept-p (op "=" a (cast (:rref T) b)))))
          (let ((tmp (cast (:rref T) a)))
            (declare (type T tmp))
            (op "=" a (cast (:rref T) b))
            (op "=" b (cast (:rref T) tmp))))))
    (:concept "swappable" (:clause "[concept.swappable]" :template ((:type T)))
      (requires ((a (:ref T)) (b (:ref T))) (:expr ("ranges::swap" a b))))
    (:concept "movable" (:clause "[concepts.object]" :template ((:type T)))
      (and ("is_object_v" T) ("move_constructible" T) ("assignable_from" (:ref T) T) ("swappable" T)))))
