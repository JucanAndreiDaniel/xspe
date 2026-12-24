;;;; numeric.lisp - <numeric>: the generalised sums, the scans, gcd, lcm, midpoint.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950]: [numeric.ops.overview] and each subclause of [numeric.ops] (signatures, constraints,
;;;; effects). Not checked: [algorithms.parallel] beyond the overload rule, the complexity clauses. Not said: the preconditions; that gcd and lcm refuse character types.

(in-package :libcxx)

(defcxx "numeric" (:clause "[numeric.ops]" :uses ("concepts" "type_traits" "iterator" "ranges" "utility" "algorithm"))
  (:namespace "std"
    (:needs :variable "is_execution_policy_v" (:header "execution" :arity 1 :clause "[execpol.type]"))
    (:needs :class "plus" (:header "functional" :clause "[arithmetic.operations.plus]"))
    (:needs :class "multiplies" (:header "functional" :clause "[arithmetic.operations.multiplies]"))
    (:needs :class "iterator_traits" (:header "iterator" :clause "[iterator.traits]"))
    (:needs :alias "common_type_t" (:header "type_traits" :clause "[meta.trans.other]"))
    (:needs :alias "make_unsigned_t" (:header "type_traits" :arity 1 :clause "[meta.trans.sign]"))
    (:needs :concept "integral" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:function "accumulate" ((first I) (last I) (init T)) T
      (:clause "[accumulate]" :template ((:type I) (:type T)) :constexpr t)
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          (op "=" acc (op "+" ("std::move" acc) (deref first)))
          (op "++" first))
        (ret acc)))
    (:function "inner_product" ((first1 I) (last1 I) (first2 I2) (init T)) T
      (:clause "[inner.product]" :template ((:type I) (:type I2) (:type T)) :constexpr t)
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first1 last1) do
          (op "=" acc (op "+" ("std::move" acc) (op "*" (deref first1) (deref first2))))
          (op "++" first1)
          (op "++" first2))
        (ret acc)))
    (:function "transform_reduce" ((first1 I) (last1 I) (first2 I2) (init T)) T
      (:clause "[transform.reduce]" :template ((:type I) (:type I2) (:type T)) :constexpr t)
      (ret ("std::transform_reduce" first1 last1 first2 ("std::move" init) (make ("plus" :void))
             (make ("multiplies" :void)))))
    (:function "transform_reduce" ((exec (:rref EP)) (first1 I) (last1 I) (first2 I2) (init T)) T
      (:clause "[transform.reduce]" :template ((:type EP) (:type I) (:type I2) (:type T)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)))
      (terminate-on-throw (ret ("std::transform_reduce" first1 last1 first2 init))))
    (:function "adjacent_difference" ((first I) (last I) (result O)) O
      (:clause "[adjacent.difference]" :template ((:type I) (:type O)) :constexpr t :mandates (and ("constructible_from" ("std::iter_value_t" I) (:decltype (deref first))) (requires ((acc ("std::iter_value_t" I)) (val ("std::iter_value_t" I))) (:expr (op "=" (deref result) acc)) (:expr (op "=" (deref result) (op "-" val ("std::move" acc)))))))
      (when (op "==" first last) (ret result))
      (let ((acc (deref first)))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" first)
        (loop while (op "!=" first last) do
          (let ((value (deref first)))
            (declare (type (:dep ("iterator_traits" I) "value_type") value))
            (op "++" result)
            (op "=" (deref result) (op "-" value ("std::move" acc)))
            (op "=" acc ("std::move" value)))
          (op "++" first))
        (op "++" result)
        (ret result)))
    (:function "adjacent_difference" ((exec (:rref EP)) (first I) (last I) (result O)) O
      (:clause "[adjacent.difference]" :template ((:type EP) (:type I) (:type O)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "=" (deref result) (op "-" (deref first) (deref first)))) (:expr (op "=" (deref result) (deref first)))))
      (terminate-on-throw
        (when (op "==" first last) (ret result))
        (op "=" (deref result) (deref first))
        (let ((previous first))
          (declare (type I previous))
          (op "++" first)
          (loop while (op "!=" first last) do
            (op "++" result)
            (op "=" (deref result) (op "-" (deref first) (deref previous)))
            (op "=" previous first)
            (op "++" first)))
        (op "++" result)
        (ret result)))
    (:function "partial_sum" ((first I) (last I) (result O)) O
      (:clause "[partial.sum]" :template ((:type I) (:type O)) :constexpr t :mandates (and ("constructible_from" ("std::iter_value_t" I) (:decltype (deref first))) (requires ((acc ("std::iter_value_t" I))) (:expr (op "+" ("std::move" acc) (deref first)) :returns ("convertible_to" ("std::iter_value_t" I))) (:expr (op "=" (deref result) acc)))))
      (when (op "==" first last) (ret result))
      (let ((acc (deref first)))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" first)
        (loop while (op "!=" first last) do
          (op "=" acc (op "+" ("std::move" acc) (deref first)))
          (op "++" result)
          (op "=" (deref result) acc)
          (op "++" first))
        (op "++" result)
        (ret result)))
    (:function "accumulate" ((first I) (last I) (init T) (binary_op BinaryOp)) T
      (:clause "[accumulate]" :template ((:type I) (:type T) (:type BinaryOp)) :constexpr t)
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (deref first)))
          (op "++" first))
        (ret acc)))
    (:function "inner_product" ((first1 I) (last1 I) (first2 I2) (init T) (binary_op1 BinaryOp1)
            (binary_op2 BinaryOp2)) T
      (:clause "[inner.product]" :template ((:type I) (:type I2) (:type T) (:type BinaryOp1) (:type BinaryOp2))
        :constexpr t)
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first1 last1) do
          (op "=" acc (op "invoke" binary_op1 ("std::move" acc)
                  (op "invoke" binary_op2 (deref first1) (deref first2))))
          (op "++" first1)
          (op "++" first2))
        (ret acc)))
    (:function "transform_reduce" ((first1 I) (last1 I) (first2 I2) (init T) (binary_op1 BinaryOp1)
            (binary_op2 BinaryOp2)) T
      (:clause "[transform.reduce]" :template ((:type I) (:type I2) (:type T) (:type BinaryOp1) (:type BinaryOp2))
        :constexpr t :mandates (requires () (:expr (op "invoke" binary_op1 init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 init (op "invoke" binary_op2 (deref first1) (deref first2))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 (op "invoke" binary_op2 (deref first1) (deref first2)) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 (op "invoke" binary_op2 (deref first1) (deref first2)) (op "invoke" binary_op2 (deref first1) (deref first2))) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first1 last1) do
          (op "=" acc (op "invoke" binary_op1 ("std::move" acc)
                  (op "invoke" binary_op2 (deref first1) (deref first2))))
          (op "++" first1)
          (op "++" first2))
        (ret acc)))
    (:function "transform_reduce" ((exec (:rref EP)) (first1 I) (last1 I) (first2 I2) (init T) (binary_op1 BinaryOp1)
            (binary_op2 BinaryOp2)) T
      (:clause "[transform.reduce]" :template ((:type EP) (:type I) (:type I2) (:type T) (:type BinaryOp1)
              (:type BinaryOp2)) :requires ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op1 init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 init (op "invoke" binary_op2 (deref first1) (deref first2))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 (op "invoke" binary_op2 (deref first1) (deref first2)) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op1 (op "invoke" binary_op2 (deref first1) (deref first2)) (op "invoke" binary_op2 (deref first1) (deref first2))) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::transform_reduce" first1 last1 first2 init binary_op1 binary_op2))))
    (:function "adjacent_difference" ((first I) (last I) (result O) (binary_op BinaryOp)) O
      (:clause "[adjacent.difference]" :template ((:type I) (:type O) (:type BinaryOp)) :constexpr t :mandates (and ("constructible_from" ("std::iter_value_t" I) (:decltype (deref first))) (requires ((acc ("std::iter_value_t" I)) (val ("std::iter_value_t" I))) (:expr (op "=" (deref result) acc)) (:expr (op "=" (deref result) (op "invoke" binary_op val ("std::move" acc)))))))
      (when (op "==" first last) (ret result))
      (let ((acc (deref first)))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" first)
        (loop while (op "!=" first last) do
          (let ((value (deref first)))
            (declare (type (:dep ("iterator_traits" I) "value_type") value))
            (op "++" result)
            (op "=" (deref result) (op "invoke" binary_op value ("std::move" acc)))
            (op "=" acc ("std::move" value)))
          (op "++" first))
        (op "++" result)
        (ret result)))
    (:function "adjacent_difference" ((exec (:rref EP)) (first I) (last I) (result O) (binary_op BinaryOp)) O
      (:clause "[adjacent.difference]" :template ((:type EP) (:type I) (:type O) (:type BinaryOp)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "=" (deref result) (op "invoke" binary_op (deref first) (deref first)))) (:expr (op "=" (deref result) (deref first)))))
      (terminate-on-throw
        (when (op "==" first last) (ret result))
        (op "=" (deref result) (deref first))
        (let ((previous first))
          (declare (type I previous))
          (op "++" first)
          (loop while (op "!=" first last) do
            (op "++" result)
            (op "=" (deref result) (op "invoke" binary_op (deref first) (deref previous)))
            (op "=" previous first)
            (op "++" first)))
        (op "++" result)
        (ret result)))
    (:function "partial_sum" ((first I) (last I) (result O) (binary_op BinaryOp)) O
      (:clause "[partial.sum]" :template ((:type I) (:type O) (:type BinaryOp)) :constexpr t :mandates (and ("constructible_from" ("std::iter_value_t" I) (:decltype (deref first))) (requires ((acc ("std::iter_value_t" I))) (:expr (op "invoke" binary_op ("std::move" acc) (deref first)) :returns ("convertible_to" ("std::iter_value_t" I))) (:expr (op "=" (deref result) acc)))))
      (when (op "==" first last) (ret result))
      (let ((acc (deref first)))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" first)
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (deref first)))
          (op "++" result)
          (op "=" (deref result) acc)
          (op "++" first))
        (op "++" result)
        (ret result)))
    (:function "reduce" ((first I) (last I)) (:dep ("iterator_traits" I) "value_type")
      (:clause "[reduce]" :template ((:type I)) :constexpr t)
      (ret ("std::reduce" first last (make (:dep ("iterator_traits" I) "value_type")) (make ("plus" :void)))))
    (:function "reduce" ((exec (:rref EP)) (first I) (last I)) (:dep ("iterator_traits" I) "value_type")
      (:clause "[reduce]" :template ((:type EP) (:type I)) :requires ("is_execution_policy_v" ("remove_cvref_t" EP)))
      (terminate-on-throw (ret ("std::reduce" first last))))
    (:function "reduce" ((first I) (last I) (init T)) T
      (:clause "[reduce]" :template ((:type I) (:type T)) :constexpr t)
      (ret ("std::reduce" first last ("std::move" init) (make ("plus" :void)))))
    (:function "reduce" ((exec (:rref EP)) (first I) (last I) (init T)) T
      (:clause "[reduce]" :template ((:type EP) (:type I) (:type T)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)))
      (terminate-on-throw (ret ("std::reduce" first last init))))
    (:function "reduce" ((first I) (last I) (init T) (binary_op BinaryOp)) T
      (:clause "[reduce]" :template ((:type I) (:type T) (:type BinaryOp)) :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      ;; one of the groupings that the generalised sum allows
      (ret ("std::accumulate" first last ("std::move" init) binary_op)))
    (:function "reduce" ((exec (:rref EP)) (first I) (last I) (init T) (binary_op BinaryOp)) T
      (:clause "[reduce]" :template ((:type EP) (:type I) (:type T) (:type BinaryOp)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::reduce" first last init binary_op))))
    (:function "transform_reduce" ((first I) (last I) (init T) (binary_op BinaryOp) (unary_op UnaryOp)) T
      (:clause "[transform.reduce]" :template ((:type I) (:type T) (:type BinaryOp) (:type UnaryOp)) :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (op "invoke" unary_op (deref first))))
          (op "++" first))
        (ret acc)))
    (:function "transform_reduce" ((exec (:rref EP)) (first I) (last I) (init T) (binary_op BinaryOp)
            (unary_op UnaryOp)) T
      (:clause "[transform.reduce]" :template ((:type EP) (:type I) (:type T) (:type BinaryOp) (:type UnaryOp))
        :requires ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::transform_reduce" first last init binary_op unary_op))))
    (:function "inclusive_scan" ((first I) (last I) (result O)) O
      (:clause "[inclusive.scan]" :template ((:type I) (:type O)) :constexpr t)
      (ret ("std::inclusive_scan" first last result (make ("plus" :void)))))
    (:function "inclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O)) O
      (:clause "[inclusive.scan]" :template ((:type EP) (:type I) (:type O)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)))
      (terminate-on-throw (ret ("std::inclusive_scan" first last result))))
    (:function "inclusive_scan" ((first I) (last I) (result O) (binary_op BinaryOp)) O
      (:clause "[inclusive.scan]" :template ((:type I) (:type O) (:type BinaryOp)) :constexpr t :mandates (requires () (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" ("std::iter_value_t" I)))))
      (when (op "==" first last) (ret result))
      (let ((acc (deref first)))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" result)
        (op "++" first)
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (deref first)))
          (op "=" (deref result) acc)
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "inclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (binary_op BinaryOp)) O
      (:clause "[inclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type BinaryOp)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" ("std::iter_value_t" I)))))
      (terminate-on-throw (ret ("std::inclusive_scan" first last result binary_op))))
    (:function "inclusive_scan" ((first I) (last I) (result O) (binary_op BinaryOp) (init T)) O
      (:clause "[inclusive.scan]" :template ((:type I) (:type O) (:type BinaryOp) (:type T)) :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (deref first)))
          (op "=" (deref result) acc)
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "inclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (binary_op BinaryOp) (init T)) O
      (:clause "[inclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type BinaryOp) (:type T)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::inclusive_scan" first last result binary_op init))))
    (:function "exclusive_scan" ((first I) (last I) (result O) (init T)) O
      (:clause "[exclusive.scan]" :template ((:type I) (:type O) (:type T)) :constexpr t)
      (ret ("std::exclusive_scan" first last result ("std::move" init) (make ("plus" :void)))))
    (:function "exclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (init T)) O
      (:clause "[exclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type T)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)))
      (terminate-on-throw (ret ("std::exclusive_scan" first last result init))))
    (:function "exclusive_scan" ((first I) (last I) (result O) (init T) (binary_op BinaryOp)) O
      (:clause "[exclusive.scan]" :template ((:type I) (:type O) (:type T) (:type BinaryOp)) :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          ;; the element is read before the result is written: the two ranges can be one
          (let ((following (op "invoke" binary_op acc (deref first))))
            (declare (type T following))
            (op "=" (deref result) ("std::move" acc))
            (op "=" acc ("std::move" following)))
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "exclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (init T) (binary_op BinaryOp)) O
      (:clause "[exclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type T) (:type BinaryOp)) :requires
        ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (deref first)) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (deref first) (deref first)) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::exclusive_scan" first last result init binary_op))))
    (:function "transform_exclusive_scan" ((first I) (last I) (result O) (init T) (binary_op BinaryOp)
            (unary_op UnaryOp)) O
      (:clause "[transform.exclusive.scan]" :template ((:type I) (:type O) (:type T) (:type BinaryOp) (:type UnaryOp))
        :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          ;; the element is read before the result is written: the two ranges can be one
          (let ((following (op "invoke" binary_op acc (op "invoke" unary_op (deref first)))))
            (declare (type T following))
            (op "=" (deref result) ("std::move" acc))
            (op "=" acc ("std::move" following)))
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "transform_exclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (init T)
            (binary_op BinaryOp) (unary_op UnaryOp)) O
      (:clause "[transform.exclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type T) (:type BinaryOp)
              (:type UnaryOp)) :requires ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::transform_exclusive_scan" first last result init binary_op unary_op))))
    (:function "transform_inclusive_scan" ((first I) (last I) (result O) (binary_op BinaryOp) (unary_op UnaryOp)) O
      (:clause "[transform.inclusive.scan]" :template ((:type I) (:type O) (:type BinaryOp) (:type UnaryOp))
        :constexpr t :mandates (requires () (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" ("std::iter_value_t" I)))))
      (when (op "==" first last) (ret result))
      (let ((acc (op "invoke" unary_op (deref first))))
        (declare (type (:dep ("iterator_traits" I) "value_type") acc))
        (op "=" (deref result) acc)
        (op "++" result)
        (op "++" first)
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (op "invoke" unary_op (deref first))))
          (op "=" (deref result) acc)
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "transform_inclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (binary_op BinaryOp)
            (unary_op UnaryOp)) O
      (:clause "[transform.inclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type BinaryOp)
              (:type UnaryOp)) :requires ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" ("std::iter_value_t" I)))))
      (terminate-on-throw (ret ("std::transform_inclusive_scan" first last result binary_op unary_op))))
    (:function "transform_inclusive_scan" ((first I) (last I) (result O) (binary_op BinaryOp) (unary_op UnaryOp)
            (init T)) O
      (:clause "[transform.inclusive.scan]" :template ((:type I) (:type O) (:type BinaryOp) (:type UnaryOp) (:type T))
        :constexpr t :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (let ((acc ("std::move" init)))
        (declare (type T acc))
        (loop while (op "!=" first last) do
          (op "=" acc (op "invoke" binary_op ("std::move" acc) (op "invoke" unary_op (deref first))))
          (op "=" (deref result) acc)
          (op "++" result)
          (op "++" first))
        (ret result)))
    (:function "transform_inclusive_scan" ((exec (:rref EP)) (first I) (last I) (result O) (binary_op BinaryOp)
            (unary_op UnaryOp) (init T)) O
      (:clause "[transform.inclusive.scan]" :template ((:type EP) (:type I) (:type O) (:type BinaryOp) (:type UnaryOp)
              (:type T)) :requires ("is_execution_policy_v" ("remove_cvref_t" EP)) :mandates (requires () (:expr (op "invoke" binary_op init init) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op init (op "invoke" unary_op (deref first))) :returns ("convertible_to" T)) (:expr (op "invoke" binary_op (op "invoke" unary_op (deref first)) (op "invoke" unary_op (deref first))) :returns ("convertible_to" T))))
      (terminate-on-throw (ret ("std::transform_inclusive_scan" first last result binary_op unary_op init))))
    (:function "iota" ((first I) (last I) (value T)) :void
      (:clause "[numeric.iota]" :template ((:type I) (:type T)) :constexpr t :mandates (and ("is_convertible_v" T ("std::iter_value_t" I)) (requires ((val T)) (:expr (op "++" val)))))
      (loop while (op "!=" first last) do
        (op "=" (deref first) value)
        (op "++" first)
        (op "++" value)))
    (:function "gcd" ((m M) (n N)) ("common_type_t" M N)
      (:clause "[numeric.ops.gcd]" :template ((:type M) (:type N)) :constexpr t :mandates
        (and ("integral" M) ("integral" N) (not ("same_as" ("remove_cv_t" M) :bool))
             (not ("same_as" ("remove_cv_t" N) :bool))))
      ;; the magnitudes, which the draft asks to be representable. The argument's sign decides: the common type of a
      ;; signed and an unsigned type is unsigned, and its negation is then the magnitude
      (let ((a (cast ("common_type_t" M N) m)) (b (cast ("common_type_t" M N) n)))
        (declare (type ("common_type_t" M N) a b))
        (when (< m 0) (setq a (- a)))
        (when (< n 0) (setq b (- b)))
        (loop while (/= b 0) do
          (let ((remainder (rem a b)))
            (declare (type ("common_type_t" M N) remainder))
            (setq a b)
            (setq b remainder)))
        (ret a)))
    (:function "lcm" ((m M) (n N)) ("common_type_t" M N)
      (:clause "[numeric.ops.lcm]" :template ((:type M) (:type N)) :constexpr t :mandates
        (and ("integral" M) ("integral" N) (not ("same_as" ("remove_cv_t" M) :bool))
             (not ("same_as" ("remove_cv_t" N) :bool))))
      (when (or (= m 0) (= n 0)) (ret 0))
      (let ((a (cast ("common_type_t" M N) m)) (b (cast ("common_type_t" M N) n)))
        (declare (type ("common_type_t" M N) a b))
        (when (< m 0) (setq a (- a)))
        (when (< n 0) (setq b (- b)))
        (ret (* (truncate a ("std::gcd" a b)) b))))
    (:function "midpoint" ((a T) (b T)) T
      (:clause "[numeric.ops.midpoint]" :template ((:type T :is "integral")) :constexpr t :noexcept t :requires
        (not ("same_as" ("remove_cv_t" T) :bool)))
      ;; the distance as an unsigned number cannot overflow; a narrow type's difference is promoted to int, so it is
      ;; converted back before the half is taken, towards a
      (if (> a b)
          (ret (- a (cast T (truncate (cast ("make_unsigned_t" T)
                                       (- (cast ("make_unsigned_t" T) a) (cast ("make_unsigned_t" T) b))) 2))))
          (ret (+ a (cast T (truncate (cast ("make_unsigned_t" T)
                                       (- (cast ("make_unsigned_t" T) b) (cast ("make_unsigned_t" T) a))) 2))))))
    (:function "midpoint" ((a T) (b T)) T
      (:clause "[numeric.ops.midpoint]" :template ((:type T :is "floating_point")) :constexpr t :noexcept t)
      ;; one inexact operation: the sum is halved where it cannot overflow, and no number below twice the least
      ;; normal one is halved
      (let ((x (if (< a 0) (- a) a)) (y (if (< b 0) (- b) b))
            (least (op "*" (intrinsic :float-limit T (text "min")) (cast T 2)))
            (greatest (op "/" (max-of T) (cast T 2))))
        (declare (type T x y least greatest))
        (cond ((and (<= x greatest) (<= y greatest)) (ret (op "/" (+ a b) (cast T 2))))
              ((< x least) (ret (+ a (op "/" b (cast T 2)))))
              ((< y least) (ret (+ (op "/" a (cast T 2)) b)))
              (t (ret (+ (op "/" a (cast T 2)) (op "/" b (cast T 2))))))))
    (:function "midpoint" ((a (:ptr T)) (b (:ptr T))) (:ptr T)
      (:clause "[numeric.ops.midpoint]" :template ((:type T)) :constexpr t :requires ("is_object_v" T) :mandates (> (sizeof T) 0))
      (ret (p+ a (truncate (p- b a) 2))))
    (:namespace "ranges"
      (:alias "iota_result" (:clause "[numeric.iota]" :template ((:type O) (:type T)))
        ("out_value_result" O T))
      (:object "iota" (:clause "[numeric.iota]")
        (:call ((first O) (last S) (value T)) ("iota_result" O T)
          (:template ((:type O :is "input_or_output_iterator") (:type S :is ("sentinel_for" O))
                      (:type T :is "weakly_incrementable"))
            :requires ("indirectly_writable" O (:ref (:const T))) :constexpr t)
          (loop while (op "!=" first last) do
            (op "=" (deref first) ("std::as_const" value))
            (op "++" first)
            (op "++" value))
          (ret (make ("iota_result" O T) ("std::move" first) ("std::move" value))))
        (:call ((r (:rref R)) (value T)) ("iota_result" ("borrowed_iterator_t" R) T)
          (:template ((:type T :is "weakly_incrementable") (:type R :is ("output_range" (:ref (:const T)))))
            :constexpr t)
          (ret ("ranges::iota" ("ranges::begin" r) ("ranges::end" r) ("std::move" value))))))))
