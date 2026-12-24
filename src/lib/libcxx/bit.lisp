;;;; bit.lisp - <bit>: bit_cast, the counts, the rotations, the powers of two, byteswap, endian.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; No width is written here: the digits of an unsigned type are counted from its largest value.

(in-package :libcxx)

(defcxx "bit" (:clause "[bit]" :uses ("utility" "type_traits" "concepts"))
  (:namespace "std"
    ;; which of the three are equal depends on the ABI's byte order, so each value is its
    (:enum "endian" (:clause "[bit.endian]" :scoped t)
      ("little" (intrinsic :endian (text "little")))
      ("big" (intrinsic :endian (text "big")))
      ("native" (intrinsic :endian (text "native"))))

    (:function "bit_cast" ((from (:ref (:const From)))) To
      (:clause "[bit.cast]" :template ((:type To) (:type From)) :constexpr t :noexcept t
       :requires (and (= (sizeof To) (sizeof From)) ("is_trivially_copyable_v" To) ("is_trivially_copyable_v" From)))
      (ret (bit-cast To from)))

    ;; "an unsigned integer type" of [basic.fundamental]: unsigned_integral takes bool and the character types too
    (:concept "__unsigned_integer" (:clause "[bit.count]" :template ((:type T)))
      (and ("unsigned_integral" T) (not ("is_same_v" T :bool)) (not ("is_same_v" T :char)) (not ("is_same_v" T :char8))
           (not ("is_same_v" T :char16)) (not ("is_same_v" T :char32)) (not ("is_same_v" T :wchar))))

    (:function "__digits" () :int
      (:clause "[bit.count]" :template ((:type T)) :consteval t :noexcept t)
      (let ((m (max-of T)) (n 0))
        (declare (type T m) (type :int n))
        (loop while (/= m 0) do
          (setq m (truncate m 2))
          (setq n (+ n 1)))
        (ret n)))

    (:function "countl_zero" ((x T)) :int
      (:clause "[bit.count]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (let ((v x) (n (tcall "__digits" (T))))
        (declare (type T v) (type :int n))
        (loop while (/= v 0) do
          (setq v (truncate v 2))
          (setq n (- n 1)))
        (ret n)))
    (:function "countl_one" ((x T)) :int
      (:clause "[bit.count]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (ret ("countl_zero" (cast T (- (max-of T) x)))))
    (:function "countr_zero" ((x T)) :int
      (:clause "[bit.count]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (when (= x 0) (ret (tcall "__digits" (T))))
      (let ((v x) (n 0))
        (declare (type T v) (type :int n))
        (loop while (= (rem v 2) 0) do
          (setq v (truncate v 2))
          (setq n (+ n 1)))
        (ret n)))
    (:function "countr_one" ((x T)) :int
      (:clause "[bit.count]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (ret ("countr_zero" (cast T (- (max-of T) x)))))
    (:function "popcount" ((x T)) :int
      (:clause "[bit.count]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (let ((v x) (n 0))
        (declare (type T v) (type :int n))
        (loop while (/= v 0) do
          (setq n (+ n (cast :int (rem v 2))))
          (setq v (truncate v 2)))
        (ret n)))

    (:function "has_single_bit" ((x T)) :bool
      (:clause "[bit.pow.two]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (ret (= ("popcount" x) 1)))
    (:function "bit_width" ((x T)) :int
      (:clause "[bit.pow.two]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (ret (- (tcall "__digits" (T)) ("countl_zero" x))))
    (:function "bit_floor" ((x T)) T
      (:clause "[bit.pow.two]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (when (= x 0) (ret 0))
      (ret (cast T (op "<<" (cast T 1) (- ("bit_width" x) 1)))))
    ;; undefined where the result is not representable
    (:function "bit_ceil" ((x T)) T
      (:clause "[bit.pow.two]" :template ((:type T :is "__unsigned_integer")) :constexpr t)
      (when (<= x 1) (ret (cast T 1)))
      (if-constexpr (< (sizeof T) (sizeof :uint))
        (let ((extra (- (tcall "__digits" (:uint)) (tcall "__digits" (T)))))
          (declare (type :int extra))
          (ret (cast T (op ">>" (op "<<" (cast :uint 1) (+ ("bit_width" (cast T (- x 1))) extra)) extra))))
        (ret (cast T (op "<<" (cast T 1) ("bit_width" (cast T (- x 1))))))))

    (:function "rotl" ((x T) (s :int)) T
      (:clause "[bit.rotate]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (let* ((n (tcall "__digits" (T)))
             (r (rem s n)))
        (declare (type :int n r))
        (cond ((= r 0) (ret x))
              ((> r 0) (ret (cast T (op "|" (op "<<" x r) (op ">>" x (- n r))))))
              (t (ret (cast T (op "|" (op ">>" x (- 0 r)) (op "<<" x (+ n r)))))))))
    (:function "rotr" ((x T) (s :int)) T
      (:clause "[bit.rotate]" :template ((:type T :is "__unsigned_integer")) :constexpr t :noexcept t)
      (let* ((n (tcall "__digits" (T)))
             (r (rem s n)))
        (declare (type :int n r))
        (cond ((= r 0) (ret x))
              ((> r 0) (ret (cast T (op "|" (op ">>" x r) (op "<<" x (- n r))))))
              (t (ret (cast T (op "|" (op "<<" x (- 0 r)) (op ">>" x (+ n r)))))))))

    ;; the bytes of the value in the other order, said on the value, so no byte order is named
    (:function "byteswap" ((value T)) T
      (:clause "[bit.byteswap]" :template ((:type T :is "integral")) :constexpr t :noexcept t :mandates ("has_unique_object_representations_v" T))
      (if-constexpr (= (sizeof T) 1)
        (ret value)
        (let ((v (cast ("make_unsigned_t" T) value))
              (r 0)
              (i 0))
          (declare (type ("make_unsigned_t" T) v r) (type :size i))
          (loop while (< i (sizeof T)) do
            (setq r (cast ("make_unsigned_t" T)
                          (op "|" (op "<<" r (tcall "__digits" (:uchar))) (op "&" v (max-of :uchar)))))
            (setq v (cast ("make_unsigned_t" T) (op ">>" v (tcall "__digits" (:uchar)))))
            (setq i (+ i 1)))
          (ret (cast T r)))))))
