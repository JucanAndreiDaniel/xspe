;;;; ratio.lisp - <ratio>: compile-time rational arithmetic.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the synopsis, num and den,
;;;; the four operations, the comparisons and the prefixes. ratio_equal is said by two comparisons of order, not by
;;;; num and den; a zero denominator is excluded by a constraint where the draft makes the program ill-formed.
;;;;
;;;; An overflow or a zero denominator makes the constant evaluation, and so the program, ill-formed. The prefixes
;;;; that intmax_t may not hold (quecto to zepto, zetta to quetta) are not declared.

(in-package :libcxx)

(defcxx "ratio" (:clause "[ratio]" :uses ("type_traits" "cstdint"))
  (:namespace "std"
    (:function "__gcd" ((a "intmax_t") (b "intmax_t")) "intmax_t" (:clause "[ratio.ratio]" :consteval t)
      (loop while (/= b 0) do
        (let ((r (rem a b)))
          (declare (type "intmax_t" r))
          (setq a b)
          (setq b r)))
      (ret (if (< a 0) (- a) a)))
    (:class "ratio" (:clause "[ratio.ratio]" :template ((:value N "intmax_t") (:value D "intmax_t" :default 1))
                    :requires (/= D 0))
      (:variable "num" "intmax_t" (:static t :constexpr t) (truncate (if (< D 0) (- N) N) ("__gcd" N D)))
      (:variable "den" "intmax_t" (:static t :constexpr t) (truncate (if (< D 0) (- D) D) ("__gcd" N D)))
      (:alias "type" () ("ratio" "num" "den")))
    (:class "__ratio_add" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2))))
    (:class "__ratio_add"
      (:clause "[ratio.arithmetic]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)))
      (:variable "g1" "intmax_t" (:static t :constexpr t) ("__gcd" D1 D2))
      (:variable "g2" "intmax_t" (:static t :constexpr t) 1)
      (:variable "n" "intmax_t" (:static t :constexpr t) (+ (* N1 (truncate D2 "g1")) (* N2 (truncate D1 "g1"))))
      (:variable "d" "intmax_t" (:static t :constexpr t) (* (truncate D1 "g1") D2))
      (:alias "type" () (:dep ("ratio" "n" "d") "type")))
    (:alias "ratio_add" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2)))
      (:dep ("__ratio_add" R1 R2) "type"))
    (:class "__ratio_subtract" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2))))
    (:class "__ratio_subtract"
      (:clause "[ratio.arithmetic]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)))
      (:variable "g1" "intmax_t" (:static t :constexpr t) ("__gcd" D1 D2))
      (:variable "g2" "intmax_t" (:static t :constexpr t) 1)
      (:variable "n" "intmax_t" (:static t :constexpr t) (- (* N1 (truncate D2 "g1")) (* N2 (truncate D1 "g1"))))
      (:variable "d" "intmax_t" (:static t :constexpr t) (* (truncate D1 "g1") D2))
      (:alias "type" () (:dep ("ratio" "n" "d") "type")))
    (:alias "ratio_subtract" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2)))
      (:dep ("__ratio_subtract" R1 R2) "type"))
    (:class "__ratio_multiply" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2))))
    (:class "__ratio_multiply"
      (:clause "[ratio.arithmetic]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)))
      (:variable "g1" "intmax_t" (:static t :constexpr t) ("__gcd" N1 D2))
      (:variable "g2" "intmax_t" (:static t :constexpr t) ("__gcd" N2 D1))
      (:variable "n" "intmax_t" (:static t :constexpr t) (* (truncate N1 "g1") (truncate N2 "g2")))
      (:variable "d" "intmax_t" (:static t :constexpr t) (* (truncate D1 "g2") (truncate D2 "g1")))
      (:alias "type" () (:dep ("ratio" "n" "d") "type")))
    (:alias "ratio_multiply" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2)))
      (:dep ("__ratio_multiply" R1 R2) "type"))
    (:class "__ratio_divide" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2))))
    (:class "__ratio_divide"
      (:clause "[ratio.arithmetic]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)))
      (:variable "g1" "intmax_t" (:static t :constexpr t) ("__gcd" N1 N2))
      (:variable "g2" "intmax_t" (:static t :constexpr t) ("__gcd" D1 D2))
      (:variable "n" "intmax_t" (:static t :constexpr t) (* (truncate N1 "g1") (truncate D2 "g2")))
      (:variable "d" "intmax_t" (:static t :constexpr t) (* (truncate D1 "g2") (truncate N2 "g1")))
      (:alias "type" () (:dep ("ratio" "n" "d") "type")))
    (:alias "ratio_divide" (:clause "[ratio.arithmetic]" :template ((:type R1) (:type R2)))
      (:dep ("__ratio_divide" R1 R2) "type"))
    ;; a/b < c/d with b and d positive, by their continued fractions, so that no product overflows
    (:function "__less" ((a "intmax_t") (b "intmax_t") (c "intmax_t") (d "intmax_t")) :bool
      (:clause "[ratio.comparison]" :consteval t)
      (let ((q (truncate a b))
            (r (rem a b))
            (s (truncate c d))
            (u (rem c d)))
        (declare (type "intmax_t" q r s u))
        (when (< r 0)
          (setq q (- q 1))
          (setq r (+ r b)))
        (when (< u 0)
          (setq s (- s 1))
          (setq u (+ u d)))
        (cond ((/= q s) (ret (< q s)))
              ((= u 0) (ret nil))
              ((= r 0) (ret t))
              (t (ret ("__less" d u b r))))))
    (:function "__ratio_less" ((a "intmax_t") (b "intmax_t") (c "intmax_t") (d "intmax_t")) :bool
      (:clause "[ratio.comparison]" :consteval t)
      (ret ("__less" (if (< b 0) (- a) a) (if (< b 0) (- b) b) (if (< d 0) (- c) c) (if (< d 0) (- d) d))))
    (:variable "__is_ratio_v" :bool (:clause "[ratio.general]" :template ((:type R)) :constexpr t) nil)
    (:variable "__is_ratio_v" :bool
      (:clause "[ratio.general]" :template ((:value N "intmax_t") (:value D "intmax_t")) :specializes (("ratio" N D))
       :constexpr t)
      t)
    (:variable "ratio_equal_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_equal_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      (and (not ("__ratio_less" N1 D1 N2 D2)) (not ("__ratio_less" N2 D2 N1 D1))))
    (:class "ratio_equal" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_equal_v" R1 R2))))))
    (:variable "ratio_not_equal_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_not_equal_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      (or ("__ratio_less" N1 D1 N2 D2) ("__ratio_less" N2 D2 N1 D1)))
    (:class "ratio_not_equal" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_not_equal_v" R1 R2))))))
    (:variable "ratio_less_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_less_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      ("__ratio_less" N1 D1 N2 D2))
    (:class "ratio_less" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_less_v" R1 R2))))))
    (:variable "ratio_less_equal_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_less_equal_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      (not ("__ratio_less" N2 D2 N1 D1)))
    (:class "ratio_less_equal" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_less_equal_v" R1 R2))))))
    (:variable "ratio_greater_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_greater_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      ("__ratio_less" N2 D2 N1 D1))
    (:class "ratio_greater" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_greater_v" R1 R2))))))
    (:variable "ratio_greater_equal_v" :bool
      (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :constexpr t :inline t
       :requires (and ("__is_ratio_v" R1) ("__is_ratio_v" R2)))
      nil)
    (:variable "ratio_greater_equal_v" :bool
      (:clause "[ratio.comparison]" :template
        ((:value N1 "intmax_t") (:value D1 "intmax_t") (:value N2 "intmax_t") (:value D2 "intmax_t")) :specializes
        (("ratio" N1 D1) ("ratio" N2 D2)) :constexpr t)
      (not ("__ratio_less" N1 D1 N2 D2)))
    (:class "ratio_greater_equal" (:clause "[ratio.comparison]" :template ((:type R1) (:type R2)) :key :struct
      :bases ((:public ("bool_constant" ("ratio_greater_equal_v" R1 R2))))))
    (:alias "atto" (:clause "[ratio.si]") ("ratio" 1 (draft 1000000000000000000)))
    (:alias "femto" (:clause "[ratio.si]") ("ratio" 1 (draft 1000000000000000)))
    (:alias "pico" (:clause "[ratio.si]") ("ratio" 1 (draft 1000000000000)))
    (:alias "nano" (:clause "[ratio.si]") ("ratio" 1 (draft 1000000000)))
    (:alias "micro" (:clause "[ratio.si]") ("ratio" 1 (draft 1000000)))
    (:alias "milli" (:clause "[ratio.si]") ("ratio" 1 (draft 1000)))
    (:alias "centi" (:clause "[ratio.si]") ("ratio" 1 100))
    (:alias "deci" (:clause "[ratio.si]") ("ratio" 1 10))
    (:alias "deca" (:clause "[ratio.si]") ("ratio" 10 1))
    (:alias "hecto" (:clause "[ratio.si]") ("ratio" 100 1))
    (:alias "kilo" (:clause "[ratio.si]") ("ratio" (draft 1000) 1))
    (:alias "mega" (:clause "[ratio.si]") ("ratio" (draft 1000000) 1))
    (:alias "giga" (:clause "[ratio.si]") ("ratio" (draft 1000000000) 1))
    (:alias "tera" (:clause "[ratio.si]") ("ratio" (draft 1000000000000) 1))
    (:alias "peta" (:clause "[ratio.si]") ("ratio" (draft 1000000000000000) 1))
    (:alias "exa" (:clause "[ratio.si]") ("ratio" (draft 1000000000000000000) 1))))
