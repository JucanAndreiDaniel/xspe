;;;; syncstrm.lisp - <syncstream>: output that threads do not interleave.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [syncstream]: names, parameters, explicit, noexcept and behaviour. Not checked: anything
;;;; by a C++ compiler. emit is not drafted (a lock for each wrapped buffer). syncbuf_base, its two virtuals and the
;;;; overrides of overflow and xsputn are exposition names.

(in-package :libcxx)

(defcxx "syncstream" (:clause "[syncstream]"
              :uses ("syncstream" "ios" "streambuf" "ostream" "iosfwd" "utility" "memory"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    ;; [ostream.manip] allows an intermediate base, through which a manipulator reaches a basic_syncbuf of any
    ;; allocator
    (:class "syncbuf_base" (:clause "[ostream.manip]")
      (:public
       (:method "emit_on_sync_erased" ((b :bool)) :void (:virtual t :pure t))
       (:method "emit_erased" () :bool (:virtual t :pure t))))
    (:class "basic_syncbuf" (:clause "[syncstream.syncbuf]" :template ((:type charT) (:type traits
             :default ("char_traits" charT)) (:type Allocator :default ("allocator" charT)))
                             :bases ((:public "syncbuf_base") (:public ("basic_streambuf" charT traits))))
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
       (:ctor ((other (:rref "basic_syncbuf"))) ()
         (:init (:base ("basic_streambuf" charT traits) other)
                ("wrapped_" ("std::exchange" (field other "wrapped_") (cast (:ptr "streambuf_type") (null-ptr))))
                ("buf_" ("move" (field other "buf_")))
                ("emit_on_sync_" (field other "emit_on_sync_"))
                ("flushed_" (field other "flushed_")))
         (mcall (field other "buf_") "clear"))
       (:dtor () (try (mcall this "emit") (:catch :all)))
       (:method "operator=" ((rhs (:rref "basic_syncbuf"))) (:ref "basic_syncbuf") ()
         (mcall this "emit")
         (mcall this "assign_base" rhs)
         (op "=" (@ "wrapped_") ("std::exchange" (field rhs "wrapped_") (cast (:ptr "streambuf_type") (null-ptr))))
         (op "=" (@ "buf_") ("move" (field rhs "buf_")))
         (op "=" (@ "emit_on_sync_") (field rhs "emit_on_sync_"))
         (op "=" (@ "flushed_") (field rhs "flushed_"))
         (mcall (field rhs "buf_") "clear")
         (ret (deref this)))
       (:method "swap" ((other (:ref "basic_syncbuf"))) :void ()
         (mcall this "swap_base" other)
         ("std::swap" (@ "wrapped_") (field other "wrapped_"))
         ("std::swap" (@ "buf_") (field other "buf_"))
         ("std::swap" (@ "emit_on_sync_") (field other "emit_on_sync_"))
         ("std::swap" (@ "flushed_") (field other "flushed_")))
       (:method "emit" () :bool (:refused "system: the transfer to the wrapped buffer is atomic among threads"))
       (:method "get_wrapped" () (:ptr "streambuf_type") (:const t :noexcept t) (ret (@ "wrapped_")))
       (:method "get_allocator" () "allocator_type" (:const t :noexcept t) (ret (mcall (@ "buf_") "get_allocator")))
       (:method "set_emit_on_sync" ((b :bool)) :void (:noexcept t) (op "=" (@ "emit_on_sync_") b)))
      (:protected
       (:method "sync" () :int (:override t)
         (op "=" (@ "flushed_") t)
         (when (@ "emit_on_sync_")
           (unless (mcall this "emit") (ret (- 0 1))))
         (ret 0))
       ;; exposition: with no put area, what is written comes here and is kept until emit
       (:method "overflow" ((c "int_type" :default (scall traits "eof"))) "int_type" (:override t)
         (unless (scall traits "eq_int_type" c (scall traits "eof"))
           (mcall (@ "buf_") "push_back" (scall traits "to_char_type" c)))
         (ret (scall traits "not_eof" c)))
       (:method "xsputn" ((s (:ptr (:const "char_type"))) (n "streamsize")) "streamsize" (:override t)
         (mcall (@ "buf_") "append" s n)
         (ret n))
       (:method "emit_on_sync_erased" ((b :bool)) :void (:override t) (mcall this "set_emit_on_sync" b))
       (:method "emit_erased" () :bool (:override t) (ret (mcall this "emit"))))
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
       (:ctor ((rhs (:rref "basic_osyncstream"))) (:noexcept t)
         (:init (:base ("basic_ostream" charT traits) ("move" rhs)) ("sb_" ("move" (field rhs "sb_"))))
         (mcall this "set_rdbuf" ("addressof" (@ "sb_"))))
       (:dtor (:defaulted t))
       (:method "operator=" ((rhs (:rref "basic_osyncstream"))) (:ref "basic_osyncstream") ()
         (mcall this "swap_state" rhs)
         (op "=" (@ "sb_") ("move" (field rhs "sb_")))
         (ret (deref this)))
       (:method "emit" () :void ()
         (let ((state "ios_base::goodbit")
               (ok (make (:dep ("basic_ostream" charT traits) "sentry") (deref this))))
           (declare (type "ios_base::iostate" state) (type (:dep ("basic_ostream" charT traits) "sentry") ok))
           (when (cast :bool ok)
             (try
              (unless (mcall (@ "sb_") "emit") (setq state "ios_base::badbit"))
              (:catch :all
                (mcall this "set_quiet" (op "|" state "ios_base::badbit"))
                (when (op "!=" (op "&" (mcall this "exceptions") "ios_base::badbit") 0) (rethrow)))))
           (mcall this "setstate" state)))
       (:method "get_wrapped" () (:ptr "streambuf_type") (:const t :noexcept t) (ret (mcall (@ "sb_")
                "get_wrapped")))
       (:method "rdbuf" () (:ptr "syncbuf_type") (:const t :noexcept t)
         (ret (const-cast (:ptr "syncbuf_type") ("addressof" (@ "sb_"))))))
      (:private
       (:field "sb_" "syncbuf_type")))))
