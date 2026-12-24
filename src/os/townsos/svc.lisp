;;;; svc.lisp - the Towns OS / Phar Lap (INT 21h) and TBIOS (INT 90h) services that are implemented, each declared
;;;; once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "table.name" :ret type ...)
;;;;
;;;; A number is the interrupt's vector in bits 8 up and AH below. A service's registers are the handler's own: no
;;;; argument list. :ret, :outcomes and :clobbers are DEFHOOK's (src/core/hook.lisp), ABI :sysv-i386.

(in-package :os.townsos)

(os:define-svc-table)

(defsvc-decl #x2102 dos-putchar "dos.putchar" :ret :u32)
(defsvc-decl #x2109 dos-puts "dos.puts" :ret :void)
(defsvc-decl #x212C dos-get-time "dos.get_time" :ret :void :clobbers ("ECX" "EDX"))
(defsvc-decl #x2130 dos-get-version "dos.get_version" :ret :u32 :clobbers ("EAX" "EBX" "ECX"))
(defsvc-decl #x2140 dos-write "dos.write" :ret :u32 :outcomes (:error))
(defsvc-decl #x2148 dos-alloc "dos.alloc" :ret :u32 :clobbers ("EAX" "EBX") :outcomes (:error))
(defsvc-decl #x214C dos-exit "dos.exit" :ret :void :outcomes (:exit))
(defsvc-decl #x9000 tbios-query-screen "tbios.query_screen" :ret :u32 :clobbers ("EAX" "EBX" "ECX" "EDX"))
(defsvc-decl #x9001 tbios-present "tbios.present" :ret :u32)
(defsvc-decl #x9002 tbios-read-pads "tbios.read_pads" :ret :u32)
