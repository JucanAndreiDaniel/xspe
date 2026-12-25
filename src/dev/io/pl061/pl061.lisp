;;;; pl061.lisp - ARM PrimeCell PL061 8-bit GPIO controller: masked data, edge/level IRQs, PrimeCell IDs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PL061] (ARM PrimeCell General Purpose Input/Output (PL061) Technical
;;;; Reference Manual, ARM DDI 0190B, Chapter 3):
;;;;   000h..3FCh  GPIODATA  Masked data access; address bits [9:2] are the 8-bit mask
;;;;   400h        GPIODIR   Direction (1=output, 0=input)
;;;;   404h        GPIOIS    Interrupt Sense (1=level, 0=edge)
;;;;   408h        GPIOIBE   Interrupt Both Edges (1=both edges when IS=0)
;;;;   40Ch        GPIOIEV   Interrupt Event (1=rising/high, 0=falling/low)
;;;;   410h        GPIOIE    Interrupt Mask (1=unmasked)
;;;;   414h        GPIORIS   Raw Interrupt Status (RO)
;;;;   418h        GPIOMIS   Masked Interrupt Status (RO: RIS & IE)
;;;;   41Ch        GPIOIC    Interrupt Clear (WO: clears edge-triggered RIS bits written 1)
;;;;   420h        GPIOAFSEL Mode Control Select (1=hardware alt function, 0=software)
;;;;   FE0h..FECh  PeriphID0..3 (61h, 10h, 04h, 00h)
;;;;   FF0h..FFCh  PCellID0..3  (0Dh, F0h, 05h, B1h)

(in-package :dev.io.pl061)

(defstruct (pl061 (:include dev))
  ;; Declared register backing slots
  (data 0 :type u32)
  (dir 0 :type u32)
  (is 0 :type u32)
  (ibe 0 :type u32)
  (iev 0 :type u32)
  (ie 0 :type u32)
  (ris 0 :type u32)
  (afsel 0 :type u32)
  ;; External pin state & previous sampled pin levels
  (ext 0 :type u32)
  (last 0 :type u32))

(defun pl061-get-pins (g)
  "Effective 8-bit pin levels: driven outputs from DATA, inputs from EXT."
  (declare (type pl061 g))
  (let ((dir (logand (pl061-dir g) #xFF)))
    (declare (type u32 dir))
    (logand #xFF (logior (logand (pl061-data g) dir)
                         (logand (pl061-ext g) (logxor #xFF dir))))))

(defun pl061-update (g)
  "Sample current pins, latch edge/level triggers into RIS, and update DEV-IRQ."
  (declare (type pl061 g))
  (let* ((now (pl061-get-pins g))
         (was (pl061-last g))
         (changed (logxor now was))
         (is (pl061-is g))
         (ibe (pl061-ibe g))
         (iev (pl061-iev g))
         (at-active (logxor #xFF (logxor now iev)))         ; 1 where pin matches IEV level
         (edge-mask (logxor #xFF is))
         (edge-hit (logior (logand edge-mask ibe changed)
                           (logand edge-mask (logxor #xFF ibe) changed at-active)))
         (level-hit (logand is at-active))
         ;; Level-triggered RIS reflects live level; edge-triggered RIS latches until GPIOIC clear
         (new-ris (logand #xFF (logior (logand (pl061-ris g) edge-mask) edge-hit level-hit))))
    (declare (type u32 now was changed is ibe iev at-active edge-mask edge-hit level-hit new-ris))
    (setf (pl061-last g) now
          (pl061-ris g) new-ris
          (dev-irq g) (if (/= (logand new-ris (pl061-ie g)) 0) 1 0)))
  nil)

(defun pl061-set-pins (g pins)
  "Drive external 8-bit input pin levels and update interrupts."
  (declare (type pl061 g) (type u32 pins))
  (setf (pl061-ext g) (logand pins #xFF))
  (pl061-update g)
  nil)

(defun pl061-data-read (g bitmask)
  (declare (type pl061 g) (type u32 bitmask))
  (logand (pl061-get-pins g) bitmask))

(defun pl061-data-write (g bitmask v)
  (declare (type pl061 g) (type u32 bitmask v))
  (let ((m (logand bitmask #xFF)))
    (declare (type u32 m))
    (setf (pl061-data g) (logior (logand (pl061-data g) (logxor #xFF m)) (logand v m))))
  (pl061-update g)
  nil)

(defun pl061-ic-write (g written)
  (declare (type pl061 g) (type u32 written))
  (let ((edge-mask (logxor #xFF (pl061-is g))))
    (declare (type u32 edge-mask))
    (setf (pl061-ris g) (logand (pl061-ris g) (logxor #xFF (logand written edge-mask)))))
  (pl061-update g)
  nil)

(defun pl061-periph-id (idx)
  (declare (type u32 idx))
  (case idx (0 #x61) (1 #x10) (2 #x04) (t #x00)))

(defun pl061-pcell-id (idx)
  (declare (type u32 idx))
  (case idx (0 #x0D) (1 #xF0) (2 #x05) (t #xB1)))

(defdevice pl061 :size #x1000 :width 32 :order :le :lanes t :state (pl061 g :declared t) :rest 0)

(defdevreg pl061 gdata     (#x000 :count 256 :stride 4) :keep 0
  :read (pl061-data-read g i) :write ((pl061-data-write g i written)))
(defdevreg pl061 dir       #x400 :keep #xFF :write ((pl061-update g)))
(defdevreg pl061 is        #x404 :keep #xFF :write ((pl061-update g)))
(defdevreg pl061 ibe       #x408 :keep #xFF :write ((pl061-update g)))
(defdevreg pl061 iev       #x40C :keep #xFF :write ((pl061-update g)))
(defdevreg pl061 ie        #x410 :keep #xFF :write ((pl061-update g)))
(defdevreg pl061 ris       #x414 :access :ro)
(defdevreg pl061 mis       #x418 :access :ro :read (logand (pl061-ris g) (pl061-ie g)))
(defdevreg pl061 ic        #x41C :access :wo :keep 0 :write ((pl061-ic-write g written)))
(defdevreg pl061 afsel     #x420 :keep #xFF)
(defdevreg pl061 periph-id (#xFE0 :count 4 :stride 4) :access :ro :read (pl061-periph-id i))
(defdevreg pl061 pcell-id  (#xFF0 :count 4 :stride 4) :access :ro :read (pl061-pcell-id i))

(define-device-access pl061)

(defun pl061-reset (g)
  (declare (type pl061 g))
  (dev-reset g)
  (pl061-registers-reset g)
  (setf (pl061-data g) 0 (pl061-last g) (pl061-get-pins g))
  (pl061-update g)
  nil)
