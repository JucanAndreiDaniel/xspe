;;;; regex.lisp - <regex>: the results' observers and the iterators' shape; compiling and matching an expression
;;;; are not drafted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [re]: the synopsis's names, template parameters, signatures, noexcept, explicit and the
;;;; bodies of the wrappers, the iterators and the comparisons. Not checked: noexcept and constraints that the
;;;; synopsis does not show, [re.grammar], the traits' matching members and match_results::format's replacement rules
;;;; (all refused). sub_match::string_type::const_iterator's aliases assume <string>'s.

(in-package :libcxx)

(defcxx "regex" (:clause "[re]" :uses ("regex" "locale" "iosfwd" "utility" "memory" "stdexcept" "initializer_list"
                                        "vector" "type_traits" "iterator" "algorithm"
                                        "compare" "string" "memory_resource"
                                        "ostream" "algorithm"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:needs :class "basic_string_view" (:header "string_view" :clause "[string.view]"))
    (:needs :class "runtime_error" (:header "stdexcept" :clause "[runtime.error]"))
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:needs :alias "wstring" (:header "string" :clause "[string.syn]"))
    (:needs :class "basic_ostream" (:header "ostream" :clause "[ostream]"))
    (:needs :class "char_traits" (:header "string" :arity 1 :clause "[char.traits]"))
    (:needs :class "iterator_traits" (:header "iterator" :clause "[iterator.traits]"))
    (:needs :class "forward_iterator_tag" (:header "iterator" :clause "[std.iterator.tags]"))
    (:needs :class "input_iterator_tag" (:header "iterator" :clause "[std.iterator.tags]"))
    (:needs :class "default_sentinel_t" (:header "iterator" :clause "[default.sentinel]"))
    (:needs :function "distance" (:header "iterator" :clause "[iterator.operations]"))
    (:needs :function "back_inserter" (:header "iterator" :clause "[back.inserter]"))
    (:needs :class "allocator_traits" (:header "memory" :clause "[allocator.traits]"))
    (:needs :function "equal" (:header "algorithm" :clause "[alg.equal]"))
    (:needs :variable "is_nothrow_swappable_v" (:header "type_traits" :clause "[meta.unary.prop]"))
    (:needs :alias "compare_three_way_result_t" (:header "compare" :clause "[cmp.result]"))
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
      (:alias "error_type" (:clause "[re.err]") :uint)
      (:variable "error_collate" "error_type" (:clause "[re.err]" :inline t :constexpr t) 0)
      (:variable "error_ctype" "error_type" (:clause "[re.err]" :inline t :constexpr t) 1)
      (:variable "error_escape" "error_type" (:clause "[re.err]" :inline t :constexpr t) 2)
      (:variable "error_backref" "error_type" (:clause "[re.err]" :inline t :constexpr t) 3)
      (:variable "error_brack" "error_type" (:clause "[re.err]" :inline t :constexpr t) 4)
      (:variable "error_paren" "error_type" (:clause "[re.err]" :inline t :constexpr t) 5)
      (:variable "error_brace" "error_type" (:clause "[re.err]" :inline t :constexpr t) 6)
      (:variable "error_badbrace" "error_type" (:clause "[re.err]" :inline t :constexpr t) 7)
      (:variable "error_range" "error_type" (:clause "[re.err]" :inline t :constexpr t) 8)
      (:variable "error_space" "error_type" (:clause "[re.err]" :inline t :constexpr t) 9)
      (:variable "error_badrepeat" "error_type" (:clause "[re.err]" :inline t :constexpr t) 10)
      (:variable "error_complexity" "error_type" (:clause "[re.err]" :inline t :constexpr t) 11)
      (:variable "error_stack" "error_type" (:clause "[re.err]" :inline t :constexpr t) 12))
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
       (:method "length" ((p (:ptr (:const charT)))) :size (:static t)
         (ret (scall ("char_traits" charT) "length" p)))
       (:method "translate" ((c charT)) charT (:const t) (ret c))
       (:method "translate_nocase" ((c charT)) charT (:const t) (ret (mcall (tcall "use_facet" (("ctype" charT)) (@
                "loc_")) "tolower" c)))
       (:method "transform" ((first Iter) (last Iter)) "string_type" (:template ((:type Iter)) :const t)
         (let ((str (make "string_type" first last)))
           (declare (type "string_type" str))
           (ret (mcall (tcall "use_facet" (("collate" charT)) (@ "loc_")) "transform" (mcall str "data")
                       (p+ (mcall str "data") (mcall str "length"))))))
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
       (:variable "icase" "flag_type" (:static t :constexpr t) "regex_constants::icase")
       (:variable "nosubs" "flag_type" (:static t :constexpr t) "regex_constants::nosubs")
       (:variable "optimize" "flag_type" (:static t :constexpr t) "regex_constants::optimize")
       (:variable "collate" "flag_type" (:static t :constexpr t) "regex_constants::collate")
       (:variable "ECMAScript" "flag_type" (:static t :constexpr t) "regex_constants::ECMAScript")
       (:variable "basic" "flag_type" (:static t :constexpr t) "regex_constants::basic")
       (:variable "extended" "flag_type" (:static t :constexpr t) "regex_constants::extended")
       (:variable "awk" "flag_type" (:static t :constexpr t) "regex_constants::awk")
       (:variable "grep" "flag_type" (:static t :constexpr t) "regex_constants::grep")
       (:variable "egrep" "flag_type" (:static t :constexpr t) "regex_constants::egrep")
       (:variable "multiline" "flag_type" (:static t :constexpr t) "regex_constants::multiline")
       (:method "operator=" ((e (:ref (:const "basic_regex")))) (:ref "basic_regex") (:defaulted t))
       (:method "operator=" ((e (:rref "basic_regex"))) (:ref "basic_regex") (:noexcept t :defaulted t))
       (:method "operator=" ((p (:ptr (:const charT)))) (:ref "basic_regex") () (ret (mcall this "assign" p)))
       (:method "operator=" ((il ("initializer_list" charT))) (:ref "basic_regex") ()
         (ret (mcall this "assign" (mcall il "begin") (mcall il "end"))))
       (:method "operator=" ((s (:ref (:const ("basic_string" charT ST SA))))) (:ref "basic_regex")
         (:template ((:type ST) (:type SA))) (ret (mcall this "assign" s)))
       (:method "assign" ((e (:ref (:const "basic_regex")))) (:ref "basic_regex") ()
         (ret (op "=" (deref this) e)))
       (:method "assign" ((e (:rref "basic_regex"))) (:ref "basic_regex") (:noexcept t)
         (ret (op "=" (deref this) ("std::move" e))))
       (:method "assign" ((p (:ptr (:const charT))) (f "flag_type" :default "regex_constants::ECMAScript")) (:ref
           "basic_regex") ()
         (ret (mcall this "assign" (make "string_type" p) f)))
       (:method "assign" ((p (:ptr (:const charT))) (len :size) (f "flag_type" :default "regex_constants::ECMAScript"))
                (:ref "basic_regex") () (ret (mcall this "assign" (make "string_type" p len) f)))
       (:method "assign" ((s (:ref (:const ("basic_string" charT ST SA)))) (f "flag_type" :default
           "regex_constants::ECMAScript"))
                (:ref "basic_regex") (:template ((:type ST) (:type SA)) :refused
                    "not drafted: the matcher of [re.grammar]"))
       (:method "assign" ((first It) (last It) (f "flag_type" :default "regex_constants::ECMAScript")) (:ref
           "basic_regex")
                (:template ((:type It))) (ret (mcall this "assign" (make "string_type" first last) f)))
       (:method "assign" ((il ("initializer_list" charT)) (f "flag_type" :default "regex_constants::ECMAScript"))
           (:ref "basic_regex") ()
         (ret (mcall this "assign" (mcall il "begin") (mcall il "end") f)))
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
    (:function "swap" ((e1 (:ref ("basic_regex" charT traits))) (e2 (:ref ("basic_regex" charT traits)))) :void
      (:clause "[re.regex.nonmemb]" :template ((:type charT) (:type traits)))
      (mcall e1 "swap" e2))
    (:guide "basic_regex" ((first It) (last It) (f "regex_constants::syntax_option_type" :default
        "regex_constants::ECMAScript"))
        ("basic_regex" (:dep ("iterator_traits" It) "value_type"))
      (:clause "[re.regex.general]" :template ((:type It))))

    (:class "sub_match" (:clause "[re.submatch]" :template ((:type BiIt)) :bases ((:public ("pair" BiIt BiIt))))
      (:public
       (:alias "value_type" () ("iter_value_t" BiIt))
       (:alias "difference_type" () ("iter_difference_t" BiIt))
       (:alias "iterator" () BiIt)
       (:alias "string_type" () ("basic_string" "value_type"))
       (:ctor () (:constexpr t) (progn))
       (:field "matched" :bool)
       (:method "length" () "difference_type" (:const t)
         (if (@ "matched") (ret ("std::distance" (field this "first") (field this "second"))) (ret 0)))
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
       (:method "swap" ((s (:ref "sub_match"))) :void (:noexcept ("is_nothrow_swappable_v" BiIt))
         (mcall (cast (:ref ("pair" BiIt BiIt)) (deref this)) "swap" (cast (:ref ("pair" BiIt BiIt)) s))
         ("std::swap" (@ "matched") (field s "matched")))))
    (:alias "csub_match" (:clause "[re.syn]") ("sub_match" (:ptr (:const :char))))
    (:alias "wcsub_match" (:clause "[re.syn]") ("sub_match" (:ptr (:const :wchar))))
    (:alias "ssub_match" (:clause "[re.syn]") ("sub_match" (:dep "string" "const_iterator")))
    (:alias "wssub_match" (:clause "[re.syn]") ("sub_match" (:dep "wstring" "const_iterator")))
    (:function "operator==" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("sub_match" BiIter)))))
        :bool
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (op "==" (mcall lhs "compare" rhs) 0)))
    (:function "operator<=>" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("sub_match" BiIter)))))
        :auto
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (cast ("compare_three_way_result_t" ("basic_string" (:dep ("iterator_traits" BiIter) "value_type"))) (op
          "<=>" (mcall lhs "compare" rhs) 0))))
    (:function "operator==" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("basic_string" (:dep
        ("iterator_traits" BiIter) "value_type") ST SA))))) :bool
      (:clause "[re.submatch.op]" :template ((:type BiIter) (:type ST) (:type SA)))
      (ret (op "==" (mcall lhs "compare" (make (:dep ("sub_match" BiIter) "string_type") (mcall rhs "data") (mcall
          rhs "size"))) 0)))
    (:function "operator<=>" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const ("basic_string" (:dep
        ("iterator_traits" BiIter) "value_type") ST SA))))) :auto
      (:clause "[re.submatch.op]" :template ((:type BiIter) (:type ST) (:type SA)))
      (ret (cast ("compare_three_way_result_t" ("basic_string" (:dep ("iterator_traits" BiIter) "value_type"))) (op
          "<=>" (mcall lhs "compare" (make (:dep ("sub_match" BiIter) "string_type") (mcall rhs "data") (mcall rhs
          "size"))) 0))))
    (:function "operator==" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ptr (:const (:dep ("iterator_traits"
        BiIter) "value_type"))))) :bool
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (op "==" (mcall lhs "compare" rhs) 0)))
    (:function "operator<=>" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ptr (:const (:dep ("iterator_traits"
        BiIter) "value_type"))))) :auto
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (cast ("compare_three_way_result_t" ("basic_string" (:dep ("iterator_traits" BiIter) "value_type"))) (op
          "<=>" (mcall lhs "compare" rhs) 0))))
    (:function "operator==" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const (:dep ("iterator_traits"
        BiIter) "value_type"))))) :bool
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (op "==" (mcall lhs "compare" (make (:dep ("sub_match" BiIter) "string_type") 1 rhs)) 0)))
    (:function "operator<=>" ((lhs (:ref (:const ("sub_match" BiIter)))) (rhs (:ref (:const (:dep ("iterator_traits"
        BiIter) "value_type"))))) :auto
      (:clause "[re.submatch.op]" :template ((:type BiIter)))
      (ret (cast ("compare_three_way_result_t" ("basic_string" (:dep ("iterator_traits" BiIter) "value_type"))) (op
          "<=>" (mcall lhs "compare" (make (:dep ("sub_match" BiIter) "string_type") 1 rhs)) 0))))
    (:function "operator<<" ((os (:ref ("basic_ostream" charT ST))) (m (:ref (:const ("sub_match" BiIter)))))
             (:ref ("basic_ostream" charT ST))
      (:clause "[re.submatch.op]" :template ((:type charT) (:type ST) (:type BiIter)))
      (ret (op "<<" os (mcall m "str"))))
    (:class "match_results" (:clause "[re.results]" :template ((:type BiIt) (:type Allocator
             :default ("allocator" ("sub_match" BiIt)))))
      (:public
       (:alias "value_type" () ("sub_match" BiIt))
       (:alias "const_reference" () (:ref (:const "value_type")))
       (:alias "reference" () (:ref "value_type"))
       (:alias "const_iterator" () (:ptr (:const "value_type")))
       (:alias "iterator" () "const_iterator")
       (:alias "size_type" () (:dep ("allocator_traits" Allocator) "size_type"))
       (:alias "difference_type" () ("iter_difference_t" BiIt))
       (:alias "char_type" () ("iter_value_t" BiIt))
       (:alias "string_type" () ("basic_string" "char_type"))
       (:alias "allocator_type" () Allocator)
       (:ctor () () (:init ("(delegate)" (make Allocator))) (progn))
       (:ctor ((a (:ref (:const Allocator)))) (:explicit t) (:init ("subs_" a)) (progn))
       (:ctor ((m (:ref (:const "match_results")))) (:defaulted t))
       (:ctor ((m (:ref (:const "match_results"))) (a (:ref (:const Allocator)))) ()
         (:init ("subs_" (field m "subs_") a) ("prefix_" (field m "prefix_")) ("suffix_" (field m "suffix_"))
                ("unmatched_" (field m "unmatched_")) ("ready_" (field m "ready_")) ("base_" (field m "base_")))
         (progn))
       (:ctor ((m (:rref "match_results"))) (:noexcept t :defaulted t))
       (:ctor ((m (:rref "match_results")) (a (:ref (:const Allocator)))) ()
         (:init ("subs_" ("std::move" (field m "subs_")) a) ("prefix_" (field m "prefix_"))
                ("suffix_" (field m "suffix_")) ("unmatched_" (field m "unmatched_")) ("ready_" (field m "ready_"))
                ("base_" (field m "base_")))
         (progn))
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
         (ret ("std::distance" (@ "base_") (field (op "[]" (deref this) sub) "first"))))
       (:method "str" ((sub "size_type" :default 0)) "string_type" (:const t)
         (ret (make "string_type" (op "[]" (deref this) sub))))
       (:method "operator[]" ((n "size_type")) "const_reference" (:const t)
         (if (< n (mcall this "size")) (ret (op "[]" (@ "subs_") n)) (ret (@ "unmatched_"))))
       (:method "prefix" () "const_reference" (:const t) (ret (@ "prefix_")))
       (:method "suffix" () "const_reference" (:const t) (ret (@ "suffix_")))
       (:method "cbegin" () "const_iterator" (:const t) (ret (mcall this "begin")))
       (:method "cend" () "const_iterator" (:const t) (ret (mcall this "end")))
       (:method "begin" () "const_iterator" (:const t) (ret (mcall (@ "subs_") "data")))
       (:method "end" () "const_iterator" (:const t) (ret (p+ (mcall (@ "subs_") "data") (mcall (@
                "subs_") "size"))))
       (:method "get_allocator" () "allocator_type" (:const t) (ret (mcall (@ "subs_") "get_allocator")))
       (:method "format" ((out OutputIter) (fmt_first (:ptr (:const "char_type")))
                          (fmt_last (:ptr (:const "char_type"))) (flags "regex_constants::match_flag_type" :default
                              "regex_constants::format_default"))
                OutputIter (:template ((:type OutputIter)) :const t :refused "not drafted: the replacement text"))
       (:method "format" ((out OutputIter) (fmt (:ref (:const ("basic_string" "char_type" ST SA)))) (flags
           "regex_constants::match_flag_type" :default "regex_constants::format_default"))
                OutputIter (:template ((:type OutputIter) (:type ST) (:type SA)) :const t)
         (ret (mcall this "format" out (mcall fmt "data") (p+ (mcall fmt "data") (mcall fmt "size")) flags)))
       (:method "format" ((fmt (:ref (:const ("basic_string" "char_type" ST SA)))) (flags
           "regex_constants::match_flag_type" :default "regex_constants::format_default"))
                ("basic_string" "char_type" ST SA) (:template ((:type ST) (:type SA)) :const t)
         (let ((result (make ("basic_string" "char_type" ST SA))))
           (declare (type ("basic_string" "char_type" ST SA) result))
           (mcall this "format" ("back_inserter" result) fmt flags)
           (ret result)))
       (:method "format" ((fmt (:ptr (:const "char_type"))) (flags "regex_constants::match_flag_type" :default
           "regex_constants::format_default")) "string_type" (:const t)
         (let ((result (make "string_type")))
           (declare (type "string_type" result))
           (mcall this "format" ("back_inserter" result) fmt
                  (p+ fmt (scall ("char_traits" "char_type") "length" fmt)) flags)
           (ret result)))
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
       (:field "ready_" :bool :default nil)
       (:field "base_" BiIt)))
    (:function "operator==" ((m1 (:ref (:const ("match_results" BiIt A)))) (m2 (:ref (:const ("match_results" BiIt
        A))))) :bool
      (:clause "[re.results.nonmember]" :template ((:type BiIt) (:type A)))
      (if (or (not (mcall m1 "ready")) (not (mcall m2 "ready")))
          (ret (and (not (mcall m1 "ready")) (not (mcall m2 "ready"))))
          (if (or (mcall m1 "empty") (mcall m2 "empty"))
              (ret (and (mcall m1 "empty") (mcall m2 "empty")))
              (ret (and (op "==" (mcall m1 "prefix") (mcall m2 "prefix"))
                        (op "==" (mcall m1 "size") (mcall m2 "size"))
                        ("std::equal" (mcall m1 "begin") (mcall m1 "end") (mcall m2 "begin"))
                        (op "==" (mcall m1 "suffix") (mcall m2 "suffix")))))))
    (:function "swap" ((m1 (:ref ("match_results" BiIt A))) (m2 (:ref ("match_results" BiIt A)))) :void
      (:clause "[re.results.swap]" :template ((:type BiIt) (:type A)))
      (mcall m1 "swap" m2))
    (:alias "cmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :char))))
    (:alias "wcmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :wchar))))
    (:alias "smatch" (:clause "[re.syn]") ("match_results" (:dep "string" "const_iterator")))
    (:alias "wsmatch" (:clause "[re.syn]") ("match_results" (:dep "wstring" "const_iterator")))
    (:function "regex_match" ((first BiIt) (last BiIt) (m (:ref ("match_results" BiIt Allocator))) (e (:ref (:const
        ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type" :default
        "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type BiIt) (:type Allocator) (:type charT) (:type traits)) :refused
          "not drafted: the matcher of [re.grammar]"))
    (:function "regex_match" ((first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT traits)))) (flags
        "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type BiIt) (:type charT) (:type traits)))
      (let ((what (make ("match_results" BiIt))))
        (declare (type ("match_results" BiIt) what))
        (ret ("regex_match" first last what e flags))))
    (:function "regex_match" ((str (:ptr (:const charT))) (m (:ref ("match_results" (:ptr (:const charT))
        Allocator))) (e (:ref (:const ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type"
        :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type charT) (:type Allocator) (:type traits)))
      (ret ("regex_match" str (p+ str (scall ("char_traits" charT) "length" str)) m e flags)))
    (:function "regex_match" ((str (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (flags
        "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type charT) (:type traits)))
      (ret ("regex_match" str (p+ str (scall ("char_traits" charT) "length" str)) e flags)))
    (:function "regex_match" ((s (:ref (:const ("basic_string" charT ST SA)))) (m (:ref ("match_results" (:dep
        ("basic_string" charT ST SA) "const_iterator") Allocator))) (e (:ref (:const ("basic_regex" charT traits))))
        (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type ST) (:type SA) (:type Allocator) (:type charT) (:type traits)))
      (ret ("regex_match" (mcall s "begin") (mcall s "end") m e flags)))
    (:function "regex_match" ((s (:rref (:const ("basic_string" charT ST SA)))) (m (:ref ("match_results" (:dep
        ("basic_string" charT ST SA) "const_iterator") Allocator))) (e (:ref (:const ("basic_regex" charT traits))))
        (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type ST) (:type SA) (:type Allocator) (:type charT) (:type traits))
          :deleted t))
    (:function "regex_match" ((s (:ref (:const ("basic_string" charT ST SA)))) (e (:ref (:const ("basic_regex" charT
        traits)))) (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.match]" :template ((:type ST) (:type SA) (:type charT) (:type traits)))
      (ret ("regex_match" (mcall s "begin") (mcall s "end") e flags)))
    (:function "regex_search" ((first BiIt) (last BiIt) (m (:ref ("match_results" BiIt Allocator))) (e (:ref (:const
        ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type" :default
        "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type BiIt) (:type Allocator) (:type charT) (:type traits)) :refused
          "not drafted: the matcher of [re.grammar]"))
    (:function "regex_search" ((first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT traits)))) (flags
        "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type BiIt) (:type charT) (:type traits)))
      (let ((what (make ("match_results" BiIt))))
        (declare (type ("match_results" BiIt) what))
        (ret ("regex_search" first last what e flags))))
    (:function "regex_search" ((str (:ptr (:const charT))) (m (:ref ("match_results" (:ptr (:const charT))
        Allocator))) (e (:ref (:const ("basic_regex" charT traits)))) (flags "regex_constants::match_flag_type"
        :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type charT) (:type Allocator) (:type traits)))
      (ret ("regex_search" str (p+ str (scall ("char_traits" charT) "length" str)) m e flags)))
    (:function "regex_search" ((str (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (flags
        "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type charT) (:type traits)))
      (ret ("regex_search" str (p+ str (scall ("char_traits" charT) "length" str)) e flags)))
    (:function "regex_search" ((s (:ref (:const ("basic_string" charT ST SA)))) (m (:ref ("match_results" (:dep
        ("basic_string" charT ST SA) "const_iterator") Allocator))) (e (:ref (:const ("basic_regex" charT traits))))
        (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type ST) (:type SA) (:type Allocator) (:type charT) (:type traits)))
      (ret ("regex_search" (mcall s "begin") (mcall s "end") m e flags)))
    (:function "regex_search" ((s (:rref (:const ("basic_string" charT ST SA)))) (m (:ref ("match_results" (:dep
        ("basic_string" charT ST SA) "const_iterator") Allocator))) (e (:ref (:const ("basic_regex" charT traits))))
        (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type ST) (:type SA) (:type Allocator) (:type charT) (:type traits))
          :deleted t))
    (:function "regex_search" ((s (:ref (:const ("basic_string" charT ST SA)))) (e (:ref (:const ("basic_regex"
        charT traits)))) (flags "regex_constants::match_flag_type" :default "regex_constants::match_default")) :bool
      (:clause "[re.alg.search]" :template ((:type ST) (:type SA) (:type charT) (:type traits)))
      (ret ("regex_search" (mcall s "begin") (mcall s "end") e flags)))
    (:function "regex_replace" ((out OutputIter) (first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT
        traits)))) (fmt (:ref (:const ("basic_string" charT ST SA)))) (flags "regex_constants::match_flag_type"
        :default "regex_constants::match_default")) OutputIter
      (:clause "[re.alg.replace]" :template ((:type OutputIter) (:type BiIt) (:type traits) (:type charT) (:type ST)
          (:type SA)) :refused "not drafted: the matcher of [re.grammar]"))
    (:function "regex_replace" ((out OutputIter) (first BiIt) (last BiIt) (e (:ref (:const ("basic_regex" charT
        traits)))) (fmt (:ptr (:const charT))) (flags "regex_constants::match_flag_type" :default
        "regex_constants::match_default")) OutputIter
      (:clause "[re.alg.replace]" :template ((:type OutputIter) (:type BiIt) (:type traits) (:type charT)) :refused
          "not drafted: the matcher of [re.grammar]"))
    (:function "regex_replace" ((s (:ref (:const ("basic_string" charT ST SA)))) (e (:ref (:const ("basic_regex"
        charT traits)))) (fmt (:ref (:const ("basic_string" charT FST FSA)))) (flags
        "regex_constants::match_flag_type" :default "regex_constants::match_default")) ("basic_string" charT ST SA)
      (:clause "[re.alg.replace]" :template ((:type traits) (:type charT) (:type ST) (:type SA) (:type FST) (:type
          FSA)))
      (let ((result (make ("basic_string" charT ST SA))))
        (declare (type ("basic_string" charT ST SA) result))
        ("regex_replace" ("back_inserter" result) (mcall s "begin") (mcall s "end") e fmt flags)
        (ret result)))
    (:function "regex_replace" ((s (:ref (:const ("basic_string" charT ST SA)))) (e (:ref (:const ("basic_regex"
        charT traits)))) (fmt (:ptr (:const charT))) (flags "regex_constants::match_flag_type" :default
        "regex_constants::match_default")) ("basic_string" charT ST SA)
      (:clause "[re.alg.replace]" :template ((:type traits) (:type charT) (:type ST) (:type SA)))
      (let ((result (make ("basic_string" charT ST SA))))
        (declare (type ("basic_string" charT ST SA) result))
        ("regex_replace" ("back_inserter" result) (mcall s "begin") (mcall s "end") e fmt flags)
        (ret result)))
    (:function "regex_replace" ((s (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (fmt
        (:ref (:const ("basic_string" charT ST SA)))) (flags "regex_constants::match_flag_type" :default
        "regex_constants::match_default")) ("basic_string" charT)
      (:clause "[re.alg.replace]" :template ((:type traits) (:type charT) (:type ST) (:type SA)))
      (let ((result (make ("basic_string" charT))))
        (declare (type ("basic_string" charT) result))
        ("regex_replace" ("back_inserter" result) s (p+ s (scall ("char_traits" charT) "length" s)) e fmt flags)
        (ret result)))
    (:function "regex_replace" ((s (:ptr (:const charT))) (e (:ref (:const ("basic_regex" charT traits)))) (fmt
        (:ptr (:const charT))) (flags "regex_constants::match_flag_type" :default "regex_constants::match_default"))
        ("basic_string" charT)
      (:clause "[re.alg.replace]" :template ((:type traits) (:type charT)))
      (let ((result (make ("basic_string" charT))))
        (declare (type ("basic_string" charT) result))
        ("regex_replace" ("back_inserter" result) s (p+ s (scall ("char_traits" charT) "length" s)) e fmt flags)
        (ret result)))
    (:class "regex_iterator" (:clause "[re.regiter]" :template ((:type BiIt) (:type charT :default (:dep
        ("iterator_traits" BiIt) "value_type")) (:type traits :default ("regex_traits" charT))))
      (:public
       (:alias "regex_type" () ("basic_regex" charT traits))
       (:alias "iterator_category" () "forward_iterator_tag")
       (:alias "iterator_concept" () "input_iterator_tag")
       (:alias "value_type" () ("match_results" BiIt))
       (:alias "difference_type" () :ptrdiff)
       (:alias "pointer" () (:ptr (:const "value_type")))
       (:alias "reference" () (:ref (:const "value_type")))
       (:ctor () () (:init ("pregex_" (null-ptr))) (progn))
       (:ctor ((a BiIt) (b BiIt) (re (:ref (:const "regex_type"))) (m "regex_constants::match_flag_type" :default
           "regex_constants::match_default")) ()
         (:init ("begin_" a) ("end_" b) ("pregex_" ("addressof" re)) ("flags_" m))
         (unless ("regex_search" (@ "begin_") (@ "end_") (@ "match_") (deref (@ "pregex_")) (@ "flags_"))
           (op "=" (deref this) (make "regex_iterator"))))
       (:ctor ((a BiIt) (b BiIt) (re (:rref (:const "regex_type"))) (m "regex_constants::match_flag_type" :default
           "regex_constants::match_default")) (:deleted t))
       (:ctor ((other (:ref (:const "regex_iterator")))) (:defaulted t))
       (:method "operator=" ((other (:ref (:const "regex_iterator")))) (:ref "regex_iterator") (:defaulted t))
       (:method "operator==" ((right (:ref (:const "regex_iterator")))) :bool (:const t)
         (if (or (nullp (@ "pregex_")) (nullp (field right "pregex_")))
             (ret (and (nullp (@ "pregex_")) (nullp (field right "pregex_"))))
             (ret (and (op "==" (@ "begin_") (field right "begin_")) (op "==" (@ "end_") (field right "end_"))
                       (p= (@ "pregex_") (field right "pregex_")) (op "==" (@ "flags_") (field right "flags_"))
                       (op "==" (op "[]" (@ "match_") 0) (op "[]" (field right "match_") 0))))))
       (:method "operator==" ((s "default_sentinel_t")) :bool (:const t)
         (ret (op "==" (deref this) (make "regex_iterator"))))
       (:method "operator*" () (:ref (:const "value_type")) (:const t) (ret (@ "match_")))
       (:method "operator->" () (:ptr (:const "value_type")) (:const t) (ret ("addressof" (@ "match_"))))
       ;; the matcher sets match_results' base_; a search that starts later keeps the target's start and the prefix
       ;; begins at the last match's end
       (:method "operator++" () (:ref "regex_iterator") ()
         (let ((previous (field (op "[]" (@ "match_") 0) "second")))
           (declare (type BiIt previous))
           (let ((start previous))
             (declare (type BiIt start))
             (when (op "==" (field (op "[]" (@ "match_") 0) "first") previous)
               (when (op "==" start (@ "end_"))
                 (op "=" (deref this) (make "regex_iterator"))
                 (ret (deref this)))
               (when ("regex_search" start (@ "end_") (@ "match_") (deref (@ "pregex_"))
                                     (op "|" (@ "flags_") (op "|" "regex_constants::match_not_null"
                                                              "regex_constants::match_continuous")))
                 (mcall this "rebase" previous)
                 (ret (deref this)))
               (op "++" start))
             (op "=" (@ "flags_") (op "|" (@ "flags_") "regex_constants::match_prev_avail"))
             (if ("regex_search" start (@ "end_") (@ "match_") (deref (@ "pregex_")) (@ "flags_"))
                 (mcall this "rebase" previous)
                 (op "=" (deref this) (make "regex_iterator")))
             (ret (deref this)))))
       (:method "operator++" ((n :int)) "regex_iterator" ()
         (let ((tmp (deref this)))
           (declare (type "regex_iterator" tmp))
           (op "++" (deref this))
           (ret tmp))))
      (:private
       (:method "rebase" ((previous BiIt)) :void ()
         (op "=" (field (@ "match_") "base_") (@ "begin_"))
         (op "=" (field (field (@ "match_") "prefix_") "first") previous)
         (op "=" (field (field (@ "match_") "prefix_") "matched")
             (op "!=" previous (field (field (@ "match_") "prefix_") "second"))))
       (:field "begin_" BiIt)
       (:field "end_" BiIt)
       (:field "pregex_" (:ptr (:const "regex_type")))
       (:field "flags_" "regex_constants::match_flag_type")
       (:field "match_" ("match_results" BiIt))))
    (:class "regex_token_iterator" (:clause "[re.tokiter]" :template ((:type BiIt) (:type charT :default (:dep
        ("iterator_traits" BiIt) "value_type")) (:type traits :default ("regex_traits" charT))))
      (:public
       (:alias "regex_type" () ("basic_regex" charT traits))
       (:alias "iterator_category" () "forward_iterator_tag")
       (:alias "iterator_concept" () "input_iterator_tag")
       (:alias "value_type" () ("sub_match" BiIt))
       (:alias "difference_type" () :ptrdiff)
       (:alias "pointer" () (:ptr (:const "value_type")))
       (:alias "reference" () (:ref (:const "value_type")))
       (:ctor () () (:init ("result_" (null-ptr)) ("n_" 0)) (progn))
       (:ctor ((a BiIt) (b BiIt) (re (:ref (:const "regex_type"))) (submatch :int :default 0) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) ()
         (:init ("position_" a b re m) ("subs_" 1 submatch) ("result_" (null-ptr)) ("n_" 0))
         (mcall this "start" a b))
       (:ctor ((a BiIt) (b BiIt) (re (:rref (:const "regex_type"))) (submatch :int :default 0) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) (:deleted t))
       (:ctor ((a BiIt) (b BiIt) (re (:ref (:const "regex_type"))) (submatches (:ref (:const ("vector" :int)))) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) ()
         (:init ("position_" a b re m) ("subs_" submatches) ("result_" (null-ptr)) ("n_" 0))
         (mcall this "start" a b))
       (:ctor ((a BiIt) (b BiIt) (re (:rref (:const "regex_type"))) (submatches (:ref (:const ("vector" :int)))) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) (:deleted t))
       (:ctor ((a BiIt) (b BiIt) (re (:ref (:const "regex_type"))) (submatches ("initializer_list" :int)) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) ()
         (:init ("position_" a b re m) ("subs_" submatches) ("result_" (null-ptr)) ("n_" 0))
         (mcall this "start" a b))
       (:ctor ((a BiIt) (b BiIt) (re (:rref (:const "regex_type"))) (submatches ("initializer_list" :int)) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) (:deleted t))
       (:ctor ((a BiIt) (b BiIt) (re (:ref (:const "regex_type"))) (submatches (:ref (:array (:const :int) N))) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) (:template ((:value N :size)))
         (:init ("position_" a b re m) ("subs_" submatches (p+ submatches N)) ("result_" (null-ptr)) ("n_" 0))
         (mcall this "start" a b))
       (:ctor ((a BiIt) (b BiIt) (re (:rref (:const "regex_type"))) (submatches (:ref (:array (:const :int) N))) (m
           "regex_constants::match_flag_type" :default "regex_constants::match_default")) (:template ((:value N
           :size)) :deleted t))
       (:ctor ((other (:ref (:const "regex_token_iterator")))) ()
         (:init ("position_" (field other "position_")) ("subs_" (field other "subs_"))
                ("result_" (null-ptr)) ("suffix_" (field other "suffix_")) ("n_" (field other "n_")))
         (mcall this "seat" other))
       (:method "operator=" ((other (:ref (:const "regex_token_iterator")))) (:ref "regex_token_iterator") ()
         (op "=" (@ "position_") (field other "position_"))
         (op "=" (@ "subs_") (field other "subs_"))
         (op "=" (@ "suffix_") (field other "suffix_"))
         (op "=" (@ "n_") (field other "n_"))
         (mcall this "seat" other)
         (ret (deref this)))
       (:method "operator==" ((right (:ref (:const "regex_token_iterator")))) :bool (:const t)
         (cond ((or (nullp (@ "result_")) (nullp (field right "result_")))
                (ret (and (nullp (@ "result_")) (nullp (field right "result_")))))
               ((or (mcall this "is_suffix") (mcall right "is_suffix"))
                (ret (and (mcall this "is_suffix") (mcall right "is_suffix")
                          (op "==" (@ "suffix_") (field right "suffix_")))))
               (t (ret (and (op "==" (@ "position_") (field right "position_"))
                            (op "==" (@ "n_") (field right "n_")) (op "==" (@ "subs_") (field right "subs_")))))))
       (:method "operator==" ((s "default_sentinel_t")) :bool (:const t)
         (ret (op "==" (deref this) (make "regex_token_iterator"))))
       (:method "operator*" () (:ref (:const "value_type")) (:const t) (ret (deref (@ "result_"))))
       (:method "operator->" () (:ptr (:const "value_type")) (:const t) (ret (@ "result_")))
       (:method "operator++" () (:ref "regex_token_iterator") ()
         (let ((prev (@ "position_")))
           (declare (type "position_iterator" prev))
           (cond ((mcall this "is_suffix") (setq prev prev) (op "=" (@ "result_") (null-ptr)))
                 ((< (+ (@ "n_") 1) (mcall (@ "subs_") "size"))
                  (op "++" (@ "n_"))
                  (op "=" (@ "result_") (mcall this "current")))
                 (t (op "=" (@ "n_") 0)
                    (op "++" (@ "position_"))
                    (cond ((op "!=" (@ "position_") (make "position_iterator"))
                           (op "=" (@ "result_") (mcall this "current")))
                          ((and (mcall this "splits")
                                (op "!=" (mcall (mcall (op "*" prev) "suffix") "length") 0))
                           (mcall this "to_suffix" (field (mcall (op "*" prev) "suffix") "first")
                                  (field (mcall (op "*" prev) "suffix") "second")))
                          (t (op "=" (@ "result_") (null-ptr))))))
           (ret (deref this))))
       (:method "operator++" ((i :int)) "regex_token_iterator" ()
         (let ((tmp (deref this)))
           (declare (type "regex_token_iterator" tmp))
           (op "++" (deref this))
           (ret tmp))))
      (:private
       (:alias "position_iterator" () ("regex_iterator" BiIt charT traits))
       (:method "start" ((a BiIt) (b BiIt)) :void ()
         (cond ((op "!=" (@ "position_") (make "position_iterator")) (op "=" (@ "result_") (mcall this "current")))
               ((mcall this "splits") (mcall this "to_suffix" a b))
               (t (op "=" (@ "result_") (null-ptr)))))
       ;; whether the fields between the matches are enumerated: an index of -1
       (:method "splits" () :bool (:const t)
         (let ((i 0))
           (declare (type :size i))
           (loop while (< i (mcall (@ "subs_") "size")) do
             (when (op "==" (op "[]" (@ "subs_") i) (- 0 1)) (ret t))
             (setq i (+ i 1)))
           (ret nil)))
       (:method "current" () (:ptr (:const "value_type")) (:const t)
         (if (op "==" (op "[]" (@ "subs_") (@ "n_")) (- 0 1))
             (ret ("addressof" (mcall (op "*" (@ "position_")) "prefix")))
             (ret ("addressof" (op "[]" (op "*" (@ "position_")) (op "[]" (@ "subs_") (@ "n_")))))))
       (:method "to_suffix" ((first BiIt) (second BiIt)) :void ()
         (op "=" (field (@ "suffix_") "matched") t)
         (op "=" (field (@ "suffix_") "first") first)
         (op "=" (field (@ "suffix_") "second") second)
         (op "=" (@ "result_") ("addressof" (@ "suffix_"))))
       (:method "is_suffix" () :bool (:const t) (ret (p= (@ "result_") ("addressof" (@ "suffix_")))))
       ;; result_ points into this object, not into the one that it was copied from
       (:method "seat" ((other (:ref (:const "regex_token_iterator")))) :void ()
         (cond ((nullp (field other "result_")) (op "=" (@ "result_") (null-ptr)))
               ((mcall other "is_suffix") (op "=" (@ "result_") ("addressof" (@ "suffix_"))))
               (t (op "=" (@ "result_") (mcall this "current")))))
       (:field "position_" "position_iterator")
       (:field "result_" (:ptr (:const "value_type")))
       (:field "suffix_" "value_type")
       (:field "n_" :size)
       (:field "subs_" ("vector" :int))))
    (:alias "cregex_iterator" (:clause "[re.syn]") ("regex_iterator" (:ptr (:const :char))))
    (:alias "wcregex_iterator" (:clause "[re.syn]") ("regex_iterator" (:ptr (:const :wchar))))
    (:alias "sregex_iterator" (:clause "[re.syn]") ("regex_iterator" (:dep "string" "const_iterator")))
    (:alias "wsregex_iterator" (:clause "[re.syn]") ("regex_iterator" (:dep "wstring" "const_iterator")))
    (:alias "cregex_token_iterator" (:clause "[re.syn]") ("regex_token_iterator" (:ptr (:const :char))))
    (:alias "wcregex_token_iterator" (:clause "[re.syn]") ("regex_token_iterator" (:ptr (:const :wchar))))
    (:alias "sregex_token_iterator" (:clause "[re.syn]") ("regex_token_iterator" (:dep "string" "const_iterator")))
    (:alias "wsregex_token_iterator" (:clause "[re.syn]") ("regex_token_iterator" (:dep "wstring" "const_iterator")))
    (:namespace "pmr"
      (:needs :class "polymorphic_allocator" (:header "memory_resource" :clause "[mem.poly.allocator.class]"))
      (:alias "match_results" (:clause "[re.syn]" :template ((:type BiIt)))
        ("std::match_results" BiIt ("polymorphic_allocator" ("std::sub_match" BiIt))))
      (:alias "cmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :char))))
      (:alias "wcmatch" (:clause "[re.syn]") ("match_results" (:ptr (:const :wchar))))
      (:alias "smatch" (:clause "[re.syn]") ("match_results" (:dep "std::string" "const_iterator")))
      (:alias "wsmatch" (:clause "[re.syn]") ("match_results" (:dep "std::wstring" "const_iterator"))))
    (:needs :alias "iter_value_t" (:header "iterator" :clause "[readable.traits]"))
    (:needs :alias "iter_difference_t" (:header "iterator" :clause "[incrementable.traits]"))
    (:namespace "ranges"
      (:needs :object "distance" (:header "ranges" :clause "[range.iter.op.distance]")))))
