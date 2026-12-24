;;;; ehci.lisp - tests of the EHCI controller's description, from the specification: registers, resets, ports, microframes, schedules.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A controller of the test's own with two ports, 64 KiB of memory of the
;;;; test's, its time moved by the test, each value from [EHCI] (EHCI 1.0),
;;;; the section in the label:
;;;;  - the capability registers, the operational registers' reset values,
;;;;    their writable bits, the byte lanes of a write (2.2, 2.3);
;;;;  - HCRESET (2.3.1); CONFIGFLAG and Port Owner (2.3.8, 4.2); the ports
;;;;    with no device (2.3.9);
;;;;  - run and halt, FRINDEX, Frame List Rollover by the frame list's size,
;;;;    the async advance doorbell (2.3.1-2.3.4, 4.8.2);
;;;;  - the asynchronous schedule: a qTD that nothing answers, CERR, the
;;;;    halt, the write-back, the data toggle by DTC, NakCnt, Reclamation and
;;;;    the H bit, the interrupt threshold (4.8, 4.10, 4.15);
;;;;  - the periodic schedule: iTDs IN and OUT, an interrupt QH by its
;;;;    S-mask (4.6, 4.7, 4.12);
;;;;  - what is refused by name, and a host system error (2.3.2).

(in-package :dev.usb.ehci)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defvar *o* (make-ehci))
(defconstant +mem+ #x200000)             ; the test's memory, a flat address: bus addresses 0-FFFFh

(defun r (off) (ehci-read *o* off))
(defun w (off v) (ehci-write *o* off v #xFFFFFFFF))
(defun m (a) (mem-read 32 (+ +mem+ a) :le))
(defun put (a &rest words) (loop for x in words for k from a by 4 do (mem-write 32 (+ +mem+ k) x :le)))
(defun uframe () "to the next microframe boundary" (ehci-advance *o* (ehci-to-event *o*)))
(defun uframes (n) (dotimes (k n) (uframe)))

(defun frame-list (entry) "every entry of the frame list at 1000h" (dotimes (k 1024) (put (+ #x1000 (* 4 k)) entry)))

(defun start (cmd)
  "a reset, CONFIGFLAG set, the frame list at 1000h all T, the async list at 3000h, then CMD to USBCMD"
  (ehci-reset *o*)
  (w #x60 1)
  (frame-list 1)
  (w #x34 #x1000)
  (w #x38 #x3000)
  (w #x20 cmd))

;; a QH at QH linking to LINK, its overlay idle with toggle DT, its next qTD TD; the qTD's token TOKEN
(defun qh (qh link chars smask dt td token)
  (put td 1 1 token #x4000 0 0 0 0)
  (put qh link chars smask 0 td 1 (ash dt 31) 0 0 0 0 0))

(defun ehci-main ()
  (ehci-set-ports *o* 2)
  (ehci-set-memory *o* +mem+ #xFFFF #x10000)
  (ehci-reset *o*)
  ;; ---- the reset values (2.2, 2.3)
  (check "2.2 CAPLENGTH 20h, HCIVERSION 0100h; HCSPARAMS 2 ports, PPC 0, no companion; HCCPARAMS programmable list, IST 8; PORTROUTE 0"
         (list (r #x00) (r #x04) (r #x08) (r #x0C) (r #x10)) '(#x01000020 2 #x82 0 0))
  (check "2.3 reset: USBCMD ITC 8, USBSTS HCHalted, USBINTR, FRINDEX, CTRLDSSEGMENT, the list bases, CONFIGFLAG 0"
         (list (r #x20) (r #x24) (r #x28) (r #x2C) (r #x30) (r #x34) (r #x38) (r #x60)) '(#x80000 #x1000 0 0 0 0 0 0))
  (check "2.3.9 reset: the ports powered (PPC 0) and the companion's" (list (r #x64) (r #x68)) '(#x3000 #x3000))
  (check "reset: the line down, no microframe due" (list (ehci-line *o*) (ehci-to-event *o*)) (list 0 +ehci-never+))
  ;; ---- the registers' bits
  (dolist (off '(#x00 #x04 #x08 #x0C #x30)) (w off #xFFFFFFFF))
  (check "the capability registers and CTRLDSSEGMENT (2.3.5, no 64-bit addressing) are not written"
         (list (r #x00) (r #x04) (r #x08) (r #x0C) (r #x30)) '(#x01000020 2 #x82 0 0))
  (w #x20 #xFFFFFFFC)
  (check "2.3.1 USBCMD keeps FLS, PSE, ASE, IAAD, ITC; LHCR and the park bits read 0" (r #x20) #xFF007C)
  (w #x20 #x80000)
  (w #x28 #xFFFFFFFF)
  (check "2.3.3 USBINTR: the six enables" (r #x28) #x3F)
  (w #x28 0)
  (w #x2C #xFFFFFFFF)
  (check "2.3.4 FRINDEX written while halted: 14 bits" (r #x2C) #x3FFF)
  (w #x2C 0)
  (w #x34 #xFFFFFFFF) (w #x38 #xFFFFFFFF)
  (check "2.3.6, 2.3.7 PERIODICLISTBASE's 12 low bits and ASYNCLISTADDR's 5 read 0" (list (r #x34) (r #x38)) '(#xFFFFF000 #xFFFFFFE0))
  (w #x24 #xFFFFFFFF)
  (check "2.3.2 USBSTS written all ones: nothing to clear, HCHalted the controller's" (r #x24) #x1000)
  (ehci-write *o* #x34 #x12345678 #x00FF0000)
  (check "a byte written to PERIODICLISTBASE's lane 2: that byte" (r #x34) #xFF34F000)
  (ehci-write *o* #x20 #xFFFFFFFF #x00FF0000)
  (check "a byte written to USBCMD's lane 2: ITC" (r #x20) #xFF0000)
  (ehci-write *o* #x21 0 #x00FF0000)
  (check "a write at no multiple of 4 has no register: USBCMD keeps its ITC" (r #x20) #xFF0000)
  (w #x20 #x80000)
  ;; ---- CONFIGFLAG and the ports (2.3.8, 2.3.9, 4.2)
  (w #x64 0)
  (check "2.3.9 Port Owner written 0 with CONFIGFLAG 0: still the companion's" (r #x64) #x3000)
  (w #x60 #xFFFFFFFF)
  (check "2.3.8, 4.2 CONFIGFLAG going to 1 (bit 0 only): every port this controller's" (list (r #x60) (r #x64) (r #x68)) '(1 #x1000 #x1000))
  (w #x64 #xFFFFFFFF)
  (check "2.3.9 all ones to a port with no device: PR, PTC, the wake enables, Port Owner; not PE, Suspend, FPR, PP's 1 kept"
         (list (r #x64) (r #x68)) '(#x7F3100 #x1000))
  (ehci-write *o* #x64 0 #x000000FF)
  (check "a byte of 0s to a port's lane 0: nothing there that 0 changes" (r #x64) #x7F3100)
  (w #x64 0)
  (check "2.3.9 0s written: PR, PTC and the wake enables clear, the port this controller's again" (r #x64) #x1000)
  (w #x64 #x2000)
  (w #x60 0)
  (check "4.2 CONFIGFLAG going to 0: every port the companion's" (list (r #x60) (r #x64) (r #x68)) '(0 #x3000 #x3000))
  ;; ---- HCRESET (2.3.1)
  (w #x60 1) (w #x28 #x3F) (w #x34 #x1000) (w #x2C #x123) (w #x20 #x80031)
  (w #x20 #x2)
  (check "2.3.1 HCRESET: done in the write, every register at its reset value, the ports the companion's"
         (list (r #x20) (r #x24) (r #x28) (r #x2C) (r #x34) (r #x60) (r #x64) (ehci-to-event *o*))
         (list #x80000 #x1000 0 0 0 0 #x3000 +ehci-never+))
  ;; ---- run and halt, FRINDEX (2.3.1, 2.3.4)
  (w #x20 #x80001)
  (check "2.3.1 RS set: HCHalted clear, no schedule enabled, a microframe of 500 ticks due" (list (r #x24) (ehci-to-event *o*)) '(0 500))
  (ehci-advance *o* 499)
  (check "499 ticks: FRINDEX still 0, 1 tick left" (list (r #x2C) (ehci-to-event *o*)) '(0 1))
  (ehci-advance *o* 1)
  (check "4.5 the microframe boundary: FRINDEX 1" (list (r #x2C) (ehci-to-event *o*)) '(1 500))
  (ehci-advance *o* 2000)
  (check "2000 ticks: four microframes" (r #x2C) 5)
  (w #x2C #x100)
  (check "2.3.4 FRINDEX is not written while running" (r #x2C) 5)
  (w #x20 #x80000)
  (check "2.3.1 RS clear: HCHalted at once, no microframe due" (list (r #x24) (ehci-to-event *o*)) (list #x1000 +ehci-never+))
  (ehci-advance *o* 5000)
  (check "halted: FRINDEX holds" (r #x2C) 5)
  ;; ---- Frame List Rollover (2.3.2)
  (w #x2C #x1FFF) (w #x28 #x8) (w #x20 #x80001)
  (uframe)
  (check "2.3.2 1024 entries: FRINDEX[13] toggles, Frame List Rollover and the line" (list (r #x2C) (r #x24) (ehci-line *o*)) '(#x2000 #x8 1))
  (w #x24 #x8)
  (check "2.3.2 a 1 written clears it, the line down" (list (r #x24) (ehci-line *o*)) '(0 0))
  (uframes #x2000)
  (check "2.3.2 the 14 bits wrap: FRINDEX[13] toggles again" (list (r #x2C) (r #x24)) '(0 #x8))
  (w #x20 #x80000) (w #x24 #x8) (w #x2C #x7FF) (w #x20 #x80009)
  (uframe)
  (check "2.3.2 256 entries (FLS 10b): FRINDEX[11] toggles" (list (r #x2C) (r #x24)) '(#x800 #x8))
  (w #x20 #x80000) (w #x24 #x8) (w #x2C #x7FF) (w #x20 #x80001)
  (uframe)
  (check "2.3.2 1024 entries: FRINDEX[11] toggling is no rollover" (r #x24) 0)
  ;; ---- the async advance doorbell (4.8.2)
  (start #x80041)
  (check "2.3.1 IAAD written: kept until the controller answers" (list (r #x20) (r #x24)) '(#x80041 0))
  (uframe)
  (check "4.8.2 the next microframe: IAAD clear, Interrupt on Async Advance" (list (r #x20) (r #x24)) '(#x80001 #x20))
  ;; ---- the schedules' status
  (put #x3000 #x3002 #x8000 0 0 1 1 #x40 0 0 0 0 0)          ; a QH alone, H set, halted
  (start #x80031)
  (check "2.3.2 PSE and ASE while running: PSS and ASS" (r #x24) #xC000)
  (uframe)
  (check "an empty periodic list and a halted QH: no transaction, Reclamation clear after the walk" (list (r #x24) (r #x38))
         '(#xC000 #x3000))
  (w #x20 #x80030)
  (check "halted: PSS and ASS read 0" (r #x24) #x1000)
  ;; ---- a qTD that nothing answers (4.10, 4.15)
  (qh #x3000 #x3002 #x5000A000 #x40000000 1 #x3100 #x00408D80)  ; H, high speed, RL 5; IN, CERR 3, IOC, 64 bytes
  (start #x10021)
  (w #x28 #x3)
  (uframe)
  (check "4.15.1.1 three transactions in one walk: CERR 0, XactErr, Halted, Active clear; written back with the toggle DTC 0 kept"
         (list (m #x3108) (m #x3018)) '(#x80408148 #x80408148))
  (check "4.10.2 the overlay: Current qTD 3100h, Next qTD the qTD's, NakCnt from RL" (list (m #x300C) (m #x3010) (m #x3014))
         '(#x3100 1 #xB))
  (check "4.15.1.2 ITC 1: USBINT and USBERRINT (IOC and the halt), the line; the walk ends at the H QH"
         (list (r #x24) (ehci-line *o*) (r #x38)) '(#x8003 1 #x3000))
  (w #x24 3)
  (uframe)
  (check "the QH halted: no transaction, no event" (list (r #x24) (m #x3108)) '(#x8000 #x80408148))
  (qh #x3000 #x3002 #x5000E000 #x40000000 1 #x3100 #x00000980)    ; DTC set; IN, CERR 2, the qTD's toggle 0
  (start #x10021)
  (uframe)
  (check "4.10.2 DTC set: the qTD's toggle; CERR 2: two transactions, no IOC: USBERRINT only"
         (list (m #x3108) (r #x24)) '(#x148 #x8002))
  (qh #x3000 #x3002 #x5000A000 #x40000000 0 #x3100 #x00000D80)
  (start #x80021)
  (uframes 7)
  (check "2.3.1 ITC 8: the halt held 7 microframes" (r #x24) #x8000)
  (uframe)
  (check "and given at the 8th" (r #x24) #x8002)
  ;; a QH that is not the head, between the head's turns
  (put #x3000 #x3042 #x5000A000 #x40000000 0 1 1 0 0 0 0 0 0)
  (qh #x3040 #x3002 #x50002000 #x40000000 0 #x3100 #x00000D80)
  (start #x10021)
  (uframe)
  (check "4.8.3 two QHs: the head's Reclamation clear ends the walk once the second's qTD is halted, at the head"
         (list (m #x3108) (r #x38) (r #x24)) '(#x148 #x3000 #x8002))
  ;; nothing to do
  (qh #x3000 #x3002 #x5000A000 #x40000000 0 #x3100 #x00000D00)
  (start #x10021)
  (uframe)
  (check "4.10.2 the next qTD not Active: the overlay stays idle, no transaction" (list (m #x300C) (m #x3108) (r #x24)) '(0 #xD00 #x8000))
  ;; ---- refused, by name
  (qh #x3000 #x3002 #x5000A000 #x40000000 0 #x3100 #x00000F80)
  (start #x10021)
  (uframe)
  (check "a qTD with the reserved PID 11b: refused, left Active, loaded in the overlay" (list (m #x300C) (m #x3108) (m #x3018) (r #x24))
         '(#x3100 #xF80 #xF80 #x8000))
  (qh #x3000 #x3002 #x5000A000 #x40000000 0 #x3100 #x00000180)  ; CERR 0: no retry limit
  (start #x10021)
  (uframe)
  (check "4.15.1.1 CERR 0 and nothing answers: the microframe's service is refused after 16384 visits, the qTD still Active, Reclamation set"
         (list (m #x3108) (r #x24) (ehci-to-event *o*)) '(#x188 #xA000 500))
  (put #x3000 #x3001 #x8000 0 0 1 1 #x40 0 0 0 0 0)
  (start #x10021)
  (uframe)
  (check "a QH whose link has T set in the asynchronous schedule: refused, the walk stops there" (list (r #x38) (r #x24)) '(#x3000 #x8000))
  ;; ---- the periodic schedule (4.6, 4.7, 4.12)
  (put #x5000 1 #x80648000 #x80648000 #x00648000 #x80640000 0 0 0 0 #x4000 #x800 1 0 0 0 0)
  (start #x10011)
  (frame-list #x5000)
  (w #x28 3)
  (uframe)
  (check "4.7 an iTD IN in microframe 1: Active clear, XactErr, length 0, IOC: USBINT and USBERRINT"
         (list (m #x5004) (m #x5008) (m #x500C) (r #x24)) '(#x80648000 #x10008000 #x00648000 #x4003))
  (w #x24 3)
  (uframes 2)
  (check "4.7 microframe 2's not Active: nothing; microframe 3's, no IOC: USBERRINT only" (list (m #x500C) (m #x5010) (r #x24))
         '(#x00648000 #x10000000 #x4002))
  (put #x5028 #x000)
  (put #x5004 #x80648000)
  (w #x20 #x10010) (w #x24 3) (w #x2C 7) (w #x20 #x10011)
  (uframe)
  (check "4.7.3 an iTD OUT in microframe 0 (frame 1): Active clear, the length kept, no error; IOC: USBINT" (list (r #x2C) (m #x5004) (r #x24))
         '(8 #x00648000 #x4001))
  (start #x10011)
  (frame-list #x6002)
  (qh #x6000 1 #x00002000 #x40000001 0 #x6100 #x00000D80)       ; S-mask: microframe 0
  (uframes 7)
  (check "4.12.1 an interrupt QH, S-mask 01h: not served in microframes 1-7" (m #x6108) #xD80)
  (uframe)
  (check "4.12.1 served in microframe 0: CERR 2, XactErr, still Active" (list (r #x2C) (m #x6108)) '(8 #x988))
  (uframes 16)
  (check "4.15.1.1 two frames more: halted" (list (m #x6108) (r #x24)) '(#x148 #x4002))
  (start #x10011)
  (frame-list #x5004)
  (put #x5000 #x6002)
  (qh #x6000 1 #x00002000 #x400000FF 0 #x6100 #x00000D80)
  (uframe)
  (check "an siTD: refused, its next link followed to the QH" (m #x6108) #x988)
  ;; ---- a host system error (2.3.2)
  (start #x80021)
  (w #x38 #x9000)
  (w #x28 #x10)
  (ehci-set-memory *o* +mem+ #xFFFF #x8000)
  (uframe)
  (check "2.3.2 the asynchronous schedule outside the memory: Host System Error, RS clear, halted, the line"
         (list (r #x24) (r #x20) (ehci-line *o*) (ehci-to-event *o*)) (list #x1010 #x80020 1 +ehci-never+))
  (w #x20 #x80021)
  (check "no microframe until a reset" (list (r #x24) (ehci-to-event *o*)) (list #x1010 +ehci-never+))
  (ehci-set-memory *o* +mem+ #xFFFF #x10000)
  (ehci-reset *o*)
  (check "a reset: the registers at their reset values, the line down"
         (list (r #x20) (r #x24) (r #x38) (ehci-line *o*) (ehci-to-event *o*)) (list #x80000 #x1000 0 0 +ehci-never+))
  nil)

(ehci-main)
