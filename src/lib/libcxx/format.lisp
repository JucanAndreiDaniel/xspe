;;;; format.lisp - <format>: the declarations, the parse context and format_error. The formatting itself needs
;;;; the parser of the format string, which the draft gives as prose over every standard formatter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "format" (:clause "[format]" :uses ("type_traits" "concepts" "utility" "iterator" "string" "string_view"
                                            "stdexcept" "locale"))
  (:namespace "std"
    (:needs :class "runtime_error" (:header "stdexcept" :clause "[runtime.error]"))
    (:needs :class "locale" (:header "locale" :clause "[locale]"))
    (:needs :class "back_insert_iterator" (:header "iterator" :clause "[back.insert.iterator]"))
    (:needs :concept "output_iterator" (:header "iterator" :clause "[iterator.concept.output]"))
    (:needs :alias "iter_difference_t" (:header "iterator" :clause "[incrementable.traits]"))
    (:class "format_error" (:clause "[format.error]" :bases ((:public "runtime_error")))
      (:ctor ((what_arg (:ref (:const "string")))) (:explicit t)
        (:init (:base "runtime_error" what_arg)))
      (:ctor ((what_arg (:ptr (:const :char)))) (:explicit t)
        (:init (:base "runtime_error" what_arg))))

    (:class "basic_format_parse_context" (:clause "[format.parse.ctx]" :template ((:type CharT)))
      (:alias "char_type" () CharT)
      (:alias "const_iterator" () (:dep ("basic_string_view" CharT) "const_iterator"))
      (:alias "iterator" () "const_iterator")
      (:enum "indexing" (:clause "[format.parse.ctx]" :scoped t) "unknown" "manual" "automatic")
      (:private
       (:field "begin_" "iterator")
       (:field "end_" "iterator")
       (:field "indexing_" "indexing" :default "indexing::unknown")
       (:field "next_arg_id_" :size :default 0)
       (:field "num_args_" :size :default 0))
      (:public
       (:ctor ((fmt ("basic_string_view" CharT)) (num_args :size :default 0)) (:constexpr t :explicit t :noexcept t)
         (:init ("begin_" (mcall fmt "begin")) ("end_" (mcall fmt "end")) ("num_args_" num_args)))
       (:ctor ((x (:ref (:const "basic_format_parse_context")))) (:deleted t))
       (:method "operator=" ((x (:ref (:const "basic_format_parse_context")))) (:ref "basic_format_parse_context")
        (:deleted t))
       (:method "begin" () "const_iterator" (:constexpr t :const t :noexcept t) (ret (@ "begin_")))
       (:method "end" () "const_iterator" (:constexpr t :const t :noexcept t) (ret (@ "end_")))
       (:method "advance_to" ((it "const_iterator")) :void (:constexpr t) (op "=" (@ "begin_") it))
       (:method "next_arg_id" () :size (:constexpr t :throws ("format_error"))
         (when (op "==" (@ "indexing_") "indexing::manual")
           (throw (make "format_error" (text "manual to automatic argument indexing"))))
         (op "=" (@ "indexing_") "indexing::automatic")
         (let ((id (@ "next_arg_id_")))
           (declare (type :size id))
           (op "=" (@ "next_arg_id_") (+ id 1))
           (ret id)))
       (:method "check_arg_id" ((id :size)) :void (:constexpr t :throws ("format_error"))
         (when (op "==" (@ "indexing_") "indexing::automatic")
           (throw (make "format_error" (text "automatic to manual argument indexing"))))
         (op "=" (@ "indexing_") "indexing::manual"))))
    (:alias "format_parse_context" (:clause "[format.syn]") ("basic_format_parse_context" :char))
    (:alias "wformat_parse_context" (:clause "[format.syn]") ("basic_format_parse_context" :wchar))

    (:class "basic_format_string" (:clause "[format.fmt.string]" :template ((:type CharT) (:pack Args)) :key :struct)
      (:private
       (:field "str_" ("basic_string_view" CharT)))
      (:public
       (:ctor ((s (:ref (:const T)))) (:consteval t :template ((:type T)) :requires
                                       ("convertible_to" (:ref (:const T)) ("basic_string_view" CharT))
                                       :refused "needs the compile-time check of the format string"))
       (:method "get" () ("basic_string_view" CharT) (:constexpr t :const t :noexcept t) (ret (@ "str_")))))
    (:alias "format_string" (:clause "[format.syn]" :template ((:pack Args)))
      ("basic_format_string" :char (:pack ("type_identity_t" Args))))
    (:alias "wformat_string" (:clause "[format.syn]" :template ((:pack Args)))
      ("basic_format_string" :wchar (:pack ("type_identity_t" Args))))
    (:needs :alias "type_identity_t" (:header "type_traits" :clause "[meta.trans.other]"))

    (:class "formatter" (:clause "[format.formatter.spec]" :template
                         ((:type T) (:type CharT :default :char)) :key :struct
                         :refused "the primary template is the disabled specialisation"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:char CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:bool CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:int CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:uint CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:llong CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:ullong CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:float CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:double CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:ldouble CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         ((:ptr (:const :char)) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:nullptr CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT) (:type Traits))
                         :specializes (("basic_string_view" CharT Traits) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT) (:type Traits) (:type Allocator))
                         :specializes (("basic_string" CharT Traits Allocator) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:uchar CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:short CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:ushort CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:long CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         (:ulong CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         ((:ptr :char) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         ((:ptr :void) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:class "formatter" (:clause "[format.formatter.spec]" :template ((:type CharT)) :specializes
                         ((:ptr (:const :void)) CharT) :key :struct
                         :refused "needs the standard format specification parser"))
    (:concept "formattable" (:clause "[format.formattable]" :template ((:type T) (:type CharT)))
      (requires ((f ("formatter" ("remove_cvref_t" T) CharT)) (pc (:ref ("basic_format_parse_context" CharT))))
        (:expr (mcall f "parse" pc))))
    (:class "basic_format_context" (:clause "[format.context]" :template ((:type Out) (:type CharT))
                                    :refused "holds type-erased arguments: needs a union over the handle types"))
    (:class "basic_format_arg" (:clause "[format.arg]" :template ((:type Context))
                                :refused "a variant with a type-erasing handle"))
    (:class "basic_format_args" (:clause "[format.args]" :template ((:type Context))
                                 :refused "views the argument store"))
    (:alias "format_context" (:clause "[format.syn]")
      ("basic_format_context" ("back_insert_iterator" "string") :char))
    (:alias "wformat_context" (:clause "[format.syn]")
      ("basic_format_context" ("back_insert_iterator" "wstring") :wchar))
    (:alias "format_args" (:clause "[format.syn]") ("basic_format_args" "format_context"))
    (:alias "wformat_args" (:clause "[format.syn]") ("basic_format_args" "wformat_context"))
    (:enum "range_format" (:clause "[format.range.fmtkind]" :scoped t)
      "disabled" "map" "set" "sequence" "string" "debug_string")
    (:class "range_formatter" (:clause "[format.range.formatter]" :template ((:type T) (:type CharT :default :char))
                               :refused "needs the standard format specification parser"))
    (:function "vformat" ((fmt "string_view") (args "format_args")) "string"
      (:clause "[format.functions]" :refused "needs the format string parser and the argument store"))
    (:function "vformat_to" ((out Out) (fmt "string_view") (args "format_args")) Out
      (:clause "[format.functions]" :template ((:type Out :is
                                                ("output_iterator"
                                                 (:ref (:const :char))))) :refused
                                                   "needs the format string parser and the argument store"))
    (:function "vformat" ((loc (:ref (:const "locale"))) (fmt "string_view") (args "format_args")) "string"
      (:clause "[format.functions]" :refused "needs the format string parser and the argument store"))
    (:function "vformat_to" ((loc (:ref (:const "locale"))) (out Out) (fmt "string_view") (args "format_args")) Out
      (:clause "[format.functions]" :template ((:type Out :is
                                                ("output_iterator"
                                                 (:ref (:const :char))))) :refused
                                                   "needs the format string parser and the argument store"))
    (:function "vformat" ((fmt "wstring_view") (args "wformat_args")) "wstring"
      (:clause "[format.functions]" :refused "needs the format string parser and the argument store"))
    (:function "vformat_to" ((out Out) (fmt "wstring_view") (args "wformat_args")) Out
      (:clause "[format.functions]" :template ((:type Out :is
                                                ("output_iterator"
                                                 (:ref (:const :wchar))))) :refused
                                                   "needs the format string parser and the argument store"))
    (:function "vformat" ((loc (:ref (:const "locale"))) (fmt "wstring_view") (args "wformat_args")) "wstring"
      (:clause "[format.functions]" :refused "needs the format string parser and the argument store"))
    (:function "vformat_to" ((loc (:ref (:const "locale"))) (out Out) (fmt "wstring_view") (args "wformat_args")) Out
      (:clause "[format.functions]" :template ((:type Out :is
                                                ("output_iterator"
                                                 (:ref (:const :wchar))))) :refused
                                                   "needs the format string parser and the argument store"))
    (:function "format" ((fmt ("format_string" (:pack Args))) (args (:pack (:rref Args)))) "string"
      (:clause "[format.functions]" :template ((:pack Args)))
      (ret ("vformat" (mcall fmt "get") ("make_format_args" (expand args)))))
    (:function "format_to" ((out Out) (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args)))) Out
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :char)))) (:pack Args)))
      (ret ("vformat_to" ("std::move" out) (mcall fmt "get") ("make_format_args" (expand args)))))
    (:function "format_to_n" ((out Out) (n ("iter_difference_t" Out)) (fmt ("format_string" (:pack Args)))
                              (args (:pack (:rref Args))))
        ("format_to_n_result" Out)
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :char)))) (:pack Args))
       :refused "needs a truncating output iterator over the formatting"))
    (:function "formatted_size" ((fmt ("format_string" (:pack Args))) (args (:pack (:rref Args)))) :size
      (:clause "[format.functions]" :template ((:pack Args)) :refused
       "needs a counting output iterator over the formatting"))
    (:function "format" ((loc (:ref (:const "locale"))) (fmt ("format_string" (:pack Args)))
                         (args (:pack (:rref Args)))) "string"
      (:clause "[format.functions]" :template ((:pack Args)))
      (ret ("vformat" loc (mcall fmt "get") ("make_format_args" (expand args)))))
    (:function "format_to" ((out Out) (loc (:ref (:const "locale"))) (fmt ("format_string" (:pack Args)))
                            (args (:pack (:rref Args)))) Out
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :char)))) (:pack Args)))
      (ret ("vformat_to" ("std::move" out) loc (mcall fmt "get") ("make_format_args" (expand args)))))
    (:function "format_to_n" ((out Out) (n ("iter_difference_t" Out)) (loc (:ref (:const "locale")))
                              (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args))))
        ("format_to_n_result" Out)
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :char)))) (:pack Args))
       :refused "needs a truncating output iterator over the formatting"))
    (:function "formatted_size" ((loc (:ref (:const "locale"))) (fmt ("format_string" (:pack Args)))
                                 (args (:pack (:rref Args)))) :size
      (:clause "[format.functions]" :template ((:pack Args)) :refused
       "needs a counting output iterator over the formatting"))
    (:function "format" ((fmt ("wformat_string" (:pack Args))) (args (:pack (:rref Args)))) "wstring"
      (:clause "[format.functions]" :template ((:pack Args)))
      (ret ("vformat" (mcall fmt "get") ("make_wformat_args" (expand args)))))
    (:function "format_to" ((out Out) (fmt ("wformat_string" (:pack Args))) (args (:pack (:rref Args)))) Out
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :wchar)))) (:pack Args)))
      (ret ("vformat_to" ("std::move" out) (mcall fmt "get") ("make_wformat_args" (expand args)))))
    (:function "format_to_n" ((out Out) (n ("iter_difference_t" Out)) (fmt ("wformat_string" (:pack Args)))
                              (args (:pack (:rref Args))))
        ("format_to_n_result" Out)
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :wchar)))) (:pack Args))
       :refused "needs a truncating output iterator over the formatting"))
    (:function "formatted_size" ((fmt ("wformat_string" (:pack Args))) (args (:pack (:rref Args)))) :size
      (:clause "[format.functions]" :template ((:pack Args)) :refused
       "needs a counting output iterator over the formatting"))
    (:function "format" ((loc (:ref (:const "locale"))) (fmt ("wformat_string" (:pack Args)))
                         (args (:pack (:rref Args)))) "wstring"
      (:clause "[format.functions]" :template ((:pack Args)))
      (ret ("vformat" loc (mcall fmt "get") ("make_wformat_args" (expand args)))))
    (:function "format_to" ((out Out) (loc (:ref (:const "locale"))) (fmt ("wformat_string" (:pack Args)))
                            (args (:pack (:rref Args)))) Out
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :wchar)))) (:pack Args)))
      (ret ("vformat_to" ("std::move" out) loc (mcall fmt "get") ("make_wformat_args" (expand args)))))
    (:function "format_to_n" ((out Out) (n ("iter_difference_t" Out)) (loc (:ref (:const "locale")))
                              (fmt ("wformat_string" (:pack Args))) (args (:pack (:rref Args))))
        ("format_to_n_result" Out)
      (:clause "[format.functions]" :template ((:type Out :is ("output_iterator" (:ref (:const :wchar)))) (:pack Args))
       :refused "needs a truncating output iterator over the formatting"))
    (:function "formatted_size" ((loc (:ref (:const "locale"))) (fmt ("wformat_string" (:pack Args)))
                                 (args (:pack (:rref Args)))) :size
      (:clause "[format.functions]" :template ((:pack Args)) :refused
       "needs a counting output iterator over the formatting"))
    (:class "format_to_n_result" (:clause "[format.syn]" :template ((:type Out)) :key :struct)
      (:field "out" Out)
      (:field "size" ("iter_difference_t" Out)))
    (:function "make_format_args" ((fmt_args (:pack (:rref Args)))) :auto
      (:clause "[format.arg.store]" :template ((:type Context :default "format_context") (:pack Args))
       :refused "makes the exposition-only argument store"))
    (:function "make_wformat_args" ((args (:pack (:rref Args)))) :auto
      (:clause "[format.arg.store]" :template ((:pack Args)) :refused "makes the exposition-only argument store"))
    (:function "visit_format_arg" ((vis (:rref Visitor)) (arg ("basic_format_arg" Context))) :decltype-auto
      (:clause "[format.arg]" :template ((:type Visitor) (:type Context)) :refused "visits the argument's variant"))))
