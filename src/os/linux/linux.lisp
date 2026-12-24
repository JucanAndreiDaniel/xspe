;;;; linux.lisp - Linux: how a call enters the kernel on each ISA, and the system of each of its numberings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The registers, instructions and error rules are the facts of syscall(2)'s "Architecture calling conventions"
;;;; [MANSYSCALL]. The numbers and constants are gen/'s. Where Linux differs from the shared calls, it is declared:
;;;;
;;;;   exit_group   is _exit (a process's end); Linux's "exit" ends one thread, which nothing here describes
;;;;   i386 mmap    is old_mmap, which takes a pointer to its arguments: refused
;;;;
;;;; A guest's kernel is (define-unix-dispatch NAME linux-...), in the machine's package.

(in-package :os.unix)

(define-unix-conv linux-x86-64 :abi sysv-x86-64 :number "RAX" :args ("RDI" "RSI" "RDX" "R10" "R8" "R9")
  :result "RAX" :error :negated :insn "syscall" :clobbers ("rcx" "r11") :ref "[MANSYSCALL]")
(define-unix-conv linux-i386 :abi sysv-i386 :number "EAX" :args ("EBX" "ECX" "EDX" "ESI" "EDI" "EBP")
  :result "EAX" :error :negated :insn "int $0x80" :clobbers () :ref "[MANSYSCALL]")
(define-unix-conv linux-arm :abi aapcs32 :number "R7" :args ("R0" "R1" "R2" "R3" "R4" "R5")
  :result "R0" :error :negated :insn "svc #0" :clobbers () :ref "[MANSYSCALL]")
(define-unix-conv linux-a64 :abi aapcs64 :number "X8" :args ("X0" "X1" "X2" "X3" "X4" "X5")
  :result "X0" :error :negated :insn "svc #0" :clobbers () :ref "[MANSYSCALL]")
(define-unix-conv linux-rv64 :abi lp64d :number "X17" :args ("X10" "X11" "X12" "X13" "X14" "X15")
  :result "X10" :error :negated :insn "ecall" :clobbers () :ref "[MANSYSCALL]")
;; ppc64: CR0.SO set and the positive errno in r3; o32: a3 nonzero, and arguments past the fourth on the stack
(define-unix-conv linux-ppc64 :abi ppc64-elfv2 :number "R0" :args ("R3" "R4" "R5" "R6" "R7" "R8")
  :result "R3" :error (:flag "CR0.SO") :insn "sc" :clobbers () :ref "[MANSYSCALL]")
(define-unix-conv linux-o32 :abi mips-o32 :number "R2" :args ("R4" "R5" "R6" "R7")
  :result "R2" :error (:flag "R7") :insn "syscall" :clobbers () :ref "[MANSYSCALL]")

(in-package :os.linux.x86-64)
(os:define-svc-table)
(define-unix-system linux-x86-64 :numbers linux-x86-64 :conv linux-x86-64 :calls (("exit_group" "_exit"))
  :structs (("stat" linux-x86-64-stat) ("timespec" linux-timespec64)))

(in-package :os.linux.i386)
(os:define-svc-table)
(define-unix-system linux-i386 :numbers linux-i386 :conv linux-i386 :calls (("exit_group" "_exit"))
  :refused (("mmap" "takes a pointer to its six arguments (old_mmap)")))

(in-package :os.linux.arm)
(os:define-svc-table)
(define-unix-system linux-arm :numbers linux-arm :conv linux-arm :calls (("exit_group" "_exit")))

(in-package :os.linux.a64)
(os:define-svc-table)
(define-unix-system linux-a64 :numbers linux-a64 :conv linux-a64 :calls (("exit_group" "_exit"))
  :structs (("stat" linux-generic-stat) ("timespec" linux-timespec64)))

(in-package :os.linux.rv64)
(os:define-svc-table)
(define-unix-system linux-rv64 :numbers linux-rv64 :conv linux-rv64 :calls (("exit_group" "_exit"))
  :structs (("stat" linux-generic-stat) ("timespec" linux-timespec64)))

(in-package :os.linux.ppc64)
(os:define-svc-table)
(define-unix-system linux-ppc64 :numbers linux-ppc64 :conv linux-ppc64 :calls (("exit_group" "_exit")))

(in-package :os.linux.o32)
(os:define-svc-table)
(define-unix-system linux-o32 :numbers linux-o32 :conv linux-o32 :calls (("exit_group" "_exit")))
