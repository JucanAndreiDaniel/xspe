;;;; chrono.lisp - <chrono>: durations, time points and the civil calendar as bodies; reading a clock and the time
;;;; zone database are holes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "chrono" (:clause "[time]" :uses ("chrono" "type_traits" "concepts" "ratio" "compare" "ctime"))
  (:namespace "std"
    (:needs :class "ratio" (:header "ratio" :clause "[ratio.ratio]"))
    (:needs :alias "ratio_multiply" (:header "ratio" :clause "[ratio.arithmetic]"))
    (:needs :alias "ratio_divide" (:header "ratio" :clause "[ratio.arithmetic]"))
    (:needs :alias "nano" (:header "ratio" :clause "[ratio.si]"))
    (:needs :alias "micro" (:header "ratio" :clause "[ratio.si]"))
    (:needs :alias "milli" (:header "ratio" :clause "[ratio.si]"))
    (:needs :alias "common_type_t" (:header "type_traits" :clause "[meta.trans.other]"))
    (:needs :class "common_type" (:header "type_traits" :clause "[meta.trans.other]"))
    (:needs :variable "is_floating_point_v" (:header "type_traits" :clause "[meta.unary.cat]"))

    (:needs :class "numeric_limits" (:header "limits" :clause "[numeric.limits]"))

    (:namespace "chrono"
      (:class "duration_values" (:clause "[time.traits.duration.values]" :template ((:type Rep)) :key :struct)
        (:method "zero" () Rep (:static t :constexpr t :noexcept t) (ret (make Rep 0)))
        (:method "min" () Rep (:static t :constexpr t :noexcept t) (ret (min-of Rep)))
        (:method "max" () Rep (:static t :constexpr t :noexcept t) (ret (max-of Rep))))
      (:variable "treat_as_floating_point_v" :bool
        (:clause "[time.traits.is.fp]" :template ((:type Rep)) :constexpr t :inline t)
        ("is_floating_point_v" Rep))

      (:class "duration" (:clause "[time.duration]" :template ((:type Rep) (:type Period :default ("ratio" 1))))
        (:public
         (:alias "rep" () Rep)
         (:alias "period" () (:dep Period "type"))
         (:ctor () (:constexpr t :defaulted t))
         (:ctor ((r (:ref (:const Rep2))))
           (:constexpr t :explicit t :template ((:type Rep2))
            :requires (and ("is_convertible_v" (:ref (:const Rep2)) "rep")
                           (or ("treat_as_floating_point_v" "rep") (not ("treat_as_floating_point_v" Rep2)))))
           (:init ("rep_" (cast "rep" r))) (progn))
         (:ctor ((d (:ref (:const ("duration" Rep2 Period2)))))
           (:constexpr t :template ((:type Rep2) (:type Period2)))
           (:init ("rep_" (mcall (tcall "duration_cast" ("duration" Rep2 Period2) d) "count"))) (progn))
         (:ctor ((d (:ref (:const "duration")))) (:constexpr t :defaulted t))
         (:dtor (:constexpr t :defaulted t))
         (:method "operator=" ((d (:ref (:const "duration")))) (:ref "duration") (:constexpr t :defaulted t))
         (:method "count" () "rep" (:constexpr t :const t) (ret (@ "rep_")))
         (:method "operator+" () ("common_type_t" "duration") (:constexpr t :const t)
           (ret (make ("common_type_t" "duration") (deref this))))
         (:method "operator-" () ("common_type_t" "duration") (:constexpr t :const t)
           (ret (make ("common_type_t" "duration") (- 0 (@ "rep_")))))
         (:method "operator++" () (:ref "duration") (:constexpr t) (op "++" (@ "rep_")) (ret (deref this)))
         (:method "operator++" ((postfix :int)) "duration" (:constexpr t)
           (let ((old (@ "rep_")))
             (declare (type "rep" old))
             (op "++" (@ "rep_"))
             (ret (make "duration" old))))
         (:method "operator--" () (:ref "duration") (:constexpr t) (op "--" (@ "rep_")) (ret (deref this)))
         (:method "operator--" ((postfix :int)) "duration" (:constexpr t)
           (let ((old (@ "rep_")))
             (declare (type "rep" old))
             (op "--" (@ "rep_"))
             (ret (make "duration" old))))
         (:method "operator+=" ((d (:ref (:const "duration")))) (:ref "duration") (:constexpr t)
           (op "+=" (@ "rep_") (mcall d "count"))
           (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "duration")))) (:ref "duration") (:constexpr t)
           (op "-=" (@ "rep_") (mcall d "count"))
           (ret (deref this)))
         (:method "operator*=" ((r (:ref (:const "rep")))) (:ref "duration") (:constexpr t)
           (op "*=" (@ "rep_") r)
           (ret (deref this)))
         (:method "operator/=" ((r (:ref (:const "rep")))) (:ref "duration") (:constexpr t)
           (op "/=" (@ "rep_") r)
           (ret (deref this)))
         (:method "operator%=" ((r (:ref (:const "rep")))) (:ref "duration") (:constexpr t)
           (op "=" (@ "rep_") (op "%" (@ "rep_") r))
           (ret (deref this)))
         (:method "operator%=" ((d (:ref (:const "duration")))) (:ref "duration") (:constexpr t)
           (op "=" (@ "rep_") (op "%" (@ "rep_") (mcall d "count")))
           (ret (deref this)))
         (:method "zero" () "duration" (:static t :constexpr t :noexcept t)
           (ret (make "duration" (mcall (make ("duration_values" "rep")) "zero"))))
         (:method "min" () "duration" (:static t :constexpr t :noexcept t)
           (ret (make "duration" (mcall (make ("duration_values" "rep")) "min"))))
         (:method "max" () "duration" (:static t :constexpr t :noexcept t)
           (ret (make "duration" (mcall (make ("duration_values" "rep")) "max")))))
        (:private
         (:field "rep_" "rep")))
      (:function "operator+" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) ("common_type_t" ("duration" Rep1 Period1)
               ("duration" Rep2 Period2))
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) (op "+" (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs) "count") (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs) "count")))))
      (:function "operator-" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) ("common_type_t" ("duration" Rep1 Period1)
               ("duration" Rep2 Period2))
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) (op "-" (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs) "count") (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs) "count")))))
      (:function "operator/" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) ("common_type_t" Rep1 Rep2)
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op "/" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator%" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) ("common_type_t" ("duration" Rep1 Period1)
               ("duration" Rep2 Period2))
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) (op "%" (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs) "count") (mcall (make
                 ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs) "count")))))
      (:function "operator==" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :bool
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op "==" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator<" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :bool
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op "<" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator>" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :bool
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op ">" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator<=" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :bool
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op "<=" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator>=" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :bool
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op ">=" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator<=>" ((lhs (:ref (:const ("duration" Rep1 Period1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2))))) :auto
        (:clause "[time.duration.comparisons]" :template ((:type Rep1) (:type Period1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (op "<=>" (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) lhs)
                 "count") (mcall (make ("common_type_t" ("duration" Rep1 Period1) ("duration" Rep2 Period2)) rhs)
                 "count"))))
      (:function "operator*" ((d (:ref (:const ("duration" Rep1 Period)))) (s (:ref (:const Rep2)))) ("duration"
               ("common_type_t" Rep1 Rep2) Period)
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period) (:type Rep2)) :constexpr t
         :requires ("is_convertible_v" (:ref (:const Rep2)) ("common_type_t" Rep1 Rep2)))
        (ret (make ("duration" ("common_type_t" Rep1 Rep2) Period) (op "*" (mcall (make ("duration"
                 ("common_type_t" Rep1 Rep2) Period) d) "count") s))))
      (:function "operator*" ((s (:ref (:const Rep2))) (d (:ref (:const ("duration" Rep1 Period))))) ("duration"
               ("common_type_t" Rep1 Rep2) Period)
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period) (:type Rep2)) :constexpr t
         :requires ("is_convertible_v" (:ref (:const Rep2)) ("common_type_t" Rep1 Rep2)))
        (ret (make ("duration" ("common_type_t" Rep1 Rep2) Period) (op "*" (mcall (make ("duration"
                 ("common_type_t" Rep1 Rep2) Period) d) "count") s))))
      (:function "operator/" ((d (:ref (:const ("duration" Rep1 Period)))) (s (:ref (:const Rep2)))) ("duration"
               ("common_type_t" Rep1 Rep2) Period)
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period) (:type Rep2)) :constexpr t
         :requires ("is_convertible_v" (:ref (:const Rep2)) ("common_type_t" Rep1 Rep2)))
        (ret (make ("duration" ("common_type_t" Rep1 Rep2) Period) (op "/" (mcall (make ("duration"
                 ("common_type_t" Rep1 Rep2) Period) d) "count") s))))
      (:function "operator%" ((d (:ref (:const ("duration" Rep1 Period)))) (s (:ref (:const Rep2)))) ("duration"
               ("common_type_t" Rep1 Rep2) Period)
        (:clause "[time.duration.nonmember]" :template ((:type Rep1) (:type Period) (:type Rep2)) :constexpr t
         :requires ("is_convertible_v" (:ref (:const Rep2)) ("common_type_t" Rep1 Rep2)))
        (ret (make ("duration" ("common_type_t" Rep1 Rep2) Period) (op "%" (mcall (make ("duration"
                 ("common_type_t" Rep1 Rep2) Period) d) "count") s))))
      (:function "duration_cast" ((d (:ref (:const ("duration" Rep Period))))) ToDuration
        (:clause "[time.duration.cast]" :template ((:type ToDuration) (:type Rep) (:type Period))
         :constexpr t :nodiscard t)
        (let ((c (cast ("common_type_t" (:dep ToDuration "rep") Rep :llong) (mcall d "count"))))
          (declare (type ("common_type_t" (:dep ToDuration "rep") Rep :llong) c))
          ;; multiply by the ratio of the periods, the numerator first; a factor of 1 is no operation
          (ret (make ToDuration (cast (:dep ToDuration "rep")
                                      (op "/" (op "*" c (field (make ("ratio_divide" Period (:dep ToDuration
                                               "period")))
                                                              "num"))
                                          (field (make ("ratio_divide" Period (:dep ToDuration "period")))
                                                   "den")))))))
      (:function "floor" ((d (:ref (:const ("duration" Rep Period))))) ToDuration
        (:clause "[time.duration.alg]" :template ((:type ToDuration) (:type Rep) (:type Period))
         :constexpr t :nodiscard t)
        (let ((t_ (tcall "duration_cast" (ToDuration Rep Period) d)))
          (declare (type ToDuration t_))
          (if (op ">" t_ d) (ret (op "-" t_ (make ToDuration 1))) (ret t_))))
      (:function "ceil" ((d (:ref (:const ("duration" Rep Period))))) ToDuration
        (:clause "[time.duration.alg]" :template ((:type ToDuration) (:type Rep) (:type Period))
         :constexpr t :nodiscard t)
        (let ((t_ (tcall "duration_cast" (ToDuration Rep Period) d)))
          (declare (type ToDuration t_))
          (if (op "<" t_ d) (ret (op "+" t_ (make ToDuration 1))) (ret t_))))
      (:function "round" ((d (:ref (:const ("duration" Rep Period))))) ToDuration
        (:clause "[time.duration.alg]" :template ((:type ToDuration) (:type Rep) (:type Period))
         :constexpr t :nodiscard t)
        (let* ((t0 (tcall "floor" (ToDuration Rep Period) d))
               (t1 (op "+" t0 (make ToDuration 1))))
          (declare (type ToDuration t0 t1))
          (let ((d0 (op "-" d t0)) (d1 (op "-" t1 d)))
            (declare (type :auto d0 d1))
            (cond ((op "==" d0 d1)
                   (if (op "!=" (op "&" (mcall t0 "count") 1) 0) (ret t1) (ret t0)))
                  ((op "<" d0 d1) (ret t0))
                  (t (ret t1))))))
      (:function "abs" ((d ("duration" Rep Period))) ("duration" Rep Period)
        (:clause "[time.duration.alg]" :template ((:type Rep) (:type Period)) :constexpr t
         :requires (field (make ("numeric_limits" Rep)) "is_signed"))
        (if (op ">=" d (mcall d "zero")) (ret d) (ret (op "-" d))))
      (:alias "nanoseconds" (:clause "[time.syn]") ("duration" :llong "std::nano"))
      (:alias "microseconds" (:clause "[time.syn]") ("duration" :llong "std::micro"))
      (:alias "milliseconds" (:clause "[time.syn]") ("duration" :llong "std::milli"))
      (:alias "seconds" (:clause "[time.syn]") ("duration" :llong))
      (:alias "minutes" (:clause "[time.syn]") ("duration" :llong ("std::ratio" 60)))
      (:alias "hours" (:clause "[time.syn]") ("duration" :llong ("std::ratio" (* 60 60))))
      (:alias "days" (:clause "[time.syn]") ("duration" :llong ("std::ratio_multiply" ("std::ratio" 24)
               (:dep "hours" "period"))))
      (:alias "weeks" (:clause "[time.syn]") ("duration" :llong ("std::ratio_multiply" ("std::ratio" 7) (:dep "days"
               "period"))))
      (:alias "years" (:clause "[time.syn]") ("duration" :llong ("std::ratio_multiply" ("std::ratio" (+
               (* 4 100 5 73) 97) (* 4 100)) (:dep "days" "period"))))
      (:alias "months" (:clause "[time.syn]") ("duration" :llong ("std::ratio_divide" (:dep "years" "period")
               ("std::ratio" 12))))

      (:class "time_point" (:clause "[time.point]" :template ((:type Clock) (:type Duration
               :default (:dep Clock "duration"))))
        (:public
         (:alias "clock" () Clock)
         (:alias "duration" () Duration)
         (:alias "rep" () (:dep Duration "rep"))
         (:alias "period" () (:dep Duration "period"))
         (:ctor () (:constexpr t) (:init ("d_" (mcall (make "duration") "zero"))) (progn))
         (:ctor ((d (:ref (:const "duration")))) (:constexpr t :explicit t) (:init ("d_" d)) (progn))
         (:ctor ((pt (:ref (:const ("time_point" "clock" Duration2)))))
           (:constexpr t :template ((:type Duration2)) :requires ("is_convertible_v" Duration2 "duration"))
           (:init ("d_" (mcall pt "time_since_epoch"))) (progn))
         (:method "time_since_epoch" () "duration" (:constexpr t :const t) (ret (@ "d_")))
         (:method "operator++" () (:ref "time_point") (:constexpr t) (op "++" (@ "d_")) (ret (deref this)))
         (:method "operator++" ((postfix :int)) "time_point" (:constexpr t)
           (let ((old (@ "d_")))
             (declare (type "duration" old))
             (op "++" (@ "d_"))
             (ret (make "time_point" old))))
         (:method "operator--" () (:ref "time_point") (:constexpr t) (op "--" (@ "d_")) (ret (deref this)))
         (:method "operator--" ((postfix :int)) "time_point" (:constexpr t)
           (let ((old (@ "d_")))
             (declare (type "duration" old))
             (op "--" (@ "d_"))
             (ret (make "time_point" old))))
         (:method "operator+=" ((d (:ref (:const "duration")))) (:ref "time_point") (:constexpr t)
           (op "+=" (@ "d_") d)
           (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "duration")))) (:ref "time_point") (:constexpr t)
           (op "-=" (@ "d_") d)
           (ret (deref this)))
         (:method "min" () "time_point" (:static t :constexpr t :noexcept t)
           (ret (make "time_point" (mcall (make "duration") "min"))))
         (:method "max" () "time_point" (:static t :constexpr t :noexcept t)
           (ret (make "time_point" (mcall (make "duration") "max")))))
        (:private
         (:field "d_" "duration")))
      (:function "operator==" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :bool
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op "==" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator<" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :bool
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op "<" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator>" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :bool
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op ">" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator<=" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :bool
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op "<=" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator>=" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :bool
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op ">=" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator<=>" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) :auto
        (:clause "[time.point.comparisons]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op "<=>" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator-" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("time_point" Clock Duration2))))) ("common_type_t" Duration1 Duration2)
        (:clause "[time.point.nonmember]" :template ((:type Clock) (:type Duration1) (:type Duration2))
                 :constexpr t)
        (ret (op "-" (mcall lhs "time_since_epoch") (mcall rhs "time_since_epoch"))))
      (:function "operator+" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2)))))
          ("time_point" Clock ("common_type_t" Duration1 ("duration" Rep2 Period2)))
        (:clause "[time.point.nonmember]" :template ((:type Clock) (:type Duration1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (make ("time_point" Clock ("common_type_t" Duration1 ("duration" Rep2 Period2)))
                   (op "+" (mcall lhs "time_since_epoch") rhs))))
      (:function "operator-" ((lhs (:ref (:const ("time_point" Clock Duration1)))) (rhs
               (:ref (:const ("duration" Rep2 Period2)))))
          ("time_point" Clock ("common_type_t" Duration1 ("duration" Rep2 Period2)))
        (:clause "[time.point.nonmember]" :template ((:type Clock) (:type Duration1) (:type Rep2) (:type Period2))
         :constexpr t)
        (ret (make ("time_point" Clock ("common_type_t" Duration1 ("duration" Rep2 Period2)))
                   (op "-" (mcall lhs "time_since_epoch") rhs))))
      (:function "floor" ((tp (:ref (:const ("time_point" Clock Duration))))) ("time_point" Clock ToDuration)
        (:clause "[time.point.cast]" :template ((:type ToDuration) (:type Clock) (:type Duration))
         :constexpr t :nodiscard t)
        (ret (make ("time_point" Clock ToDuration) (tcall "floor" (ToDuration (:dep Duration "rep") (:dep Duration
                 "period"))
                     (mcall tp "time_since_epoch")))))
      (:function "ceil" ((tp (:ref (:const ("time_point" Clock Duration))))) ("time_point" Clock ToDuration)
        (:clause "[time.point.cast]" :template ((:type ToDuration) (:type Clock) (:type Duration))
         :constexpr t :nodiscard t)
        (ret (make ("time_point" Clock ToDuration) (tcall "ceil" (ToDuration (:dep Duration "rep") (:dep Duration
                 "period"))
                     (mcall tp "time_since_epoch")))))
      (:function "round" ((tp (:ref (:const ("time_point" Clock Duration))))) ("time_point" Clock ToDuration)
        (:clause "[time.point.cast]" :template ((:type ToDuration) (:type Clock) (:type Duration))
         :constexpr t :nodiscard t)
        (ret (make ("time_point" Clock ToDuration) (tcall "round" (ToDuration (:dep Duration "rep") (:dep Duration
                 "period"))
                     (mcall tp "time_since_epoch")))))
      (:function "time_point_cast" ((tp (:ref (:const ("time_point" Clock Duration)))))
               ("time_point" Clock ToDuration)
        (:clause "[time.point.cast]" :template ((:type ToDuration) (:type Clock) (:type Duration))
         :constexpr t :nodiscard t)
        (ret (make ("time_point" Clock ToDuration)
                   (tcall "duration_cast" (ToDuration (:dep Duration "rep") (:dep Duration "period"))
                          (mcall tp "time_since_epoch")))))
      (:class "system_clock" (:clause "[time.clock.system]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "system_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) nil)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock"))
        (:method "to_time_t" ((p (:ref (:const "time_point")))) "std::time_t"
          (:static t :noexcept t :refused "needs: time_t is the system's arithmetic type"))
        (:method "from_time_t" ((s "std::time_t")) "time_point"
          (:static t :noexcept t :refused "needs: time_t is the system's arithmetic type")))
      (:class "steady_clock" (:clause "[time.clock.steady]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "steady_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) t)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock")))
      (:class "utc_clock" (:clause "[time.clock.utc]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "utc_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) nil)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock")))
      (:class "tai_clock" (:clause "[time.clock.tai]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "tai_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) nil)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock")))
      (:class "gps_clock" (:clause "[time.clock.gps]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "gps_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) nil)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock")))
      (:class "file_clock" (:clause "[time.clock.file]")
        (:alias "rep" () :llong)
        (:alias "period" () "std::nano")
        (:alias "duration" () ("chrono::duration" "rep" "period"))
        (:alias "time_point" () ("chrono::time_point" "file_clock"))
        (:variable "is_steady" :bool (:static t :constexpr t) nil)
        (:method "now" () "time_point" (:static t :noexcept t :refused "system: read the clock")))
      (:alias "high_resolution_clock" (:clause "[time.clock.hires]") "steady_clock")
      (:class "local_t" (:clause "[time.clock.local]" :key :struct))
      (:alias "sys_time" (:clause "[time.clock.system.overview]" :template ((:type Duration)))
        ("time_point" "system_clock" Duration))
      (:alias "sys_seconds" (:clause "[time.clock.system.overview]") ("sys_time" "seconds"))
      (:alias "sys_days" (:clause "[time.clock.system.overview]") ("sys_time" "days"))
      (:alias "local_time" (:clause "[time.clock.local]" :template ((:type Duration)))
        ("time_point" "local_t" Duration))
      (:alias "local_seconds" (:clause "[time.clock.local]") ("local_time" "seconds"))
      (:alias "local_days" (:clause "[time.clock.local]") ("local_time" "days"))
      (:alias "utc_time" (:clause "[time.clock.utc.overview]" :template ((:type Duration)))
        ("time_point" "utc_clock" Duration))
      (:alias "tai_time" (:clause "[time.clock.tai.overview]" :template ((:type Duration)))
        ("time_point" "tai_clock" Duration))
      (:alias "gps_time" (:clause "[time.clock.gps.overview]" :template ((:type Duration)))
        ("time_point" "gps_clock" Duration))
      (:alias "file_time" (:clause "[time.clock.file.overview]" :template ((:type Duration)))
        ("time_point" "file_clock" Duration))
      (:function "clock_cast" ((t_ (:ref (:const ("time_point" SourceClock Duration))))) (:decltype 0)
        (:clause "[time.clock.cast.fn]" :template ((:type DestClock) (:type SourceClock) (:type Duration))
         :refused "not drafted: the clock_time_conversion chain"))
      (:function "get_leap_second_info" ((ut (:ref (:const ("utc_time" Duration))))) "leap_second_info"
        (:clause "[time.clock.utc.nonmembers]" :template ((:type Duration))
         :refused "system: the leap second list"))
      (:class "leap_second_info" (:clause "[time.clock.utc.nonmembers]" :key :struct)
        (:field "is_leap_second" :bool)
        (:field "elapsed" "seconds"))
      (:class "day" (:clause "[time.cal.day]")
        (:public
         (:ctor () (:defaulted t))
         (:ctor ((v :uint)) (:explicit t :constexpr t :noexcept t) (:init ("d_" (cast :uchar v))) (progn))
         (:method "operator unsigned" () :uint (:explicit t :constexpr t :const t :noexcept t) (ret (@ "d_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (>= (@ "d_") 1) (<= (@ "d_") 31))))
         (:method "operator++" () (:ref "day") (:constexpr t :noexcept t) (op "++" (@ "d_")) (ret (deref this)))
         (:method "operator++" ((postfix :int)) "day" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "day" old))
            (op "++" (deref this))
            (ret old)))
         (:method "operator--" () (:ref "day") (:constexpr t :noexcept t) (op "--" (@ "d_")) (ret (deref this)))
         (:method "operator--" ((postfix :int)) "day" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "day" old))
            (op "--" (deref this))
            (ret old)))
         (:method "operator+=" ((d (:ref (:const "days")))) (:ref "day") (:constexpr t :noexcept t)
          (op "+=" (@ "d_") (mcall d "count"))
          (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "days")))) (:ref "day") (:constexpr t :noexcept t)
          (op "-=" (@ "d_") (mcall d "count"))
          (ret (deref this))))
        (:private
         (:field "d_" :uchar)))
      (:function "operator==" ((x (:ref (:const "day"))) (y (:ref (:const "day")))) :bool
        (:clause "[time.cal.day.nonmembers]" :constexpr t :noexcept t)
        (ret (op "==" (cast :int x) (cast :int y))))
      (:function "operator<=>" ((x (:ref (:const "day"))) (y (:ref (:const "day")))) "std::strong_ordering"
        (:clause "[time.cal.day.nonmembers]" :constexpr t :noexcept t)
        (ret (op "<=>" (cast :int x) (cast :int y))))
      (:class "month" (:clause "[time.cal.month]")
        (:public
         (:ctor () (:defaulted t))
         (:ctor ((v :uint)) (:explicit t :constexpr t :noexcept t) (:init ("m_" (cast :uchar v))) (progn))
         (:method "operator unsigned" () :uint (:explicit t :constexpr t :const t :noexcept t) (ret (@ "m_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (>= (@ "m_") 1) (<= (@ "m_") 12))))
         (:method "operator++" () (:ref "month") (:constexpr t :noexcept t)
          (op "+=" (deref this) (make "months" 1))
          (ret (deref this)))
         (:method "operator++" ((postfix :int)) "month" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "month" old))
            (op "++" (deref this))
            (ret old)))
         (:method "operator--" () (:ref "month") (:constexpr t :noexcept t)
          (op "-=" (deref this) (make "months" 1))
          (ret (deref this)))
         (:method "operator--" ((postfix :int)) "month" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "month" old))
            (op "--" (deref this))
            (ret old)))
         (:method "operator+=" ((d (:ref (:const "months")))) (:ref "month") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "+" (deref this) d))
          (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "months")))) (:ref "month") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "-" (deref this) d))
          (ret (deref this))))
        (:private
         (:field "m_" :uchar)))
      (:function "operator==" ((x (:ref (:const "month"))) (y (:ref (:const "month")))) :bool
        (:clause "[time.cal.month.nonmembers]" :constexpr t :noexcept t)
        (ret (op "==" (cast :int x) (cast :int y))))
      (:function "operator<=>" ((x (:ref (:const "month"))) (y (:ref (:const "month")))) "std::strong_ordering"
        (:clause "[time.cal.month.nonmembers]" :constexpr t :noexcept t)
        (ret (op "<=>" (cast :int x) (cast :int y))))
      (:class "year" (:clause "[time.cal.year]")
        (:public
         (:ctor () (:defaulted t))
         (:ctor ((v :int)) (:explicit t :constexpr t :noexcept t) (:init ("y_" (cast :short v))) (progn))
         (:method "operator int" () :int (:explicit t :constexpr t :const t :noexcept t) (ret (@ "y_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (>= (@ "y_") (- 0 (* 7 31 151))) (<= (@ "y_") (* 7 31 151)))))
         (:method "operator++" () (:ref "year") (:constexpr t :noexcept t) (op "++" (@ "y_")) (ret (deref this)))
         (:method "operator++" ((postfix :int)) "year" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "year" old))
            (op "++" (deref this))
            (ret old)))
         (:method "operator--" () (:ref "year") (:constexpr t :noexcept t) (op "--" (@ "y_")) (ret (deref this)))
         (:method "operator--" ((postfix :int)) "year" (:constexpr t :noexcept t)
          (let ((old (deref this)))
            (declare (type "year" old))
            (op "--" (deref this))
            (ret old)))
         (:method "operator+=" ((d (:ref (:const "years")))) (:ref "year") (:constexpr t :noexcept t)
          (op "+=" (@ "y_") (mcall d "count"))
          (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "years")))) (:ref "year") (:constexpr t :noexcept t)
          (op "-=" (@ "y_") (mcall d "count"))
          (ret (deref this)))
         (:method "operator+" () "year" (:constexpr t :const t :noexcept t) (ret (deref this)))
         (:method "operator-" () "year" (:constexpr t :const t :noexcept t) (ret (make "year" (- 0 (@ "y_")))))
         (:method "is_leap" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (= (rem (@ "y_") 4) 0) (or (/= (rem (@ "y_") 100) 0) (= (rem (@ "y_") (* 4 100)) 0)))))
         (:method "min" () "year" (:static t :constexpr t :noexcept t) (ret (make "year" (- 0 (* 7 31 151)))))
         (:method "max" () "year" (:static t :constexpr t :noexcept t) (ret (make "year" (* 7 31 151)))))
        (:private
         (:field "y_" :short)))
      (:function "operator==" ((x (:ref (:const "year"))) (y (:ref (:const "year")))) :bool
        (:clause "[time.cal.year.nonmembers]" :constexpr t :noexcept t)
        (ret (op "==" (cast :int x) (cast :int y))))
      (:function "operator<=>" ((x (:ref (:const "year"))) (y (:ref (:const "year")))) "std::strong_ordering"
        (:clause "[time.cal.year.nonmembers]" :constexpr t :noexcept t)
        (ret (op "<=>" (cast :int x) (cast :int y))))
      (:function "operator+" ((x (:ref (:const "day"))) (y (:ref (:const "days")))) "day"
        (:clause "[time.cal.day.nonmembers]" :constexpr t :noexcept t)
        (ret (make "day" (cast :uint (+ (cast :int x) (mcall y "count"))))))
      (:function "operator-" ((x (:ref (:const "day"))) (y (:ref (:const "days")))) "day"
        (:clause "[time.cal.day.nonmembers]" :constexpr t :noexcept t)
        (ret (make "day" (cast :uint (- (cast :int x) (mcall y "count"))))))
      (:function "operator-" ((x (:ref (:const "day"))) (y (:ref (:const "day")))) "days"
        (:clause "[time.cal.day.nonmembers]" :constexpr t :noexcept t)
        (ret (make "days" (- (cast :int x) (cast :int y)))))
      (:function "operator+" ((x (:ref (:const "month"))) (y (:ref (:const "months")))) "month"
        (:clause "[time.cal.month.nonmembers]" :constexpr t :noexcept t)
        (let ((r (rem (+ (- (cast :llong x) 1) (mcall y "count")) 12)))
          (declare (type :llong r))
          (when (< r 0) (setq r (+ r 12)))
          (ret (make "month" (cast :uint (+ r 1))))))
      (:function "operator-" ((x (:ref (:const "month"))) (y (:ref (:const "months")))) "month"
        (:clause "[time.cal.month.nonmembers]" :constexpr t :noexcept t)
        (ret (op "+" x (op "-" y))))
      (:function "operator-" ((x (:ref (:const "month"))) (y (:ref (:const "month")))) "months"
        (:clause "[time.cal.month.nonmembers]" :constexpr t :noexcept t)
        (let ((r (rem (- (cast :int x) (cast :int y)) 12)))
          (declare (type :int r))
          (when (< r 0) (setq r (+ r 12)))
          (ret (make "months" r))))
      (:function "operator+" ((x (:ref (:const "year"))) (y (:ref (:const "years")))) "year"
        (:clause "[time.cal.year.nonmembers]" :constexpr t :noexcept t)
        (ret (make "year" (cast :int (+ (cast :int x) (mcall y "count"))))))
      (:function "operator-" ((x (:ref (:const "year"))) (y (:ref (:const "years")))) "year"
        (:clause "[time.cal.year.nonmembers]" :constexpr t :noexcept t)
        (ret (make "year" (cast :int (- (cast :int x) (mcall y "count"))))))
      (:function "operator-" ((x (:ref (:const "year"))) (y (:ref (:const "year")))) "years"
        (:clause "[time.cal.year.nonmembers]" :constexpr t :noexcept t)
        (ret (make "years" (- (cast :int x) (cast :int y)))))

      (:class "weekday" (:clause "[time.cal.wd]")
        (:public
         (:ctor () (:defaulted t))
         (:ctor ((wd :uint)) (:explicit t :constexpr t :noexcept t)
           (:init ("wd_" (cast :uchar (if (= wd 7) 0 wd)))) (progn))
         (:ctor ((dp (:ref (:const "sys_days")))) (:constexpr t :noexcept t)
           (:init ("wd_" 0))
           ;; 1 January 1970 was a Thursday
           (let ((z (rem (+ (mcall (mcall dp "time_since_epoch") "count") 4) 7)))
             (declare (type :llong z))
             (when (< z 0) (setq z (+ z 7)))
             (op "=" (@ "wd_") (cast :uchar z))))
         (:ctor ((dp (:ref (:const "local_days")))) (:explicit t :constexpr t :noexcept t)
           (:init ("(delegate)" (make "sys_days" (mcall dp "time_since_epoch")))) (progn))
         (:method "operator++" () (:ref "weekday") (:constexpr t :noexcept t)
           (op "+=" (deref this) (make "days" 1))
           (ret (deref this)))
         (:method "operator--" () (:ref "weekday") (:constexpr t :noexcept t)
           (op "-=" (deref this) (make "days" 1))
           (ret (deref this)))
         (:method "operator+=" ((d (:ref (:const "days")))) (:ref "weekday") (:constexpr t :noexcept t)
           (op "=" (deref this) (op "+" (deref this) d))
           (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "days")))) (:ref "weekday") (:constexpr t :noexcept t)
           (op "=" (deref this) (op "-" (deref this) d))
           (ret (deref this)))
         (:method "c_encoding" () :uint (:constexpr t :const t :noexcept t) (ret (@ "wd_")))
         (:method "iso_encoding" () :uint (:constexpr t :const t :noexcept t)
           (if (= (@ "wd_") 0) (ret 7) (ret (@ "wd_"))))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t) (ret (<= (@ "wd_") 6)))
         (:method "operator[]" ((index :uint)) "weekday_indexed" (:constexpr t :const t :noexcept t)
           (ret (make "weekday_indexed" (deref this) index)))
         (:method "operator[]" ((tag "last_spec")) "weekday_last" (:constexpr t :const t :noexcept t)
           (ret (make "weekday_last" (deref this)))))
        (:private
         (:field "wd_" :uchar)))
      (:function "operator==" ((x (:ref (:const "weekday"))) (y (:ref (:const "weekday")))) :bool
        (:clause "[time.cal.wd.nonmembers]" :constexpr t :noexcept t)
        (ret (= (mcall x "c_encoding") (mcall y "c_encoding"))))
      (:function "operator+" ((x (:ref (:const "weekday"))) (y (:ref (:const "days")))) "weekday"
        (:clause "[time.cal.wd.nonmembers]" :constexpr t :noexcept t)
        (let ((r (rem (+ (cast :llong (mcall x "c_encoding")) (mcall y "count")) 7)))
          (declare (type :llong r))
          (when (< r 0) (setq r (+ r 7)))
          (ret (make "weekday" (cast :uint r)))))
      (:function "operator-" ((x (:ref (:const "weekday"))) (y (:ref (:const "days")))) "weekday"
        (:clause "[time.cal.wd.nonmembers]" :constexpr t :noexcept t)
        (ret (op "+" x (op "-" y))))
      (:function "operator-" ((x (:ref (:const "weekday"))) (y (:ref (:const "weekday")))) "days"
        (:clause "[time.cal.wd.nonmembers]" :constexpr t :noexcept t)
        (let ((r (rem (- (cast :int (mcall x "c_encoding")) (cast :int (mcall y "c_encoding"))) 7)))
          (declare (type :int r))
          (when (< r 0) (setq r (+ r 7)))
          (ret (make "days" r))))

      (:class "last_spec" (:clause "[time.cal.last]" :key :struct)
        (:ctor () (:explicit t :defaulted t)))
      (:variable "last" "last_spec" (:clause "[time.cal.last]" :inline t :constexpr t) (make "last_spec"))
      (:class "weekday_indexed" (:clause "[time.cal.wdidx]")
        (:public
         (:ctor () (:defaulted t))
         (:ctor ((wd (:ref (:const "chrono::weekday"))) (index :uint)) (:constexpr t :noexcept t)
           (:init ("weekday_" wd) ("index_" (cast :uchar index))) (progn))
         (:method "weekday" () "chrono::weekday" (:constexpr t :const t :noexcept t) (ret (@ "weekday_")))
         (:method "index" () :uint (:constexpr t :const t :noexcept t) (ret (@ "index_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
           (ret (and (mcall (@ "weekday_") "ok") (>= (@ "index_") 1) (<= (@ "index_") 5)))))
        (:private
         (:field "weekday_" "chrono::weekday")
         (:field "index_" :uchar)))
      (:function "operator==" ((x (:ref (:const "weekday_indexed"))) (y (:ref (:const "weekday_indexed")))) :bool
        (:clause "[time.cal.wdidx.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "weekday") (mcall y "weekday")) (= (mcall x "index") (mcall y "index")))))
      (:class "weekday_last" (:clause "[time.cal.wdlast]")
        (:public
         (:ctor ((wd (:ref (:const "chrono::weekday")))) (:constexpr t :noexcept t) (:init ("weekday_" wd)) (progn))
         (:method "weekday" () "chrono::weekday" (:constexpr t :const t :noexcept t) (ret (@ "weekday_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (mcall (@ "weekday_") "ok"))))
        (:private
         (:field "weekday_" "chrono::weekday")))
      (:function "operator==" ((x (:ref (:const "weekday_last"))) (y (:ref (:const "weekday_last")))) :bool
        (:clause "[time.cal.wdlast.nonmembers]" :constexpr t :noexcept t)
        (ret (op "==" (mcall x "weekday") (mcall y "weekday"))))
      (:class "month_day" (:clause "[time.cal.md]")
        (:public
         (:ctor ((m (:ref (:const "chrono::month"))) (d (:ref (:const "chrono::day")))) (:constexpr t
                  :noexcept t) (:init ("month_" m) ("day_" d)) (progn))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "day" () "chrono::day" (:constexpr t :const t :noexcept t) (ret (@ "day_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (let ((most 31)
                (m (cast :uint (@ "month_"))))
            (declare (type :uint most m))
            (cond ((= m 2) (setq most 29))
                  ((or (= m 4) (= m 6) (= m 9) (= m 11)) (setq most 30)))
            (ret (and (mcall (@ "month_") "ok") (mcall (@ "day_") "ok") (<= (cast :uint (@ "day_")) most))))))
        (:private
         (:field "month_" "chrono::month")
         (:field "day_" "chrono::day")))
      (:function "operator==" ((x (:ref (:const "month_day"))) (y (:ref (:const "month_day")))) :bool
        (:clause "[time.cal.md.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "month") (mcall y "month")) (op "==" (mcall x "day") (mcall y "day")))))
      (:class "month_day_last" (:clause "[time.cal.mdlast]")
        (:public
         (:ctor ((m (:ref (:const "chrono::month")))) (:constexpr t :noexcept t) (:init ("month_" m)) (progn))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (mcall (@ "month_") "ok"))))
        (:private
         (:field "month_" "chrono::month")))
      (:function "operator==" ((x (:ref (:const "month_day_last"))) (y (:ref (:const "month_day_last")))) :bool
        (:clause "[time.cal.mdlast.nonmembers]" :constexpr t :noexcept t)
        (ret (op "==" (mcall x "month") (mcall y "month"))))
      (:class "month_weekday" (:clause "[time.cal.mwd]")
        (:public
         (:ctor ((m (:ref (:const "chrono::month"))) (wdi (:ref (:const "chrono::weekday_indexed")))) (:constexpr t
                  :noexcept t) (:init ("month_" m) ("weekday_indexed_" wdi)) (progn))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "weekday_indexed" () "chrono::weekday_indexed" (:constexpr t :const t
                  :noexcept t) (ret (@ "weekday_indexed_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (mcall (@ "month_") "ok") (mcall (@ "weekday_indexed_") "ok")))))
        (:private
         (:field "month_" "chrono::month")
         (:field "weekday_indexed_" "chrono::weekday_indexed")))
      (:function "operator==" ((x (:ref (:const "month_weekday"))) (y (:ref (:const "month_weekday")))) :bool
        (:clause "[time.cal.mwd.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "month") (mcall y "month")) (op "==" (mcall x "weekday_indexed") (mcall y
                 "weekday_indexed")))))
      (:class "month_weekday_last" (:clause "[time.cal.mwdlast]")
        (:public
         (:ctor ((m (:ref (:const "chrono::month"))) (wdl (:ref (:const "chrono::weekday_last")))) (:constexpr t
                  :noexcept t) (:init ("month_" m) ("weekday_last_" wdl)) (progn))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "weekday_last" () "chrono::weekday_last" (:constexpr t :const t
                  :noexcept t) (ret (@ "weekday_last_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (mcall (@ "month_") "ok") (mcall (@ "weekday_last_") "ok")))))
        (:private
         (:field "month_" "chrono::month")
         (:field "weekday_last_" "chrono::weekday_last")))
      (:function "operator==" ((x (:ref (:const "month_weekday_last"))) (y (:ref (:const "month_weekday_last"))))
               :bool
        (:clause "[time.cal.mwdlast.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "month") (mcall y "month")) (op "==" (mcall x "weekday_last") (mcall y
                 "weekday_last")))))
      (:class "year_month" (:clause "[time.cal.ym]")
        (:public
         (:ctor ((y (:ref (:const "chrono::year"))) (m (:ref (:const "chrono::month")))) (:constexpr t
                  :noexcept t) (:init ("year_" y) ("month_" m)) (progn))
         (:method "year" () "chrono::year" (:constexpr t :const t :noexcept t) (ret (@ "year_")))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (mcall (@ "year_") "ok") (mcall (@ "month_") "ok")))))
        (:private
         (:field "year_" "chrono::year")
         (:field "month_" "chrono::month")))
      (:function "operator==" ((x (:ref (:const "year_month"))) (y (:ref (:const "year_month")))) :bool
        (:clause "[time.cal.ym.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "year") (mcall y "year")) (op "==" (mcall x "month") (mcall y "month")))))
      (:class "year_month_day" (:clause "[time.cal.ymd]")
        (:public
         (:ctor ((y (:ref (:const "chrono::year"))) (m (:ref (:const "chrono::month"))) (d
                  (:ref (:const "chrono::day")))) (:constexpr t :noexcept t) (:init ("year_" y) ("month_" m)
                  ("day_" d)) (progn))
         (:method "year" () "chrono::year" (:constexpr t :const t :noexcept t) (ret (@ "year_")))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "day" () "chrono::day" (:constexpr t :const t :noexcept t) (ret (@ "day_")))
         (:method "operator+=" ((d (:ref (:const "months")))) (:ref "year_month_day") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "+" (deref this) d))
          (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "months")))) (:ref "year_month_day") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "-" (deref this) d))
          (ret (deref this)))
         (:method "operator+=" ((d (:ref (:const "years")))) (:ref "year_month_day") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "+" (deref this) d))
          (ret (deref this)))
         (:method "operator-=" ((d (:ref (:const "years")))) (:ref "year_month_day") (:constexpr t :noexcept t)
          (op "=" (deref this) (op "-" (deref this) d))
          (ret (deref this)))
         (:ctor ((dp (:ref (:const "sys_days")))) (:constexpr t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
          (ret (and (mcall (@ "year_") "ok") (mcall (@ "month_") "ok") (op ">=" (@ "day_") (make "chrono::day" 1))
                    (op "<=" (@ "day_") (mcall (make "year_month_day_last" (@ "year_")
                                                     (make "month_day_last" (@ "month_"))) "day")))))
         (:method "operator sys_days" () "sys_days" (:constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "operator local_days" () "local_days" (:explicit t :constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open")))
        (:private
         (:field "year_" "chrono::year")
         (:field "month_" "chrono::month")
         (:field "day_" "chrono::day")))
      (:function "operator==" ((x (:ref (:const "year_month_day"))) (y (:ref (:const "year_month_day")))) :bool
        (:clause "[time.cal.ymd.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "year") (mcall y "year")) (op "==" (mcall x "month") (mcall y "month")) (op "=="
                 (mcall x "day") (mcall y "day")))))
      (:class "year_month_day_last" (:clause "[time.cal.ymdlast]")
        (:public
         (:ctor ((y (:ref (:const "chrono::year"))) (mdl (:ref (:const "chrono::month_day_last")))) (:constexpr t
                  :noexcept t)
           (:init ("year_" y) ("mdl_" mdl)) (progn))
         (:method "year" () "chrono::year" (:constexpr t :const t :noexcept t) (ret (@ "year_")))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (mcall (@ "mdl_") "month")))
         (:method "month_day_last" () "chrono::month_day_last" (:constexpr t :const t :noexcept t) (ret (@ "mdl_")))
         (:method "day" () "chrono::day" (:constexpr t :const t :noexcept t)
           (let ((m (cast :uint (mcall this "month"))))
             (declare (type :uint m))
             (cond ((and (= m 2) (mcall (@ "year_") "is_leap")) (ret (make "chrono::day" 29)))
                   ((= m 2) (ret (make "chrono::day" 28)))
                   ((or (= m 4) (= m 6) (= m 9) (= m 11)) (ret (make "chrono::day" 30)))
                   (t (ret (make "chrono::day" 31))))))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t)
           (ret (and (mcall (@ "year_") "ok") (mcall (@ "mdl_") "ok")))))
        (:private
         (:field "year_" "chrono::year")
         (:field "mdl_" "chrono::month_day_last")))
      (:class "year_month_weekday" (:clause "[time.cal.ymwd]")
        (:public
         (:ctor ((y (:ref (:const "chrono::year"))) (m (:ref (:const "chrono::month"))) (wd
                  (:ref (:const "chrono::weekday_indexed")))) (:constexpr t
                  :noexcept t) (:init ("year_" y) ("month_" m) ("weekday_indexed_" wd)) (progn))
         (:method "year" () "chrono::year" (:constexpr t :const t :noexcept t) (ret (@ "year_")))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "weekday_indexed" () "chrono::weekday_indexed" (:constexpr t :const t
                  :noexcept t) (ret (@ "weekday_indexed_")))
         (:method "operator sys_days" () "sys_days" (:constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "operator local_days" () "local_days" (:explicit t :constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t
                  :refused "not drafted: needs the civil calendar")))
        (:private
         (:field "year_" "chrono::year")
         (:field "month_" "chrono::month")
         (:field "weekday_indexed_" "chrono::weekday_indexed")))
      (:function "operator==" ((x (:ref (:const "year_month_weekday"))) (y (:ref (:const "year_month_weekday"))))
               :bool
        (:clause "[time.cal.ymwd.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "year") (mcall y "year")) (op "==" (mcall x "month") (mcall y "month")) (op "=="
                 (mcall x "weekday_indexed") (mcall y "weekday_indexed")))))
      (:class "year_month_weekday_last" (:clause "[time.cal.ymwdlast]")
        (:public
         (:ctor ((y (:ref (:const "chrono::year"))) (m (:ref (:const "chrono::month"))) (wd
                  (:ref (:const "chrono::weekday_last")))) (:constexpr t
                  :noexcept t) (:init ("year_" y) ("month_" m) ("weekday_last_" wd)) (progn))
         (:method "year" () "chrono::year" (:constexpr t :const t :noexcept t) (ret (@ "year_")))
         (:method "month" () "chrono::month" (:constexpr t :const t :noexcept t) (ret (@ "month_")))
         (:method "weekday_last" () "chrono::weekday_last" (:constexpr t :const t
                  :noexcept t) (ret (@ "weekday_last_")))
         (:method "operator sys_days" () "sys_days" (:constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "operator local_days" () "local_days" (:explicit t :constexpr t :const t :noexcept t
                  :refused "not drafted: the calendar arithmetic, which the draft leaves open"))
         (:method "ok" () :bool (:constexpr t :const t :noexcept t
                  :refused "not drafted: needs the civil calendar")))
        (:private
         (:field "year_" "chrono::year")
         (:field "month_" "chrono::month")
         (:field "weekday_last_" "chrono::weekday_last")))
      (:function "operator==" ((x (:ref (:const "year_month_weekday_last"))) (y
               (:ref (:const "year_month_weekday_last")))) :bool
        (:clause "[time.cal.ymwdlast.nonmembers]" :constexpr t :noexcept t)
        (ret (and (op "==" (mcall x "year") (mcall y "year")) (op "==" (mcall x "month") (mcall y "month")) (op "=="
                 (mcall x "weekday_last") (mcall y "weekday_last")))))

      (:class "hh_mm_ss" (:clause "[time.hms]" :template ((:type Duration)))
        (:public
         (:alias "precision" () Duration)
         (:ctor () (:constexpr t :noexcept t) (:init ("(delegate)" (mcall (make Duration) "zero"))) (progn))
         (:ctor ((d Duration)) (:constexpr t :explicit t
                                :refused "not drafted: fractional_width of the period"))
         (:method "is_negative" () :bool (:constexpr t :const t :noexcept t) (ret (@ "neg_")))
         (:method "hours" () "chrono::hours" (:constexpr t :const t :noexcept t) (ret (@ "h_")))
         (:method "minutes" () "chrono::minutes" (:constexpr t :const t :noexcept t) (ret (@ "m_")))
         (:method "seconds" () "chrono::seconds" (:constexpr t :const t :noexcept t) (ret (@ "s_")))
         (:method "subseconds" () "precision" (:constexpr t :const t :noexcept t) (ret (@ "ss_")))
         (:method "operator precision" () "precision" (:constexpr t :explicit t :const t :noexcept t)
           (ret (mcall this "to_duration")))
         (:method "to_duration" () "precision" (:constexpr t :const t :noexcept t)
           (let ((d (op "+" (op "+" (op "+" (@ "h_") (@ "m_")) (@ "s_")) (@ "ss_"))))
             (declare (type :auto d))
             (if (@ "neg_") (ret (op "-" d)) (ret d)))))
        (:private
         (:field "neg_" :bool)
         (:field "h_" "chrono::hours")
         (:field "m_" "chrono::minutes")
         (:field "s_" "chrono::seconds")
         (:field "ss_" "precision")))
      (:function "is_am" ((h (:ref (:const "hours")))) :bool (:clause "[time.12]" :constexpr t :noexcept t)
        (ret (and (>= (mcall h "count") 0) (<= (mcall h "count") 11))))
      (:function "is_pm" ((h (:ref (:const "hours")))) :bool (:clause "[time.12]" :constexpr t :noexcept t)
        (ret (and (>= (mcall h "count") 12) (<= (mcall h "count") 23))))
      (:function "make12" ((h (:ref (:const "hours")))) "hours" (:clause "[time.12]" :constexpr t :noexcept t)
        (let ((n (rem (mcall h "count") 12)))
          (declare (type :llong n))
          (when (= n 0) (setq n 12))
          (ret (make "hours" n))))
      (:function "make24" ((h (:ref (:const "hours"))) (is_pm_ :bool)) "hours"
        (:clause "[time.12]" :constexpr t :noexcept t)
        (let ((n (rem (mcall h "count") 12)))
          (declare (type :llong n))
          (when is_pm_ (setq n (+ n 12)))
          (ret (make "hours" n))))

      (:class "tzdb" (:clause "[time.zone.db.tzdb]" :key :struct :refused "system: the time zone database"))
      (:class "tzdb_list" (:clause "[time.zone.db.list]" :refused "system: the time zone database"))
      (:class "time_zone" (:clause "[time.zone.timezone]" :refused "system: the time zone database"))
      (:class "time_zone_link" (:clause "[time.zone.link]" :refused "system: the time zone database"))
      (:class "leap_second" (:clause "[time.zone.leap]" :refused "system: the time zone database"))
      (:class "sys_info" (:clause "[time.zone.info.sys]" :key :struct :refused "system: the time zone database"))
      (:class "local_info" (:clause "[time.zone.info.local]"
               :key :struct :refused "system: the time zone database"))
      (:class "zoned_time" (:clause "[time.zone.zonedtime]"
                            :template ((:type Duration) (:type TimeZonePtr :default (:ptr "time_zone")))
                            :refused "system: the time zone database"))
      (:function "get_tzdb" () (:ref (:const "tzdb")) (:clause "[time.zone.db.access]"
               :refused "system: the time zone database"))
      (:function "get_tzdb_list" () (:ref "tzdb_list") (:clause "[time.zone.db.access]"
               :refused "system: the time zone database"))
      (:function "current_zone" () (:ptr (:const "time_zone")) (:clause "[time.zone.db.access]"
               :refused "system: the time zone database"))
      (:function "reload_tzdb" () (:ref (:const "tzdb")) (:clause "[time.zone.db.remote]"
               :refused "system: the time zone database"))
      (:function "remote_version" () (:ptr (:const :char)) (:clause "[time.zone.db.remote]"
               :refused "system: the time zone database"))
      (:function "parse" ((fmt (:ptr (:const CharT))) (tp (:ref Parsable))) :auto
        (:clause "[time.parse]" :template ((:type CharT) (:type Parsable))
         :refused "not drafted: the parse conversion specifiers")))

    (:namespace "literals"
      (:namespace "chrono_literals"
        (:function "operator\"\"h" ((v :ullong)) "std::chrono::hours"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::hours" v)))
        (:function "operator\"\"min" ((v :ullong)) "std::chrono::minutes"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::minutes" v)))
        (:function "operator\"\"s" ((v :ullong)) "std::chrono::seconds"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::seconds" v)))
        (:function "operator\"\"ms" ((v :ullong)) "std::chrono::milliseconds"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::milliseconds" v)))
        (:function "operator\"\"us" ((v :ullong)) "std::chrono::microseconds"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::microseconds" v)))
        (:function "operator\"\"ns" ((v :ullong)) "std::chrono::nanoseconds"
          (:clause "[time.duration.literals]" :constexpr t)
          (ret (make "std::chrono::nanoseconds" v)))
        (:function "operator\"\"y" ((v :ullong)) "std::chrono::year" (:clause "[time.cal.year.nonmembers]"
                 :constexpr t :noexcept t)
          (ret (make "std::chrono::year" (cast :int v))))
        (:function "operator\"\"d" ((v :ullong)) "std::chrono::day" (:clause "[time.cal.day.nonmembers]"
                 :constexpr t :noexcept t)
          (ret (make "std::chrono::day" (cast :uint v))))))))
