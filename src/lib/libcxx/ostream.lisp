;;;; ostream.lisp - <ostream>: output; the formatted and unformatted functions catch, so are refused.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "ostream" (:clause "[output.streams]"
              :uses ("ostream" "ios" "streambuf" "iosfwd" "utility" "memory" "type_traits" "stdfloat"))
  (:namespace "std"
    (:class "basic_ostream" (:clause "[ostream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)))
                             :bases ((:public ("basic_ios" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor ((sb (:ptr ("basic_streambuf" "char_type" traits)))) (:explicit t)
         (mcall this "init" sb))
       (:dtor (:virtual t :override t :defaulted t))
       (:class "sentry" (:clause "[ostream.sentry]")
         (:ctor ((os (:ref "basic_ostream"))) (:explicit t)
           (:init ("os_" os) ("ok_" nil))
           (when (and (mcall os "good") (not (nullp (mcall os "tie"))))
             (mcall (deref (mcall os "tie")) "flush"))
           (if (mcall os "good")
               (op "=" (@ "ok_") t)
               (mcall os "setstate" "ios_base::failbit")))
         (:dtor (:refused "not drafted: a flush for unitbuf whose exception must not leave"))
         (:method "operator bool" () :bool (:explicit t :const t) (ret (@ "ok_")))
         (:ctor ((s (:ref (:const "sentry")))) (:deleted t))
         (:method "operator=" ((s (:ref (:const "sentry")))) (:ref "sentry") (:deleted t))
         (:field "os_" (:ref "basic_ostream"))
         (:field "ok_" :bool))
       (:method "operator<<" ((pf (:ptr (:fn (:ref "basic_ostream") (:ref "basic_ostream")))))
                (:ref "basic_ostream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator<<" ((pf (:ptr (:fn (:ref ("basic_ios" charT traits)) (:ref ("basic_ios" charT traits))))))
                (:ref "basic_ostream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator<<" ((pf (:ptr (:fn (:ref "ios_base") (:ref "ios_base"))))) (:ref "basic_ostream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator<<" ((val :bool)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :short)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :ushort)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :int)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :uint)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :long)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :ulong)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :llong)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :ullong)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :float)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :double)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val :ldouble)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val (:ptr (:const :void)))) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val (:ptr (:const (:volatile :void))))) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((val "float16_t")) (:ref "basic_ostream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator<<" ((val "float32_t")) (:ref "basic_ostream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator<<" ((val "float64_t")) (:ref "basic_ostream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator<<" ((val "float128_t")) (:ref "basic_ostream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator<<" ((val "bfloat16_t")) (:ref "basic_ostream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator<<" ((p :nullptr)) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator<<" ((sb (:ptr ("basic_streambuf" "char_type" traits)))) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "put" ((c "char_type")) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "write" ((s (:ptr (:const "char_type"))) (n "streamsize")) (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "flush" () (:ref "basic_ostream")
                (:refused
                "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
       (:method "tellp" () "pos_type" ()
         (if (mcall this "fail")
             (ret (make "pos_type" (- 0 1)))
             (ret (mcall (deref (mcall this "rdbuf")) "pubseekoff" 0 "ios_base::cur" "ios_base::out"))))
       (:method "seekp" ((pos "pos_type")) (:ref "basic_ostream") ()
         (unless (mcall this "fail")
           (when (op "==" (mcall (deref (mcall this "rdbuf")) "pubseekpos" pos "ios_base::out")
                     (make "pos_type" (make "off_type" (- 0 1))))
             (mcall this "setstate" "ios_base::failbit")))
         (ret (deref this)))
       (:method "seekp" ((off "off_type") (dir "ios_base::seekdir")) (:ref "basic_ostream") ()
         (unless (mcall this "fail")
           (when (op "==" (mcall (deref (mcall this "rdbuf")) "pubseekoff" off dir "ios_base::out")
                     (make "pos_type" (make "off_type" (- 0 1))))
             (mcall this "setstate" "ios_base::failbit")))
         (ret (deref this))))
      (:protected
       (:ctor ((os (:ref (:const "basic_ostream")))) (:deleted t))
       (:ctor ((rhs (:rref "basic_ostream"))) () (mcall this "move" rhs))
       (:method "operator=" ((rhs (:ref (:const "basic_ostream")))) (:ref "basic_ostream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_ostream"))) (:ref "basic_ostream") ()
         (mcall this "swap" rhs)
         (ret (deref this)))
       (:method "swap" ((rhs (:ref "basic_ostream"))) :void () (mcall this "swap_state" rhs))
       (:method "swap_state" ((rhs (:ref "basic_ostream"))) :void (:refused "not drafted: basic_ios::swap"))))
    (:function "operator<<" ((out (:ref ("basic_ostream" charT traits))) (c charT))
             (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.inserters.character]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" charT traits))) (s (:ptr (:const charT))))
             (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.inserters.character]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" charT traits))) (c
             :char)) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.inserters.character]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" charT traits))) (s
             (:ptr (:const :char)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.inserters.character]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :signed-char)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :signed-char)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :uchar)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :uchar)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits))
       :refused "not drafted: an exception of the output sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :char8)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :char8)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (c :char8)) (:ref ("basic_ostream"
             :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (s
             (:ptr (:const :char8)))) (:ref ("basic_ostream" :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :char16)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :char16)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (c :char16)) (:ref ("basic_ostream"
             :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (s
             (:ptr (:const :char16)))) (:ref ("basic_ostream" :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :char32)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :char32)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (c :char32)) (:ref ("basic_ostream"
             :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :wchar traits))) (s
             (:ptr (:const :char32)))) (:ref ("basic_ostream" :wchar traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (c :wchar)) (:ref ("basic_ostream"
             :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "operator<<" ((out (:ref ("basic_ostream" :char traits))) (s
             (:ptr (:const :wchar)))) (:ref ("basic_ostream" :char traits))
      (:clause "[ostream.inserters.character]" :template ((:type traits)) :deleted t))
    (:function "endl" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits)))
      (mcall os "put" (mcall os "widen" (deref (text "
"))))
      (mcall os "flush")
      (ret os))
    (:function "ends" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits)))
      (mcall os "put" (make charT))
      (ret os))
    (:function "flush" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits)))
      (mcall os "flush")
      (ret os))
    (:function "emit_on_flush" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits))
       :refused "form: no dynamic_cast to a basic_syncbuf"))
    (:function "noemit_on_flush" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits))
       :refused "form: no dynamic_cast to a basic_syncbuf"))
    (:function "flush_emit" ((os (:ref ("basic_ostream" charT traits)))) (:ref ("basic_ostream" charT traits))
      (:clause "[ostream.manip]" :template ((:type charT) (:type traits))
       :refused "form: no dynamic_cast to a basic_syncbuf"))
    (:function "operator<<" ((os (:rref Ostream)) (x (:ref (:const T)))) (:rref Ostream)
      (:clause "[ostream.rvalue]" :template ((:type Ostream) (:type T))
       :requires (requires ((o (:ref Ostream)) (v (:ref (:const T)))) (:expr (op "<<" o v))))
      (op "<<" os x)
      (ret ("move" os)))
    (:function "vprint_unicode" ((os (:ref "ostream")) (fmt "string_view") (args "format_args")) :void
      (:clause "[ostream.formatted.print]" :refused "system: a terminal's native Unicode writing"))
    (:function "vprint_nonunicode" ((os (:ref "ostream")) (fmt "string_view") (args "format_args")) :void
      (:clause "[ostream.formatted.print]" :refused "not drafted: a formatted output function of the stream"))
    (:function "print" ((os (:ref "ostream")) (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args))))
             :void
      (:clause "[ostream.formatted.print]" :template ((:pack Args)))
      ;; the literal encoding is UTF-8, a choice of xcc
      ("vprint_unicode" os (mcall fmt "get") ("make_format_args" (expand args))))
    (:function "println" ((os (:ref "ostream")) (fmt ("format_string" (:pack Args))) (args (:pack (:rref Args))))
             :void
      (:clause "[ostream.formatted.print]" :template ((:pack Args)))
      ("print" os (text "{}
") ("format" fmt (expand (tcall "forward" (Args) args)))))
    (:needs :alias "string_view" (:header "string_view" :clause "[string.view]"))
    (:needs :alias "format_args" (:header "format" :clause "[format.arguments]"))
    (:needs :alias "format_string" (:header "format" :clause "[format.fmt.string]"))
    (:needs :function "format" (:header "format" :clause "[format.functions]"))
    (:needs :function "make_format_args" (:header "format" :clause "[format.arg.store]"))
    (:needs :alias "float16_t" (:header "stdfloat" :clause "[basic.extended.fp]"))
    (:needs :alias "float32_t" (:header "stdfloat" :clause "[basic.extended.fp]"))
    (:needs :alias "float64_t" (:header "stdfloat" :clause "[basic.extended.fp]"))
    (:needs :alias "float128_t" (:header "stdfloat" :clause "[basic.extended.fp]"))
    (:needs :alias "bfloat16_t" (:header "stdfloat" :clause "[basic.extended.fp]"))))
