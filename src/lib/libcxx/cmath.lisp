;;;; cmath.lisp - <cmath>: the mathematical functions; the classifications and comparisons have bodies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cmath" (:clause "[c.math]" :uses ("concepts" "type_traits"))
  (:namespace "std"
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:function "acos" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "asin" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atan" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "cos" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sin" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tan" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atan2" ((y F) (x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "acosh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "asinh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "atanh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "cosh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sinh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tanh" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "exp" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "exp2" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "expm1" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log10" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log1p" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "log2" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "cbrt" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "sqrt" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "erf" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "erfc" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "lgamma" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "tgamma" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "logb" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ceil" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "floor" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nearbyint" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "rint" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "round" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "trunc" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ilogb" ((x F)) :int
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "lrint" ((x F)) :long
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "lround" ((x F)) :long
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "llrint" ((x F)) :llong
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "llround" ((x F)) :llong
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "frexp" ((x F) (exp (:ptr :int))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "ldexp" ((x F) (exp :int)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "scalbn" ((x F) (exp :int)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "scalbln" ((x F) (exp :long)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "modf" ((x F) (iptr (:ptr F))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fmod" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "remainder" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "copysign" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nextafter" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nexttoward" ((x F) (y :ldouble)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "remquo" ((x F) (y F) (quo (:ptr :int))) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "pow" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "hypot" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "hypot" ((x F) (y F) (z F)) F
      (:clause "[c.math.hypot3]" :template ((:type F :is "floating_point")) :refused "libc declares no <math.h>"))
    (:function "fma" ((x F) (y F) (z F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fabs" ((x F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "fpclassify" ((x F)) :int
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "isnormal" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "signbit" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "libc declares no <math.h>"))
    (:function "nan" ((tag (:ptr (:const :char)))) :double
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "nanf" ((tag (:ptr (:const :char)))) :float
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "nanl" ((tag (:ptr (:const :char)))) :ldouble
      (:clause "[cmath.syn]" :refused "libc declares no <math.h>"))
    (:function "abs" ((x F)) F
      (:clause "[c.math.abs]" :template ((:type F :is "floating_point")) :constexpr t :refused
        "a negative zero needs the sign bit"))
    (:function "isnan" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (/= x x)))
    (:function "isinf" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (or (> x (max-of F)) (< x (- (max-of F))))))
    (:function "isfinite" ((x F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (and (>= x (- (max-of F))) (<= x (max-of F)))))
    (:function "isgreater" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (> x y)))
    (:function "isgreaterequal" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (>= x y)))
    (:function "isless" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (< x y)))
    (:function "islessequal" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (<= x y)))
    (:function "islessgreater" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (or (< x y) (> x y))))
    (:function "isunordered" ((x F) (y F)) :bool
      (:clause "[c.math.fpclass]" :template ((:type F :is "floating_point")) :constexpr t)
      (ret (or (/= x x) (/= y y))))
    (:function "fmax" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (/= x x) (ret y))
      (when (/= y y) (ret x))
      (if (< x y) (ret y) (ret x)))
    (:function "fmin" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (/= x x) (ret y))
      (when (/= y y) (ret x))
      (if (< y x) (ret y) (ret x)))
    (:function "fdim" ((x F) (y F)) F
      (:clause "[cmath.syn]" :template ((:type F :is "floating_point")) :constexpr t)
      (when (or (/= x x) (/= y y)) (ret (+ x y)))
      (if (> x y) (ret (- x y)) (ret (cast F 0))))
    (:function "lerp" ((a F) (b F) (u F)) F
      (:clause "[c.math.lerp]" :template ((:type F :is "floating_point")) :constexpr t :noexcept t :refused
        "monotonicity and exactness need a rounding analysis"))
    (:function "assoc_laguerre" ((n :uint) (m :uint) (x F)) F
      (:clause "[sf.cmath.assoc.laguerre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "assoc_legendre" ((l :uint) (m :uint) (x F)) F
      (:clause "[sf.cmath.assoc.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "beta" ((x F) (y F)) F
      (:clause "[sf.cmath.beta]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_1" ((k F)) F
      (:clause "[sf.cmath.comp.ellint.1]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_2" ((k F)) F
      (:clause "[sf.cmath.comp.ellint.2]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "comp_ellint_3" ((k F) (nu F)) F
      (:clause "[sf.cmath.comp.ellint.3]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_i" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.i]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_j" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.j]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_bessel_k" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.bessel.k]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "cyl_neumann" ((nu F) (x F)) F
      (:clause "[sf.cmath.cyl.neumann]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_1" ((k F) (phi F)) F
      (:clause "[sf.cmath.ellint.1]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_2" ((k F) (phi F)) F
      (:clause "[sf.cmath.ellint.2]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "ellint_3" ((k F) (nu F) (phi F)) F
      (:clause "[sf.cmath.ellint.3]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "expint" ((x F)) F
      (:clause "[sf.cmath.expint]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "hermite" ((n :uint) (x F)) F
      (:clause "[sf.cmath.hermite]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "laguerre" ((n :uint) (x F)) F
      (:clause "[sf.cmath.laguerre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "legendre" ((l :uint) (x F)) F
      (:clause "[sf.cmath.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "riemann_zeta" ((x F)) F
      (:clause "[sf.cmath.riemann.zeta]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_bessel" ((n :uint) (x F)) F
      (:clause "[sf.cmath.sph.bessel]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_legendre" ((l :uint) (m :uint) (theta F)) F
      (:clause "[sf.cmath.sph.legendre]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))
    (:function "sph_neumann" ((n :uint) (x F)) F
      (:clause "[sf.cmath.sph.neumann]" :template ((:type F :is "floating_point")) :refused
        "a special function, not drafted"))))
