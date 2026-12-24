;;;; low.lisp - lowerable IA-32 end-to-end test for FM Towns Marty.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :tests.towns.low
  (:use :cl :core :lib :isa.i386 :os.townsos :sys.towns))

(in-package :tests.towns.low)

;; 222-byte 32-bit IA-32 program:
;; - reads Machine ID (port 0030h -> 04h) -> [00020000h]
;; - INT 21h AH=30h (Towns OS version) -> [00020004h], [00020008h]
;; - INT 21h AH=48h (allocate 0x100 paragraphs) -> [0002000Ch]
;; - INT 90h AH=00h (TBIOS geometry) -> [00020010h], [00020014h]
;; - enables Layer 0 + Layer 1 GRB555 via ports 0448h/044Ah and FDA0h
;; - fills Layer 0 top half red (03E0h), bottom half blue (001Fh)
;; - draws 64x64 green (7C00h) box on Layer 1 at (128, 88)
;; - draws 16x16 white (7FFFh) direct-colour sprite at (152, 112), enables sprites (0450h/0452h)
;; - writes sentinel 544F574Eh ("TOWN") -> [00020018h]
;; - presents frame (INT 90h AH=01h) and exits cleanly (INT 21h AX=4C00h)
(declaim (type (simple-array u8 (222)) *towns-prog*))
(defparameter *towns-prog*
  (make-array 222 :element-type 'u8 :initial-contents
    '(;; IN AL, 30h; MOVZX EAX, AL; MOV [00020000h], EAX
      #xE4 #x30 #x0F #xB6 #xC0 #xA3 #x00 #x00 #x02 #x00
      ;; MOV EAX, 3000h; INT 21h; MOV [00020004h], EAX; MOV [00020008h], EBX
      #xB8 #x00 #x30 #x00 #x00 #xCD #x21
      #xA3 #x04 #x00 #x02 #x00 #x89 #x1D #x08 #x00 #x02 #x00
      ;; MOV EBX, 0100h; MOV EAX, 4800h; INT 21h; MOV [0002000Ch], EAX
      #xBB #x00 #x01 #x00 #x00 #xB8 #x00 #x48 #x00 #x00 #xCD #x21
      #xA3 #x0C #x00 #x02 #x00
      ;; XOR EAX, EAX; INT 90h; MOV [00020010h], EAX; MOV [00020014h], EBX
      #x31 #xC0 #xCD #x90
      #xA3 #x10 #x00 #x02 #x00 #x89 #x1D #x14 #x00 #x02 #x00
      ;; OUT 0448h, 0; OUT 044Ah, 3; OUT FDA0h, 0Fh
      #xBA #x48 #x04 #x00 #x00 #xB0 #x00 #xEE
      #xBA #x4A #x04 #x00 #x00 #xB0 #x03 #xEE
      #xBA #xA0 #xFD #x00 #x00 #xB0 #x0F #xEE
      ;; Layer 0 top half red (03E0h x 38400 pixels = 19200 dwords)
      #xBF #x00 #x00 #x00 #x80 #xB8 #xE0 #x03 #xE0 #x03 #xB9 #x00 #x4B #x00 #x00 #xFC #xF3 #xAB
      ;; Layer 0 bottom half blue (001Fh x 38400 pixels = 19200 dwords)
      #xB8 #x1F #x00 #x1F #x00 #xB9 #x00 #x4B #x00 #x00 #xF3 #xAB
      ;; Layer 1 64x64 green (7C00h) at (128, 88) -> 8004DD00h
      #xBF #x00 #xDD #x04 #x80 #xB8 #x00 #x7C #x00 #x7C #xBB #x40 #x00 #x00 #x00
      #xB9 #x20 #x00 #x00 #x00 #xF3 #xAB #x81 #xC7 #x00 #x02 #x00 #x00 #x4B #x75 #xF0
      ;; Sprite pattern 1 at 81000200h: 16x16 white (7FFFh)
      #xBF #x00 #x02 #x00 #x81 #xB8 #xFF #x7F #xFF #x7F #xB9 #x80 #x00 #x00 #x00 #xF3 #xAB
      ;; Sprite 0 attr at 81000000h: x=152 (0098h), y=112 (0070h), attr=1, col=0
      #xC7 #x05 #x00 #x00 #x00 #x81 #x98 #x00 #x70 #x00
      #xC7 #x05 #x04 #x00 #x00 #x81 #x01 #x00 #x00 #x00
      ;; Enable Sprite controller: OUT 0450h, 6; OUT 0452h, 80h
      #xBA #x50 #x04 #x00 #x00 #xB0 #x06 #xEE
      #xBA #x52 #x04 #x00 #x00 #xB0 #x80 #xEE
      ;; Sentinel 544F574Eh ("TOWN") -> [00020018h]
      #xC7 #x05 #x18 #x00 #x02 #x00 #x4E #x57 #x4F #x54
      ;; INT 90h AH=01h (present frame); INT 21h AX=4C00h (exit 0)
      #xB8 #x00 #x01 #x00 #x00 #xCD #x90
      #xB8 #x00 #x4C #x00 #x00 #xCD #x21)))

(define-entry main "main" ()
  (towns-reset)
  (dotimes (i 222)
    (mem-write 8 (+ +stage-base+ i) (aref *towns-prog* i)))
  (towns-load-staged +stage-base+ 222)
  (towns-boot)
  (setq *frame-limit* 2)
  (towns-run)
  (say 0 "towns: stop " (udec *towns-stop*) " exit " (udec *exit-code*)
       " frames " (udec *frames*) " ints " (udec *int-calls*))
  (say 0 "size " (udec *fb-w*) "x" (udec *fb-h*) " hash " (hex (towns-frame-hash) 16))
  (say 0 "id " (hex (towns-peek32 #x00020000) 4)
       " ver " (hex (towns-peek32 #x00020004) 4) "/" (hex (towns-peek32 #x00020008) 4)
       " heap " (hex (towns-peek32 #x0002000C) 8)
       " dim " (udec (towns-peek32 #x00020010)) "x" (udec (towns-peek32 #x00020014))
       " sentinel " (hex (towns-peek32 #x00020018) 8))
  (say 0 "pixels " (hex (towns-screen-rgb 10 10) 6)
       " " (hex (towns-screen-rgb 10 200) 6)
       " " (hex (towns-screen-rgb 132 92) 6)
       " " (hex (towns-screen-rgb 156 116) 6))
  (say 0 "unmapped " (udec (+ *unmapped-reads* *unmapped-writes* *port-unmapped*)))
  0)
