;;;; istream.lisp - <istream>: input; the formatted and unformatted functions catch, so are refused.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "istream" (:clause "[input.streams]"
              :uses ("istream" "ostream" "ios" "streambuf" "iosfwd" "utility" "type_traits"))
  (:namespace "std"
    (:class "basic_istream" (:clause "[istream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)))
                             :bases ((:public ("basic_ios" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor ((sb (:ptr ("basic_streambuf" charT traits)))) (:explicit t)
         (mcall this "init" sb))
       (:dtor (:virtual t :override t :defaulted t))
       (:class "sentry" (:clause "[istream.sentry]")
         (:ctor ((is (:ref "basic_istream")) (noskipws :bool :default nil)) (:explicit t
           :refused "not drafted: skipping white space reads the buffer, which can throw"))
         (:method "operator bool" () :bool (:explicit t :const t) (ret (@ "ok_")))
         (:ctor ((s (:ref (:const "sentry")))) (:deleted t))
         (:method "operator=" ((s (:ref (:const "sentry")))) (:ref "sentry") (:deleted t))
         (:field "ok_" :bool))
       (:method "operator>>" ((pf (:ptr (:fn (:ref "basic_istream") (:ref "basic_istream")))))
                (:ref "basic_istream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator>>" ((pf (:ptr (:fn (:ref ("basic_ios" charT traits)) (:ref ("basic_ios" charT traits))))))
                (:ref "basic_istream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator>>" ((pf (:ptr (:fn (:ref "ios_base") (:ref "ios_base"))))) (:ref "basic_istream") ()
         (call pf (deref this))
         (ret (deref this)))
       (:method "operator>>" ((n (:ref :bool))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :short))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :ushort))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :int))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :uint))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :long))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :ulong))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :llong))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :ullong))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :float))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :double))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref :ldouble))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((n (:ref "float16_t"))) (:ref "basic_istream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator>>" ((n (:ref "float32_t"))) (:ref "basic_istream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator>>" ((n (:ref "float64_t"))) (:ref "basic_istream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator>>" ((n (:ref "float128_t"))) (:ref "basic_istream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator>>" ((n (:ref "bfloat16_t"))) (:ref "basic_istream")
                (:refused "not drafted: <stdfloat> names are group 1's"))
       (:method "operator>>" ((p (:ref (:ptr :void)))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "operator>>" ((sb (:ptr ("basic_streambuf" "char_type" traits)))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "gcount" () "streamsize" (:const t) (ret (@ "gcount_")))
       (:method "get" () "int_type"
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "get" ((c (:ref "char_type"))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "get" ((s (:ptr "char_type")) (n "streamsize")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "get" ((s (:ptr "char_type")) (n "streamsize") (delim "char_type")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "get" ((sb (:ref ("basic_streambuf" "char_type" traits)))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "get" ((sb (:ref ("basic_streambuf" "char_type" traits))) (delim "char_type"))
                (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "getline" ((s (:ptr "char_type")) (n "streamsize")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "getline" ((s (:ptr "char_type")) (n "streamsize") (delim "char_type")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "ignore" ((n "streamsize" :default 1) (delim "int_type"
                :default (scall traits "eof"))) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "peek" () "int_type"
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "read" ((s (:ptr "char_type")) (n "streamsize")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "readsome" ((s (:ptr "char_type")) (n "streamsize")) "streamsize"
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "putback" ((c "char_type")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "unget" () (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "sync" ()
                :int (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "tellg" () "pos_type"
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "seekg" ((pos "pos_type")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       (:method "seekg" ((off "off_type") (dir "ios_base::seekdir")) (:ref "basic_istream")
                (:refused
                "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
       )
      (:protected
       (:ctor ((is (:ref (:const "basic_istream")))) (:deleted t))
       (:ctor ((rhs (:rref "basic_istream"))) ()
         (:init ("gcount_" (field rhs "gcount_")))
         (mcall this "move" rhs)
         (op "=" (field rhs "gcount_") 0))
       (:method "operator=" ((rhs (:ref (:const "basic_istream")))) (:ref "basic_istream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_istream"))) (:ref "basic_istream") ()
         (mcall this "swap" rhs)
         (ret (deref this)))
       (:method "swap" ((rhs (:ref "basic_istream"))) :void ()
         (mcall this "swap_state" rhs)
         ("std::swap" (@ "gcount_") (field rhs "gcount_")))
       (:method "swap_state" ((rhs (:ref "basic_istream"))) :void (:refused "not drafted: basic_ios::swap")))
      (:private
       (:field "gcount_" "streamsize" :default 0)))
    (:function "operator>>" ((in (:ref ("basic_istream" charT traits))) (c (:ref charT)))
             (:ref ("basic_istream" charT traits))
      (:clause "[istream.extractors]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((in (:ref ("basic_istream" charT traits))) (s (:ref (:array charT n))))
             (:ref ("basic_istream" charT traits))
      (:clause "[istream.extractors]" :template ((:type charT) (:type traits) (:value n :size))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((in (:ref ("basic_istream" :char traits))) (c (:ref :uchar))) (:ref ("basic_istream"
             :char traits))
      (:clause "[istream.extractors]" :template ((:type traits))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((in (:ref ("basic_istream" :char traits))) (s (:ref (:array :uchar n))))
             (:ref ("basic_istream" :char traits))
      (:clause "[istream.extractors]" :template ((:type traits) (:value n :size))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((in (:ref ("basic_istream" :char traits))) (c
             (:ref :signed-char))) (:ref ("basic_istream" :char traits))
      (:clause "[istream.extractors]" :template ((:type traits))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((in (:ref ("basic_istream" :char traits))) (s (:ref (:array :signed-char n))))
             (:ref ("basic_istream" :char traits))
      (:clause "[istream.extractors]" :template ((:type traits) (:value n :size))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "ws" ((is (:ref ("basic_istream" charT traits)))) (:ref ("basic_istream" charT traits))
      (:clause "[istream.manip]" :template ((:type charT) (:type traits))
       :refused "not drafted: an exception of the input sets badbit, and is rethrown only if exceptions() has it"))
    (:function "operator>>" ((is (:rref Istream)) (x (:rref T))) (:rref Istream)
      (:clause "[istream.rvalue]" :template ((:type Istream) (:type T))
       :requires (requires ((i (:ref Istream)) (v (:ref T))) (:expr (op ">>" i v))))
      (op ">>" is (tcall "forward" (T) x))
      (ret ("move" is)))
    (:class "basic_iostream" (:clause "[iostreamclass]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)))
                              :bases ((:public ("basic_istream" charT traits))
                                       (:public ("basic_ostream" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor ((sb (:ptr ("basic_streambuf" charT traits)))) (:explicit t)
         (:init (:base ("basic_istream" charT traits) sb) (:base ("basic_ostream" charT traits) sb)) (progn))
       (:dtor (:virtual t :override t :defaulted t)))
      (:protected
       (:ctor ((s (:ref (:const "basic_iostream")))) (:deleted t))
       (:ctor ((rhs (:rref "basic_iostream"))) ()
         (:init (:base ("basic_istream" charT traits) ("move" rhs))) (progn))
       (:method "operator=" ((rhs (:ref (:const "basic_iostream")))) (:ref "basic_iostream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_iostream"))) (:ref "basic_iostream") ()
         (mcall this "swap" rhs)
         (ret (deref this)))
       (:method "swap" ((rhs (:ref "basic_iostream"))) :void () (mcall this "swap_state" rhs))
       (:method "swap_state" ((rhs (:ref "basic_iostream"))) :void (:refused "not drafted: basic_ios::swap"))))))
