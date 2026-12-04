;;;; usb.lisp - the USB host controller on the IOP: an OpenHCI one at 1F801600h, its line 22, its DMA channel's enable in DPCR2, its clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The controller is src/dev/ohci's description, with two ports ([PCSX2]
;;;; pcsx2/USB/USB.cpp's ohci_create; [PS2SDK] iop/usb/usbd/src/hub_resets.c
;;;; resets HcRhPortStatus[0] and [1]) and no device on them. What is the
;;;; IOP's:
;;;;
;;;; - The registers at 1F801600h ([PS2SDK] usbdpriv.h's OHCI_REG_BASE,
;;;;   [PCSX2]): HcRevision to HcRhPortStatus[2], 1F801600h-1F80165Bh. A
;;;;   word's write goes whole, a narrower one by its byte lanes, as the
;;;;   baseline device takes them ([OHCI] 7 asks for whole words; [PCSX2]
;;;;   drops a narrower access; *(unverified)* what the console does with
;;;;   one). The rest of the page is not the controller's: 1F801680h, where
;;;;   [PS2SDK] hcd.c writes 1 once after the controller's reset, is a
;;;;   register not modelled (counted and said as the others,
;;;;   IOP-IO-UNMODELLED): nothing at hand says what it is.
;;;; - Its memory is the IOP's RAM, as the IOP's bus mirrors it below
;;;;   800000h ([PS2TEK] "Memory Map").
;;;; - Its interrupt is line 22 ([PS2TEK] "IOP Interrupts"): I_STAT's bit is
;;;;   set when the controller's line rises. A driver that wants the bit again
;;;;   for what is still pending lowers the line and lets it rise: [PS2SDK]
;;;;   hcd.c's PostIntrEnableFunction writes MIE to HcInterruptDisable, then
;;;;   to HcInterruptEnable.
;;;; - Its DMA is the IOP's channel 'U', DPCR2's bits 24-27 ([PS2TEK] "IOP
;;;;   DMA": "USB DMA, controlled through USB registers", bit 27 the
;;;;   enable as a channel's in DPCR; [PS2SDK] hcd.c sets it after the
;;;;   controller's reset, before it writes HcHCCA). With the bit clear the
;;;;   controller cannot reach memory. What it then does with a frame is not
;;;;   known: here its clock is held, and a controller held in USBOPERATIONAL
;;;;   is refused, said once.
;;;; - Its clock: 12 MHz bit times, 125 in 384 of the IOP's cycles (36.864
;;;;   MHz). It is brought up to the IOP's clock at each access and at each
;;;;   frame boundary (the counters' event, iopcnt.lisp).

(in-package :sys.ps2)

(defvar *usb* (make-ohci))
(defconstant +iop-usb-line+ 22)
(declaim (type (unsigned-byte 64) *usb-last* *usb-event*)
         (type (unsigned-byte 32) *usb-frac* *usb-level* *usb-held-said*))
(defparameter *usb-last* 0)               ; the IOP cycle the controller's time was brought to
(defparameter *usb-frac* 0)               ; what that left of a bit time, in 384ths
(defparameter *usb-event* #xFFFFFFFFFFFFFFFF) ; the IOP cycle of its next frame boundary
(defparameter *usb-level* 0)              ; its line as the interrupt controller last saw it
(defparameter *usb-held-said* 0)

(defun iop-usb-reset ()
  (ohci-set-ports *usb* 2)
  (ohci-set-memory *usb* +iop-flat+ (- +iop-size+ 1) #x800000)
  (ohci-reset *usb*)
  (setq *usb-last* *iop-cycles* *usb-frac* 0 *usb-event* #xFFFFFFFFFFFFFFFF *usb-level* 0 *usb-held-said* 0)
  nil)

(defun iop-usb-sync ()
  "the controller brought up to the IOP's clock in whole bit times while DPCR2 enables its channel; its line's rise
   sent to the interrupt controller, its next frame boundary set"
  ;; the IOP's clock starts again at its kernel's reset
  (when (< *iop-cycles* *usb-last*) (setq *usb-last* *iop-cycles*))
  (let ((on (logbitp 27 (aref *iop-dma* 60))) (d (- *iop-cycles* *usb-last*)))
    (declare (type (unsigned-byte 64) d))
    (setq *usb-last* *iop-cycles*)
    (if on
        (let* ((total (+ (* d 125) *usb-frac*)) (n (floor total 384)))
          (declare (type (unsigned-byte 64) total n))
          (setq *usb-frac* (wrap 32 (- total (* n 384))))
          (unless (= n 0) (ohci-advance *usb* (min n #xFFFFFFFF))))
        (when (and (/= (ohci-to-event *usb*) +ohci-never+) (= *usb-held-said* 0))
          (setq *usb-held-said* 1)
          (say 0 "usb: the controller is in USBOPERATIONAL with its DMA channel off (DPCR2 bit 27 clear): refused, "
               "its frames are held until the bit is set (what the console does then is not known; said once)")))
    (let ((l (ohci-line *usb*)) (w (ohci-to-event *usb*)))
      (declare (type (unsigned-byte 32) l w))
      (when (and (= l 1) (= *usb-level* 0)) (iop-intc-raise +iop-usb-line+))
      (setq *usb-level* l
            *usb-event* (if (or (= w +ohci-never+) (not on))
                            #xFFFFFFFFFFFFFFFF
                            (+ *iop-cycles* (ceiling (- (* w 384) *usb-frac*) 125))))))
  (icnt-next-update)
  nil)

(defun iop-usb-read32 (p)
  "the controller's register word at physical P"
  (declare (type (unsigned-byte 32) p))
  (iop-usb-sync)
  (ohci-read *usb* (- p #x1F801600)))

(defun iop-usb-write32 (p v mask)
  "the byte lanes MASK selects of V to the controller's register word at physical P"
  (declare (type (unsigned-byte 32) p v mask))
  (iop-usb-sync)
  (ohci-write *usb* (- p #x1F801600) v mask)
  (iop-usb-sync)
  nil)
