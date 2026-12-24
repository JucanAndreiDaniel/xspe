;;;; print.lisp - <print>: formatting into a C stream.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "print" (:clause "[print.syn]" :uses ("print" "cstdio" "utility"))
  (:namespace "std"
    (:needs :alias "format_string" (:header "format" :clause "[format.fmt.string]"))
    (:needs :alias "format_args" (:header "format" :clause "[format.arguments]"))
    (:needs :alias "string_view" (:header "string_view" :clause "[string.view]"))
    (:needs :function "format" (:header "format" :clause "[format.functions]"))
    (:needs :function "make_format_args" (:header "format" :clause "[format.arg.store]"))
    (:function "print" ((fmt ("format_string" (:pack Args))) (args (:pack (:rref Args)))) :void
      (:clause "[print.fun]" :template ((:pack Args)))
      ("vprint_unicode" "stdout" (mcall fmt "get") ("make_format_args" (expand args))))
    (:function "print" ((stream (:ptr "FILE")) (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args))))
             :void
      (:clause "[print.fun]" :template ((:pack Args)))
      ("vprint_unicode" stream (mcall fmt "get") ("make_format_args" (expand args))))
    (:function "println" ((fmt ("format_string" (:pack Args))) (args (:pack (:rref Args)))) :void
      (:clause "[print.fun]" :template ((:pack Args)))
      ("println" "stdout" fmt (expand (tcall "forward" (Args) args))))
    (:function "println" ((stream (:ptr "FILE")) (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args))))
             :void
      (:clause "[print.fun]" :template ((:pack Args)))
      ("std::print" stream (text "{}
") ("format" fmt (expand (tcall "forward" (Args) args)))))
    (:function "vprint_unicode" ((fmt "string_view") (args "format_args")) :void
      (:clause "[print.fun]")
      ("vprint_unicode" "stdout" fmt args))
    (:function "vprint_unicode" ((stream (:ptr "FILE")) (fmt "string_view") (args "format_args")) :void
      (:clause "[print.fun]" :refused "system: write to a C stream, and to a terminal's native Unicode writing"))
    (:function "vprint_nonunicode" ((fmt "string_view") (args "format_args")) :void
      (:clause "[print.fun]")
      ("vprint_nonunicode" "stdout" fmt args))
    (:function "vprint_nonunicode" ((stream (:ptr "FILE")) (fmt "string_view") (args "format_args")) :void
      (:clause "[print.fun]" :refused "system: write to a C stream"))))
