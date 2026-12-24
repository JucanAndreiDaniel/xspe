;;;; strstrm.lisp - <strstream>: the deprecated streams over arrays of char.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [depr.str.strstreams]: names, parameters, explicit, defaults and the stream classes'
;;;; behaviour. Not checked: anything by a C++ compiler. The modes of strstreambuf and its virtuals are not drafted.

(in-package :libcxx)

(defcxx "strstream" (:clause "[depr.str.strstreams]"
              :uses ("strstream" "ios" "streambuf" "istream" "ostream" "iosfwd" "utility" "memory"))
  (:namespace "std"
    (:class "strstreambuf" (:clause "[depr.strstreambuf]" :bases ((:public ("basic_streambuf" :char))))
      (:public
       (:ctor () () (:init ("(delegate)" 0)) (progn))
       (:ctor ((alsize "streamsize")) (:explicit t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:ctor ((palloc (:ptr (:fn (:ptr :void) :size))) (pfree
                (:ptr (:fn :void (:ptr :void))))) (:refused
                "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:ctor ((gnext (:ptr :char)) (n "streamsize") (pbeg (:ptr :char) :default (null-ptr)))
                (:refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:ctor ((gnext (:ptr (:const :char))) (n "streamsize"))
                (:refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:ctor ((gnext (:ptr :signed-char)) (n "streamsize") (pbeg (:ptr :signed-char) :default (null-ptr))) ()
         (:init ("(delegate)" (cast (:ptr :char) gnext) n (cast (:ptr :char) pbeg))) (progn))
       (:ctor ((gnext (:ptr (:const :signed-char))) (n "streamsize")) ()
         (:init ("(delegate)" (cast (:ptr (:const :char)) gnext) n)) (progn))
       (:ctor ((gnext (:ptr :uchar)) (n "streamsize") (pbeg (:ptr :uchar) :default (null-ptr))) ()
         (:init ("(delegate)" (cast (:ptr :char) gnext) n (cast (:ptr :char) pbeg))) (progn))
       (:ctor ((gnext (:ptr (:const :uchar))) (n "streamsize")) ()
         (:init ("(delegate)" (cast (:ptr (:const :char)) gnext) n)) (progn))
       (:dtor (:virtual t :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "freeze" ((freezefl :bool :default t))
                :void (:refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "str" () (:ptr :char) () (mcall this "freeze") (ret (mcall this "gptr_begin")))
       (:method "pcount" () :int (:const t)
         (if (nullp (mcall this "pptr"))
             (ret 0)
             (ret (cast :int (p- (mcall this "pptr") (mcall this "pbase")))))))
      (:protected
       (:method "overflow" ((c :int :default (- 0 1))) :int (:override t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "pbackfail" ((c :int :default (- 0 1))) :int (:override t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "underflow" () :int (:override t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "seekoff" ((off "streamoff") (way "ios_base::seekdir")
                           (which "ios_base::openmode" :default (op "|" "ios_base::in" "ios_base::out")))
                             "streampos"
         (:override t :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "seekpos" ((sp "streampos") (which "ios_base::openmode" :default
                                             (op "|" "ios_base::in" "ios_base::out"))) "streampos" (:override t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]"))
       (:method "setbuf" ((s (:ptr :char)) (n "streamsize")) (:ptr ("basic_streambuf" :char)) (:override t
                :refused "not drafted: the array's growth and freezing in [depr.strstreambuf]")))
      (:private
       (:method "gptr_begin" () (:ptr :char) (:const t) (ret (mcall this "eback")))))
    (:class "istrstream" (:clause "[depr.istrstream]" :bases ((:public ("basic_istream" :char))))
      (:public
       (:ctor ((s (:ptr (:const :char)))) (:explicit t)
         (:init (:base ("basic_istream" :char) ("addressof" (@ "sb_"))) ("sb_" s 0)) (progn))
       (:ctor ((s (:ptr :char))) (:explicit t)
         (:init (:base ("basic_istream" :char) ("addressof" (@ "sb_"))) ("sb_" s 0)) (progn))
       (:ctor ((s (:ptr (:const :char))) (n "streamsize")) ()
         (:init (:base ("basic_istream" :char) ("addressof" (@ "sb_"))) ("sb_" s n)) (progn))
       (:ctor ((s (:ptr :char)) (n "streamsize")) ()
         (:init (:base ("basic_istream" :char) ("addressof" (@ "sb_"))) ("sb_" s n)) (progn))
       (:dtor (:virtual t :defaulted t))
       (:method "rdbuf" () (:ptr "strstreambuf") (:const t)
         (ret (cast (:ptr "strstreambuf") ("addressof" (@ "sb_")))))
       (:method "str" () (:ptr :char) () (ret (mcall (@ "sb_") "str"))))
      (:private
       (:field "sb_" "strstreambuf")))
    (:class "ostrstream" (:clause "[depr.ostrstream]" :bases ((:public ("basic_ostream" :char))))
      (:public
       (:ctor () ()
         (:init (:base ("basic_ostream" :char) ("addressof" (@ "sb_"))) ("sb_")) (progn))
       (:ctor ((s (:ptr :char)) (n :int) (mode "ios_base::openmode" :default "ios_base::out")) ()
         (:init (:base ("basic_ostream" :char) ("addressof" (@ "sb_")))
          ("sb_" s n (if (= (op "&" mode "ios_base::app") 0) s (p+ s (lc-strlen s))))) (progn))
       (:dtor (:virtual t :defaulted t))
       (:method "rdbuf" () (:ptr "strstreambuf") (:const t)
         (ret (cast (:ptr "strstreambuf") ("addressof" (@ "sb_")))))
       (:method "freeze" ((freezefl :bool :default t)) :void () (mcall (@ "sb_") "freeze" freezefl))
       (:method "pcount" () :int (:const t) (ret (mcall (@ "sb_") "pcount")))
       (:method "str" () (:ptr :char) () (ret (mcall (@ "sb_") "str"))))
      (:private
       (:field "sb_" "strstreambuf")))
    (:class "strstream" (:clause "[depr.strstream]" :bases ((:public ("basic_iostream" :char))))
      (:public
       (:alias "char_type" () :char)
       (:alias "int_type" () (:dep ("char_traits" :char) "int_type"))
       (:alias "pos_type" () (:dep ("char_traits" :char) "pos_type"))
       (:alias "off_type" () (:dep ("char_traits" :char) "off_type"))
       (:ctor () ()
         (:init (:base ("basic_iostream" :char) ("addressof" (@ "sb_"))) ("sb_")) (progn))
       (:ctor ((s (:ptr :char)) (n :int) (mode "ios_base::openmode" :default
                                          (op "|" "ios_base::in" "ios_base::out"))) ()
         (:init (:base ("basic_iostream" :char) ("addressof" (@ "sb_")))
          ("sb_" s n (if (= (op "&" mode "ios_base::app") 0) s (p+ s (lc-strlen s))))) (progn))
       (:dtor (:virtual t :defaulted t))
       (:method "rdbuf" () (:ptr "strstreambuf") (:const t)
         (ret (cast (:ptr "strstreambuf") ("addressof" (@ "sb_")))))
       (:method "freeze" ((freezefl :bool :default t)) :void () (mcall (@ "sb_") "freeze" freezefl))
       (:method "pcount" () :int (:const t) (ret (mcall (@ "sb_") "pcount")))
       (:method "str" () (:ptr :char) () (ret (mcall (@ "sb_") "str"))))
      (:private
       (:field "sb_" "strstreambuf")))))
