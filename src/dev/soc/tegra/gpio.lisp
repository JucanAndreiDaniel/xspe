;;;; gpio.lisp - Tegra's GPIO block: eight banks of four ports, plain and masked registers, an interrupt line a bank.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The general-purpose pins of src/dev/io/gpio with Tegra's register layout,
;;;; as [HEKATE] bdk/soc/gpio.c drives it; the interrupt registers checked
;;;; against [T210TRM] 9.13.5-9.13.8 (when INT_STA latches: src/dev/io/gpio),
;;;; the rest *unverified* beyond that use. Port P (A = 0 ... EE = 29) is in bank
;;;; P/4 at 100h * bank + 4 * (P mod 4) from each register's base:
;;;;
;;;;   00h CNF (1: GPIO, 0: the pin's special function)   80h its masked form
;;;;   10h OE                                              90h
;;;;   20h OUT                                             A0h
;;;;   30h IN (read only)
;;;;   40h INT_STA                                         C0h (masked W1C)
;;;;   50h INT_ENB                                         D0h
;;;;   60h INT_LVL (src/dev/io/gpio's layout)              E0h (masked lvl 7:0)
;;;;   70h INT_CLR: a 1 clears that pin's INT_STA
;;;;   B0h DB_CTRL, F0h DB_CNT: debounce, kept (a debounced pin changes at once)
;;;;
;;;; A masked register writes the pins whose bit is set in 15:8 with bits
;;;; 7:0 (the T210 TRM *unverified*: [HEKATE] does not use them); C0h clears
;;;; latched INT_STA bits where both mask (15:8) and value (7:0) are 1, and
;;;; E0h updates INT_LVL bits 7:0 while preserving EDGE (15:8) and DELTA (23:16)
;;;; (UNVERIFIED, derived from alula/tegra_slopemu hw/arm/tegra2/ppsb/gpio/gpio.c).
;;;; Bank B's interrupt is line B of DEV-IRQ.

(in-package :dev.soc.tegra)

(defstruct (tegra-gpio (:include gpio) (:conc-name tgpio-)))

(defun tgpio-port (off)
  "the port of the register at byte offset OFF"
  (declare (type u32 off))
  (+ (* 4 (ldb (byte 3 8) off)) (ldb (byte 2 2) off)))

(defun tgpio-update-irq (g)
  (declare (type tegra-gpio g))
  (let ((lines 0))
    (dotimes (b 8)
      (when (= (gpio-irq-ports g (* 4 b) 4) 1) (setq lines (logior lines (ash 1 b)))))
    (setf (dev-irq g) lines))
  nil)

(defun tgpio-after (g p)
  "after a write of port P: its levels seen again, the lines"
  (declare (type tegra-gpio g) (type u32 p))
  (gpio-update g p)
  (tgpio-update-irq g)
  nil)

(defmacro tgpio-masked (place v)
  "a masked register write: the pins bits 15:8 of V select take bits 7:0"
  `(let ((m (ldb (byte 8 8) ,v)))
     (setf ,place (logior (logand ,place (logxor #xFF m)) (logand ,v m)))))

;;; ---- the registers -----------------------------------------------------------------------
;;; Port I = 4 * bank + its place in the bank.  From 800h nothing answers; the offsets with no register are kept

(defdevice tgpio :size #x1000 :width 32 :lanes t :state (tegra-gpio g :declared t)
  :rest (if (>= off #x800) 0 (dev-read g off))
  :rest-write ((when (< off #x800) (dev-store g off v mask) (tgpio-after g (tgpio-port off)))))

(defdevreg tgpio cnf     (#x00 :count (4 8) :stride (4 #x100)) :place (aref (gpio-cnf g) i) :keep #xFF
  :write ((tgpio-after g i)))
(defdevreg tgpio oe      (#x10 :count (4 8) :stride (4 #x100)) :place (aref (gpio-oe g) i) :keep #xFF
  :write ((tgpio-after g i)))
(defdevreg tgpio out     (#x20 :count (4 8) :stride (4 #x100)) :place (aref (gpio-out g) i) :keep #xFF
  :write ((tgpio-after g i)))
(defdevreg tgpio in      (#x30 :count (4 8) :stride (4 #x100)) :access :ro :read (gpio-level g i)
  :write ((tgpio-after g i)))
(defdevreg tgpio int-sta (#x40 :count (4 8) :stride (4 #x100)) :place (aref (gpio-int-sta g) i) :keep #xFF
  :write ((tgpio-after g i)))
(defdevreg tgpio int-enb (#x50 :count (4 8) :stride (4 #x100)) :place (aref (gpio-int-enb g) i) :keep #xFF
  :write ((tgpio-after g i)))
(defdevreg tgpio int-lvl (#x60 :count (4 8) :stride (4 #x100)) :place (aref (gpio-int-lvl g) i) :keep #xFFFFFF
  :write ((tgpio-after g i)))
(defdevreg tgpio int-clr (#x70 :count (4 8) :stride (4 #x100)) :keep 0 :read 0
  :write ((setf (aref (gpio-int-sta g) i) (logand (aref (gpio-int-sta g) i) (logxor #xFF (logand v #xFF))))
          (tgpio-after g i)))
(defdevreg tgpio cnf-msk (#x80 :count (4 8) :stride (4 #x100)) :keep 0 :read (aref (gpio-cnf g) i)
  :write ((tgpio-masked (aref (gpio-cnf g) i) written) (tgpio-after g i)))
(defdevreg tgpio oe-msk  (#x90 :count (4 8) :stride (4 #x100)) :keep 0 :read (aref (gpio-oe g) i)
  :write ((tgpio-masked (aref (gpio-oe g) i) written) (tgpio-after g i)))
(defdevreg tgpio out-msk (#xA0 :count (4 8) :stride (4 #x100)) :keep 0 :read (aref (gpio-out g) i)
  :write ((tgpio-masked (aref (gpio-out g) i) written) (tgpio-after g i)))
(defdevreg tgpio db-msk  (#xB0 :count (4 8) :stride (4 #x100)) :keep 0 :read (dev-read g off)
  :write ((tgpio-masked (dev-reg g off) written) (tgpio-after g i)))
(defdevreg tgpio sta-msk (#xC0 :count (4 8) :stride (4 #x100)) :keep 0 :read (aref (gpio-int-sta g) i)
  :write ((let ((clr (logand (ldb (byte 8 8) written) (logand written #xFF))))
            (setf (aref (gpio-int-sta g) i) (logand (aref (gpio-int-sta g) i) (logxor #xFF clr))))
          (tgpio-after g i)))
(defdevreg tgpio enb-msk (#xD0 :count (4 8) :stride (4 #x100)) :keep 0 :read (aref (gpio-int-enb g) i)
  :write ((tgpio-masked (aref (gpio-int-enb g) i) written) (tgpio-after g i)))
(defdevreg tgpio lvl-msk (#xE0 :count (4 8) :stride (4 #x100)) :keep 0 :read (logand (aref (gpio-int-lvl g) i) #xFF)
  :write ((let ((m (ldb (byte 8 8) written)))
            (setf (aref (gpio-int-lvl g) i)
                  (logior (logand (aref (gpio-int-lvl g) i) (logxor #xFFFFFF m)) (logand written m))))
          (tgpio-after g i)))

(define-device-access tgpio :read tgpio-read :write tgpio-write)

(defun tgpio-drive (g port pins level)
  "the board drives PINS of PORT to LEVEL"
  (declare (type tegra-gpio g) (type u32 port pins level))
  (gpio-drive g port pins level)
  (tgpio-update-irq g))

(defun tgpio-reset (g)
  "reset Tegra GPIO configuration and interrupt state while preserving board-driven levels"
  (declare (type tegra-gpio g))
  (gpio-reset g)
  (tgpio-update-irq g))
