;;;; thread.lisp - <thread>: thread and jthread over the system's threads, which are holes; the rest is bodies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against [N4950]: synopses, declarations, noexcept, explicit, constexpr, nodiscard, clauses and bodies.
;;;; Not checked: the error conditions and the synchronisation wording.

(in-package :libcxx)

(defcxx "thread" (:clause "[thread.threads]" :uses ("thread" "type_traits" "utility" "stop_token" "chrono"
                                                    "ostream" "iosfwd" "memory" "exception" "compare"
                                                    "format"))
  (:namespace "std"
    (:needs :class "hash" (:header "functional" :arity 1 :clause "[unord.hash]"))
    (:needs :class "system_error" (:header "system_error" :clause "[syserr.syserr]"))

    (:class "thread" (:clause "[thread.thread.class]")
      (:public
       (:class "native_handle_type" (:refused "system: the thread's handle"))
       (:class "id" (:clause "[thread.thread.id]")
         (:field "handle_" "native_handle_type")
         (:ctor () (:noexcept t :defaulted t)))
       (:ctor () (:noexcept t :defaulted t))
       (:ctor ((f (:rref F)) (args (:pack (:rref Args))))
         (:template ((:type F) (:pack Args)) :explicit t :throws ("system_error")
          :requires (not ("is_same_v" ("remove_cvref_t" F) "thread"))
          :refused "system: create a thread that invokes decayed copies" :mandates (and (and ("is_constructible_v" ("decay_t" F) F) (fold "&&" ("is_constructible_v" ("decay_t" (:pack Args)) (:pack Args)))) ("is_invocable_v" ("decay_t" F) (:pack ("decay_t" Args))))))
       (:dtor () (when (mcall this "joinable") ("std::terminate")))
       (:ctor ((other (:ref (:const "thread")))) (:deleted t))
       (:ctor ((other (:rref "thread"))) (:noexcept t)
         (:init ("id_" ("std::exchange" (field other "id_") (make "id")))))
       (:method "operator=" ((other (:ref (:const "thread")))) (:ref "thread") (:deleted t))
       (:method "operator=" ((other (:rref "thread"))) (:ref "thread")
         (:noexcept t)
         (when (mcall this "joinable") ("std::terminate"))
         (op "=" (@ "id_") ("std::exchange" (field other "id_") (make "id")))
         (ret (deref this)))
       (:method "swap" ((other (:ref "thread"))) :void (:noexcept t)
         ("std::swap" (@ "id_") (field other "id_")))
       (:method "joinable" () :bool (:const t :noexcept t) (ret (op "!=" (mcall this "get_id") (make "id"))))
       (:method "join" () :void (:throws ("system_error") :refused "system: wait for the thread to end"))
       (:method "detach" () :void (:throws ("system_error") :refused "system: let the thread run unowned"))
       (:method "get_id" () "id" (:const t :noexcept t) (ret (@ "id_")))
       (:method "native_handle" () "native_handle_type" (:refused "system: the thread's handle"))
       (:method "hardware_concurrency" () :uint (:static t :noexcept t :refused "system: the count of processors")))
      (:private
       (:field "id_" "id")))

    (:function "swap" ((x (:ref "thread")) (y (:ref "thread"))) :void (:clause "[thread.thread.algorithm]"
             :noexcept t)
      (mcall x "swap" y))
    (:function "operator==" ((x "thread::id") (y "thread::id")) :bool (:clause "[thread.thread.id]" :noexcept t)
      (ret (op "==" (field x "handle_") (field y "handle_"))))
    (:function "operator<=>" ((x "thread::id") (y "thread::id")) "strong_ordering"
      (:clause "[thread.thread.id]" :noexcept t)
      (ret (op "<=>" (field x "handle_") (field y "handle_"))))
    (:function "operator<<" ((out (:ref ("basic_ostream" CharT Traits))) (id "thread::id"))
        (:ref ("basic_ostream" CharT Traits))
      (:clause "[thread.thread.id]" :template ((:type CharT) (:type Traits))
       :refused "not drafted: the text of a thread::id is the system's"))
    (:class "formatter" (:clause "[thread.thread.id]" :template ((:type CharT))
                         :specializes ("thread::id" CharT) :key :struct
                         :refused "system: the text of a thread::id"))
    (:class "hash" (:clause "[thread.thread.id]" :specializes ("thread::id"))
      (:method "operator()" ((id (:ref (:const "thread::id")))) :size
        (:const t :noexcept t :refused "system: the thread's handle")))

    (:class "jthread" (:clause "[thread.jthread.class]")
      (:public
       (:alias "id" () "thread::id")
       (:alias "native_handle_type" () "thread::native_handle_type")
       (:ctor () (:noexcept t) (:init ("ssource_" (make "stop_source" "nostopstate"))))
       (:ctor ((f (:rref F)) (args (:pack (:rref Args))))
         (:template ((:type F) (:pack Args)) :explicit t :throws ("system_error")
          :requires (not ("is_same_v" ("remove_cvref_t" F) "jthread"))
          :refused "system: create a thread, with the stop token when the callable takes one" :mandates (and (and ("is_constructible_v" ("decay_t" F) F) (fold "&&" ("is_constructible_v" ("decay_t" (:pack Args)) (:pack Args)))) (or ("is_invocable_v" ("decay_t" F) (:pack ("decay_t" Args))) ("is_invocable_v" ("decay_t" F) "stop_token" (:pack ("decay_t" Args)))))))
       (:dtor ()
         (when (mcall this "joinable")
           (mcall this "request_stop")
           (mcall this "join")))
       (:ctor ((other (:ref (:const "jthread")))) (:deleted t))
       (:ctor ((other (:rref "jthread"))) (:noexcept t :defaulted t))
       (:method "operator=" ((other (:ref (:const "jthread")))) (:ref "jthread") (:deleted t))
       (:method "operator=" ((other (:rref "jthread"))) (:ref "jthread") (:noexcept t)
         (unless (p= ("addressof" other) this)
           (when (mcall this "joinable")
             (mcall this "request_stop")
             (mcall this "join"))
           (op "=" (@ "thread_") ("move" (field other "thread_")))
           (op "=" (@ "ssource_") ("move" (field other "ssource_"))))
         (ret (deref this)))
       (:method "swap" ((other (:ref "jthread"))) :void (:noexcept t)
         (mcall (@ "ssource_") "swap" (field other "ssource_"))
         (mcall (@ "thread_") "swap" (field other "thread_")))
       (:method "joinable" () :bool (:const t :noexcept t :nodiscard t) (ret (mcall (@ "thread_") "joinable")))
       (:method "join" () :void (:throws ("system_error")) (mcall (@ "thread_") "join"))
       (:method "detach" () :void (:throws ("system_error")) (mcall (@ "thread_") "detach"))
       (:method "get_id" () "id" (:const t :noexcept t :nodiscard t) (ret (mcall (@ "thread_") "get_id")))
       (:method "native_handle" () "native_handle_type" (:nodiscard t) (ret (mcall (@ "thread_") "native_handle")))
       (:method "get_stop_source" () "stop_source" (:noexcept t :nodiscard t) (ret (@ "ssource_")))
       (:method "get_stop_token" () "stop_token" (:const t :noexcept t :nodiscard t)
         (ret (mcall (@ "ssource_") "get_token")))
       (:method "request_stop" () :bool (:noexcept t) (ret (mcall (@ "ssource_") "request_stop")))
       (:method "hardware_concurrency" () :uint (:static t :noexcept t :nodiscard t)
         (ret ("thread::hardware_concurrency")))
       (:friend (:function "swap" ((x (:ref "jthread")) (y (:ref "jthread"))) :void
                  (:clause "[thread.jthread.special]" :noexcept t)
                  (mcall x "swap" y))))
      (:private
       (:field "ssource_" "stop_source")
       (:field "thread_" "std::thread")))
    (:namespace "this_thread"
      (:function "get_id" () "thread::id" (:clause "[thread.thread.this]" :noexcept t
                                           :refused "system: the calling thread's handle"))
      (:function "yield" () :void (:clause "[thread.thread.this]" :noexcept t
                                   :refused "system: offer the processor to another thread"))
      (:function "sleep_until" ((abs_time (:ref (:const ("chrono::time_point" Clock Duration))))) :void
        (:clause "[thread.thread.this]" :template ((:type Clock) (:type Duration))
         :refused "system: block the thread until a time of a clock"))
      (:function "sleep_for" ((rel_time (:ref (:const ("chrono::duration" Rep Period))))) :void
        (:clause "[thread.thread.this]" :template ((:type Rep) (:type Period))
         :refused "system: block the thread for a duration")))))
