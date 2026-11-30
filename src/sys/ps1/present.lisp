;;;; present.lisp - showing the PS1's picture: the display area of VRAM through Vulkan, once a vblank.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; At each vblank the display area (GP1(05h) start, GP1(08h) resolution,
;;;; 15- or 24-bit, [PSXSPX] "GPU Display Control Commands (GP1)") is turned
;;;; into RGBA8 in the presenter's upload buffer, copied into an image of
;;;; its size and shown: blitted to the window, or offscreen to the output
;;;; image the platform reads back and, with --dump-frames (the setting
;;;; PRESENT_DUMP), writes as a PPM (the vulkan resolute's device layer,
;;;; hosts.lisp). With the output the size of the display area the PPM is
;;;; the display area exactly; VRAM itself stays the machine's, exact for
;;;; the CPU's reads and the GPU's copies. A display turned off (GP1(03h))
;;;; shows black. --frame-hash N prints a hash of the display area every N
;;;; frames (what the tests compare: it does not need a GPU).

(in-package :sys.ps1)

(defconstant vk-format-r8g8b8a8-unorm 37)

(declaim (type u8 *present-on*) (type u32 *pr-image* *pr-w* *pr-h*) (type u64 *hash-every*))
(defparameter *present-on* 0)
(defparameter *pr-image* 0)
(defparameter *pr-w* 0)
(defparameter *pr-h* 0)
(defparameter *hash-every* 0)
(declaim (type u64 *present-every*))
(defparameter *present-every* 1)        ; --present-every N: a frame in N is shown (headless dumps)

(defun ps1-present-open (width height mode)
  "the presenter: MODE 0 a window when there is a display, 1 a window, 2 offscreen -> 0 or < 0"
  (declare (type u32 width height mode))
  (let ((r (host-vkp-open width height mode)))
    (setq *present-on* (if (= r 0) 1 0) *pr-image* 0)
    r))

(defun ps1-present-close ()
  (when (= *present-on* 1)
    (host-vkp-close)
    (setq *present-on* 0))
  nil)

(defun ps1-present-poll ()
  "1 once the window was asked to close"
  (if (= *present-on* 1) (host-vkp-poll) 0))

(defun display-size ()
  "the display area's width and height, clipped to VRAM -> width + 65536 * height"
  (let* ((w (gpu-display-width *gpu*)) (h (gpu-display-height *gpu*))
         (x (gpu-disp-x *gpu*)) (y (gpu-disp-y *gpu*)))
    (when (> (+ y h) 512) (setq h (- 512 y)))
    (if (gpu-24bit-p *gpu*)
        (when (> (+ (* 2 x) (* 3 w)) 2048) (setq w (floor (- 2048 (* 2 x)) 3)))
        (when (> (+ x w) 1024) (setq w (- 1024 x))))
    (+ w (* 65536 h))))

(defun ps1-frame-hash ()
  "a 64-bit FNV-1a hash of the displayed picture's RGB"
  (let* ((s (display-size)) (w (logand s #xFFFF)) (h (ash s -16)) (hash #xCBF29CE484222325))
    (declare (type u64 hash))
    (dotimes (y h)
      (dotimes (x w)
        (setq hash (wrap 64 (* (logxor hash (display-rgb *gpu* x y)) #x100000001B3)))))
    hash))

(declaim (type u8 *show-vram*))
(defparameter *show-vram* 0)            ; 1: all of VRAM is shown (15-bit), for debugging

(defun ps1-present-frame ()
  "show the display area"
  (let* ((s (if (= *show-vram* 1) (+ 1024 (* 65536 512)) (display-size))) (w (logand s #xFFFF)) (h (ash s -16)))
    (if (or (and (= *show-vram* 0) (not (gpu-display-enabled-p *gpu*))) (= w 0) (= h 0))
        (host-vkp-frame-end 0)
        (progn
          (when (or (= *pr-image* 0) (/= w *pr-w*) (/= h *pr-h*))
            (setq *pr-image* (host-vkp-texture w h 1 1 1 vk-format-r8g8b8a8-unorm 0) *pr-w* w *pr-h* h))
          (host-vkp-frame-begin)
          (let ((o 0))
            (declare (type u32 o))
            (dotimes (y h)
              (dotimes (x w)
                (let ((c (if (= *show-vram* 1) (vram-rgb (vram-ref *gpu* x y)) (display-rgb *gpu* x y))))
                  ;; R G B A in memory order: a little-endian word
                  (host-vkp-put32 o (logior (ash (logand c #xFF) 16) (logand c #xFF00) (ash c -16) #xFF000000))
                  (setq o (+ o 4))))))
          (host-vkp-texture-copy *pr-image* 0 0 w h 1 0)
          (host-vkp-frame-end *pr-image*))))
  nil)

(defun ps1-vblank ()
  "a frame: shown, hashed when asked"
  (setq *frames* (+ *frames* 1))
  (when (and (= *present-on* 1) (= (mod *frames* *present-every*) 0))
    (ps1-present-frame))
  (when (and (/= *hash-every* 0) (= (mod *frames* *hash-every*) 0))
    (say 0 "frame " (udec *frames*) " hash " (hex (ps1-frame-hash) 16) " size "
         (udec (gpu-display-width *gpu*)) "x" (udec (gpu-display-height *gpu*))
         " draws " (udec (gpu-draws *gpu*))))
  nil)
