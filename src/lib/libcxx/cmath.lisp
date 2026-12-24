;;;; cmath.lisp - <cmath>: the mathematical functions; libc declares no <math.h>, so few have bodies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950]: [cmath.syn] (each name, signature and constexpr), [c.math.abs], [c.math.hypot3],
;;;; [c.math.lerp], [c.math.fpclass] and the declarations of [sf.cmath]. An f or l function calls the generic one. An
;;;; overload for arithmetic arguments of other types casts to the type of [cmath.syn]; common_type stands for the
;;;; greatest rank and subrank, which the form cannot say.
;;;; abs of the integer types is <cstdlib>'s. Not said: that nexttoward refuses an extended floating-point type.
;;;; Not checked: the semantics of the refused functions against C's <math.h>, the domains and errors of [sf.cmath].

(in-package :libcxx)

(defcxx "cmath" (:clause "[c.math]" :uses ("concepts" "type_traits" "cstdlib"))
  (:macro "HUGE_VAL" :constant (:clause "[cmath.syn]")
    (intrinsic :float-limit :double (text "infinity")))
  (:macro "HUGE_VALF" :constant (:clause "[cmath.syn]")
    (intrinsic :float-limit :float (text "infinity")))
  (:macro "HUGE_VALL" :constant (:clause "[cmath.syn]")
    (intrinsic :float-limit :ldouble (text "infinity")))
  (:macro "INFINITY" :constant (:clause "[cmath.syn]")
    (intrinsic :float-limit :float (text "infinity")))
  (:macro "NAN" :constant (:clause "[cmath.syn]")
    (intrinsic :float-limit :float (text "quiet_NaN")))
  (:macro "FP_INFINITE" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_NAN" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_NORMAL" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_SUBNORMAL" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_ZERO" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_ILOGB0" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_ILOGBNAN" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "MATH_ERRNO" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "MATH_ERREXCEPT" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "math_errhandling" :constant (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
  (:macro "FP_FAST_FMA" :constant (:clause "[cmath.syn]" :refused "whether fma is fast is the target's"))
  (:macro "FP_FAST_FMAF" :constant (:clause "[cmath.syn]" :refused "whether fma is fast is the target's"))
  (:macro "FP_FAST_FMAL" :constant (:clause "[cmath.syn]" :refused "whether fma is fast is the target's"))
  (:namespace "std"
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:needs :concept "integral" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:needs :alias "common_type_t" (:header "type_traits" :clause "[meta.trans.other]"))
    (:needs :function "abs" (:header "cstdlib" :clause "[c.math.abs]"))
    ;; exposition only: the type that arguments of several arithmetic types are cast to ([cmath.syn])
    (:alias "__promoted_t" (:clause "[cmath.syn]" :template ((:pack Ts)))
      ("common_type_t" (:pack ("conditional_t" ("is_integral_v" Ts) :double Ts))))
    (:alias "float_t" (:clause "[cmath.syn]" :refused "the evaluation method is the ABI's"))
    (:alias "double_t" (:clause "[cmath.syn]" :refused "the evaluation method is the ABI's"))
    (:function "acos" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "acosf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::acos" x)))
    (:function "acosl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::acos" x)))
    (:function "acos" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::acos" (cast :double x))))
    (:function "asin" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "asinf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::asin" x)))
    (:function "asinl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::asin" x)))
    (:function "asin" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::asin" (cast :double x))))
    (:function "atan" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atanf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::atan" x)))
    (:function "atanl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::atan" x)))
    (:function "atan" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::atan" (cast :double x))))
    (:function "atan2" ((y F) (x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atan2f" ((y :float) (x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::atan2" y x)))
    (:function "atan2l" ((y :ldouble) (x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::atan2" y x)))
    (:function "atan2" ((y A) (x B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::atan2" (cast ("__promoted_t" A B) y) (cast ("__promoted_t" A B) x))))
    (:function "cos" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "cosf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::cos" x)))
    (:function "cosl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::cos" x)))
    (:function "cos" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::cos" (cast :double x))))
    (:function "sin" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sinf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::sin" x)))
    (:function "sinl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::sin" x)))
    (:function "sin" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::sin" (cast :double x))))
    (:function "tan" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tanf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::tan" x)))
    (:function "tanl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::tan" x)))
    (:function "tan" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::tan" (cast :double x))))
    (:function "acosh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "acoshf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::acosh" x)))
    (:function "acoshl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::acosh" x)))
    (:function "acosh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::acosh" (cast :double x))))
    (:function "asinh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "asinhf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::asinh" x)))
    (:function "asinhl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::asinh" x)))
    (:function "asinh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::asinh" (cast :double x))))
    (:function "atanh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atanhf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::atanh" x)))
    (:function "atanhl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::atanh" x)))
    (:function "atanh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::atanh" (cast :double x))))
    (:function "cosh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "coshf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::cosh" x)))
    (:function "coshl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::cosh" x)))
    (:function "cosh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::cosh" (cast :double x))))
    (:function "sinh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sinhf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::sinh" x)))
    (:function "sinhl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::sinh" x)))
    (:function "sinh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::sinh" (cast :double x))))
    (:function "tanh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tanhf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::tanh" x)))
    (:function "tanhl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::tanh" x)))
    (:function "tanh" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::tanh" (cast :double x))))
    (:function "exp" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "expf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::exp" x)))
    (:function "expl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::exp" x)))
    (:function "exp" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::exp" (cast :double x))))
    (:function "exp2" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "exp2f" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::exp2" x)))
    (:function "exp2l" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::exp2" x)))
    (:function "exp2" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::exp2" (cast :double x))))
    (:function "expm1" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "expm1f" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::expm1" x)))
    (:function "expm1l" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::expm1" x)))
    (:function "expm1" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::expm1" (cast :double x))))
    (:function "frexp" ((value F) (exp (:ptr :int))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "frexpf" ((value :float) (exp (:ptr :int))) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::frexp" value exp)))
    (:function "frexpl" ((value :ldouble) (exp (:ptr :int))) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::frexp" value exp)))
    (:function "frexp" ((value A) (exp (:ptr :int))) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::frexp" (cast :double value) exp)))
    (:function "ilogb" ((x F)) :int
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ilogbf" ((x :float)) :int
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ilogb" x)))
    (:function "ilogbl" ((x :ldouble)) :int
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ilogb" x)))
    (:function "ilogb" ((x A)) :int
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::ilogb" (cast :double x))))
    (:function "ldexp" ((x F) (exp :int)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ldexpf" ((x :float) (exp :int)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ldexp" x exp)))
    (:function "ldexpl" ((x :ldouble) (exp :int)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ldexp" x exp)))
    (:function "ldexp" ((x A) (exp :int)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::ldexp" (cast :double x) exp)))
    (:function "log" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "logf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::log" x)))
    (:function "logl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::log" x)))
    (:function "log" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::log" (cast :double x))))
    (:function "log10" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log10f" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::log10" x)))
    (:function "log10l" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::log10" x)))
    (:function "log10" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::log10" (cast :double x))))
    (:function "log1p" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log1pf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::log1p" x)))
    (:function "log1pl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::log1p" x)))
    (:function "log1p" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::log1p" (cast :double x))))
    (:function "log2" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log2f" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::log2" x)))
    (:function "log2l" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::log2" x)))
    (:function "log2" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::log2" (cast :double x))))
    (:function "logb" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "logbf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::logb" x)))
    (:function "logbl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::logb" x)))
    (:function "logb" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::logb" (cast :double x))))
    (:function "modf" ((value F) (iptr (:ptr F))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "modff" ((value :float) (iptr (:ptr :float))) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::modf" value iptr)))
    (:function "modfl" ((value :ldouble) (iptr (:ptr :ldouble))) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::modf" value iptr)))
    (:function "scalbn" ((x F) (n :int)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "scalbnf" ((x :float) (n :int)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::scalbn" x n)))
    (:function "scalbnl" ((x :ldouble) (n :int)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::scalbn" x n)))
    (:function "scalbn" ((x A) (n :int)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::scalbn" (cast :double x) n)))
    (:function "scalbln" ((x F) (n :long)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "scalblnf" ((x :float) (n :long)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::scalbln" x n)))
    (:function "scalblnl" ((x :ldouble) (n :long)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::scalbln" x n)))
    (:function "scalbln" ((x A) (n :long)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::scalbln" (cast :double x) n)))
    (:function "cbrt" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "cbrtf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::cbrt" x)))
    (:function "cbrtl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::cbrt" x)))
    (:function "cbrt" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::cbrt" (cast :double x))))
    (:function "abs" ((x F)) F
      (:clause "[c.math.abs]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret ("std::fabs" x)))
    (:function "fabs" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fabsf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fabs" x)))
    (:function "fabsl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fabs" x)))
    (:function "fabs" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::fabs" (cast :double x))))
    (:function "hypot" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "hypotf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::hypot" x y)))
    (:function "hypotl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::hypot" x y)))
    (:function "hypot" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::hypot" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "hypot" ((x F) (y F) (z F)) F
      (:clause "[c.math.hypot3]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "hypot" ((x A) (y B) (z C)) ("__promoted_t" A B C)
      (:clause "[c.math.hypot3]" :template ((:type A) (:type B) (:type C))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B) ("is_arithmetic_v" C)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B) ("is_same_v" A C)))))
      (ret ("std::hypot" (cast ("__promoted_t" A B C) x) (cast ("__promoted_t" A B C) y) (cast ("__promoted_t" A B
          C) z))))
    (:function "pow" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "powf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::pow" x y)))
    (:function "powl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::pow" x y)))
    (:function "pow" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::pow" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "sqrt" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sqrtf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::sqrt" x)))
    (:function "sqrtl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::sqrt" x)))
    (:function "sqrt" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::sqrt" (cast :double x))))
    (:function "erf" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "erff" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::erf" x)))
    (:function "erfl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::erf" x)))
    (:function "erf" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::erf" (cast :double x))))
    (:function "erfc" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "erfcf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::erfc" x)))
    (:function "erfcl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::erfc" x)))
    (:function "erfc" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::erfc" (cast :double x))))
    (:function "lgamma" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "lgammaf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::lgamma" x)))
    (:function "lgammal" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::lgamma" x)))
    (:function "lgamma" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::lgamma" (cast :double x))))
    (:function "tgamma" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tgammaf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::tgamma" x)))
    (:function "tgammal" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::tgamma" x)))
    (:function "tgamma" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::tgamma" (cast :double x))))
    (:function "ceil" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ceilf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ceil" x)))
    (:function "ceill" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::ceil" x)))
    (:function "ceil" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::ceil" (cast :double x))))
    (:function "floor" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "floorf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::floor" x)))
    (:function "floorl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::floor" x)))
    (:function "floor" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::floor" (cast :double x))))
    (:function "nearbyint" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "nearbyintf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::nearbyint" x)))
    (:function "nearbyintl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::nearbyint" x)))
    (:function "nearbyint" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::nearbyint" (cast :double x))))
    (:function "rint" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "rintf" ((x :float)) :float
      (:clause "[cmath.syn]")
      (ret ("std::rint" x)))
    (:function "rintl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]")
      (ret ("std::rint" x)))
    (:function "rint" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::rint" (cast :double x))))
    (:function "lrint" ((x F)) :long
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "lrintf" ((x :float)) :long
      (:clause "[cmath.syn]")
      (ret ("std::lrint" x)))
    (:function "lrintl" ((x :ldouble)) :long
      (:clause "[cmath.syn]")
      (ret ("std::lrint" x)))
    (:function "lrint" ((x A)) :long
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::lrint" (cast :double x))))
    (:function "llrint" ((x F)) :llong
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "llrintf" ((x :float)) :llong
      (:clause "[cmath.syn]")
      (ret ("std::llrint" x)))
    (:function "llrintl" ((x :ldouble)) :llong
      (:clause "[cmath.syn]")
      (ret ("std::llrint" x)))
    (:function "llrint" ((x A)) :llong
      (:clause "[cmath.syn]" :template ((:type A :is "integral")))
      (ret ("std::llrint" (cast :double x))))
    (:function "round" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "roundf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::round" x)))
    (:function "roundl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::round" x)))
    (:function "round" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::round" (cast :double x))))
    (:function "lround" ((x F)) :long
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "lroundf" ((x :float)) :long
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::lround" x)))
    (:function "lroundl" ((x :ldouble)) :long
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::lround" x)))
    (:function "lround" ((x A)) :long
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::lround" (cast :double x))))
    (:function "llround" ((x F)) :llong
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "llroundf" ((x :float)) :llong
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::llround" x)))
    (:function "llroundl" ((x :ldouble)) :llong
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::llround" x)))
    (:function "llround" ((x A)) :llong
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::llround" (cast :double x))))
    (:function "trunc" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "truncf" ((x :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::trunc" x)))
    (:function "truncl" ((x :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::trunc" x)))
    (:function "trunc" ((x A)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::trunc" (cast :double x))))
    (:function "fmod" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fmodf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmod" x y)))
    (:function "fmodl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmod" x y)))
    (:function "fmod" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::fmod" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "remainder" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "remainderf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::remainder" x y)))
    (:function "remainderl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::remainder" x y)))
    (:function "remainder" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::remainder" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "remquo" ((x F) (y F) (quo (:ptr :int))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "remquof" ((x :float) (y :float) (quo (:ptr :int))) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::remquo" x y quo)))
    (:function "remquol" ((x :ldouble) (y :ldouble) (quo (:ptr :int))) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::remquo" x y quo)))
    (:function "remquo" ((x A) (y B) (quo (:ptr :int))) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::remquo" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y) quo)))
    (:function "copysign" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "copysignf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::copysign" x y)))
    (:function "copysignl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::copysign" x y)))
    (:function "copysign" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::copysign" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "nan" ((tagp (:ptr (:const :char)))) :double
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "nanf" ((tagp (:ptr (:const :char)))) :float
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "nanl" ((tagp (:ptr (:const :char)))) :ldouble
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "nextafter" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nextafterf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::nextafter" x y)))
    (:function "nextafterl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::nextafter" x y)))
    (:function "nextafter" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::nextafter" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "nexttoward" ((x F) (y :ldouble)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nexttowardf" ((x :float) (y :ldouble)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::nexttoward" x y)))
    (:function "nexttowardl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::nexttoward" x y)))
    (:function "nexttoward" ((x A) (y :ldouble)) :double
      (:clause "[cmath.syn]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::nexttoward" (cast :double x) y)))
    (:function "fdim" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret (+ x y)))
      (if (> x y) (ret (- x y)) (ret (cast F 0))))
    (:function "fdimf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fdim" x y)))
    (:function "fdiml" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fdim" x y)))
    (:function "fdim" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::fdim" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "fmax" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (/= x x) (ret y))
      (when (/= y y) (ret x))
      (if (< x y) (ret y) (ret x)))
    (:function "fmaxf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmax" x y)))
    (:function "fmaxl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmax" x y)))
    (:function "fmax" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::fmax" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "fmin" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (/= x x) (ret y))
      (when (/= y y) (ret x))
      (if (< y x) (ret y) (ret x)))
    (:function "fminf" ((x :float) (y :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmin" x y)))
    (:function "fminl" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fmin" x y)))
    (:function "fmin" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[cmath.syn]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::fmin" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "fma" ((x F) (y F) (z F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fmaf" ((x :float) (y :float) (z :float)) :float
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fma" x y z)))
    (:function "fmal" ((x :ldouble) (y :ldouble) (z :ldouble)) :ldouble
      (:clause "[cmath.syn]" :constexpr t)
      (ret ("std::fma" x y z)))
    (:function "fma" ((x A) (y B) (z C)) ("__promoted_t" A B C)
      (:clause "[cmath.syn]" :template ((:type A) (:type B) (:type C)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B) ("is_arithmetic_v" C)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B) ("is_same_v" A C)))))
      (ret ("std::fma" (cast ("__promoted_t" A B C) x) (cast ("__promoted_t" A B C) y) (cast ("__promoted_t" A B C)
          z))))
    (:function "lerp" ((a F) (b F) (u F)) F
      (:clause "[c.math.lerp]" :template ((:type F :is "floating_point")) :constexpr t :noexcept t :refused
        "monotonicity and exactness need a rounding analysis"))
    (:function "lerp" ((a A) (b B) (u C)) ("__promoted_t" A B C)
      (:clause "[c.math.lerp]" :template ((:type A) (:type B) (:type C)) :constexpr t :noexcept t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B) ("is_arithmetic_v" C)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B) ("is_same_v" A C)))))
      (ret ("std::lerp" (cast ("__promoted_t" A B C) a) (cast ("__promoted_t" A B C) b) (cast ("__promoted_t" A B C)
          u))))
    (:function "fpclassify" ((x F)) :int
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fpclassify" ((x A)) :int
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::fpclassify" (cast :double x))))
    (:function "isfinite" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (and (= x x) (>= x (- (max-of F))) (<= x (max-of F)))))
    (:function "isfinite" ((x A)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::isfinite" (cast :double x))))
    (:function "isinf" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (and (= x x) (or (> x (max-of F)) (< x (- (max-of F)))))))
    (:function "isinf" ((x A)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::isinf" (cast :double x))))
    (:function "isnan" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (/= x x)))
    (:function "isnan" ((x A)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::isnan" (cast :double x))))
    (:function "isnormal" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (and (= x x) (>= x (- (max-of F))) (<= x (max-of F))
                (or (>= x (intrinsic :float-limit F (text "min"))) (<= x (- (intrinsic :float-limit F (text
          "min"))))))))
    (:function "isnormal" ((x A)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::isnormal" (cast :double x))))
    (:function "signbit" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "signbit" ((x A)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A :is "integral")) :constexpr t)
      (ret ("std::signbit" (cast :double x))))
    (:function "isgreater" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret nil))
      (ret (> x y)))
    (:function "isgreater" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::isgreater" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "isgreaterequal" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret nil))
      (ret (>= x y)))
    (:function "isgreaterequal" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::isgreaterequal" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "isless" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret nil))
      (ret (< x y)))
    (:function "isless" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::isless" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "islessequal" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret nil))
      (ret (<= x y)))
    (:function "islessequal" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::islessequal" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "islessgreater" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret nil))
      (ret (or (< x y) (> x y))))
    (:function "islessgreater" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::islessgreater" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "isunordered" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (or (/= x x) (/= y y))))
    (:function "isunordered" ((x A) (y B)) :bool
      (:clause "[c.math.fpclass]" :template ((:type A) (:type B)) :constexpr t
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::isunordered" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "assoc_laguerre" ((n :uint) (m :uint) (x F)) F
      (:clause "[sf.cmath.assoc.laguerre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "assoc_laguerref" ((n :uint) (m :uint) (x :float)) :float
      (:clause "[sf.cmath.assoc.laguerre]")
      (ret ("std::assoc_laguerre" n m x)))
    (:function "assoc_laguerrel" ((n :uint) (m :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.assoc.laguerre]")
      (ret ("std::assoc_laguerre" n m x)))
    (:function "assoc_laguerre" ((n :uint) (m :uint) (x A)) :double
      (:clause "[sf.cmath.assoc.laguerre]" :template ((:type A :is "integral")))
      (ret ("std::assoc_laguerre" n m (cast :double x))))
    (:function "assoc_legendre" ((l :uint) (m :uint) (x F)) F
      (:clause "[sf.cmath.assoc.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "assoc_legendref" ((l :uint) (m :uint) (x :float)) :float
      (:clause "[sf.cmath.assoc.legendre]")
      (ret ("std::assoc_legendre" l m x)))
    (:function "assoc_legendrel" ((l :uint) (m :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.assoc.legendre]")
      (ret ("std::assoc_legendre" l m x)))
    (:function "assoc_legendre" ((l :uint) (m :uint) (x A)) :double
      (:clause "[sf.cmath.assoc.legendre]" :template ((:type A :is "integral")))
      (ret ("std::assoc_legendre" l m (cast :double x))))
    (:function "beta" ((x F) (y F)) F
      (:clause "[sf.cmath.beta]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "betaf" ((x :float) (y :float)) :float
      (:clause "[sf.cmath.beta]")
      (ret ("std::beta" x y)))
    (:function "betal" ((x :ldouble) (y :ldouble)) :ldouble
      (:clause "[sf.cmath.beta]")
      (ret ("std::beta" x y)))
    (:function "beta" ((x A) (y B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.beta]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::beta" (cast ("__promoted_t" A B) x) (cast ("__promoted_t" A B) y))))
    (:function "comp_ellint_1" ((k F)) F
      (:clause "[sf.cmath.comp.ellint.1]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_1f" ((k :float)) :float
      (:clause "[sf.cmath.comp.ellint.1]")
      (ret ("std::comp_ellint_1" k)))
    (:function "comp_ellint_1l" ((k :ldouble)) :ldouble
      (:clause "[sf.cmath.comp.ellint.1]")
      (ret ("std::comp_ellint_1" k)))
    (:function "comp_ellint_1" ((k A)) :double
      (:clause "[sf.cmath.comp.ellint.1]" :template ((:type A :is "integral")))
      (ret ("std::comp_ellint_1" (cast :double k))))
    (:function "comp_ellint_2" ((k F)) F
      (:clause "[sf.cmath.comp.ellint.2]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_2f" ((k :float)) :float
      (:clause "[sf.cmath.comp.ellint.2]")
      (ret ("std::comp_ellint_2" k)))
    (:function "comp_ellint_2l" ((k :ldouble)) :ldouble
      (:clause "[sf.cmath.comp.ellint.2]")
      (ret ("std::comp_ellint_2" k)))
    (:function "comp_ellint_2" ((k A)) :double
      (:clause "[sf.cmath.comp.ellint.2]" :template ((:type A :is "integral")))
      (ret ("std::comp_ellint_2" (cast :double k))))
    (:function "comp_ellint_3" ((k F) (nu F)) F
      (:clause "[sf.cmath.comp.ellint.3]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_3f" ((k :float) (nu :float)) :float
      (:clause "[sf.cmath.comp.ellint.3]")
      (ret ("std::comp_ellint_3" k nu)))
    (:function "comp_ellint_3l" ((k :ldouble) (nu :ldouble)) :ldouble
      (:clause "[sf.cmath.comp.ellint.3]")
      (ret ("std::comp_ellint_3" k nu)))
    (:function "comp_ellint_3" ((k A) (nu B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.comp.ellint.3]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::comp_ellint_3" (cast ("__promoted_t" A B) k) (cast ("__promoted_t" A B) nu))))
    (:function "cyl_bessel_i" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.i]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_if" ((nu :float) (x :float)) :float
      (:clause "[sf.cmath.cyl.bessel.i]")
      (ret ("std::cyl_bessel_i" nu x)))
    (:function "cyl_bessel_il" ((nu :ldouble) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.cyl.bessel.i]")
      (ret ("std::cyl_bessel_i" nu x)))
    (:function "cyl_bessel_i" ((nu A) (x B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.cyl.bessel.i]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::cyl_bessel_i" (cast ("__promoted_t" A B) nu) (cast ("__promoted_t" A B) x))))
    (:function "cyl_bessel_j" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.j]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_jf" ((nu :float) (x :float)) :float
      (:clause "[sf.cmath.cyl.bessel.j]")
      (ret ("std::cyl_bessel_j" nu x)))
    (:function "cyl_bessel_jl" ((nu :ldouble) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.cyl.bessel.j]")
      (ret ("std::cyl_bessel_j" nu x)))
    (:function "cyl_bessel_j" ((nu A) (x B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.cyl.bessel.j]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::cyl_bessel_j" (cast ("__promoted_t" A B) nu) (cast ("__promoted_t" A B) x))))
    (:function "cyl_bessel_k" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.k]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_kf" ((nu :float) (x :float)) :float
      (:clause "[sf.cmath.cyl.bessel.k]")
      (ret ("std::cyl_bessel_k" nu x)))
    (:function "cyl_bessel_kl" ((nu :ldouble) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.cyl.bessel.k]")
      (ret ("std::cyl_bessel_k" nu x)))
    (:function "cyl_bessel_k" ((nu A) (x B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.cyl.bessel.k]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::cyl_bessel_k" (cast ("__promoted_t" A B) nu) (cast ("__promoted_t" A B) x))))
    (:function "cyl_neumann" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.neumann]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_neumannf" ((nu :float) (x :float)) :float
      (:clause "[sf.cmath.cyl.neumann]")
      (ret ("std::cyl_neumann" nu x)))
    (:function "cyl_neumannl" ((nu :ldouble) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.cyl.neumann]")
      (ret ("std::cyl_neumann" nu x)))
    (:function "cyl_neumann" ((nu A) (x B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.cyl.neumann]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::cyl_neumann" (cast ("__promoted_t" A B) nu) (cast ("__promoted_t" A B) x))))
    (:function "ellint_1" ((k F) (phi F)) F
      (:clause "[sf.cmath.ellint.1]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_1f" ((k :float) (phi :float)) :float
      (:clause "[sf.cmath.ellint.1]")
      (ret ("std::ellint_1" k phi)))
    (:function "ellint_1l" ((k :ldouble) (phi :ldouble)) :ldouble
      (:clause "[sf.cmath.ellint.1]")
      (ret ("std::ellint_1" k phi)))
    (:function "ellint_1" ((k A) (phi B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.ellint.1]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::ellint_1" (cast ("__promoted_t" A B) k) (cast ("__promoted_t" A B) phi))))
    (:function "ellint_2" ((k F) (phi F)) F
      (:clause "[sf.cmath.ellint.2]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_2f" ((k :float) (phi :float)) :float
      (:clause "[sf.cmath.ellint.2]")
      (ret ("std::ellint_2" k phi)))
    (:function "ellint_2l" ((k :ldouble) (phi :ldouble)) :ldouble
      (:clause "[sf.cmath.ellint.2]")
      (ret ("std::ellint_2" k phi)))
    (:function "ellint_2" ((k A) (phi B)) ("__promoted_t" A B)
      (:clause "[sf.cmath.ellint.2]" :template ((:type A) (:type B))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B)))))
      (ret ("std::ellint_2" (cast ("__promoted_t" A B) k) (cast ("__promoted_t" A B) phi))))
    (:function "ellint_3" ((k F) (nu F) (phi F)) F
      (:clause "[sf.cmath.ellint.3]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_3f" ((k :float) (nu :float) (phi :float)) :float
      (:clause "[sf.cmath.ellint.3]")
      (ret ("std::ellint_3" k nu phi)))
    (:function "ellint_3l" ((k :ldouble) (nu :ldouble) (phi :ldouble)) :ldouble
      (:clause "[sf.cmath.ellint.3]")
      (ret ("std::ellint_3" k nu phi)))
    (:function "ellint_3" ((k A) (nu B) (phi C)) ("__promoted_t" A B C)
      (:clause "[sf.cmath.ellint.3]" :template ((:type A) (:type B) (:type C))
       :requires (and ("is_arithmetic_v" A) ("is_arithmetic_v" B) ("is_arithmetic_v" C)
                      (not (and ("is_floating_point_v" A) ("is_same_v" A B) ("is_same_v" A C)))))
      (ret ("std::ellint_3" (cast ("__promoted_t" A B C) k) (cast ("__promoted_t" A B C) nu) (cast ("__promoted_t" A
          B C) phi))))
    (:function "expint" ((x F)) F
      (:clause "[sf.cmath.expint]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "expintf" ((x :float)) :float
      (:clause "[sf.cmath.expint]")
      (ret ("std::expint" x)))
    (:function "expintl" ((x :ldouble)) :ldouble
      (:clause "[sf.cmath.expint]")
      (ret ("std::expint" x)))
    (:function "expint" ((x A)) :double
      (:clause "[sf.cmath.expint]" :template ((:type A :is "integral")))
      (ret ("std::expint" (cast :double x))))
    (:function "hermite" ((n :uint) (x F)) F
      (:clause "[sf.cmath.hermite]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "hermitef" ((n :uint) (x :float)) :float
      (:clause "[sf.cmath.hermite]")
      (ret ("std::hermite" n x)))
    (:function "hermitel" ((n :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.hermite]")
      (ret ("std::hermite" n x)))
    (:function "hermite" ((n :uint) (x A)) :double
      (:clause "[sf.cmath.hermite]" :template ((:type A :is "integral")))
      (ret ("std::hermite" n (cast :double x))))
    (:function "laguerre" ((n :uint) (x F)) F
      (:clause "[sf.cmath.laguerre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "laguerref" ((n :uint) (x :float)) :float
      (:clause "[sf.cmath.laguerre]")
      (ret ("std::laguerre" n x)))
    (:function "laguerrel" ((n :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.laguerre]")
      (ret ("std::laguerre" n x)))
    (:function "laguerre" ((n :uint) (x A)) :double
      (:clause "[sf.cmath.laguerre]" :template ((:type A :is "integral")))
      (ret ("std::laguerre" n (cast :double x))))
    (:function "legendre" ((l :uint) (x F)) F
      (:clause "[sf.cmath.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "legendref" ((l :uint) (x :float)) :float
      (:clause "[sf.cmath.legendre]")
      (ret ("std::legendre" l x)))
    (:function "legendrel" ((l :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.legendre]")
      (ret ("std::legendre" l x)))
    (:function "legendre" ((l :uint) (x A)) :double
      (:clause "[sf.cmath.legendre]" :template ((:type A :is "integral")))
      (ret ("std::legendre" l (cast :double x))))
    (:function "riemann_zeta" ((x F)) F
      (:clause "[sf.cmath.riemann.zeta]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "riemann_zetaf" ((x :float)) :float
      (:clause "[sf.cmath.riemann.zeta]")
      (ret ("std::riemann_zeta" x)))
    (:function "riemann_zetal" ((x :ldouble)) :ldouble
      (:clause "[sf.cmath.riemann.zeta]")
      (ret ("std::riemann_zeta" x)))
    (:function "riemann_zeta" ((x A)) :double
      (:clause "[sf.cmath.riemann.zeta]" :template ((:type A :is "integral")))
      (ret ("std::riemann_zeta" (cast :double x))))
    (:function "sph_bessel" ((n :uint) (x F)) F
      (:clause "[sf.cmath.sph.bessel]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_besself" ((n :uint) (x :float)) :float
      (:clause "[sf.cmath.sph.bessel]")
      (ret ("std::sph_bessel" n x)))
    (:function "sph_bessell" ((n :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.sph.bessel]")
      (ret ("std::sph_bessel" n x)))
    (:function "sph_bessel" ((n :uint) (x A)) :double
      (:clause "[sf.cmath.sph.bessel]" :template ((:type A :is "integral")))
      (ret ("std::sph_bessel" n (cast :double x))))
    (:function "sph_legendre" ((l :uint) (m :uint) (theta F)) F
      (:clause "[sf.cmath.sph.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_legendref" ((l :uint) (m :uint) (theta :float)) :float
      (:clause "[sf.cmath.sph.legendre]")
      (ret ("std::sph_legendre" l m theta)))
    (:function "sph_legendrel" ((l :uint) (m :uint) (theta :ldouble)) :ldouble
      (:clause "[sf.cmath.sph.legendre]")
      (ret ("std::sph_legendre" l m theta)))
    (:function "sph_legendre" ((l :uint) (m :uint) (theta A)) :double
      (:clause "[sf.cmath.sph.legendre]" :template ((:type A :is "integral")))
      (ret ("std::sph_legendre" l m (cast :double theta))))
    (:function "sph_neumann" ((n :uint) (x F)) F
      (:clause "[sf.cmath.sph.neumann]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_neumannf" ((n :uint) (x :float)) :float
      (:clause "[sf.cmath.sph.neumann]")
      (ret ("std::sph_neumann" n x)))
    (:function "sph_neumannl" ((n :uint) (x :ldouble)) :ldouble
      (:clause "[sf.cmath.sph.neumann]")
      (ret ("std::sph_neumann" n x)))
    (:function "sph_neumann" ((n :uint) (x A)) :double
      (:clause "[sf.cmath.sph.neumann]" :template ((:type A :is "integral")))
      (ret ("std::sph_neumann" n (cast :double x))))))
