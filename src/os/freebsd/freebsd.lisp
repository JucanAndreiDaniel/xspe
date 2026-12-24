;;;; freebsd.lisp - FreeBSD: how a call enters the kernel on each ISA, and its system there.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One numbering for every ISA (gen/, from sys/kern/syscalls.master). A call that fails sets the carry flag and
;;;; gives the positive errno [FREEBSDTRAP]. Its names are the shared ones ("_exit" is a process's end).
;;;; The PS4's and PS5's Orbis OS (src/os/orbis) descends from FreeBSD: its games call libkernel's functions by NID,
;;;; which src/os/orbis answers, and not these traps.

(in-package :os.unix)

(define-unix-conv freebsd-x86-64 :abi sysv-x86-64 :number "RAX" :args ("RDI" "RSI" "RDX" "R10" "R8" "R9")
  :result "RAX" :error (:flag "CF") :insn "syscall" :clobbers ("rcx" "r11") :ref "[FREEBSDTRAP]")
(define-unix-conv freebsd-a64 :abi aapcs64 :number "X8" :args ("X0" "X1" "X2" "X3" "X4" "X5" "X6" "X7")
  :result "X0" :error (:flag "CF") :insn "svc #0" :clobbers () :ref "[FREEBSDTRAP]")

(in-package :os.freebsd.x86-64)
(os:define-svc-table)
(define-unix-system freebsd-x86-64 :numbers freebsd :conv freebsd-x86-64
  :structs (("stat" freebsd-stat) ("timespec" freebsd-timespec)))

(in-package :os.freebsd.a64)
(os:define-svc-table)
(define-unix-system freebsd-a64 :numbers freebsd :conv freebsd-a64
  :structs (("stat" freebsd-stat) ("timespec" freebsd-timespec)))
