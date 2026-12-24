;;;; sstream.lisp - <sstream>: string streams; the buffer's pointers over its string are not drafted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "sstream" (:clause "[string.streams]"
              :uses ("sstream" "ios" "streambuf" "istream" "ostream" "iosfwd" "utility" "memory"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:needs :class "basic_string_view" (:header "string_view" :clause "[string.view]"))
    (:class "basic_stringbuf" (:clause "[stringbuf]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
                               :bases ((:public ("basic_streambuf" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:alias "allocator_type" () Allocator)
       (:ctor () () (:init ("mode_" (op "|" "ios_base::in" "ios_base::out"))) (progn))
       (:ctor ((which "ios_base::openmode")) (:explicit t) (:init ("mode_" which)) (progn))
       (:ctor ((s (:ref (:const ("basic_string" charT traits Allocator))))
               (which "ios_base::openmode" :default (op "|" "ios_base::in" "ios_base::out")))
         (:explicit t
                  :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:ctor ((rhs (:rref "basic_stringbuf")))
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:ctor ((rhs (:ref (:const "basic_stringbuf")))) (:deleted t))
       (:method "operator=" ((rhs (:ref (:const "basic_stringbuf")))) (:ref "basic_stringbuf") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_stringbuf"))) (:ref "basic_stringbuf")
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "swap" ((rhs (:ref "basic_stringbuf")))
                :void (:refused
                "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "get_allocator" () "allocator_type" (:const t :noexcept t) (ret (mcall (@ "buf_") "get_allocator")))
       (:method "str" () ("basic_string" charT traits Allocator) (:const t
                :ref :lvalue :refused
                "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "str" () ("basic_string" charT traits Allocator)
                (:ref :rvalue :refused
                "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "view" () ("basic_string_view" charT traits) (:const t :noexcept t
                :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "str" ((s (:ref (:const ("basic_string" charT traits Allocator)))))
                :void (:refused
                "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "str" ((s (:rref ("basic_string" charT traits Allocator))))
                :void (:refused
                "not drafted: the get and put pointers over the string, which the draft leaves open")))
      (:protected
       (:method "underflow" () "int_type" (:override t
                :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "pbackfail" ((c "int_type" :default (mcall (make traits) "eof"))) "int_type" (:override t
                :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "overflow" ((c "int_type" :default (mcall (make traits) "eof"))) "int_type" (:override t
                :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "setbuf" ((s (:ptr "char_type")) (n "streamsize")) (:ptr ("basic_streambuf" charT traits))
                (:override t)
         (ret this))
       (:method "seekoff" ((off "off_type") (way "ios_base::seekdir") (which "ios_base::openmode")) "pos_type"
         (:override t
                  :refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "seekpos" ((sp "pos_type") (which "ios_base::openmode")) "pos_type" (:override t
                :refused "not drafted: the get and put pointers over the string, which the draft leaves open")))
      (:private
       (:field "mode_" "ios_base::openmode")
       (:field "buf_" ("basic_string" charT traits Allocator))))
    (:function "swap" ((x (:ref ("basic_stringbuf" charT traits Allocator))) (y
             (:ref ("basic_stringbuf" charT traits Allocator)))) :void
      (:clause "[stringbuf.assign]" :template ((:type charT) (:type traits
               :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT))))
      (mcall x "swap" y))
    (:class "basic_istringstream" (:clause "[istringstream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
              :bases ((:public ("basic_istream" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor () () (:init ("(delegate)" "ios_base::in")) (progn))
       (:ctor ((which "ios_base::openmode")) (:explicit t)
         (:init (:base ("basic_istream" charT traits) ("addressof" (@ "sb_"))) ("sb_" (op "|" which
                  "ios_base::in"))) (progn))
       (:ctor ((s (:ref (:const ("basic_string" charT traits Allocator)))) (which "ios_base::openmode"
                :default "ios_base::in")) (:explicit t)
         (:init (:base ("basic_istream" charT traits) ("addressof" (@ "sb_"))) ("sb_" s (op "|" which
                  "ios_base::in"))) (progn))
       (:ctor ((rhs (:rref "basic_istringstream")))
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:ctor ((rhs (:ref (:const "basic_istringstream")))) (:deleted t))
       (:method "operator=" ((rhs (:ref (:const "basic_istringstream")))) (:ref "basic_istringstream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_istringstream"))) (:ref "basic_istringstream")
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "rdbuf" () (:ptr ("basic_stringbuf" charT traits Allocator)) (:const t)
         (ret (cast (:ptr ("basic_stringbuf" charT traits Allocator)) ("addressof" (@ "sb_")))))
       (:method "str" () ("basic_string" charT traits Allocator) (:const t
                :ref :lvalue) (ret (mcall (@ "sb_") "str")))
       (:method "str" () ("basic_string" charT traits Allocator) (:ref :rvalue) (ret (mcall ("move" (@ "sb_"))
                "str")))
       (:method "view" () ("basic_string_view" charT traits) (:const t :noexcept t) (ret (mcall (@ "sb_") "view")))
       (:method "str" ((s (:ref (:const ("basic_string" charT traits Allocator)))))
                :void () (mcall (@ "sb_") "str" s))
       (:method "str" ((s (:rref ("basic_string" charT traits Allocator))))
                :void () (mcall (@ "sb_") "str" ("move" s)))
       (:method "swap" ((rhs (:ref "basic_istringstream"))) :void ()
         (mcall this "swap_state" rhs)
         (mcall (@ "sb_") "swap" (field rhs "sb_"))))
      (:private
       (:method "swap_state" ((rhs (:ref "basic_istringstream"))) :void (:refused "not drafted: basic_ios::swap"))
       (:field "sb_" ("basic_stringbuf" charT traits Allocator))))
    (:function "swap" ((x (:ref ("basic_istringstream" charT traits Allocator))) (y
             (:ref ("basic_istringstream" charT traits Allocator)))) :void
      (:clause "[istringstream.swap]" :template ((:type charT) (:type traits
               :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT))))
      (mcall x "swap" y))
    (:class "basic_ostringstream" (:clause "[ostringstream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
              :bases ((:public ("basic_ostream" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor () () (:init ("(delegate)" "ios_base::out")) (progn))
       (:ctor ((which "ios_base::openmode")) (:explicit t)
         (:init (:base ("basic_ostream" charT traits) ("addressof" (@ "sb_"))) ("sb_" (op "|" which
                  "ios_base::out"))) (progn))
       (:ctor ((s (:ref (:const ("basic_string" charT traits Allocator)))) (which "ios_base::openmode"
                :default "ios_base::out")) (:explicit t)
         (:init (:base ("basic_ostream" charT traits) ("addressof" (@ "sb_"))) ("sb_" s (op "|" which
                  "ios_base::out"))) (progn))
       (:ctor ((rhs (:rref "basic_ostringstream")))
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:ctor ((rhs (:ref (:const "basic_ostringstream")))) (:deleted t))
       (:method "operator=" ((rhs (:ref (:const "basic_ostringstream")))) (:ref "basic_ostringstream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_ostringstream"))) (:ref "basic_ostringstream")
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "rdbuf" () (:ptr ("basic_stringbuf" charT traits Allocator)) (:const t)
         (ret (cast (:ptr ("basic_stringbuf" charT traits Allocator)) ("addressof" (@ "sb_")))))
       (:method "str" () ("basic_string" charT traits Allocator) (:const t
                :ref :lvalue) (ret (mcall (@ "sb_") "str")))
       (:method "str" () ("basic_string" charT traits Allocator) (:ref :rvalue) (ret (mcall ("move" (@ "sb_"))
                "str")))
       (:method "view" () ("basic_string_view" charT traits) (:const t :noexcept t) (ret (mcall (@ "sb_") "view")))
       (:method "str" ((s (:ref (:const ("basic_string" charT traits Allocator)))))
                :void () (mcall (@ "sb_") "str" s))
       (:method "str" ((s (:rref ("basic_string" charT traits Allocator))))
                :void () (mcall (@ "sb_") "str" ("move" s)))
       (:method "swap" ((rhs (:ref "basic_ostringstream"))) :void ()
         (mcall this "swap_state" rhs)
         (mcall (@ "sb_") "swap" (field rhs "sb_"))))
      (:private
       (:method "swap_state" ((rhs (:ref "basic_ostringstream"))) :void (:refused "not drafted: basic_ios::swap"))
       (:field "sb_" ("basic_stringbuf" charT traits Allocator))))
    (:function "swap" ((x (:ref ("basic_ostringstream" charT traits Allocator))) (y
             (:ref ("basic_ostringstream" charT traits Allocator)))) :void
      (:clause "[ostringstream.swap]" :template ((:type charT) (:type traits
               :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT))))
      (mcall x "swap" y))
    (:class "basic_stringstream" (:clause "[stringstream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
              :bases ((:public ("basic_iostream" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:ctor () () (:init ("(delegate)" (op "|" "ios_base::out" "ios_base::in"))) (progn))
       (:ctor ((which "ios_base::openmode")) (:explicit t)
         (:init (:base ("basic_iostream" charT traits) ("addressof" (@ "sb_"))) ("sb_" which)) (progn))
       (:ctor ((s (:ref (:const ("basic_string" charT traits Allocator)))) (which "ios_base::openmode"
                :default (op "|" "ios_base::out" "ios_base::in"))) (:explicit t)
         (:init (:base ("basic_iostream" charT traits) ("addressof" (@ "sb_"))) ("sb_" s which)) (progn))
       (:ctor ((rhs (:rref "basic_stringstream")))
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:ctor ((rhs (:ref (:const "basic_stringstream")))) (:deleted t))
       (:method "operator=" ((rhs (:ref (:const "basic_stringstream")))) (:ref "basic_stringstream") (:deleted t))
       (:method "operator=" ((rhs (:rref "basic_stringstream"))) (:ref "basic_stringstream")
                (:refused "not drafted: the get and put pointers over the string, which the draft leaves open"))
       (:method "rdbuf" () (:ptr ("basic_stringbuf" charT traits Allocator)) (:const t)
         (ret (cast (:ptr ("basic_stringbuf" charT traits Allocator)) ("addressof" (@ "sb_")))))
       (:method "str" () ("basic_string" charT traits Allocator) (:const t
                :ref :lvalue) (ret (mcall (@ "sb_") "str")))
       (:method "str" () ("basic_string" charT traits Allocator) (:ref :rvalue) (ret (mcall ("move" (@ "sb_"))
                "str")))
       (:method "view" () ("basic_string_view" charT traits) (:const t :noexcept t) (ret (mcall (@ "sb_") "view")))
       (:method "str" ((s (:ref (:const ("basic_string" charT traits Allocator)))))
                :void () (mcall (@ "sb_") "str" s))
       (:method "str" ((s (:rref ("basic_string" charT traits Allocator))))
                :void () (mcall (@ "sb_") "str" ("move" s)))
       (:method "swap" ((rhs (:ref "basic_stringstream"))) :void ()
         (mcall this "swap_state" rhs)
         (mcall (@ "sb_") "swap" (field rhs "sb_"))))
      (:private
       (:method "swap_state" ((rhs (:ref "basic_stringstream"))) :void (:refused "not drafted: basic_ios::swap"))
       (:field "sb_" ("basic_stringbuf" charT traits Allocator))))
    (:function "swap" ((x (:ref ("basic_stringstream" charT traits Allocator))) (y
             (:ref ("basic_stringstream" charT traits Allocator)))) :void
      (:clause "[stringstream.swap]" :template ((:type charT) (:type traits
               :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT))))
      (mcall x "swap" y))))
