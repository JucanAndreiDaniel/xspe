;;;; syncstrm.lisp - <syncstream>: output that threads do not interleave.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "syncstream" (:clause "[syncstream]"
              :uses ("syncstream" "ios" "streambuf" "ostream" "iosfwd" "utility" "memory"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:class "basic_syncbuf" (:clause "[syncstream.syncbuf]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
                             :bases ((:public ("basic_streambuf" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:alias "allocator_type" () Allocator)
       (:alias "streambuf_type" () ("basic_streambuf" charT traits))
       (:ctor () () (:init ("(delegate)" (cast (:ptr "streambuf_type") (null-ptr)))) (progn))
       (:ctor ((obuf (:ptr "streambuf_type"))) (:explicit t) (:init ("(delegate)" obuf (make Allocator))) (progn))
       (:ctor ((obuf (:ptr "streambuf_type")) (a (:ref (:const Allocator)))) () (:init ("wrapped_" obuf) ("buf_" a))
                (progn))
       (:ctor ((other (:rref "basic_syncbuf")))
                (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:dtor (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "operator=" ((rhs (:rref "basic_syncbuf"))) (:ref "basic_syncbuf")
                (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "swap" ((other (:ref "basic_syncbuf")))
                :void (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "emit" () :bool (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "get_wrapped" () (:ptr "streambuf_type") (:const t :noexcept t) (ret (@ "wrapped_")))
       (:method "get_allocator" () "allocator_type" (:const t :noexcept t) (ret (mcall (@ "buf_") "get_allocator")))
       (:method "set_emit_on_sync" ((b :bool)) :void (:noexcept t) (op "=" (@ "emit_on_sync_") b)))
      (:protected
       (:method "sync" () :int (:override t)
         (op "=" (@ "flushed_") t)
         (when (@ "emit_on_sync_")
           (unless (mcall this "emit") (ret (- 0 1))))
         (ret 0)))
      (:private
       (:field "wrapped_" (:ptr "streambuf_type"))
       (:field "buf_" ("basic_string" charT traits Allocator))
       (:field "emit_on_sync_" :bool :default nil)
       (:field "flushed_" :bool :default nil)))
    (:function "swap" ((x (:ref ("basic_syncbuf" charT traits Allocator))) (y
             (:ref ("basic_syncbuf" charT traits Allocator)))) :void
      (:clause "[syncstream.syncbuf.special]" :template ((:type charT) (:type traits
               :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT))))
      (mcall x "swap" y))
    (:class "basic_osyncstream" (:clause "[syncstream.osyncstream]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
                                 :bases ((:public ("basic_ostream" charT traits))))
      (:public
       (:alias "char_type" () charT)
       (:alias "int_type" () (:dep traits "int_type"))
       (:alias "pos_type" () (:dep traits "pos_type"))
       (:alias "off_type" () (:dep traits "off_type"))
       (:alias "traits_type" () traits)
       (:alias "allocator_type" () Allocator)
       (:alias "streambuf_type" () ("basic_streambuf" charT traits))
       (:alias "syncbuf_type" () ("basic_syncbuf" charT traits Allocator))
       (:ctor ((buf (:ptr "streambuf_type")) (a (:ref (:const Allocator)))) ()
         (:init (:base ("basic_ostream" charT traits) ("addressof" (@ "sb_"))) ("sb_" buf a)) (progn))
       (:ctor ((obuf (:ptr "streambuf_type"))) (:explicit t) (:init ("(delegate)" obuf (make Allocator))) (progn))
       (:ctor ((os (:ref ("basic_ostream" charT traits))) (a (:ref (:const Allocator)))) ()
         (:init ("(delegate)" (mcall os "rdbuf") a)) (progn))
       (:ctor ((os (:ref ("basic_ostream" charT traits)))) (:explicit t)
         (:init ("(delegate)" os (make Allocator))) (progn))
       (:ctor ((rhs (:rref "basic_osyncstream"))) (:noexcept t
                :refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:dtor (:defaulted t))
       (:method "operator=" ((rhs (:rref "basic_osyncstream"))) (:ref "basic_osyncstream") (:noexcept t
                :refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "emit" () :void () (unless (mcall (@ "sb_") "emit") (mcall this "setstate" "ios_base::badbit")))
       (:method "get_wrapped" () (:ptr "streambuf_type") (:const t :noexcept t) (ret (mcall (@ "sb_")
                "get_wrapped")))
       (:method "rdbuf" () (:ptr "syncbuf_type") (:const t :noexcept t)
         (ret (cast (:ptr "syncbuf_type") ("addressof" (@ "sb_"))))))
      (:private
       (:field "sb_" "syncbuf_type")))))
