;;;; svc.lisp - the Symbian OS 6.1 (EKA1) executive calls that are implemented, each declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "Exec::Name" :ret type :args ((name type) ...))
;;;;
;;;; A number is the SWI immediate that this description gives the call; it is not EKA1's ordinal. Types are
;;;; src/core/hook.lisp's, and the ABI is :aapcs32.

(in-package :os.symbian)

(os:define-svc-table)

(defsvc-decl #x00 user-exit "Exec::UserExit" :ret :void :args ((reason :u32)) :outcomes (:ended))
(defsvc-decl #x01 tick-count "Exec::TickCount" :ret :u32 :args ())
(defsvc-decl #x02 user-after "Exec::UserAfter" :ret :u32 :args ((usec :u32)))
(defsvc-decl #x03 hal-get "Exec::HalGet" :ret :u32 :args ((attr :u32)))
(defsvc-decl #x04 chunk-create "Exec::ChunkCreate" :ret :addr :args ((size :u32)))
(defsvc-decl #x05 screen-flush "Exec::ScreenFlush" :ret :u32 :args ())
(defsvc-decl #x06 keypad-read "Exec::KeypadRead" :ret :u32 :args ())
(defsvc-decl #x07 debug-print "Exec::DebugPrint" :ret :u32 :args ((cstr :addr)))
(defsvc-decl #x08 audio-open "Exec::AudioOpen" :ret :u32 :args ((rate :u32) (channels :u32)))
(defsvc-decl #x09 audio-write "Exec::AudioWrite" :ret :u32 :args ((ptr :addr) (samples :u32)))
(defsvc-decl #x0A screen-set-pixel "Exec::ScreenSetPixel" :ret :u32 :args ((x :u32) (y :u32) (colour :u32)))
(defsvc-decl #x0B screen-clear "Exec::ScreenClear" :ret :u32 :args ((colour :u32)))
