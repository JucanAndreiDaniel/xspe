;;;; usb.lisp - tests of the USB host controller on the IOP: its registers on the bus, its line 22, its channel's enable in DPCR2, its clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The controller (src/dev/ohci) through the IOP's bus, the IOP's clock
;;;; moved by the test:
;;;;  - its registers at 1F801600h-1F80165Bh; 1F801680h and the word past the
;;;;    second port count as not modelled;
;;;;  - a program of the test's does the reset of [PS2SDK]
;;;;    iop/usb/usbd/src/hcd.c's initHardware; the test then writes what its
;;;;    initHcdStructs writes (DPCR2's bit 27, HcHCCA, HcFmInterval,
;;;;    HcPeriodicStart, HcInterruptEnable, HcControl) and hub_resets.c's two
;;;;    port resets;
;;;;  - line 22 ([PS2TEK] "IOP Interrupts") at each rise of the controller's
;;;;    line: RootHubStatusChange, as hcd.c's handler clears it, and the rise
;;;;    its PostIntrEnableFunction makes;
;;;;  - the clock: 125 bit times in 384 IOP cycles, a frame boundary every
;;;;    36864 cycles, the cycle the IOP's next event is set at;
;;;;  - DPCR2's bit 27 clear ([PS2TEK] "IOP DMA"): the clock held, refused
;;;;    once when the controller is in USBOPERATIONAL;
;;;;  - a byte or a halfword written by its lanes;
;;;;  - the controller's memory: the IOP's RAM and its mirror, a TD that no
;;;;    device answers retired there, an address past 800000h.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun later (n) (setq *iop-cycles* (+ *iop-cycles* n)) (icnt-due))
(defun rd (a) (iop-io-read32 a))
(defun wr (a v) (iop-io-write32 a v))
(defun iram (a) (ram-read32 (+ +iop-flat+ a)))
(defun put-iop (a &rest words) (loop for x in words for k from a by 4 do (ram-write32 (+ +iop-flat+ k) x)))
(defun due-in () (if (= *icnt-next* +rcnt-never+) :never (- *icnt-next* *iop-cycles*)))
(defun fresh ()
  "the IOP at reset, the HCCA's page at F0000h zero"
  (iop-cpu-reset)
  (dotimes (k 64) (put-iop (+ #xF0000 (* 4 k)) 0))
  (setq *iop-io-unknown* 0))

;; [PS2SDK] hcd.c's initHardware (without its delay): every interrupt disabled, the lists disabled, HCR, HcControl
;; 0; it returns HcCommandStatus read again
(defparameter *reset*
  (isa.mips:mips-assemble
   :r3000a
   '((lui 8 #xBF80)
     (lui 9 #xFFFF) (ori 9 9 #xFFFF) (sw 9 #x1614 8)
     (lw 9 #x1604 8) (sll 0 0 0) (andi 9 9 #x7C3) (sw 9 #x1604 8)
     (ori 9 0 1) (sw 9 #x1608 8)
     (sw 0 #x1604 8)
     (lw 2 #x1608 8) (jr 31) (sll 0 0 0))
   #x80020000))

(defun usb-test-main ()
  (stage-reset)
  (setq *kern-log* 0)
  (fresh)
  ;; ---- the registers on the bus
  (check "the controller's reset values at 1F801600h: HcRevision, HcControl, HcFmInterval, two ports, both powered"
         (list (rd #x1F801600) (rd #x1F801604) (rd #x1F801634) (rd #x1F801648) (rd #x1F801654) (rd #x1F801658))
         '(#x10 0 #x2EDF #x202 #x100 #x100))
  (check "through kseg1, by 32, 16 and 8 bits" (list (iop-bus-read 32 #xBF801600) (iop-bus-read 16 #xBF801634) (iop-bus-read 8 #xBF801635))
         '(#x10 #x2EDF #x2E))
  (check "none of these counted as not modelled" *iop-io-unknown* 0)
  (wr #x1F801680 1)
  (check "1F801680h and the word past the second port are not the controller's: not modelled, counted"
         (list (rd #x1F801680) (rd #x1F80165C) *iop-io-unknown*) '(0 0 3))
  ;; ---- usbd's reset, by a program
  (wr #x1F801610 #x80000040) (wr #x1F801620 #x12340) (wr #x1F801604 #x300)
  (loop for x in *reset* for k from #x20000 by 4 do (ram-write32 (+ +iop-flat+ k) x))
  (check "the program returns HcCommandStatus after HCR: 0" (iop-call #x80020000 0 0 #x80040000 200) 0)
  (check "the controller after it: USBRESET, no enable, HcControlHeadED 0" (list (rd #x1F801604) (rd #x1F801610) (rd #x1F801620))
         '(0 0 0))
  ;; ---- what usbd writes next, and its port resets
  (wr #x1F801570 (logior (rd #x1F801570) #x08000000))
  (wr #x1F801618 #xF0000) (wr #x1F801634 #x27782EDF) (wr #x1F801640 #x2A2F)
  (wr #x1F801610 #x80000073)
  (wr #x1F801604 (logior (rd #x1F801604) #xBF))
  (check "DPCR2's bit 27 set; the controller in USBOPERATIONAL with its lists enabled; its first frame boundary 36864 cycles on"
         (list (rd #x1F801570) (rd #x1F801604) (rd #x1F801634) (rd #x1F801638) (rd #x1F80163C) (due-in))
         '(#x08000000 #xBF #x27782EDF #x2EDF 1 36864))
  (setq *iop-istat* 0)
  (wr #x1F801654 #x10) (wr #x1F801658 #x10)
  (check "the two port resets with no device: ConnectStatusChange, RootHubStatusChange, line 22"
         (list (rd #x1F801654) (rd #x1F801658) (rd #x1F80160C) *iop-istat*) '(#x10100 #x10100 #x40 #x400000))
  (setq *iop-istat* 0)
  (wr #x1F80160C #x40)
  (check "the handler clears RootHubStatusChange: the line falls, no bit" (list (rd #x1F80160C) *iop-istat*) '(0 0))
  (wr #x1F801654 #x1F0000)
  (check "and a port's change flags: a change, the line rises again, line 22 again"
         (list (rd #x1F801654) (rd #x1F80160C) *iop-istat*) '(#x100 #x40 #x400000))
  (setq *iop-istat* 0)
  (wr #x1F801658 #x1F0000)
  (check "the other port's with the line already up: no rise, no bit" (list (rd #x1F801658) *iop-istat*) '(#x100 0))
  (wr #x1F801614 #x80000000) (wr #x1F801610 #x80000000)
  (check "MIE disabled then enabled with an event still pending: a rise, line 22" *iop-istat* #x400000)
  (wr #x1F80160C #x40)
  (setq *iop-istat* 0)
  ;; ---- the clock
  (later 3)
  (check "3 IOP cycles are less than a bit time" (rd #x1F801638) #x2EDF)
  (later 1)
  (check "4 are one: FrameRemaining counts" (rd #x1F801638) #x2EDE)
  (later 96)
  (check "100 are 32 bit times; the frame boundary still 36864 cycles from the frame's start" (list (rd #x1F801638) (due-in))
         '(#x2EBF 36764))
  (later 36763)
  (check "a cycle before it: the frame's last bit time" (list (rd #x1F801638) (rd #x1F80163C) (due-in)) '(0 1 1))
  (later 1)
  (check "the boundary at the IOP's event: FrameNumber 2 in the HCCA in the IOP's RAM, StartOfFrame, the next one 36864 on"
         (list (iram #xF0080) (rd #x1F80163C) (rd #x1F80160C) (due-in)) '(2 2 #x4 36864))
  (check "StartOfFrame is not enabled: no line" *iop-istat* 0)
  (wr #x1F801610 #x4)
  (check "enabled with it pending: line 22" *iop-istat* #x400000)
  (wr #x1F80160C #x4)
  (setq *iop-istat* 0)
  (later 36864)
  (check "and at the next frame boundary, raised by the event" (list *iop-istat* (rd #x1F80163C)) '(#x400000 3))
  (check "the controller's registers never counted as not modelled" *iop-io-unknown* 3)
  ;; ---- DPCR2's bit 27 clear
  (fresh)
  (wr #x1F801618 #xF0000)
  (wr #x1F801604 #x80)
  (check "USBOPERATIONAL with the channel off: refused once, no frame boundary due" (list (rd #x1F80163C) (due-in)) '(1 :never))
  (later 100000)
  (check "its clock is held" (list (rd #x1F801638) (rd #x1F80163C) (iram #xF0080)) '(#x2EDF 1 0))
  (wr #x1F801570 #x08000000)
  (check "the bit set: the frame starts from there" (list (due-in) (rd #x1F801638)) '(36864 #x2EDF))
  (later 36864)
  (check "a frame later" (list (iram #xF0080) (rd #x1F80163C)) '(2 2))
  (later 1000)
  (wr #x1F801570 0)
  (check "the bit cleared 1000 cycles into a frame: held at 325 bit times" (list (due-in) (rd #x1F801638)) '(:never #x2D9A))
  (later 50000)
  (check "held, not said again" (list (rd #x1F801638) (rd #x1F80163C)) '(#x2D9A 2))
  (wr #x1F801570 #x08000000)
  (check "set again: the frame's rest, 35864 cycles" (due-in) 35864)
  (fresh)
  (wr #x1F801604 #x80)
  (check "after the IOP's reset the refusal is said once again" (due-in) :never)
  ;; ---- a frame that is no whole number of cycles, a write that ends the frames
  (fresh)
  (wr #x1F801570 #x08000000)
  (wr #x1F801618 #xF0000) (wr #x1F801634 #x9)
  (wr #x1F801604 #x80)
  (check "a frame of 10 bit times is 30.72 cycles: its boundary due at the 31st" (due-in) 31)
  (later 31)
  (check "and the next one 31 cycles on again" (list (iram #xF0080) (due-in)) '(2 31))
  (fresh)
  (wr #x1F801570 #x08000000)
  (wr #x1F801604 #x80)
  (later 1000)
  (wr #x1F801604 #xC0)
  (check "USBSUSPEND written 1000 cycles into a frame: the 325 bit times before the write counted" (rd #x1F801638) #x2D9A)
  ;; ---- a byte and a halfword by their lanes
  (fresh)
  (wr #x1F801570 #x08000000)
  (wr #x1F801610 #x80000044)
  (iop-bus-write 8 #x1F801617 #x80)
  (check "a byte written to HcInterruptDisable's top lane: MIE only, the other enables stay" (rd #x1F801610) #x44)
  (iop-bus-write 8 #x1F801610 #x02)
  (check "a byte written to HcInterruptEnable's low lane sets its bit" (rd #x1F801610) #x46)
  (wr #x1F801654 #x2)
  (iop-bus-write 8 #x1F80160D #xFF)
  (check "a byte written to HcInterruptStatus's lane 1 clears nothing of lane 0" (rd #x1F80160C) #x40)
  (iop-bus-write 8 #x1F80160C #x40)
  (check "and to lane 0, its bit" (rd #x1F80160C) 0)
  (check "a port's upper half read by 16 bits: ConnectStatusChange" (iop-bus-read 16 #x1F801656) 1)
  (wr #x1F801618 #x12345600)
  (iop-bus-write 8 #x1F80161A #xFF)
  (check "a byte written to HcHCCA's lane 2: the other lanes stay" (rd #x1F801618) #x12FF5600)
  (wr #x1F801618 0)
  (iop-bus-write 16 #x1F801604 #x0080)
  (check "a halfword written to HcControl: USBOPERATIONAL" (list (rd #x1F801604) (rd #x1F80163C)) '(#x80 1))
  (check "none counted as not modelled" *iop-io-unknown* 0)
  ;; ---- the controller's memory: a TD that no device answers, the mirror, an address that is no memory
  (fresh)
  (wr #x1F801570 #x08000000)
  (wr #x1F801618 #xF0000) (wr #x1F801620 #xF1000)
  (put-iop #xF1000 #x00080000 #xF2010 #xF2000 0)
  (put-iop #xF2000 #xF2000000 0 #xF2010 0)
  (wr #x1F801610 #x80000002)
  (wr #x1F801604 #x90) (wr #x1F801608 #x2)
  (later 36864)
  (check "a control TD in the IOP's RAM, no device: DEVICENOTRESPONDING, retired, its ED halted, on the done queue"
         (list (iram #xF2000) (iram #xF1008) (rd #x1F801630) *iop-istat*) '(#x5E000000 #xF2011 #xF2000 0))
  (later 36864)
  (check "a frame later: HccaDoneHead in the IOP's RAM, WritebackDoneHead, line 22"
         (list (iram #xF0084) (rd #x1F801630) (rd #x1F80160C) *iop-istat*) '(#xF2000 0 #x6 #x400000))
  (wr #x1F801618 #x2F0000)
  (later 36864)
  (check "the HCCA through the RAM's mirror at 200000h" (list (rd #x1F80163C) (iram #xF0080)) '(4 4))
  (wr #x1F801618 #x800000)
  (later 36864)
  (check "an HCCA past 800000h is no memory: UnrecoverableError, no further frame"
         (list (logand (rd #x1F80160C) #x10) (rd #x1F80163C) (due-in)) '(#x10 5 :never))
  ;; ---- the IOP's reset
  (iop-cpu-reset)
  (check "the IOP's reset resets the controller" (list (rd #x1F801604) (rd #x1F80160C) (rd #x1F801618) (due-in)) '(0 0 0 :never))
  nil)

(usb-test-main)
