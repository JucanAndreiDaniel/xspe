;;;; openbsd.lisp - OpenBSD: how a call enters the kernel on x86-64 and a64, and its system there.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One numbering for every ISA (gen/, from sys/kern/syscalls.master). A call that fails sets the carry flag and
;;;; gives the positive errno. On a64 the kernel returns 8 bytes after SVC: DSB NSH and ISB must follow it
;;;; [OPENBSDTRAP].
;;;;
;;;; :from :libc - the kernel takes a call only from an instruction that is in the process's table of pins, one
;;;; address for each number, and kills the process otherwise [OPENBSDPIN]. For a dynamic program, ld.so gives the
;;;; table of libc.so (pinsyscalls(2)); the program's own instructions are not in it. A kit calls libc. A static
;;;; program has a table of its own (PT_OPENBSD_SYSCALLS), which nothing here writes. A guest's calls are
;;;; answered from any address: the pins are not checked.

(in-package :os.unix)

(define-unix-conv openbsd-x86-64 :abi sysv-x86-64 :number "RAX" :args ("RDI" "RSI" "RDX" "R10" "R8" "R9")
  :result "RAX" :error (:flag "CF") :insn "syscall" :clobbers ("rcx" "r11") :from :libc :ref "[OPENBSDTRAP]")
(define-unix-conv openbsd-a64 :abi aapcs64 :number "X8" :args ("X0" "X1" "X2" "X3" "X4" "X5")
  :result "X0" :error (:flag "CF") :insn "svc #0; dsb nsh; isb" :clobbers () :from :libc :ref "[OPENBSDTRAP]")

(in-package :os.openbsd.x86-64)
(os:define-svc-table)
(define-unix-system openbsd-x86-64 :numbers openbsd :conv openbsd-x86-64 :calls (("exit" "_exit"))
  :structs (("stat" openbsd-stat) ("timespec" openbsd-timespec)))

(in-package :os.openbsd.a64)
(os:define-svc-table)
(define-unix-system openbsd-a64 :numbers openbsd :conv openbsd-a64 :calls (("exit" "_exit"))
  :structs (("stat" openbsd-stat) ("timespec" openbsd-timespec)))
