;;;; regex.lisp - <regex>: the results' observers and the iterators' shape; compiling and matching an expression
;;;; are not drafted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "regex" (:clause "[re]" :uses ("regex" "locale" "iosfwd" "utility" "memory" "stdexcept" "initializer_list"
                                        "vector"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:needs :class "basic_string_view" (:header "string_view" :clause "[string.view]"))
    (:needs :class "runtime_error" (:header "stdexcept" :clause "[runtime.error]"))
    (:namespace "regex_constants"
      (:alias "syntax_option_type" (:clause "[re.synopt]") :uint)
      (:alias "match_flag_type" (:clause "[re.matchflag]") :uint)
      (:variable "icase" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 0))
      (:variable "nosubs" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 1))
      (:variable "optimize" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 2))
      (:variable "collate" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 3))
      (:variable "ECMAScript" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 4))
      (:variable "basic" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 5))
      (:variable "extended" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 6))
      (:variable "awk" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 7))
      (:variable "grep" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 8))
      (:variable "egrep" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 9))
      (:variable "multiline" "syntax_option_type" (:clause "[re.synopt]" :inline t :constexpr t) (op "<<" 1 10))
      (:variable "match_default" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) 0)
      (:variable "match_not_bol" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 0))
      (:variable "match_not_eol" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 1))
      (:variable "match_not_bow" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 2))
      (:variable "match_not_eow" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 3))
      (:variable "match_any" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 4))
      (:variable "match_not_null" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 5))
      (:variable "match_continuous" "match_flag_type" (:clause "[re.matchflag]" :inline t
               :constexpr t) (op "<<" 1 6))
      (:variable "match_prev_avail" "match_flag_type" (:clause "[re.matchflag]" :inline t
               :constexpr t) (op "<<" 1 7))
      (:variable "format_sed" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 8))
      (:variable "format_no_copy" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) (op "<<" 1 9))
      (:variable "format_first_only" "match_flag_type" (:clause "[re.matchflag]" :inline t
               :constexpr t) (op "<<" 1 10))
      (:variable "format_default" "match_flag_type" (:clause "[re.matchflag]" :inline t :constexpr t) 0)
      (:enum "error_type" (:clause "[re.err]") "error_collate" "error_ctype" "error_escape" "error_backref"
        "error_brack" "error_paren" "error_brace" "error_badbrace" "error_range" "error_space" "error_badrepeat"
        "error_complexity" "error_stack"))
    (:class "regex_error" (:clause "[re.badexp]" :bases ((:public "runtime_error")))
      (:public
       (:ctor ((ecode "regex_constants::error_type")) (:explicit t)
         (:init (:base "runtime_error" (text "regex error")) ("code_" ecode)) (progn))
       (:method "code" () "regex_constants::error_type" (:const t) (ret (@ "code_"))))
      (:private
       (:field "code_" "regex_constants::error_type")))
    (:class "regex_traits" (:clause "[re.traits]" :template ((:type charT)) :key :struct)
      (:public
       (:alias "char_type" () charT)
       (:alias "string_type" () ("basic_string" charT))
       (:alias "locale_type" () "locale")
       (:alias "char_class_type" () :uint)
       (:ctor () () (progn))
       (:method "length" ((p (:ptr (:const charT)))) :size (:static t
                :refused "not drafted: char_traits::length of a dependent type"))
       (:method "translate" ((c charT)) charT (:const t) (ret c))
       (:method "translate_nocase" ((c charT)) charT (:const t) (ret (mcall (tcall "use_facet" (("ctype" charT)) (@
                "loc_")) "tolower" c)))
       (:method "transform" ((first Iter) (last Iter)) "string_type" (:template ((:type Iter)) :const t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:method "transform_primary" ((first Iter) (last Iter)) "string_type" (:template ((:type Iter)) :const t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:method "lookup_collatename" ((first Iter) (last Iter)) "string_type" (:template ((:type Iter)) :const t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:method "lookup_classname" ((first Iter) (last Iter) (icase :bool :default nil)) "char_class_type"
                (:template ((:type Iter)) :const t :refused "not drafted: the matcher of [re.grammar]"))
       (:method "isctype" ((c charT) (f "char_class_type")) :bool (:const t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:method "value" ((ch charT) (radix :int)) :int (:const t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:method "imbue" ((loc "locale_type")) "locale_type" () (let ((old (@ "loc_"))) (declare (type
                "locale_type" old)) (op "=" (@ "loc_") loc) (ret old)))
       (:method "getloc" () "locale_type" (:const t) (ret (@ "loc_")))
       )
      (:private
       (:field "loc_" "locale_type")))
    (:class "basic_regex" (:clause "[re.regex]" :template ((:type charT) (:type traits
             :default ("regex_traits" charT))))
      (:public
       (:alias "value_type" () charT)
       (:alias "traits_type" () traits)
       (:alias "string_type" () (:dep traits "string_type"))
       (:alias "flag_type" () "regex_constants::syntax_option_type")
       (:alias "locale_type" () (:dep traits "locale_type"))
       (:method "assign" ((p (:ptr (:const charT))) (f "flag_type" :default "regex_constants::ECMAScript"))
                (:ref "basic_regex") (:refused "not drafted: the matcher of [re.grammar]"))
       (:method "assign" ((that (:ref (:const "basic_regex")))) (:ref "basic_regex")
                (:refused "not drafted: the matcher of [re.grammar]"))
       (:ctor () () (progn))
       (:ctor ((p (:ptr (:const charT))) (f "flag_type" :default "regex_constants::ECMAScript")) (:explicit t
                :refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((p (:ptr (:const charT))) (len :size) (f "flag_type" :default "regex_constants::ECMAScript"))
                (:refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((s (:ref (:const ("basic_string" charT ST SA)))) (f "flag_type"
                :default "regex_constants::ECMAScript"))
         (:template ((:type ST) (:type SA)) :explicit t :refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((first It) (last It) (f "flag_type" :default "regex_constants::ECMAScript")) (:template ((:type It))
                :refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((il ("initializer_list" charT)) (f "flag_type" :default "regex_constants::ECMAScript"))
                (:refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((e (:ref (:const "basic_regex")))) (:refused "not drafted: the matcher of [re.grammar]"))
       (:ctor ((e (:rref "basic_regex"))) (:noexcept t :refused "not drafted: the matcher of [re.grammar]"))
       (:dtor (:defaulted t))
       (:method "mark_count" () :uint (:const t :refused "not drafted: the matcher of [re.grammar]"))
       (:method "flags" () "flag_type" (:const t) (ret (@ "flags_")))
       (:method "imbue" ((loc "locale_type")) "locale_type" () (ret (mcall (@ "traits_") "imbue" loc)))
       (:method "getloc" () "locale_type" (:const t) (ret (mcall (@ "traits_") "getloc")))
       (:method "swap" ((e (:ref "basic_regex"))) :void (:refused "not drafted: the matcher of [re.grammar]"))
       )
      (:private
       (:field "flags_" "flag_type")
       (:field "traits_" traits)))
    (:alias "regex" (:clause "[re.syn]") ("basic_regex" :char))
    (:alias "wregex" (:clause "[re.syn]") ("basic_regex" :wchar))
    (:function "swap" ((lhs (:ref ("basic_regex" charT traits))) (rhs (:ref ("basic_regex" charT traits)))) :void
      (:clause "[re.regex.nonmemb]" :template ((:type charT) (:type traits)))
      (mcall lhs "swap" rhs))

    (:class "sub_match" (:clause "[re.submatch]" :template ((:type BiIt)) :bases ((:public ("pair" BiIt BiIt))))
      (:public
       (:alias "value_type" () ("iter_value_t" BiIt))
       (:alias "difference_type" () ("iter_difference_t" BiIt))
       (:alias "iterator" () BiIt)
       (:alias "string_type" () ("basic_string" "value_type"))
       (:ctor () (:constexpr t) (progn))
       (:field "matched" :bool)
       (:method "length" () "difference_type" (:const t)
         (if (@ "matched") (ret ("ranges::distance" (field this "first") (field this "second"))) (ret 0)))
       (:method "operator string_type" () "string_type" (:const t) (ret (mcall this "str")))
       (:method "str" () "string_type" (:const t)
         (if (@ "matched") (ret (make "string_type" (field this "first") (field this "second"))) (ret (make
                  "string_type"))))
       (:method "compare" ((s (:ref (:const "sub_match")))) :int (:const t)
         (ret (mcall (mcall this "str") "compare" (mcall s "str"))))
       (:method "compare" ((s (:ref (:const "string_type")))) :int (:const t) (ret (mcall (mcall this "str")
                "compare" s)))
       (:method "compare" ((s (:ptr (:const "value_type")))) :int (:const t) (ret (mcall (mcall this "str")
                "compare" s)))
       (:method "swap" ((s (:ref "sub_match"))) :void (:refused "not drafted: pair::swap through the base"))))
    (:alias "csub_match" (:clause "[re.syn]") ("sub_match" (:ptr (:const :char))))
    (:alias "wcsub_match" (:clause "[re.syn]") ("sub_match" (:ptr (:const :wchar))))
    (:function "operator==" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("sub_match" BiIter)))))
             :bool
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (op "==" (mcall lhs "compare" rhs) 0)))
    (:function "operator<=>" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("sub_match" BiIter)))))
             :auto
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (op "<=>" (mcall lhs "compare" rhs) 0)))
    (:class "match_results" (:clause "[re.results]" :template ((:type BiIt) (:type Allocator
             :default ("allocator" ("sub_match" BiIt)))))
      (:public
       (:alias "value_type" () ("sub_match" BiIt))
       (:alias "const_reference" () (:ref (:const "value_type")))
       (:alias "size_type" () :size)
       (:alias "difference_type" () ("iter_difference_t" BiIt))
       (:alias "char_type" () ("iter_value_t" BiIt))
       (:alias "string_type" () ("basic_string" "char_type"))
       (:alias "allocator_type" () Allocator)
       (:ctor () () (progn))
       (:ctor ((a (:ref (:const Allocator)))) (:explicit t) (:init ("subs_" a)) (progn))
       (:ctor ((m (:ref (:const "match_results")))) (:defaulted t))
       (:ctor ((m (:rref "match_results"))) (:noexcept t :defaulted t))
       (:dtor (:defaulted t))
       (:method "operator=" ((m (:ref (:const "match_results")))) (:ref "match_results") (:defaulted t))
       (:method "operator=" ((m (:rref "match_results"))) (:ref "match_results") (:defaulted t))
       (:method "ready" () :bool (:const t) (ret (@ "ready_")))
       (:method "size" () "size_type" (:const t) (ret (mcall (@ "subs_") "size")))
       (:method "max_size" () "size_type" (:const t) (ret (mcall (@ "subs_") "max_size")))
       (:method "empty" () :bool (:const t :nodiscard t) (ret (= (mcall this "size") 0)))
       (:method "length" ((sub "size_type" :default 0)) "difference_type" (:const t)
         (ret (mcall (op "[]" (deref this) sub) "length")))
       (:method "position" ((sub "size_type" :default 0)) "difference_type" (:const t)
         (ret ("ranges::distance" (field (mcall this "prefix") "first") (field (op "[]" (deref this) sub)
                  "first"))))
       (:method "str" ((sub "size_type" :default 0)) "string_type" (:const t)
         (ret (make "string_type" (op "[]" (deref this) sub))))
       (:method "operator[]" ((n "size_type")) "const_reference" (:const t)
         (if (< n (mcall this "size")) (ret (op "[]" (@ "subs_") n)) (ret (@ "unmatched_"))))
       (:method "prefix" () "const_reference" (:const t) (ret (@ "prefix_")))
       (:method "suffix" () "const_reference" (:const t) (ret (@ "suffix_")))
       (:method "begin" () (:ptr (:const "value_type")) (:const t) (ret (mcall (@ "subs_") "data")))
       (:method "end" () (:ptr (:const "value_type")) (:const t) (ret (p+ (mcall (@ "subs_") "data") (mcall (@
                "subs_") "size"))))
       (:method "get_allocator" () "allocator_type" (:const t) (ret (mcall (@ "subs_") "get_allocator")))
       (:method "format" ((fmt (:ref (:const "string_type")))) "string_type" (:const t
                :refused "not drafted: the replacement text"))
       (:method "swap" ((that (:ref "match_results"))) :void ()
         (mcall (@ "subs_") "swap" (field that "subs_"))
         (adl "swap" (:using "std::swap") (@ "prefix_") (field that "prefix_"))
         (adl "swap" (:using "std::swap") (@ "suffix_") (field that "suffix_"))
         (adl "swap" (:using "std::swap") (@ "unmatched_") (field that "unmatched_"))
         ("std::swap" (@ "ready_") (field that "ready_"))))
      (:private
       (:field "subs_" ("vector" "value_type" Allocator))
       (:field "prefix_" "value_type")
       (:field "suffix_" "value_type")
       (:field "unmatched_" "value_type")
       (:field "ready_" :bool :default nil)))
    (:function "operator==" ((m1 (:ref (:const ("match_results" BiIt A)))) (m2
             (:ref (:const ("match_results" BiIt A))))) :bool
      (:clause "[re.results.nonmember]" :template ((:type BiIt) (:type A))
               :refused "not drafted: the comparison of two results"))
    (:function "swap" ((m1 (:ref ("match_results" BiIt A))) (m2 (:ref ("match_results" BiIt A)))) :void
      (:clause "[re.results.swap]" :template ((:type BiIt) (:type A)))
      (mcall m1 "swap" m2))
    (:alias "cmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :char))))
    (:alias "wcmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :wchar))))
    (:function "regex_match" ((first BiIt) (last BiIt) (m (:ref ("match_results" BiIt Allocator))) (e
             (:ref (:const ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type"
             :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type BiIt) (:type Allocator) (:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_match" ((first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT traits)))) (flags
             "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type BiIt) (:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_match" ((str (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (flags
             "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_search" ((first BiIt) (last BiIt) (m (:ref ("match_results" BiIt Allocator))) (e
             (:ref (:const ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type"
             :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type BiIt) (:type Allocator) (:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_search" ((first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT traits)))) (flags
             "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type BiIt) (:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_search" ((str (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (flags
             "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type charT) (:type traits))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_replace" ((s (:ref (:const ("basic_string" charT ST SA)))) (e
             (:ref (:const ("basic_regex" charT traits)))) (fmt (:ptr (:const charT))) (flags
             "regex_constants::match_flag_type" :default "regex_constants::match_default"))
             ("basic_string" charT ST SA)
      (:clause "[re.alg.replace]" :template ((:type traits) (:type charT) (:type ST) (:type SA))
               :refused "not drafted: the matcher of [re.grammar]"))
    (:class "regex_iterator" (:clause "[re.regiter]" :template ((:type BiIt) (:type charT
             :default ("iter_value_t" BiIt)) (:type traits :default ("regex_traits" charT)))
              :refused "not drafted: the matcher of [re.grammar]"))
    (:class "regex_token_iterator" (:clause "[re.tokiter]" :template ((:type BiIt) (:type charT
             :default ("iter_value_t" BiIt)) (:type traits :default ("regex_traits" charT)))
              :refused "not drafted: the matcher of [re.grammar]"))
    (:needs :alias "iter_value_t" (:header "iterator" :clause "[readable.traits]"))
    (:needs :alias "iter_difference_t" (:header "iterator" :clause "[incrementable.traits]"))
    (:namespace "ranges"
      (:needs :object "distance" (:header "ranges" :clause "[range.iter.op.distance]")))))
