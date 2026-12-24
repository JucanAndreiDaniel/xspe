;;;; svc.lisp - the Towns OS / Phar Lap (INT 21h) and TBIOS (INT 90h) services that are implemented, each declared
;;;; once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "table.name" :ret type ...)
;;;;
;;;; A number is the interrupt's vector in bits 8 up and AH below. A service's registers are the handler's own: no
;;;; argument list. :ret, :outcomes and :clobbers are DEFHOOK's (src/core/hook.lisp), ABI :sysv-i386. The INT 21h
;;;; numbers are DOS's, by their names in src/os/dos/svc.lisp; the arguments are flat 32-bit, which DOS's are not.

(in-package :os.townsos)

(os:define-svc-table)

(defsvc-decl (os.dos:int21-number "Std_Con_Output") dos-putchar "dos.putchar" :ret :u32)
(defsvc-decl (os.dos:int21-number "Std_Con_String_Output") dos-puts "dos.puts" :ret :void)
(defsvc-decl (os.dos:int21-number "Get_Time") dos-get-time "dos.get_time" :ret :void :clobbers ("ECX" "EDX"))
(defsvc-decl (os.dos:int21-number "Get_Version") dos-get-version "dos.get_version" :ret :u32 :clobbers ("EAX" "EBX" "ECX"))
(defsvc-decl (os.dos:int21-number "Write") dos-write "dos.write" :ret :u32 :outcomes (:error))
(defsvc-decl (os.dos:int21-number "Alloc") dos-alloc "dos.alloc" :ret :u32 :clobbers ("EAX" "EBX") :outcomes (:error))
(defsvc-decl (os.dos:int21-number "Exit") dos-exit "dos.exit" :ret :void :outcomes (:exit))
(defsvc-decl #x9000 tbios-query-screen "tbios.query_screen" :ret :u32 :clobbers ("EAX" "EBX" "ECX" "EDX"))
(defsvc-decl #x9001 tbios-present "tbios.present" :ret :u32)
(defsvc-decl #x9002 tbios-read-pads "tbios.read_pads" :ret :u32)
