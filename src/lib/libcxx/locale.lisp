;;;; locale.lisp - <locale>: the facets' public members call their virtuals; the locale object's facet table and
;;;; the conversions of numbers, money and time are not drafted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [localization], [depr.conversions] and [depr.locale.category]: the synopses' classes,
;;;; template parameters, member signatures, access, noexcept and explicit, and the effects of the forwarding members,
;;;; of ctype<char> and of time_get::get and time_put::put. Not checked: the effects of the refused virtuals and the
;;;; named-locale classes' members (declared without members). The values of locale::category and ctype_base::mask are
;;;; the implementation's.

(in-package :libcxx)

(defcxx "locale" (:clause "[localization]" :uses ("locale" "ios" "iosfwd" "streambuf" "utility" "memory"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:needs :class "tm" (:header "ctime" :clause "[ctime.syn]"))
    (:class "locale" (:clause "[locale]")
      (:public
       (:alias "category" () :int)
       (:variable "none" "category" (:static t :constexpr t) 0)
       (:variable "collate" "category" (:static t :constexpr t) 1)
       (:variable "ctype" "category" (:static t :constexpr t) 2)
       (:variable "monetary" "category" (:static t :constexpr t) 4)
       (:variable "numeric" "category" (:static t :constexpr t) 8)
       (:variable "time" "category" (:static t :constexpr t) 16)
       (:variable "messages" "category" (:static t :constexpr t) 32)
       (:variable "all" "category" (:static t :constexpr t)
         (op "|" (op "|" (op "|" "collate" "ctype") (op "|" "monetary" "numeric")) (op "|" "time" "messages")))
       (:class "facet" (:clause "[locale.facet]")
         (:protected
          (:ctor ((refs :size :default 0)) (:explicit t) (:init ("refs_" refs)) (progn))
          (:dtor (:virtual t :defaulted t)))
         (:ctor ((f (:ref (:const "facet")))) (:deleted t))
         (:method "operator=" ((f (:ref (:const "facet")))) :void (:deleted t))
         (:field "refs_" :size))
       (:class "id" (:clause "[locale.id]")
         (:ctor () (:defaulted t))
         (:ctor ((i (:ref (:const "id")))) (:deleted t))
         (:method "operator=" ((i (:ref (:const "id")))) :void (:deleted t)))
       (:ctor () (:noexcept t :refused "not drafted: the locale's facet table, shared between copies"))
       (:ctor ((other (:ref (:const "locale")))) (:noexcept t
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:ctor ((std_name (:ptr (:const :char)))) (:explicit t :refused "system: a named locale"))
       (:ctor ((std_name (:ref (:const "std::string")))) (:explicit t)
         (:init ("(delegate)" (mcall std_name "c_str"))) (progn))
       (:ctor ((other (:ref (:const "locale"))) (std_name (:ptr (:const :char))) (cat "category"))
                (:refused "system: a named locale"))
       (:ctor ((other (:ref (:const "locale"))) (std_name (:ref (:const "std::string"))) (cat "category")) ()
         (:init ("(delegate)" other (mcall std_name "c_str") cat)) (progn))
       (:ctor ((other (:ref (:const "locale"))) (f (:ptr Facet))) (:template ((:type Facet))
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:ctor ((other (:ref (:const "locale"))) (one (:ref (:const "locale"))) (cats "category"))
                (:refused "not drafted: the locale's facet table, shared between copies"))
       (:dtor (:refused "not drafted: the locale's facet table, shared between copies"))
       (:method "operator=" ((other (:ref (:const "locale")))) (:ref (:const "locale")) (:noexcept t
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:method "combine" ((other (:ref (:const "locale")))) "locale" (:template ((:type Facet)) :const t
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:method "name" () "std::string" (:const t
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:method "operator==" ((other (:ref (:const "locale")))) :bool (:const t
                :refused "not drafted: the locale's facet table, shared between copies"))
       (:method "operator()" ((s1 (:ref (:const ("basic_string" charT Traits Allocator))))
                              (s2 (:ref (:const ("basic_string" charT Traits Allocator))))) :bool
         (:template ((:type charT) (:type Traits) (:type Allocator)) :const t)
         (ret (< (mcall (tcall "use_facet" (("std::collate" charT)) (deref this)) "compare" (mcall s1 "data")
                        (p+ (mcall s1 "data") (mcall s1 "size")) (mcall s2 "data") (p+ (mcall s2 "data") (mcall s2
                                 "size")))
                 0)))
       (:method "global" ((loc (:ref (:const "locale")))) "locale" (:static t
                :refused "system: the program's global locale"))
       (:method "classic" () (:ref (:const "locale")) (:static t
                :refused "not drafted: the locale's facet table, shared between copies"))))
    (:function "use_facet" ((loc (:ref (:const "locale")))) (:ref (:const Facet))
      (:clause "[locale.global.templates]" :template ((:type Facet))
               :refused "not drafted: the locale's facet table, shared between copies" :mandates (requires () (:expr (static Facet "id")))))
    (:function "has_facet" ((loc (:ref (:const "locale")))) :bool
      (:clause "[locale.global.templates]" :template ((:type Facet)) :noexcept t
               :refused "not drafted: the locale's facet table, shared between copies"))
    (:function "isspace" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::space" c)))
    (:function "isprint" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::print" c)))
    (:function "iscntrl" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::cntrl" c)))
    (:function "isupper" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::upper" c)))
    (:function "islower" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::lower" c)))
    (:function "isalpha" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::alpha" c)))
    (:function "isdigit" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::digit" c)))
    (:function "ispunct" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::punct" c)))
    (:function "isxdigit" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::xdigit" c)))
    (:function "isalnum" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::alnum" c)))
    (:function "isgraph" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::graph" c)))
    (:function "isblank" ((c charT) (loc (:ref (:const "locale")))) :bool (:clause "[classification]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "is" "ctype_base::blank" c)))
    (:function "toupper" ((c charT) (loc (:ref (:const "locale")))) charT (:clause "[conversions.character]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "toupper" c)))
    (:function "tolower" ((c charT) (loc (:ref (:const "locale")))) charT (:clause "[conversions.character]"
             :template ((:type charT)))
      (ret (mcall (tcall "use_facet" (("std::ctype" charT)) loc) "tolower" c)))
    (:class "ctype_base" (:clause "[category.ctype]")
      (:alias "mask" () :uint)
      (:variable "space" "mask" (:static t :constexpr t) (op "<<" 1 0))
      (:variable "print" "mask" (:static t :constexpr t) (op "<<" 1 1))
      (:variable "cntrl" "mask" (:static t :constexpr t) (op "<<" 1 2))
      (:variable "upper" "mask" (:static t :constexpr t) (op "<<" 1 3))
      (:variable "lower" "mask" (:static t :constexpr t) (op "<<" 1 4))
      (:variable "alpha" "mask" (:static t :constexpr t) (op "<<" 1 5))
      (:variable "digit" "mask" (:static t :constexpr t) (op "<<" 1 6))
      (:variable "punct" "mask" (:static t :constexpr t) (op "<<" 1 7))
      (:variable "xdigit" "mask" (:static t :constexpr t) (op "<<" 1 8))
      (:variable "blank" "mask" (:static t :constexpr t) (op "<<" 1 9))
      (:variable "alnum" "mask" (:static t :constexpr t) (op "|" "alpha" "digit"))
      (:variable "graph" "mask" (:static t :constexpr t) (op "|" "alnum" "punct")))
    (:class "ctype" (:clause "[locale.ctype]" :template ((:type charT))
              :bases ((:public "locale::facet") (:public "ctype_base")))
      (:public
       (:alias "char_type" () charT)
       (:alias "mask" () "ctype_base::mask")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "is" ((m "mask") (c charT)) :bool (:const t) (ret (mcall this "do_is" m c)))
       (:method "is" ((low (:ptr (:const charT))) (high (:ptr (:const charT))) (vec (:ptr "mask")))
                (:ptr (:const charT)) (:const t) (ret (mcall this "do_is" low high vec)))
       (:method "scan_is" ((m "mask") (low (:ptr (:const charT))) (high (:ptr (:const charT))))
                (:ptr (:const charT)) (:const t) (ret (mcall this "do_scan_is" m low high)))
       (:method "scan_not" ((m "mask") (low (:ptr (:const charT))) (high (:ptr (:const charT))))
                (:ptr (:const charT)) (:const t) (ret (mcall this "do_scan_not" m low high)))
       (:method "toupper" ((c charT)) charT (:const t) (ret (mcall this "do_toupper" c)))
       (:method "toupper" ((low (:ptr charT)) (high (:ptr (:const charT)))) (:ptr (:const charT)) (:const t) (ret
                (mcall this "do_toupper" low high)))
       (:method "tolower" ((c charT)) charT (:const t) (ret (mcall this "do_tolower" c)))
       (:method "tolower" ((low (:ptr charT)) (high (:ptr (:const charT)))) (:ptr (:const charT)) (:const t) (ret
                (mcall this "do_tolower" low high)))
       (:method "widen" ((c :char)) charT (:const t) (ret (mcall this "do_widen" c)))
       (:method "widen" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (to (:ptr charT)))
                (:ptr (:const :char)) (:const t) (ret (mcall this "do_widen" low high to)))
       (:method "narrow" ((c charT) (dfault :char)) :char (:const t) (ret (mcall this "do_narrow" c dfault)))
       (:method "narrow" ((low (:ptr (:const charT))) (high (:ptr (:const charT))) (dfault
                :char) (to (:ptr :char))) (:ptr (:const charT)) (:const t) (ret (mcall this
                "do_narrow" low high dfault to)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_is" ((m "mask") (c charT)) :bool (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_is" ((low (:ptr (:const charT))) (high (:ptr (:const charT))) (vec (:ptr "mask")))
                (:ptr (:const charT)) (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_scan_is" ((m "mask") (low (:ptr (:const charT))) (high (:ptr (:const charT))))
                (:ptr (:const charT)) (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_scan_not" ((m "mask") (low (:ptr (:const charT))) (high (:ptr (:const charT))))
                (:ptr (:const charT)) (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_toupper" ((c charT)) charT (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_toupper" ((low (:ptr charT)) (high (:ptr (:const charT)))) (:ptr (:const charT)) (:const t
                :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_tolower" ((c charT)) charT (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_tolower" ((low (:ptr charT)) (high (:ptr (:const charT)))) (:ptr (:const charT)) (:const t
                :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_widen" ((c :char)) charT (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_widen" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (to (:ptr charT)))
                (:ptr (:const :char)) (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_narrow" ((c charT) (dfault :char)) :char (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_narrow" ((low (:ptr (:const charT))) (high (:ptr (:const charT))) (dfault
                :char) (to (:ptr :char))) (:ptr (:const charT)) (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))))
    (:class "ctype_byname" (:clause "[locale.ctype.byname]" :template ((:type charT))
             :bases ((:public ("ctype" charT)))
                            :refused "system: a named locale"))
    (:class "ctype" (:clause "[facet.ctype.special]" :specializes (:char) :bases ((:public "locale::facet")
             (:public "ctype_base")))
      (:public
       (:alias "char_type" () :char)
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:variable "table_size" :size (:static t :constexpr t) (op "+" (cast :size (max-of :uchar)) 1))
       (:ctor ((tab (:ptr (:const "ctype_base::mask")) :default (null-ptr)) (del_ :bool :default nil) (refs
                :size :default 0)) (:explicit t)
         (:init (:base "locale::facet" refs) ("tab_" (if (nullp tab) (mcall this "classic_table") tab))
                  ("del_" (and del_ (not (nullp tab))))) (progn))
       (:method "is" ((m "ctype_base::mask") (c :char)) :bool (:const t)
         (ret (op "!=" (op "&" (deref (p+ (mcall this "table") (to-uc c))) m) 0)))
       (:method "is" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (vec (:ptr "ctype_base::mask")))
                (:ptr (:const :char)) (:const t)
         (let ((i 0))
           (declare (type :ptrdiff i))
           (loop while (< i (p- high low)) do
             (op "=" (deref (p+ vec i)) (deref (p+ (mcall this "table") (to-uc (deref (p+ low i))))))
             (setq i (+ i 1)))
           (ret high)))
       (:method "scan_is" ((m "ctype_base::mask") (low (:ptr (:const :char))) (high
                (:ptr (:const :char)))) (:ptr (:const :char)) (:const t)
         (let ((i 0))
           (declare (type :ptrdiff i))
           (loop while (and (< i (p- high low)) (not (mcall this "is" m (deref (p+ low i))))) do (setq i (+ i 1)))
           (ret (p+ low i))))
       (:method "scan_not" ((m "ctype_base::mask") (low (:ptr (:const :char))) (high
                (:ptr (:const :char)))) (:ptr (:const :char)) (:const t)
         (let ((i 0))
           (declare (type :ptrdiff i))
           (loop while (and (< i (p- high low)) (mcall this "is" m (deref (p+ low i)))) do (setq i (+ i 1)))
           (ret (p+ low i))))
       (:method "toupper" ((c :char)) :char (:const t) (ret (mcall this "do_toupper" c)))
       (:method "toupper" ((low (:ptr :char)) (high (:ptr (:const :char)))) (:ptr (:const :char)) (:const t) (ret
                (mcall this "do_toupper" low high)))
       (:method "tolower" ((c :char)) :char (:const t) (ret (mcall this "do_tolower" c)))
       (:method "tolower" ((low (:ptr :char)) (high (:ptr (:const :char)))) (:ptr (:const :char)) (:const t) (ret
                (mcall this "do_tolower" low high)))
       (:method "widen" ((c :char)) :char (:const t) (ret (mcall this "do_widen" c)))
       (:method "widen" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (to
                (:ptr :char))) (:ptr (:const :char)) (:const t) (ret (mcall this "do_widen" low high to)))
       (:method "narrow" ((c :char) (dfault :char)) :char (:const t) (ret (mcall this "do_narrow" c dfault)))
       (:method "narrow" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (dfault
                :char) (to (:ptr :char))) (:ptr (:const :char)) (:const t) (ret (mcall this
                "do_narrow" low high dfault to)))
       (:method "table" () (:ptr (:const "ctype_base::mask")) (:const t :noexcept t) (ret (@ "tab_")))
       (:method "classic_table" () (:ptr (:const "ctype_base::mask")) (:static t :noexcept t
                :refused "not drafted: the C locale's table over the target's character set")))
      (:protected
       (:dtor (:virtual t :override t) (when (and (@ "del_") (not (nullp (@ "tab_")))) (deallocate (@ "tab_"))))
       (:method "do_toupper" ((c :char)) :char (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_toupper" ((low (:ptr :char)) (high (:ptr (:const :char)))) (:ptr (:const :char)) (:const t
                :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_tolower" ((c :char)) :char (:const t :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       (:method "do_tolower" ((low (:ptr :char)) (high (:ptr (:const :char)))) (:ptr (:const :char)) (:const t
                :virtual t
                :refused "not drafted: the classification of the C locale over the target's character set"))
       ;; char widens and narrows to itself
       (:method "do_widen" ((c :char)) :char (:const t :virtual t) (ret c))
       (:method "do_widen" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (to
                (:ptr :char))) (:ptr (:const :char)) (:const t :virtual t)
         (lc-memcpy to low (p- high low))
         (ret high))
       (:method "do_narrow" ((c :char) (dfault :char)) :char (:const t :virtual t) (ret c))
       (:method "do_narrow" ((low (:ptr (:const :char))) (high (:ptr (:const :char))) (dfault
                :char) (to (:ptr :char))) (:ptr (:const :char)) (:const t :virtual t)
         (lc-memcpy to low (p- high low))
         (ret high)))
      (:private
       (:field "tab_" (:ptr (:const "ctype_base::mask")))
       (:field "del_" :bool)))
    (:class "codecvt_base" (:clause "[locale.codecvt]")
      (:enum "result" () "ok" "partial" "error" "noconv"))
    (:class "codecvt" (:clause "[locale.codecvt]" :template ((:type internT) (:type externT) (:type stateT))
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () internT)
       (:alias "extern_type" () externT)
       (:alias "state_type" () stateT)
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref stateT)) (from (:ptr (:const internT))) (from_end (:ptr (:const internT)))
                (from_next (:ref (:ptr (:const internT)))) (to (:ptr externT)) (to_end (:ptr externT)) (to_next
                (:ref (:ptr externT)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref stateT)) (from (:ptr (:const externT))) (from_end (:ptr (:const externT)))
                (from_next (:ref (:ptr (:const externT)))) (to (:ptr internT)) (to_end (:ptr internT)) (to_next
                (:ref (:ptr internT)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref stateT)) (to (:ptr externT)) (to_end (:ptr externT)) (to_next
                (:ref (:ptr externT)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref stateT)) (from (:ptr (:const externT))) (end (:ptr (:const externT))) (most
                :size)) :int (:const t) (ret (mcall this "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref stateT)) (from (:ptr (:const internT))) (from_end (:ptr (:const internT)))
                (from_next (:ref (:ptr (:const internT)))) (to (:ptr externT)) (to_end (:ptr externT)) (to_next
                (:ref (:ptr externT)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref stateT)) (from (:ptr (:const externT))) (from_end (:ptr (:const externT)))
                (from_next (:ref (:ptr (:const externT)))) (to (:ptr internT)) (to_end (:ptr internT)) (to_next
                (:ref (:ptr internT)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref stateT)) (to (:ptr externT)) (to_end (:ptr externT)) (to_next
                (:ref (:ptr externT)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref stateT)) (from (:ptr (:const externT))) (end (:ptr (:const externT)))
                (most :size)) :int (:const t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:class "codecvt" (:clause "[locale.codecvt]" :specializes (:char :char "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :char)
       (:alias "extern_type" () :char)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end (:ptr (:const :char))) (most
                :size)) :int (:const t) (ret (mcall this "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t
                :virtual t) (op "=" from_next from) (op "=" to_next to) (ret "codecvt_base::result::noconv"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t
                :virtual t) (op "=" from_next from) (op "=" to_next to) (ret "codecvt_base::result::noconv"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t
                :virtual t) (op "=" to_next to) (ret "codecvt_base::result::noconv"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t) (ret 1))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t) (ret t))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t :virtual t) (let ((n (p- end from))) (declare
                (type :ptrdiff n)) (if (< (cast :size n) most) (ret (cast :int n)) (ret (cast :int most)))))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t) (ret 1))))
    (:class "codecvt" (:clause "[locale.codecvt]" :specializes (:char16 :char8 "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :char16)
       (:alias "extern_type" () :char8)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char16))) (from_end
                (:ptr (:const :char16))) (from_next (:ref (:ptr (:const :char16)))) (to (:ptr :char8)) (to_end
                (:ptr :char8)) (to_next (:ref (:ptr :char8)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (from_end
                (:ptr (:const :char8))) (from_next (:ref (:ptr (:const :char8)))) (to (:ptr :char16)) (to_end
                (:ptr :char16)) (to_next (:ref (:ptr :char16)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char8)) (to_end (:ptr :char8)) (to_next
                (:ref (:ptr :char8)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (end
                (:ptr (:const :char8))) (most :size)) :int (:const t) (ret (mcall this
                "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char16))) (from_end
                (:ptr (:const :char16))) (from_next (:ref (:ptr (:const :char16)))) (to (:ptr :char8)) (to_end
                (:ptr :char8)) (to_next (:ref (:ptr :char8)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (from_end
                (:ptr (:const :char8))) (from_next (:ref (:ptr (:const :char8)))) (to (:ptr :char16)) (to_end
                (:ptr :char16)) (to_next (:ref (:ptr :char16)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char8)) (to_end (:ptr :char8)) (to_next
                (:ref (:ptr :char8)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (end
                (:ptr (:const :char8))) (most :size)) :int (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:class "codecvt" (:clause "[locale.codecvt]" :specializes (:char32 :char8 "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :char32)
       (:alias "extern_type" () :char8)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char32))) (from_end
                (:ptr (:const :char32))) (from_next (:ref (:ptr (:const :char32)))) (to (:ptr :char8)) (to_end
                (:ptr :char8)) (to_next (:ref (:ptr :char8)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (from_end
                (:ptr (:const :char8))) (from_next (:ref (:ptr (:const :char8)))) (to (:ptr :char32)) (to_end
                (:ptr :char32)) (to_next (:ref (:ptr :char32)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char8)) (to_end (:ptr :char8)) (to_next
                (:ref (:ptr :char8)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (end
                (:ptr (:const :char8))) (most :size)) :int (:const t) (ret (mcall this
                "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char32))) (from_end
                (:ptr (:const :char32))) (from_next (:ref (:ptr (:const :char32)))) (to (:ptr :char8)) (to_end
                (:ptr :char8)) (to_next (:ref (:ptr :char8)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (from_end
                (:ptr (:const :char8))) (from_next (:ref (:ptr (:const :char8)))) (to (:ptr :char32)) (to_end
                (:ptr :char32)) (to_next (:ref (:ptr :char32)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char8)) (to_end (:ptr :char8)) (to_next
                (:ref (:ptr :char8)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char8))) (end
                (:ptr (:const :char8))) (most :size)) :int (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:class "codecvt" (:clause "[locale.codecvt]" :specializes (:wchar :char "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :wchar)
       (:alias "extern_type" () :char)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :wchar))) (from_end
                (:ptr (:const :wchar))) (from_next (:ref (:ptr (:const :wchar)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :wchar)) (to_end
                (:ptr :wchar)) (to_next (:ref (:ptr :wchar)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end (:ptr (:const :char))) (most
                :size)) :int (:const t) (ret (mcall this "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :wchar))) (from_end
                (:ptr (:const :wchar))) (from_next (:ref (:ptr (:const :wchar)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :wchar)) (to_end
                (:ptr :wchar)) (to_next (:ref (:ptr :wchar)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:class "codecvt" (:clause "[depr.locale.category]" :specializes (:char16 :char "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :char16)
       (:alias "extern_type" () :char)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char16))) (from_end
                (:ptr (:const :char16))) (from_next (:ref (:ptr (:const :char16)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char16)) (to_end
                (:ptr :char16)) (to_next (:ref (:ptr :char16)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t) (ret (mcall this
                "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char16))) (from_end
                (:ptr (:const :char16))) (from_next (:ref (:ptr (:const :char16)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char16)) (to_end
                (:ptr :char16)) (to_next (:ref (:ptr :char16)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:class "codecvt" (:clause "[depr.locale.category]" :specializes (:char32 :char "mbstate_t")
              :bases ((:public "locale::facet") (:public "codecvt_base")))
      (:public
       (:alias "intern_type" () :char32)
       (:alias "extern_type" () :char)
       (:alias "state_type" () "mbstate_t")
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char32))) (from_end
                (:ptr (:const :char32))) (from_next (:ref (:ptr (:const :char32)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_out" state from from_end from_next to to_end to_next)))
       (:method "in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char32)) (to_end
                (:ptr :char32)) (to_next (:ref (:ptr :char32)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_in" state from from_end from_next to to_end to_next)))
       (:method "unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t) (ret (mcall this
                "do_unshift" state to to_end to_next)))
       (:method "encoding" () :int (:const t :noexcept t) (ret (mcall this "do_encoding")))
       (:method "always_noconv" () :bool (:const t :noexcept t) (ret (mcall this "do_always_noconv")))
       (:method "length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t) (ret (mcall this
                "do_length" state from end most)))
       (:method "max_length" () :int (:const t :noexcept t) (ret (mcall this "do_max_length")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_out" ((state (:ref "mbstate_t")) (from (:ptr (:const :char32))) (from_end
                (:ptr (:const :char32))) (from_next (:ref (:ptr (:const :char32)))) (to (:ptr :char)) (to_end
                (:ptr :char)) (to_next (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_in" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (from_end
                (:ptr (:const :char))) (from_next (:ref (:ptr (:const :char)))) (to (:ptr :char32)) (to_end
                (:ptr :char32)) (to_next (:ref (:ptr :char32)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_unshift" ((state (:ref "mbstate_t")) (to (:ptr :char)) (to_end (:ptr :char)) (to_next
                (:ref (:ptr :char)))) "codecvt_base::result" (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_encoding" () :int (:const t :noexcept t :virtual t :refused "not drafted: the encoding conversion"))
       (:method "do_always_noconv" () :bool (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))
       (:method "do_length" ((state (:ref "mbstate_t")) (from (:ptr (:const :char))) (end
                (:ptr (:const :char))) (most :size)) :int (:const t :virtual t
                :refused "not drafted: the encoding conversion"))
       (:method "do_max_length" () :int (:const t :noexcept t :virtual t :refused
           "not drafted: the encoding conversion"))))
    (:needs :class "mbstate_t" (:header "cwchar" :clause "[cwchar.syn]"))
    (:class "codecvt_byname" (:clause "[locale.codecvt.byname]" :template ((:type internT) (:type externT)
             (:type stateT))
                              :bases ((:public ("codecvt" internT externT stateT)))
                                       :refused "system: a named locale"))
    (:class "num_get" (:clause "[locale.num.get]" :template ((:type charT) (:type InputIterator
             :default ("istreambuf_iterator" charT)))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () InputIterator)
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :bool))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :long))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :llong))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :ushort))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :uint))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :ulong))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :ullong))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :float))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :double))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref :ldouble))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
       (:method "get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate")) (v
                (:ref (:ptr :void)))) "iter_type" (:const t) (ret (mcall this "do_get" in end io err v)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :bool))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :long))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :llong))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :ushort))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :uint))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :ulong))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :ullong))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :float))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :double))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref :ldouble))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))
       (:method "do_get" ((in "iter_type") (end "iter_type") (io (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (v (:ref (:ptr :void)))) "iter_type" (:const t :virtual t
                :refused "not drafted: the conversion of the characters to a number"))))
    (:class "num_put" (:clause "[locale.nm.put]" :template ((:type charT) (:type OutputIterator
             :default ("ostreambuf_iterator" charT)))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () OutputIterator)
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :bool)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :long)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :llong)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :ulong)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :ullong)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :double)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v
                :ldouble)) "iter_type" (:const t) (ret (mcall this "do_put" s io fill v)))
       (:method "put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v (:ptr (:const :void)))) "iter_type"
                (:const t) (ret (mcall this "do_put" s io fill v)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :bool)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :long)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :llong)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :ulong)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :ullong)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :double)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v :ldouble)) "iter_type" (:const t
                :virtual t :refused "not drafted: the conversion of a number to characters"))
       (:method "do_put" ((s "iter_type") (io (:ref "ios_base")) (fill charT) (v (:ptr (:const :void)))) "iter_type"
                (:const t :virtual t :refused "not drafted: the conversion of a number to characters"))))
    (:needs :class "istreambuf_iterator" (:header "iterator" :clause "[istreambuf.iterator]"))
    (:needs :class "ostreambuf_iterator" (:header "iterator" :clause "[ostreambuf.iterator]"))
    (:class "numpunct" (:clause "[locale.numpunct]" :template ((:type charT))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "string_type" () ("basic_string" charT))
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "decimal_point" () charT (:const t) (ret (mcall this "do_decimal_point")))
       (:method "thousands_sep" () charT (:const t) (ret (mcall this "do_thousands_sep")))
       (:method "grouping" () "std::string" (:const t) (ret (mcall this "do_grouping")))
       (:method "truename" () ("basic_string" charT) (:const t) (ret (mcall this "do_truename")))
       (:method "falsename" () ("basic_string" charT) (:const t) (ret (mcall this "do_falsename")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_decimal_point" () charT (:const t :virtual t) (ret (cast charT (deref (text ".")))))
       (:method "do_thousands_sep" () charT (:const t :virtual t) (ret (cast charT (deref (text ",")))))
       (:method "do_grouping" () "std::string" (:const t :virtual t) (ret (make "std::string")))
       (:method "do_truename" () ("basic_string" charT) (:const t :virtual t
                :refused "not drafted: a basic_string from a literal of charT"))
       (:method "do_falsename" () ("basic_string" charT) (:const t :virtual t
                :refused "not drafted: a basic_string from a literal of charT"))))
    (:class "collate" (:clause "[locale.collate]" :template ((:type charT))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "string_type" () ("basic_string" charT))
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "compare" ((low1 (:ptr (:const charT))) (high1 (:ptr (:const charT))) (low2 (:ptr (:const charT)))
                (high2 (:ptr (:const charT)))) :int (:const t) (ret (mcall this
                "do_compare" low1 high1 low2 high2)))
       (:method "transform" ((low (:ptr (:const charT))) (high (:ptr (:const charT)))) ("basic_string" charT)
                (:const t) (ret (mcall this "do_transform" low high)))
       (:method "hash" ((low (:ptr (:const charT))) (high (:ptr (:const charT))))
                :long (:const t) (ret (mcall this "do_hash" low high)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_compare" ((low1 (:ptr (:const charT))) (high1 (:ptr (:const charT))) (low2
                (:ptr (:const charT))) (high2 (:ptr (:const charT)))) :int (:const t :virtual t) 
         (let ((i 0) (n (p- high1 low1)) (k (p- high2 low2)))
           (declare (type :ptrdiff i n k))
           (loop while (and (< i n) (< i k)) do
             (when (op "<" (deref (p+ low1 i)) (deref (p+ low2 i))) (ret (- 0 1)))
             (when (op "<" (deref (p+ low2 i)) (deref (p+ low1 i))) (ret 1))
             (setq i (+ i 1)))
           (cond ((< n k) (ret (- 0 1))) ((> n k) (ret 1)) (t (ret 0)))))
       (:method "do_transform" ((low (:ptr (:const charT))) (high (:ptr (:const charT)))) ("basic_string" charT)
                (:const t :virtual t) (ret (make ("basic_string" charT) low high)))
       (:method "do_hash" ((low (:ptr (:const charT))) (high (:ptr (:const charT)))) :long (:const t :virtual t
                :refused "not drafted: the hash"))))
    (:class "time_base" (:clause "[locale.time.get]")
      (:enum "dateorder" () "no_order" "dmy" "mdy" "ymd" "ydm"))
    (:class "time_get" (:clause "[locale.time.get]" :template ((:type charT) (:type InputIterator
             :default ("istreambuf_iterator" charT)))
              :bases ((:public "locale::facet") (:public "time_base")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () InputIterator)
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "date_order" () "time_base::dateorder" (:const t) (ret (mcall this "do_date_order")))
       (:method "get_time" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (tmb (:ptr "tm"))) "iter_type" (:const t) (ret (mcall this "do_get_time" s end f err tmb)))
       (:method "get_date" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (tmb (:ptr "tm"))) "iter_type" (:const t) (ret (mcall this "do_get_date" s end f err tmb)))
       (:method "get_weekday" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t) (ret (mcall this
                "do_get_weekday" s end f err tmb)))
       (:method "get_monthname" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t) (ret (mcall this
                "do_get_monthname" s end f err tmb)))
       (:method "get_year" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate"))
                (tmb (:ptr "tm"))) "iter_type" (:const t) (ret (mcall this "do_get_year" s end f err tmb)))
       (:method "get" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate")) (tm_
           (:ptr "tm")) (format :char) (modifier :char :default 0)) "iter_type" (:const t)
         (ret (mcall this "do_get" s end f err tm_ format modifier)))
       (:method "get" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate")) (tm_
           (:ptr "tm")) (fmt (:ptr (:const "char_type"))) (fmtend (:ptr (:const "char_type")))) "iter_type"
                (:const t)
         (op "=" err "ios_base::goodbit")
         (loop while (and (not (p= fmt fmtend)) (op "==" err "ios_base::goodbit")) do
           (cond ((op "==" s end) (op "=" err (op "|" "ios_base::eofbit" "ios_base::failbit")))
                 ((= (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "narrow" (deref fmt) 0)
                     (character "%" :char))
                  (let ((at (p+ fmt 1)) (mod_ 0))
                    (declare (type (:ptr (:const "char_type")) at) (type :char mod_))
                    (when (not (p= at fmtend))
                      (let ((c (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "narrow" (deref
                          at) 0)))
                        (declare (type :char c))
                        (when (or (= c (character "E" :char)) (= c (character "O" :char)))
                          (setq mod_ c)
                          (setq at (p+ at 1)))))
                    (if (p= at fmtend)
                        (op "=" err "ios_base::failbit")
                        (progn
                          (setq s (mcall this "do_get" s end f err tm_ (mcall (tcall "use_facet" (("std::ctype"
                              charT)) (mcall f "getloc")) "narrow" (deref at) 0) mod_))
                          (when (op "==" err "ios_base::goodbit") (setq fmt (p+ at 1)))))))
                 (("std::isspace" (deref fmt) (mcall f "getloc"))
                  (loop while (and (not (p= fmt fmtend)) ("std::isspace" (deref fmt) (mcall f "getloc"))) do
                    (setq fmt (p+ fmt 1)))
                  (loop while (and (op "!=" s end) ("std::isspace" (op "*" s) (mcall f "getloc"))) do (op "++" s)))
                 ((op "==" (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "toupper" (op "*"
                     s)) (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "toupper" (deref fmt)))
                  (setq fmt (p+ fmt 1))
                  (op "++" s))
                 (t (op "=" err "ios_base::failbit"))))
         (ret s))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_date_order" () "time_base::dateorder" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get_time" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get_date" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get_weekday" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get_monthname" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get_year" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (tmb (:ptr "tm"))) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))
       (:method "do_get" ((s "iter_type") (end "iter_type") (f (:ref "ios_base")) (err (:ref "ios_base::iostate"))
           (tm_ (:ptr "tm")) (format :char) (modifier :char)) "iter_type" (:const t :virtual t
                :refused "not drafted: the parsing of a date or a time"))))
    (:class "time_put" (:clause "[locale.time.put]" :template ((:type charT) (:type OutputIterator
             :default ("ostreambuf_iterator" charT)))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () OutputIterator)
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "put" ((s "iter_type") (f (:ref "ios_base")) (fill charT) (tmb (:ptr (:const "tm"))) (format
                :char) (modifier :char :default 0)) "iter_type" (:const t) (ret (mcall this
                "do_put" s f fill tmb format modifier)))
       (:method "put" ((s "iter_type") (f (:ref "ios_base")) (fill charT) (tmb (:ptr (:const "tm")))
                       (pattern (:ptr (:const charT))) (pat_end (:ptr (:const charT)))) "iter_type" (:const t)
         (loop while (not (p= pattern pat_end)) do
           (if (and (= (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "narrow"
                              (deref pattern) 0)
                       (character "%" :char))
                    (not (p= (p+ pattern 1) pat_end)))
               (let ((spec (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "narrow"
                                  (deref (p+ pattern 1)) 0))
                     (mod_ 0))
                 (declare (type :char spec mod_))
                 (when (and (or (= spec (character "E" :char)) (= spec (character "O" :char)))
                            (not (p= (p+ pattern 2) pat_end)))
                   (setq mod_ spec)
                   (setq spec (mcall (tcall "use_facet" (("std::ctype" charT)) (mcall f "getloc")) "narrow"
                                     (deref (p+ pattern 2)) 0))
                   (setq pattern (p+ pattern 1)))
                 (setq s (mcall this "do_put" s f fill tmb spec mod_))
                 (setq pattern (p+ pattern 2)))
               (progn (op "=" (op "*" s) (deref pattern))
                      (op "++" s)
                      (setq pattern (p+ pattern 1)))))
         (ret s))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_put" ((s "iter_type") (f (:ref "ios_base")) (fill charT) (tmb (:ptr (:const "tm"))) (format
                :char) (modifier :char)) "iter_type" (:const t :virtual t
                :refused "not drafted: the text of a date or a time"))))
    (:class "money_base" (:clause "[locale.moneypunct]")
      (:enum "part" () "none" "space" "symbol" "sign" "value")
      (:class "pattern" (:clause "[locale.moneypunct]" :key :struct)
        (:field "field" (:array :char 4))))
    (:class "moneypunct" (:clause "[locale.moneypunct]" :template ((:type charT) (:value International
             :bool :default nil))
              :bases ((:public "locale::facet") (:public "money_base")))
      (:public
       (:alias "char_type" () charT)
       (:alias "string_type" () ("basic_string" charT))
       (:variable "intl" :bool (:static t :constexpr t) International)
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "decimal_point" () charT (:const t) (ret (mcall this "do_decimal_point")))
       (:method "thousands_sep" () charT (:const t) (ret (mcall this "do_thousands_sep")))
       (:method "grouping" () "std::string" (:const t) (ret (mcall this "do_grouping")))
       (:method "curr_symbol" () ("basic_string" charT) (:const t) (ret (mcall this "do_curr_symbol")))
       (:method "positive_sign" () ("basic_string" charT) (:const t) (ret (mcall this "do_positive_sign")))
       (:method "negative_sign" () ("basic_string" charT) (:const t) (ret (mcall this "do_negative_sign")))
       (:method "frac_digits" () :int (:const t) (ret (mcall this "do_frac_digits")))
       (:method "pos_format" () "money_base::pattern" (:const t) (ret (mcall this "do_pos_format")))
       (:method "neg_format" () "money_base::pattern" (:const t) (ret (mcall this "do_neg_format")))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_decimal_point" () charT (:const t :virtual t :refused "system: the locale's money format"))
       (:method "do_thousands_sep" () charT (:const t :virtual t :refused "system: the locale's money format"))
       (:method "do_grouping" () "std::string" (:const t :virtual t :refused "system: the locale's money format"))
       (:method "do_curr_symbol" () ("basic_string" charT) (:const t :virtual t
                :refused "system: the locale's money format"))
       (:method "do_positive_sign" () ("basic_string" charT) (:const t :virtual t
                :refused "system: the locale's money format"))
       (:method "do_negative_sign" () ("basic_string" charT) (:const t :virtual t
                :refused "system: the locale's money format"))
       (:method "do_frac_digits" () :int (:const t :virtual t :refused "system: the locale's money format"))
       (:method "do_pos_format" () "money_base::pattern" (:const t :virtual t
                :refused "system: the locale's money format"))
       (:method "do_neg_format" () "money_base::pattern" (:const t :virtual t
                :refused "system: the locale's money format"))))
    (:class "money_get" (:clause "[locale.money.get]" :template ((:type charT) (:type InputIterator
             :default ("istreambuf_iterator" charT)))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () InputIterator)
       (:alias "string_type" () ("basic_string" charT))
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "get" ((s "iter_type") (end "iter_type") (intl :bool) (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (units (:ref :ldouble))) "iter_type" (:const t) (ret (mcall this
                "do_get" s end intl f err units)))
       (:method "get" ((s "iter_type") (end "iter_type") (intl :bool) (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (digits (:ref ("basic_string" charT)))) "iter_type" (:const t) (ret
                (mcall this "do_get" s end intl f err digits)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_get" ((s "iter_type") (end "iter_type") (intl :bool) (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (units (:ref :ldouble))) "iter_type" (:const t :virtual t
                :refused "not drafted: the money format"))
       (:method "do_get" ((s "iter_type") (end "iter_type") (intl :bool) (f (:ref "ios_base")) (err
                (:ref "ios_base::iostate")) (digits (:ref ("basic_string" charT)))) "iter_type" (:const t :virtual t
                :refused "not drafted: the money format"))))
    (:class "money_put" (:clause "[locale.money.put]" :template ((:type charT) (:type OutputIterator
             :default ("ostreambuf_iterator" charT)))
              :bases ((:public "locale::facet")))
      (:public
       (:alias "char_type" () charT)
       (:alias "iter_type" () OutputIterator)
       (:alias "string_type" () ("basic_string" charT))
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "put" ((s "iter_type") (intl :bool) (f (:ref "ios_base")) (fill charT) (units
                :ldouble)) "iter_type" (:const t) (ret (mcall this "do_put" s intl f fill units)))
       (:method "put" ((s "iter_type") (intl :bool) (f (:ref "ios_base")) (fill charT) (digits
                (:ref (:const ("basic_string" charT))))) "iter_type" (:const t) (ret (mcall this
                "do_put" s intl f fill digits)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_put" ((s "iter_type") (intl :bool) (f (:ref "ios_base")) (fill charT) (units
                :ldouble)) "iter_type" (:const t :virtual t :refused "not drafted: the money format"))
       (:method "do_put" ((s "iter_type") (intl :bool) (f (:ref "ios_base")) (fill charT) (digits
                (:ref (:const ("basic_string" charT))))) "iter_type" (:const t :virtual t
                :refused "not drafted: the money format"))))
    (:class "messages_base" (:clause "[locale.messages]")
      (:alias "catalog" () :int))
    (:class "messages" (:clause "[locale.messages]" :template ((:type charT))
              :bases ((:public "locale::facet") (:public "messages_base")))
      (:public
       (:alias "char_type" () charT)
       (:alias "string_type" () ("basic_string" charT))
       (:ctor ((refs :size :default 0)) (:explicit t) (:init (:base "locale::facet" refs)) (progn))
       (:variable "id" "locale::id" (:static t) (make "locale::id"))
       (:method "open" ((fn (:ref (:const ("basic_string" :char)))) (loc (:ref (:const "locale"))))
                "messages_base::catalog" (:const t) (ret (mcall this "do_open" fn loc)))
       (:method "get" ((c "messages_base::catalog") (set_ :int) (msgid
                :int) (dfault (:ref (:const ("basic_string" charT))))) ("basic_string" charT) (:const t) (ret
                (mcall this "do_get" c set_ msgid dfault)))
       (:method "close" ((c "messages_base::catalog")) :void (:const t) (ret (mcall this "do_close" c)))
)
      (:protected
       (:dtor (:virtual t :override t :defaulted t))
       (:method "do_open" ((fn (:ref (:const ("basic_string" :char)))) (loc (:ref (:const "locale"))))
                "messages_base::catalog" (:const t :virtual t :refused "system: a message catalogue"))
       (:method "do_get" ((c "messages_base::catalog") (set_ :int) (msgid
                :int) (dfault (:ref (:const ("basic_string" charT))))) ("basic_string" charT) (:const t :virtual t
                :refused "system: a message catalogue"))
       (:method "do_close" ((c "messages_base::catalog")) :void (:const t :virtual t
                :refused "system: a message catalogue"))))
    (:class "collate_byname" (:clause "[locale.collate.byname]" :template ((:type charT))
             :bases ((:public ("collate" charT)))
             :refused "system: a named locale"))
    (:class "numpunct_byname" (:clause "[locale.numpunct.byname]" :template ((:type charT))
             :bases ((:public ("numpunct" charT)))
             :refused "system: a named locale"))
    (:class "messages_byname" (:clause "[locale.messages.byname]" :template ((:type charT))
             :bases ((:public ("messages" charT)))
             :refused "system: a named locale"))
    (:class "moneypunct_byname" (:clause "[locale.moneypunct.byname]" :template ((:type charT) (:value Intl :bool
        :default nil))
             :bases ((:public ("moneypunct" charT Intl)))
             :refused "system: a named locale"))
    (:class "time_get_byname" (:clause "[locale.time.get.byname]" :template ((:type charT) (:type InputIterator
        :default ("istreambuf_iterator" charT)))
             :bases ((:public ("time_get" charT InputIterator)))
             :refused "system: a named locale"))
    (:class "time_put_byname" (:clause "[locale.time.put.byname]" :template ((:type charT) (:type OutputIterator
        :default ("ostreambuf_iterator" charT)))
             :bases ((:public ("time_put" charT OutputIterator)))
             :refused "system: a named locale"))
    (:needs :class "char_traits" (:header "string" :arity 1 :clause "[char.traits]"))
    (:needs :class "allocator" (:header "memory" :arity 1 :clause "[default.allocator]"))
    (:class "wstring_convert" (:clause "[depr.conversions.string]"
             :template ((:type Codecvt) (:type Elem :default :wchar) (:type WideAlloc :default ("allocator" Elem))
                        (:type ByteAlloc :default ("allocator" :char)))
             :refused "not drafted: the deprecated conversion adaptors"))
    (:class "wbuffer_convert" (:clause "[depr.conversions.buffer]"
             :template ((:type Codecvt) (:type Elem :default :wchar) (:type Tr :default ("char_traits" Elem)))
             :bases ((:public ("basic_streambuf" Elem Tr)))
             :refused "not drafted: the deprecated conversion adaptors"))))
