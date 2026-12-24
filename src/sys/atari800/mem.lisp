;;;; mem.lisp - Atari 800 memory map: GTIA, POKEY, MC6821 PIA, ANTIC, RAM/Cart/OS & 6502 bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

(defun a8-update-irq ()
  (setf (m6502-irq *cpu*)
        (if (or (= (pokey-irq-p) 1) (= (pia-irq-p *pia*) 1)) 1 0))
  nil)

(defun gtia-read (r)
  (declare (type u8 r))
  (case (logand r #x1F)
    (#x14 #x01) ; PAL/NTSC (bit 0 = 1: NTSC)
    (#x1F *gtia-consol*)
    (t #x00)))

(defun gtia-write (r v)
  (declare (type u8 r v))
  (let ((reg (logand r #x1F)))
    (declare (type u8 reg))
    (cond
      ((and (>= reg #x12) (<= reg #x15)) (setf (aref *gtia-colpm* (- reg #x12)) v))
      ((and (>= reg #x16) (<= reg #x19)) (setf (aref *gtia-colpf* (- reg #x16)) v))
      ((= reg #x1A) (setq *gtia-colbk* v))
      ((= reg #x1B) (setq *gtia-prior* v))
      ((= reg #x1D) (setq *gtia-gractl* v))
      (t nil)))
  nil)

(defun antic-read (r)
  (declare (type u8 r))
  (case (logand r #x0F)
    (#x0B (logand (ash *scanline* -1) #xFF)) ; VCOUNT
    (#x0F *antic-nmist*)                     ; NMIST
    (t #xFF)))

(defun antic-write (r v)
  (declare (type u8 r v))
  (case (logand r #x0F)
    (#x00 (setq *antic-dmactl* v))
    (#x01 (setq *antic-chactl* v))
    (#x02 (setq *antic-dlist* (logior (logand *antic-dlist* #xFF00) v)))
    (#x03 (setq *antic-dlist* (logior (logand *antic-dlist* #x00FF) (ash v 8))))
    (#x04 (setq *antic-hscrol* v))
    (#x05 (setq *antic-vscrol* v))
    (#x07 (setq *antic-pmbase* v))
    (#x09 (setq *antic-chbase* v))
    (#x0E (setq *antic-nmien* v))
    (#x0F (setq *antic-nmist* 0)) ; NMIRES
    (t nil))
  nil)

;;; ---- the 6502 bus -----------------------------------------------------------------------------

(declaim (notinline a8-tick-cycle))
(defun a8-tick-cycle () nil)

(defbusmap a8 (:bits 16 :sizes (8) :open #xFF :peek ((8 a8-peek8) (8 isa.m6502::m6502-bus-peek8))
               :for ((isa.m6502::m6502-bus :before (a8-tick-cycle))))
  ;; a cartridge ends at C000h, whatever its size (the loader takes 16 KiB at most): the RAM stops where it begins
  (under-cart #x8000 #x4000 :ram (+ +ram+ #x8000) :limit (- #x4000 *cart-size*) :when (> *cart-size* 0))
  (cart       #x8000 #x4000 :rom (- (+ +cart-rom+ *cart-size*) #x4000) :when (> *cart-size* 0))
  (cart-wr    #x8000 #x4000 :write :ignored :when (> *cart-size* 0))
  (ram        #x0000 #xC000 :ram +ram+)
  (gtia       #xD000 #x100  :mirror #x20 :read (gtia-read off) :write (gtia-write off v))
  (pokey      #xD200 #x100  :mirror #x10 :read (pokey-read off) :write (pokey-write off v) :after-write (a8-update-irq))
  ;; D300h PA, D301h PB, D302h CRA, D303h CRB: the PIA's register select takes the two address bits crossed
  (pia        #xD300 #x100  :read (pia-read *pia* (logior (ash (logand a 1) 1) (ash (logand a 2) -1)))
                            :write (pia-write *pia* (logior (ash (logand a 1) 1) (ash (logand a 2) -1)) v)
                            :after (a8-update-irq))
  (antic      #xD400 #x100  :mirror #x10 :read (antic-read off) :write (antic-write off v))
  ;; the rest of D000h-D7FFh reads the RAM below, which a peek does not see (FFh)
  (d-gaps     #xD000 #x800  :read (mem-read 8 (+ +ram+ a)))
  (os         #xD800 #x2800 :rom +os-rom+ :wraps *os-size* :when (> *os-size* 0))
  (under-os   #xD800 #x2800 :ram (+ +ram+ #xD800) :access :wo :when (= *os-size* 0))
  (high       #xC000 #x4000 :ram (+ +ram+ #xC000) :access :ro))
