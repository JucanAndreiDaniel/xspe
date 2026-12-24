;;;; charconv.lisp - <charconv>: to_chars and from_chars of the integers; the floating forms are not drafted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "charconv" (:clause "[charconv]" :uses ("utility" "type_traits" "concepts" "system_error"))
  (:namespace "std"
    (:enum "chars_format" (:clause "[charconv.syn]" :scoped t) 
      ;; the draft fixes only general: the other values are the library's own, one bit each
      ("scientific" 1) ("fixed" 2) ("hex" 4) ("general" (op "|" "chars_format::fixed" "chars_format::scientific")))
    (:class "to_chars_result" (:clause "[charconv.syn]" :key :struct)
      (:field "ptr" (:ptr :char))
      (:field "ec" "errc")
      (:friend (:function "operator==" ((a (:ref (:const "to_chars_result"))) (b (:ref (:const "to_chars_result")))) :bool
                 (:clause "[charconv.syn]" :defaulted t))))
    (:class "from_chars_result" (:clause "[charconv.syn]" :key :struct)
      (:field "ptr" (:ptr (:const :char)))
      (:field "ec" "errc")
      (:friend (:function "operator==" ((a (:ref (:const "from_chars_result"))) (b (:ref (:const "from_chars_result"))))
                   :bool (:clause "[charconv.syn]" :defaulted t))))

    ;; the digits of the value, the last first, counted and then written backwards; no leading zero
    (:function "__to_chars_unsigned" ((first (:ptr :char)) (last (:ptr :char)) (value U) (base :int)) "to_chars_result"
      (:clause "[charconv.to.chars]" :template ((:type U :is "unsigned_integral")) :constexpr t)
      (let ((v value)
            (n 1))
        (declare (type U v) (type :size n))
        (loop while (>= v (cast U base)) do
          (setq v (truncate v (cast U base)))
          (setq n (+ n 1)))
        (when (< (cast :size (p- last first)) n)
          (ret (make "to_chars_result" last "errc::value_too_large")))
        (let ((p (p+ first n))
              (i n))
          (declare (type (:ptr :char) p) (type :size i))
          (setq v value)
          (loop while (> i 0) do
            (setq i (- i 1))
            (setq p (p- p 1))
            (op "=" (deref p) (deref (p+ (text "0123456789abcdefghijklmnopqrstuvwxyz") (cast :int (rem v (cast U base))))))
            (setq v (truncate v (cast U base))))
          (ret (make "to_chars_result" (p+ first n) (make "errc"))))))
    ;; the value of a digit in BASE, or BASE where the character is none
    (:function "__digit_value" ((c :char) (base :int)) :int (:clause "[charconv.from.chars]" :constexpr t :noexcept t)
      (let ((i 0))
        (declare (type :int i))
        (loop while (< i base) do
          (when (or (= c (deref (p+ (text "0123456789abcdefghijklmnopqrstuvwxyz") i)))
                    (= c (deref (p+ (text "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ") i))))
            (ret i))
          (setq i (+ i 1)))
        (ret base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :bool) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.syn]" :deleted t))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :char) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :uchar (- (cast :uchar 0) (cast :uchar value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :uchar value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :char))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:char :uchar) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :signed-char) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :uchar (- (cast :uchar 0) (cast :uchar value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :uchar value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :signed-char))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:signed-char :uchar) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :uchar) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (ret ("__to_chars_unsigned" first last value base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :uchar))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:uchar :uchar) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :short) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :ushort (- (cast :ushort 0) (cast :ushort value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :ushort value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :short))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:short :ushort) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ushort) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (ret ("__to_chars_unsigned" first last value base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :ushort))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:ushort :ushort) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :int) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :uint (- (cast :uint 0) (cast :uint value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :uint value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :int))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:int :uint) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :uint) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (ret ("__to_chars_unsigned" first last value base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :uint))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:uint :uint) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :long) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :ulong (- (cast :ulong 0) (cast :ulong value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :ulong value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :long))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:long :ulong) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ulong) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (ret ("__to_chars_unsigned" first last value base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :ulong))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:ulong :ulong) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :llong) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (when (< value 0)
        (when (p= first last) (ret (make "to_chars_result" last "errc::value_too_large")))
        (op "=" (deref first) (deref (text "-")))
        (ret ("__to_chars_unsigned" (p+ first 1) last (cast :ullong (- (cast :ullong 0) (cast :ullong value))) base)))
      (ret ("__to_chars_unsigned" first last (cast :ullong value) base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :llong))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:llong :ullong) first last value base)))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ullong) (base :int :default 10)) "to_chars_result"
      (:clause "[charconv.to.chars]" :constexpr t)
      (ret ("__to_chars_unsigned" first last value base)))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :ullong))
                             (base :int :default 10)) "from_chars_result"
      (:clause "[charconv.from.chars]" :constexpr t)
      (ret (tcall "__from_chars" (:ullong :ullong) first last value base)))
    ;; the magnitude in the unsigned type U, against the largest that T takes with that sign
    (:function "__from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref T)) (base :int))
        "from_chars_result"
      (:clause "[charconv.from.chars]" :template ((:type T) (:type U)) :constexpr t)
      (let ((p first)
            (negative nil)
            (over nil)
            (any nil)
            (magnitude 0))
        (declare (type (:ptr (:const :char)) p) (type :bool negative over any) (type U magnitude))
        (when (and (< (min-of T) (cast T 0)) (not (p= p last)) (= (deref p) (deref (text "-"))))
          (setq negative t)
          (setq p (p+ p 1)))
        (let ((most (cast U (max-of T))))
          (declare (type U most))
          (when negative (setq most (cast U (+ most 1))))
          (loop while (and (not (p= p last)) (< ("__digit_value" (deref p) base) base)) do
            (let ((d (cast U ("__digit_value" (deref p) base))))
              (declare (type U d))
              (if (> magnitude (truncate (cast U (- most d)) (cast U base)))
                  (setq over t)
                  (setq magnitude (cast U (+ (* magnitude (cast U base)) d))))
              (setq any t)
              (setq p (p+ p 1)))))
        (unless any (ret (make "from_chars_result" first "errc::invalid_argument")))
        (when over (ret (make "from_chars_result" p "errc::result_out_of_range")))
        (if negative
            (op "=" value (cast T (- (cast U 0) magnitude)))
            (op "=" value (cast T magnitude)))
        (ret (make "from_chars_result" p (make "errc")))))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :float)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :float) (fmt "chars_format")) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :float) (fmt "chars_format") (precision :int)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :float))
                             (fmt "chars_format" :default "chars_format::general")) "from_chars_result"
      (:clause "[charconv.from.chars]" :refused "correct rounding of a decimal text is not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :double)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :double) (fmt "chars_format")) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :double) (fmt "chars_format") (precision :int)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :double))
                             (fmt "chars_format" :default "chars_format::general")) "from_chars_result"
      (:clause "[charconv.from.chars]" :refused "correct rounding of a decimal text is not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ldouble)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ldouble) (fmt "chars_format")) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "to_chars" ((first (:ptr :char)) (last (:ptr :char)) (value :ldouble) (fmt "chars_format") (precision :int)) "to_chars_result"
      (:clause "[charconv.to.chars]" :refused "the shortest round-trip digits of a floating value are not drafted"))
    (:function "from_chars" ((first (:ptr (:const :char))) (last (:ptr (:const :char))) (value (:ref :ldouble))
                             (fmt "chars_format" :default "chars_format::general")) "from_chars_result"
      (:clause "[charconv.from.chars]" :refused "correct rounding of a decimal text is not drafted"))
    ))
