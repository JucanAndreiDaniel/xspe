;;;; hw.lisp - FM Towns Marty I/O ports: system ID, 1 us timer, PIC, PIT, CRTC, sprites, palette,
;;;;           joypads, YM2612/RF5C68 audio and CD-ROM registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#4131): a device's registers decoded by a case. Wanted: DEFDEVREG (src/core/devreg.lisp).

(in-package :sys.towns)

(declaim (type u8 *sys-ctrl* *power-off* *pic0-imr* *pic1-imr* *pic0-irr* *pic1-irr*
               *timer-irq* *pad1* *pad2* *pad-com*
               *ym-addr0* *ym-addr1* *cd-status* *cd-cmd*)
         (type (simple-array u8 (4)) *pit-regs*)
         (type (simple-array u8 (256)) *ym-bank0* *ym-bank1*)
         (type (simple-array u8 (16)) *cd-param*)
         (type u8 *cd-param-idx*))

(defparameter *sys-ctrl* 0)
(defparameter *power-off* 0)
(defparameter *pic0-imr* #xFF)
(defparameter *pic1-imr* #xFF)
(defparameter *pic0-irr* 0)
(defparameter *pic1-irr* 0)
(defparameter *timer-irq* 0)
(defparameter *pit-regs* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *pad1* #xFF)                   ; active-low buttons (1 = released)
(defparameter *pad2* #xFF)
(defparameter *pad-com* 0)
(defparameter *ym-addr0* 0)
(defparameter *ym-addr1* 0)
(defparameter *ym-bank0* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *ym-bank1* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *cd-status* #x01)              ; bit 0 = ready
(defparameter *cd-cmd* 0)
(defparameter *cd-param* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *cd-param-idx* 0)

(defun hw-reset ()
  (setq *sys-ctrl* 0 *power-off* 0
        *pic0-imr* #xFF *pic1-imr* #xFF *pic0-irr* 0 *pic1-irr* 0
        *timer-irq* 0 *pad1* #xFF *pad2* #xFF *pad-com* 0
        *ym-addr0* 0 *ym-addr1* 0
        *cd-status* #x01 *cd-cmd* 0 *cd-param-idx* 0)
  (dotimes (i 4) (setf (aref *pit-regs* i) 0))
  (dotimes (i 256)
    (setf (aref *ym-bank0* i) 0
          (aref *ym-bank1* i) 0))
  (dotimes (i 16)
    (setf (aref *cd-param* i) 0))
  nil)

(defun hw-set-pad (port mask)
  "Set joypad PORT (0 or 1) active-low button mask."
  (declare (type u8 port mask))
  (if (= port 0)
      (setq *pad1* mask)
      (setq *pad2* mask))
  nil)

(defun hw-in8 (port)
  "Read 8 bits from FM Towns I/O PORT."
  (declare (type u32 port))
  (let ((p (logand port #xFFFF)))
    (declare (type u32 p))
    (cond
      ;; Master & Slave 8259 PIC
      ((= p #x0000) *pic0-irr*)
      ((= p #x0002) *pic0-imr*)
      ((= p #x0010) *pic1-irr*)
      ((= p #x0012) *pic1-imr*)
      ;; System control & power
      ((= p #x0020) *sys-ctrl*)
      ((= p #x0022) (if (= *power-off* 1) #x40 0))
      ;; Free-running 1 us 16-bit timer (16 MHz / 16 = 1 MHz)
      ((= p #x0026) (logand (floor *ticks* 16) #xFF))
      ((= p #x0027) (logand (ash (floor *ticks* 16) -8) #xFF))
      ;; Machine ID (FM Towns Marty / 386SX: 0004h)
      ((= p #x0030) #x04)
      ((= p #x0031) #x00)
      ((= p #x0032) 0)
      ;; 8253/8254 PIT
      ((or (= p #x0040) (= p #x0042) (= p #x0044) (= p #x0046))
       (aref *pit-regs* (ash (- p #x0040) -1)))
      ;; Timer IRQ control/status
      ((= p #x0060) *timer-irq*)
      ;; CRTC index & 16-bit data (0440h, 0442h..0443h)
      ((= p #x0440) *crtc-idx*)
      ((= p #x0442)
       (if (= *crtc-idx* 30)
           ;; R30: bit 0 = VSync active in last 10% of frame
           (let ((rem (mod *ticks* +frame-ticks+)))
             (declare (type u64 rem))
             (logior (logand (aref *crtc* 30) #xFE)
                     (if (>= rem (- +frame-ticks+ 26667)) 1 0)))
           (logand (aref *crtc* *crtc-idx*) #xFF)))
      ((= p #x0443) (logand (ash (aref *crtc* *crtc-idx*) -8) #xFF))
      ;; Video Out index & data
      ((= p #x0448) *vout-idx*)
      ((= p #x044A) (aref *vout* *vout-idx*))
      ;; Sprite controller index & data
      ((= p #x0450) *spr-idx*)
      ((= p #x0452) (aref *spr-reg* *spr-idx*))
      ;; VRAM access control
      ((= p #x0458) 0)
      ((= p #x045A) *vram-bank*)
      ;; CD-ROM registers (04C0h..04CEh)
      ((= p #x04C0) *cd-status*)
      ((and (>= p #x04C2) (<= p #x04CE)) 0)
      ;; Joypads (04D0h, 04D2h, 04D6h)
      ((= p #x04D0) *pad1*)
      ((= p #x04D2) *pad2*)
      ((= p #x04D6) *pad-com*)
      ;; YM2612 FM synth (04D8h..04DFh) - status 0 = not busy
      ((= p #x04D8) 0)
      ((= p #x04DA) (aref *ym-bank0* *ym-addr0*))
      ((= p #x04DC) 0)
      ((= p #x04DE) (aref *ym-bank1* *ym-addr1*))
      ;; 256-colour palette DAC (FD90h..FD96h) and Video output mode (FDA0h)
      ((= p #xFD90) *pal-idx*)
      ((= p #xFD92) (aref *pal-b* *pal-idx*))
      ((= p #xFD94) (aref *pal-r* *pal-idx*))
      ((= p #xFD96) (aref *pal-g* *pal-idx*))
      ((= p #xFDA0) *video-mode*)
      (t
       (setq *port-unmapped* (+ *port-unmapped* 1))
       #xFF))))

(defun hw-out8 (port val)
  "Write 8 bits VAL to FM Towns I/O PORT."
  (declare (type u32 port) (type u8 val))
  (let ((p (logand port #xFFFF)))
    (declare (type u32 p))
    (cond
      ;; PIC
      ((= p #x0000) (when (= val #x20) (setq *pic0-irr* 0)))
      ((= p #x0002) (setq *pic0-imr* val))
      ((= p #x0010) (when (= val #x20) (setq *pic1-irr* 0)))
      ((= p #x0012) (setq *pic1-imr* val))
      ;; System control & power-off
      ((= p #x0020) (setq *sys-ctrl* val))
      ((= p #x0022)
       (when (logbitp 6 val)
         (setq *power-off* 1 *towns-stop* 2 *exit-code* 0)))
      ((= p #x0032) nil)
      ;; PIT
      ((or (= p #x0040) (= p #x0042) (= p #x0044) (= p #x0046))
       (setf (aref *pit-regs* (ash (- p #x0040) -1)) val))
      ((= p #x0060) (setq *timer-irq* val))
      ;; CRTC
      ((= p #x0440) (setq *crtc-idx* (logand val #x1F)))
      ((= p #x0442)
       (setf (aref *crtc* *crtc-idx*)
             (logior (logand (aref *crtc* *crtc-idx*) #xFF00) val)))
      ((= p #x0443)
       (setf (aref *crtc* *crtc-idx*)
             (logior (logand (aref *crtc* *crtc-idx*) #x00FF) (ash val 8))))
      ;; Video Out
      ((= p #x0448) (setq *vout-idx* (logand val 3)))
      ((= p #x044A) (setf (aref *vout* *vout-idx*) val))
      ;; Sprite controller
      ((= p #x0450) (setq *spr-idx* (logand val 7)))
      ((= p #x0452) (setf (aref *spr-reg* *spr-idx*) val))
      ;; VRAM access
      ((= p #x0458) nil)
      ((= p #x045A) (setq *vram-bank* val))
      ;; CD-ROM
      ((= p #x04C2) (setq *cd-cmd* val *cd-param-idx* 0))
      ((= p #x04C4)
       (setf (aref *cd-param* (logand *cd-param-idx* 15)) val)
       (setq *cd-param-idx* (logand (+ *cd-param-idx* 1) 15)))
      ((and (>= p #x04C0) (<= p #x04CE)) nil)
      ;; Joypad COM
      ((= p #x04D6) (setq *pad-com* val))
      ;; YM2612 FM
      ((= p #x04D8) (setq *ym-addr0* val))
      ((= p #x04DA) (setf (aref *ym-bank0* *ym-addr0*) val))
      ((= p #x04DC) (setq *ym-addr1* val))
      ((= p #x04DE) (setf (aref *ym-bank1* *ym-addr1*) val))
      ;; RF5C68 PCM
      ((and (>= p #x04F0) (<= p #x04F8))
       (towns-audio-catch-up)
       (rf5c68-write (- p #x04F0) val))
      ;; Palette & Video output mode
      ((= p #xFD90) (setq *pal-idx* val))
      ((= p #xFD92) (setf (aref *pal-b* *pal-idx*) val))
      ((= p #xFD94) (setf (aref *pal-r* *pal-idx*) val))
      ((= p #xFD96) (setf (aref *pal-g* *pal-idx*) val))
      ((= p #xFDA0) (setq *video-mode* val))
      (t
       (setq *port-unmapped* (+ *port-unmapped* 1)))))
  nil)

(defun hw-port-in (port w)
  "Read W bits (8, 16 or 32) from I/O PORT."
  (declare (type u32 port) (type u8 w))
  (let ((n (ash w -3)) (v 0))
    (declare (type u8 n) (type u32 v))
    (dotimes (i n v)
      (setq v (logior v (ash (hw-in8 (+ port i)) (* i 8)))))))

(defun hw-port-out (port w v)
  "Write W bits (8, 16 or 32) V to I/O PORT."
  (declare (type u32 port v) (type u8 w))
  (let ((n (ash w -3)))
    (declare (type u8 n))
    (dotimes (i n)
      (hw-out8 (+ port i) (logand (ash v (- (* i 8))) #xFF))))
  nil)

;; Hook IA-32 IN/OUT instructions to FM Towns I/O space
(defun isa.i386:i386-port-in (c w port)
  (declare (type i386 c) (type u8 w) (type u32 port) (ignorable c))
  (hw-port-in port w))

(defun isa.i386:i386-port-out (c w port v)
  (declare (type i386 c) (type u8 w) (type u32 port v) (ignorable c))
  (hw-port-out port w v))
