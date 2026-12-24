;;;; ctime.lisp - <ctime>: the C time types and functions; the clock and the zone are the system's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "ctime" (:clause "[ctime.syn]" :uses ("ctime"))
  (:namespace "std"
    (:class "time_t" (:clause "[ctime.syn]" :refused "system: an arithmetic type of the system's"))
    (:class "clock_t" (:clause "[ctime.syn]" :refused "system: an arithmetic type of the system's"))
    (:class "tm" (:clause "[ctime.syn]"
             :refused "not drafted: the broken-down time's members are libc's to declare"))
    (:class "timespec" (:clause "[ctime.syn]" :refused "not drafted: time_t is the system's type"))
    (:function "clock" () "clock_t"
      (:clause "[ctime.syn]" :refused "system: the processor time used"))
    (:function "time" ((timer (:ptr "time_t"))) "time_t"
      (:clause "[ctime.syn]" :refused "system: read the clock"))
    (:function "timespec_get" ((ts (:ptr "timespec")) (base :int)) :int
      (:clause "[ctime.syn]" :refused "system: read the clock"))
    (:function "difftime" ((time1 "time_t") (time0 "time_t")) :double
      (:clause "[ctime.syn]" :refused "libc: libc declares no difftime"))
    (:function "mktime" ((timeptr (:ptr "tm"))) "time_t"
      (:clause "[ctime.syn]" :refused "system: the local time zone"))
    (:function "asctime" ((timeptr (:ptr (:const "tm")))) (:ptr :char)
      (:clause "[ctime.syn]" :refused "libc: libc declares no asctime"))
    (:function "ctime" ((timer (:ptr (:const "time_t")))) (:ptr :char)
      (:clause "[ctime.syn]" :refused "system: the local time zone"))
    (:function "gmtime" ((timer (:ptr (:const "time_t")))) (:ptr "tm")
      (:clause "[ctime.syn]" :refused "libc: libc declares no gmtime"))
    (:function "localtime" ((timer (:ptr (:const "time_t")))) (:ptr "tm")
      (:clause "[ctime.syn]" :refused "system: the local time zone"))
    (:function "strftime" ((s (:ptr :char)) (maxsize :size) (format (:ptr (:const :char))) (timeptr
             (:ptr (:const "tm")))) :size
      (:clause "[ctime.syn]" :refused "libc: libc declares no strftime")))
  (:macro "CLOCKS_PER_SEC" :constant (:clause "[ctime.syn]" :refused "system: the clock's units are libc's"))
  (:macro "TIME_UTC" :constant (:clause "[ctime.syn]" :refused "system: the clock's units are libc's")))
