;;;; hw.lisp - FM Towns Marty I/O ports: system ID, 1 us timer, PIC, PIT, CRTC, sprites, palette,
;;;;           joypads, YM2612/RF5C68 audio and CD-ROM registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.towns)

(declaim (type u8 *sys-ctrl* *power-off* *pic0-imr* *pic1-imr* *pic0-irr* *pic1-irr*
               *timer-irq* *pad1* *pad2* *pad-com*
               *ym-addr0* *ym-addr1* *cd-status* *cd-cmd*)
         (type (simple-array u8 (4)) *pit-regs*)
         (type (simple-array u8 (256)) *ym-bank0* *ym-bank1*)
         (type (simple-array u8 (16)) *cd-param*)
         (type u8 *cd-param-idx*))

(defparameter *power-off* 0)
(defparameter *pic0-irr* 0)
(defparameter *pic1-irr* 0)
(defparameter *pit-regs* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *pad1* #xFF)                   ; active-low buttons (1 = released)
(defparameter *pad2* #xFF)
(defparameter *ym-bank0* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *ym-bank1* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *cd-status* #x01)              ; bit 0 = ready
(defparameter *cd-cmd* 0)
(defparameter *cd-param* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *cd-param-idx* 0)

;;; ---- the I/O ports: (HW-IN8 port), (HW-OUT8 port v) ------------------------------------------
;;; A port with none reads FFh, and it and a write that no port takes are counted.

(defun port-miss ()
  (setq *port-unmapped* (+ *port-unmapped* 1))
  nil)

(defdevice ports :size #x10000 :width 8 :rest (progn (port-miss) #xFF) :rest-write ((port-miss)))

;; master and slave 8259: a 20h written ends the interrupt
(defdevreg ports pic0-irr   #x0000 :keep 0 :read *pic0-irr* :write ((when (= v #x20) (setq *pic0-irr* 0))))
(defdevreg ports pic0-imr   #x0002 :var *pic0-imr* :reset #xFF)
(defdevreg ports pic1-irr   #x0010 :keep 0 :read *pic1-irr* :write ((when (= v #x20) (setq *pic1-irr* 0))))
(defdevreg ports pic1-imr   #x0012 :var *pic1-imr* :reset #xFF)
;; system control and power off
(defdevreg ports system     #x0020 :var *sys-ctrl*)
(defdevreg ports power      #x0022 :keep 0 :read (if (= *power-off* 1) #x40 0)
  :write ((when (logbitp 6 v) (setq *power-off* 1 *towns-stop* 2 *exit-code* 0))))
;; the free-running 16-bit timer, 1 us a step
(defdevreg ports timer-low  #x0026 :access :ro :read (logand (floor *ticks* 16) #xFF) :moves t :write ((port-miss)))
(defdevreg ports timer-high #x0027 :access :ro :read (logand (ash (floor *ticks* 16) -8) #xFF) :moves t :write ((port-miss)))
;; machine ID (Marty, 386SX: 0004h)
(defdevreg ports id-low     #x0030 :access :ro :read #x04 :write ((port-miss)))
(defdevreg ports id-high    #x0031 :access :ro :read #x00 :write ((port-miss)))
(defdevreg ports id-more    #x0032 :keep 0 :read 0)
(defdevreg ports pit        (#x0040 :count 4 :stride 2) :place (aref *pit-regs* i))
(defdevreg ports timer-irq  #x0060 :var *timer-irq*)
;; CRTC: an index and 16-bit data; R30's bit 0 is VSync, up in the frame's last tenth
(defdevreg ports crtc-index #x0440 :place *crtc-idx* :keep #x1F)
(defdevreg ports crtc-low   #x0442 :place (ldb (byte 8 0) (aref *crtc* *crtc-idx*))
  :read (if (= *crtc-idx* 30)
            (let ((rem (mod *ticks* +frame-ticks+)))
              (declare (type u64 rem))
              (logior (logand (aref *crtc* 30) #xFE) (if (>= rem (- +frame-ticks+ 26667)) 1 0)))
            (logand (aref *crtc* *crtc-idx*) #xFF))
  :moves t)
(defdevreg ports crtc-high  #x0443 :place (ldb (byte 8 8) (aref *crtc* *crtc-idx*)))
(defdevreg ports vout-index #x0448 :place *vout-idx* :keep #x03)
(defdevreg ports vout-data  #x044A :place (aref *vout* *vout-idx*))
(defdevreg ports spr-index  #x0450 :place *spr-idx* :keep #x07)
(defdevreg ports spr-data   #x0452 :place (aref *spr-reg* *spr-idx*))
(defdevreg ports vram-mask  #x0458 :keep 0 :read 0)
(defdevreg ports vram-bank  #x045A :place *vram-bank*)
;; CD-ROM, 04C0h-04CEh
(defdevreg ports cd-status  #x04C0 :keep 0 :read *cd-status*)
(defdevreg ports cd-none    #x04C1 :access :wo :keep 0)
(defdevreg ports cd-command #x04C2 :keep 0 :read 0 :write ((setq *cd-cmd* v *cd-param-idx* 0)))
(defdevreg ports cd-three   #x04C3 :keep 0 :read 0)
(defdevreg ports cd-param   #x04C4 :keep 0 :read 0
  :write ((setf (aref *cd-param* (logand *cd-param-idx* 15)) v)
          (setq *cd-param-idx* (logand (+ *cd-param-idx* 1) 15))))
(defdevreg ports cd-rest    (#x04C5 :count 10 :stride 1) :keep 0 :read 0)
;; joypads
(defdevreg ports pad1       #x04D0 :access :ro :read *pad1* :write ((port-miss)))
(defdevreg ports pad2       #x04D2 :access :ro :read *pad2* :write ((port-miss)))
(defdevreg ports pad-com    #x04D6 :var *pad-com*)
;; YM2612: an address and its data, two banks; the status is never busy
(defdevreg ports ym-address0 #x04D8 :var *ym-addr0* :read 0)
(defdevreg ports ym-data0    #x04DA :place (aref *ym-bank0* *ym-addr0*))
(defdevreg ports ym-address1 #x04DC :var *ym-addr1* :read 0)
(defdevreg ports ym-data1    #x04DE :place (aref *ym-bank1* *ym-addr1*))
(defdevreg ports rf5c68      (#x04F0 :count 9 :stride 1) :access :wo :keep 0
  :write ((towns-audio-catch-up) (rf5c68-write i v)))
;; the 256-colour palette and the video output mode
(defdevreg ports pal-index  #xFD90 :place *pal-idx*)
(defdevreg ports pal-blue   #xFD92 :place (aref *pal-b* *pal-idx*) :write ((towns-pal-changed)))
(defdevreg ports pal-red    #xFD94 :place (aref *pal-r* *pal-idx*) :write ((towns-pal-changed)))
(defdevreg ports pal-green  #xFD96 :place (aref *pal-g* *pal-idx*) :write ((towns-pal-changed)))
(defdevreg ports video-mode #xFDA0 :place *video-mode*)
(define-device-access ports :read hw-in8 :write hw-out8)

(defun hw-reset ()
  (ports-registers-reset)
  (setq *power-off* 0 *pic0-irr* 0 *pic1-irr* 0 *pad1* #xFF *pad2* #xFF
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
