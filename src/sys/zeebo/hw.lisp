;;;; hw.lisp - MSM7201A MDP display, gamepad, timer, VIC IRQ, audio PCM and Adreno 130 MMIO.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.zeebo)

;;; The registers, 32 bits each, from +MMIO-BASE+; an access with no register is counted

(declaim (notinline zeebo-present-frame))

;; a write to a register that takes none is counted as one to no register
(defun hw-stray-write ()
  (setq *unmapped-writes* (+ *unmapped-writes* 1))
  nil)

(defdevice hw :size #x10000
  :rest (progn (setq *unmapped-reads* (+ *unmapped-reads* 1)) 0)
  :rest-write ((hw-stray-write)))

;; MDP display controller; bit 0 of the control word enables, bits 2..1 are the format (0 RGB565, 1 XRGB8888)
(defdevreg hw mdp-ctrl      #x0000 :var *mdp-ctrl* :reset 1)
(defdevreg hw mdp-fb-addr   #x0004 :var *mdp-fb-addr* :reset +vram-base+)
(defdevreg hw mdp-w         #x0008 :var *mdp-w* :reset +screen-w+ :access :ro :write ((setq *mdp-w* (max 1 (min 640 v)))))
(defdevreg hw mdp-h         #x000C :var *mdp-h* :reset +screen-h+ :access :ro :write ((setq *mdp-h* (max 1 (min 480 v)))))
(defdevreg hw mdp-stride    #x0010 :var *mdp-stride* :reset (* +screen-w+ 2))
;; a write shows the picture and counts a frame
(defdevreg hw mdp-flip      #x0014 :access :ro :read (wrap 32 *frames*)
  :write ((setq *frames* (+ *frames* 1) *vblanks* (+ *vblanks* 1)
                *vic-status* (logior *vic-status* 1))
          (zeebo-present-frame)))
;; gamepad: the buttons active high, the sticks X and Y (128 is centred)
(defdevreg hw pad-state     #x0020 :var *pad-state* :access :ro :write ((hw-stray-write)))
(defdevreg hw pad-stick     #x0024 :var *pad-stick* :reset #x00800080 :access :ro :write ((hw-stray-write)))
;; microsecond timer and frame counter
(defdevreg hw usec          #x0030 :access :ro :read (wrap 32 (zeebo-clock-usec)) :moves t :write ((hw-stray-write)))
(defdevreg hw frame-count   #x0034 :access :ro :read (wrap 32 *frames*) :write ((hw-stray-write)))
;; VIC interrupt controller: a 1 written at 48h clears that bit of the status
(defdevreg hw vic-status    #x0040 :var *vic-status* :access :ro :write ((hw-stray-write)))
(defdevreg hw vic-mask      #x0044 :var *vic-mask*)
(defdevreg hw vic-clear     #x0048 :access :ro :read 0
  :write ((setq *vic-status* (logand *vic-status* (wrap 32 (lognot v))))))
;; audio PCM, 22050 Hz by default; a write of the count adds to it
(defdevreg hw audio-ctrl    #x0050 :var *audio-ctrl* :reset #x00005622)
(defdevreg hw audio-samples #x0054 :var *audio-samples* :access :ro
  :write ((setq *audio-samples* (wrap 32 (+ *audio-samples* v)))))
;; Adreno 130 / GLES 1.x: core ID, status (idle), clear colour, viewport, draws
(defdevreg hw gpu-id        #x0060 :access :ro :read #x01300000 :write ((hw-stray-write)))
(defdevreg hw gpu-status    #x0064 :access :ro :read 0 :write ((hw-stray-write)))
(defdevreg hw gles-clear    #x0068 :var *gles-clear-rgb565* :keep #xFFFF)
(defdevreg hw gles-viewport #x006C :var *gles-viewport* :reset (logior +screen-w+ (ash +screen-h+ 16)))
(defdevreg hw gles-draws    #x0070 :var *gles-draws* :access :ro :write ((hw-stray-write)))
(define-device-access hw :read hw-mmio-read32 :write hw-mmio-write32)

(defun hw-reset ()
  (hw-registers-reset)
  nil)

(defun hw-set-pad (buttons stick)
  (declare (type u32 buttons stick))
  (setq *pad-state* buttons *pad-stick* stick)
  nil)
