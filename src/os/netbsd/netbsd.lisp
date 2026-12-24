;;;; netbsd.lisp - NetBSD: how a call enters the kernel on x86-64 and a64, its system there and where it differs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One numbering for every ISA (gen/, from sys/kern/syscalls.master). A call that fails sets the carry flag and
;;;; gives the positive errno [NETBSDTRAP]. On a64 the number is the immediate of SVC, not a register: a machine
;;;; gives that immediate to the dispatch. Differences from the shared calls, declared:
;;;;
;;;;   exit              is _exit
;;;;   __fstat50 ...     a call whose ABI changed has a versioned name and a new number; the old number is in no
;;;;                     table here and is refused. __fstat50, __nanosleep50 and __clock_gettime50 are the shared
;;;;                     calls. __stat50 and __lstat50 have no shared call
;;;;   lseek, ftruncate, mmap   have a padding word before the 64-bit offset (:pads)

(in-package :os.unix)

(define-unix-conv netbsd-x86-64 :abi sysv-x86-64 :number "RAX" :args ("RDI" "RSI" "RDX" "R10" "R8" "R9")
  :result "RAX" :error (:flag "CF") :insn "syscall" :clobbers ("rcx" "r11" "rdx") :ref "[NETBSDTRAP]")
(define-unix-conv netbsd-a64 :abi aapcs64 :number :immediate :args ("X0" "X1" "X2" "X3" "X4" "X5" "X6" "X7")
  :result "X0" :error (:flag "CF") :insn "svc #number" :clobbers ("x1") :ref "[NETBSDTRAP]")

(in-package :os.netbsd.x86-64)
(os:define-svc-table)
(define-unix-system netbsd-x86-64 :numbers netbsd :conv netbsd-x86-64
  :calls (("exit" "_exit") ("__fstat50" "fstat") ("__nanosleep50" "nanosleep")
          ("__clock_gettime50" "clock_gettime"))
  :pads (("lseek" 1) ("ftruncate" 1) ("mmap" 5))
  :structs (("stat" netbsd-stat) ("timespec" netbsd-timespec)))

(in-package :os.netbsd.a64)
(os:define-svc-table)
(define-unix-system netbsd-a64 :numbers netbsd :conv netbsd-a64
  :calls (("exit" "_exit") ("__fstat50" "fstat") ("__nanosleep50" "nanosleep")
          ("__clock_gettime50" "clock_gettime"))
  :pads (("lseek" 1) ("ftruncate" 1) ("mmap" 5))
  :structs (("stat" netbsd-stat) ("timespec" netbsd-timespec)))
