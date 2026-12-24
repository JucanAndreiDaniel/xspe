;;;; hw.lisp - N-Gage LCD controller, keypad, timer and audio MMIO at FF000000h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ngage)

(defconstant +lcd-fmt-rgb444+ 0)        ; 12-bit 0x0RGB little-endian halfwords (S60 native)
(defconstant +lcd-fmt-rgb565+ 1)        ; 16-bit R5G6B5 little-endian halfwords
(defconstant +lcd-fmt-xrgb8888+ 2)      ; 32-bit 0x00RRGGBB little-endian words

;;; The registers, 32 bits each (what lies between reads 0 and keeps nothing)

(defun hw-tick-count ()
  "64 Hz Symbian tick counter derived from *now*."
  (wrap 32 (floor (* *now* 64) +cpu-hz+)))

(defdevice hw :size #x1000)
(defdevreg hw ctrl          #x000 :var *lcd-ctrl* :reset 1 :keep 7) ; bit 0 enable, bits 2..1 the format
(defdevreg hw fb-addr       #x004 :var *lcd-fb-addr* :reset +vram-base+)
(defdevreg hw width         #x008 :access :ro :read +screen-w+)
(defdevreg hw height        #x00C :access :ro :read +screen-h+)
(defdevreg hw vbl           #x010 :var *lcd-vbl* :access :ro)
(defdevreg hw keypad        #x100 :var *keypad-state* :access :ro)
(defdevreg hw ticks         #x200 :access :ro :read (hw-tick-count) :moves t)
(defdevreg hw audio-ctrl    #x300 :var *audio-ctrl*)
;; a rate of 0 is not taken
(defdevreg hw audio-rate    #x304 :var *audio-rate* :reset 16000 :access :ro :write ((when (> v 0) (setq *audio-rate* v))))
(defdevreg hw audio-vol     #x308 :var *audio-vol* :reset 255 :keep #xFF)
;; a write adds to the count
(defdevreg hw audio-samples #x30C :var *audio-samples* :access :ro
  :write ((setq *audio-samples* (+ *audio-samples* v))))
(defdevreg hw uid           #x400 :access :ro :read +device-uid+)
(define-device-access hw :read hw-read32 :write hw-write32)

(defun hw-reset ()
  (hw-registers-reset)
  nil)
