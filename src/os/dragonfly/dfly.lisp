;;;; dfly.lisp - DragonFly BSD: how a call enters the kernel on x86-64, and its system there.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Its numbering is its own (gen/, from sys/kern/syscalls.master). A call that fails sets the carry flag and gives
;;;; the positive errno [DFLYTRAP]. Where it differs from the shared calls:
;;;;   - a process's end is "exit";
;;;;   - lseek, ftruncate and mmap have a padding word before their 64-bit offset, which the kernel does not read.
;;;;     mmap then takes seven words, one of them on the stack.

(in-package :os.unix)

(define-unix-conv dragonfly-x86-64 :abi sysv-x86-64 :number "RAX" :args ("RDI" "RSI" "RDX" "R10" "R8" "R9")
  :result "RAX" :error (:flag "CF") :insn "syscall" :clobbers ("rcx" "r11") :ref "[DFLYTRAP]")

(in-package :os.dragonfly.x86-64)
(os:define-svc-table)
(define-unix-system dragonfly-x86-64 :numbers dragonfly :conv dragonfly-x86-64
  :calls (("exit" "_exit"))
  :pads (("lseek" 1) ("ftruncate" 1) ("mmap" 5))
  :structs (("stat" dragonfly-stat) ("timespec" dragonfly-timespec)))
