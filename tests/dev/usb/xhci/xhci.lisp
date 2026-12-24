;;;; xhci.lisp - tests of the xHCI controller's description, from the specification: registers, resets, ports, commands, events, interrupter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A controller of the test's own with two USB 2 ports and two USB 3
;;;; ones, 64 KiB of memory of the test's, its time moved by the test, each
;;;; value from [XHCI] (xHCI 1.2), the section in the label:
;;;;  - the capability registers and the Supported Protocol capabilities,
;;;;    the operational and runtime registers' reset values and writable
;;;;    bits, the byte lanes of a write (5.3-5.5, 7.2);
;;;;  - HCRST, run and halt, MFINDEX and its wrap event (5.4.1, 5.5.1);
;;;;  - the ports with no device (4.19, 5.4.8);
;;;;  - the command ring: its cycle bit, a Link TRB and its toggle, CS, CRCR
;;;;    read back; the commands with no device: No Op, Enable Slot to No
;;;;    Slots Available, Disable Slot, Address Device, the commands that
;;;;    need a slot past Enabled, TRB Error (4.6, 4.9.3, 5.4.5);
;;;;  - the event ring: the Command Completion Event, the producer cycle
;;;;    state, a full ring (4.9.4, 6.4.2.2, 6.5);
;;;;  - the interrupter: IP, IE, EHB, EINT, interrupt moderation (4.17,
;;;;    5.5.2);
;;;;  - what is refused by name, and a host system error (5.4.2).

(in-package :dev.usb.xhci)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defvar *o* (make-xhci))
(defconstant +mem+ #x200000)             ; the test's memory, a flat address: bus addresses 0-FFFFh

(defun r (off) (xhci-read *o* off))
(defun w (off v) (xhci-write *o* off v #xFFFFFFFF))
(defun m (a) (mem-read 32 (+ +mem+ a) :le))
(defun put (a &rest words) (loop for x in words for k from a by 4 do (mem-write 32 (+ +mem+ k) x :le)))
(defun zero (a n) (dotimes (k n) (put (+ a (* 4 k)) 0)))
(defun uframe () "to the next event of the controller's time" (xhci-advance *o* (xhci-to-event *o*)))

;; the command ring at 2000h: 15 commands, then a Link TRB back with TC; the event ring at 4000h, 16 TRBs
(defvar *ci* 0)                           ; the next command's index
(defvar *cyc* 1)                          ; its cycle bit
(defvar *ei* 0)                           ; the next event's index

(defun issue (d3)
  "a command TRB, D3 its fourth word without the cycle bit"
  (put (+ #x2000 (* 16 *ci*)) 0 0 0 (logior d3 *cyc*))
  (setq *ci* (+ *ci* 1))
  (when (= *ci* 15)
    (put #x20F0 #x2000 0 0 (logior (ash 6 10) 2 *cyc*))
    (setq *ci* 0 *cyc* (logxor *cyc* 1))))

(defun ring () "doorbell 0, target 0" (w #x2000 0))

(defun event ()
  "the next event's four words, the cycle bit left out; ERDP moved past it with EHB cleared, IP cleared"
  (let* ((a (+ #x4000 (* 16 *ei*))) (ev (list (m a) (m (+ a 4)) (m (+ a 8)) (logand (m (+ a 12)) #xFFFFFFFE))))
    (setq *ei* (if (= *ei* 15) 0 (+ *ei* 1)))
    (w #x1038 (logior (+ #x4000 (* 16 *ei*)) 8))
    (w #x103C 0)
    (w #x1020 3)
    ev))

(defun setup (imod)
  "a reset; MaxSlotsEn 4; the command ring, the segment table at 3000h, the event ring; IE; IMOD; RS, INTE, HSEE"
  (xhci-reset *o*)
  (zero #x2000 64) (zero #x4000 64)
  (setq *ci* 0 *cyc* 1 *ei* 0)
  (w #x78 4)
  (w #x58 #x2001)
  (check "a read at no multiple of 4 has no register: the word kept, not CRCR's answer" (list (r #x58) (r #x59)) '(0 #x2001))
  (w #x5C 0)
  (put #x3000 #x4000 0 16 0)
  (w #x1028 1) (w #x1030 #x3000) (w #x1034 0)
  (w #x1038 #x4000) (w #x103C 0)
  (w #x1020 2)
  (w #x1024 imod)
  (w #x40 #xD))

(defun completion (cmd cc slot)
  "the Command Completion Event of the command at bus address CMD, the cycle bit left out"
  (list cmd 0 (ash cc 24) (logior (ash slot 24) (ash 33 10))))

(defun xhci-main ()
  (xhci-set-ports *o* 2 2)
  (xhci-set-memory *o* +mem+ #xFFFF #x10000)
  (xhci-reset *o*)
  ;; ---- the capability registers (5.3, 7.2)
  (check "5.3 CAPLENGTH 40h, HCIVERSION 0100h; HCSPARAMS1 32 slots, 1 interrupter, 4 ports; HCSPARAMS2, 3; HCCPARAMS1 64-bit, xECP 20h"
         (list (r #x00) (r #x04) (r #x08) (r #x0C) (r #x10)) '(#x01000040 #x04000120 #xF 0 #x00080001))
  (check "5.3.7, 5.3.8, 5.3.9 DBOFF 2000h, RTSOFF 1000h, HCCPARAMS2 0" (list (r #x14) (r #x18) (r #x1C)) '(#x2000 #x1000 0))
  (check "7.2 Supported Protocol: USB 2.0, \"USB \", ports 3-4, the next capability 4 words on"
         (list (r #x20) (r #x24) (r #x28) (r #x2C)) '(#x02000402 #x20425355 #x203 0))
  (check "7.2 Supported Protocol: USB 3.0, \"USB \", ports 1-2, the last capability"
         (list (r #x30) (r #x34) (r #x38) (r #x3C)) '(#x03000002 #x20425355 #x201 0))
  ;; ---- the reset values (5.4, 5.5)
  (check "5.4 reset: USBCMD 0, USBSTS HCHalted, PAGESIZE 4 KiB, DNCTRL, CRCR, DCBAAP, CONFIG 0"
         (list (r #x40) (r #x44) (r #x48) (r #x54) (r #x58) (r #x5C) (r #x70) (r #x74) (r #x78)) '(0 1 1 0 0 0 0 0 0))
  (check "4.19, 5.4.8 reset: each port PP and RxDetect, no device; PORTPMSC, PORTLI, PORTHLPMC 0"
         (list (r #x440) (r #x450) (r #x460) (r #x470) (r #x444) (r #x448) (r #x44C)) '(#x2A0 #x2A0 #x2A0 #x2A0 0 0 0))
  (check "5.5 reset: MFINDEX, IMAN 0, IMOD's interval 4000, ERSTSZ, ERSTBA, ERDP 0"
         (list (r #x1000) (r #x1020) (r #x1024) (r #x1028) (r #x1030) (r #x1038)) '(0 0 4000 0 0 0))
  (check "reset: the doorbells read 0, the line down, no time due" (list (r #x2000) (r #x2004) (xhci-line *o*) (xhci-to-event *o*))
         (list 0 0 0 +xhci-never+))
  ;; ---- the registers' bits
  (dolist (off '(#x00 #x04 #x10 #x20 #x28 #x48 #x1000)) (w off #xFFFFFFFF))
  (check "the capability registers, PAGESIZE and MFINDEX are not written"
         (list (r #x00) (r #x04) (r #x10) (r #x20) (r #x28) (r #x48) (r #x1000)) '(#x01000040 #x04000120 #x00080001 #x02000402 #x203 1 0))
  (w #x40 #xFFFFFFFC)
  (check "5.4.1 USBCMD keeps INTE, HSEE, EWE, EU3S; CSS and CRS done in the write: Save/Restore Error, nothing saved to restore"
         (list (r #x40) (r #x44)) '(#xC0C #x401))
  (w #x44 #xFFFFFFFF)
  (check "5.4.2 a 1 written clears SRE; HCHalted the controller's" (r #x44) 1)
  (w #x40 #x100)
  (check "5.4.1 CSS alone: no Save/Restore Error" (list (r #x40) (r #x44)) '(0 1))
  (w #x54 #xFFFFFFFF) (w #x70 #xFFFFFFFF) (w #x74 #xFFFFFFFF) (w #x78 #xFFFFFFFF)
  (check "5.4.4, 5.4.6, 5.4.7 DNCTRL's 16 bits, DCBAAP's 6 low bits 0, CONFIG's MaxSlotsEn"
         (list (r #x54) (r #x70) (r #x74) (r #x78)) '(#xFFFF #xFFFFFFC0 #xFFFFFFFF #xFF))
  (w #x1024 #xFFFFFFFF) (w #x1028 #xFFFFFFFF) (w #x1030 #xFFFFFFFF)
  (check "5.5.2.2, 5.5.2.3 IMOD's interval and counter, ERSTSZ's 16 bits, ERSTBA's 6 low bits 0"
         (list (r #x1024) (r #x1028) (r #x1030)) '(#xFFFFFFFF #xFFFF #xFFFFFFC0))
  (w #x1020 #xFFFFFFFF)
  (check "5.5.2.1 IMAN: IE written, IP cleared by a 1" (r #x1020) 2)
  (xhci-write *o* #x1024 0 #x0000FFFF)
  (check "a half word of 0s to IMOD's lanes 0-1: its interval" (r #x1024) #xFFFF0000)
  (xhci-write *o* #x78 #x12345678 #x0000FF00)
  (check "a byte to CONFIG's lane 1: nothing there" (r #x78) #xFF)
  ;; ---- the ports (4.19, 5.4.8)
  (w #x440 #xFFFFFFFF)
  (check "5.4.8 all ones to a port with no device: the wake enables; PR, WPR, LWS's link state, PED do nothing"
         (list (r #x440) (r #x44) (xhci-line *o*)) '(#xE0002A0 1 0))
  (w #x450 (logior #x10000 (ash 0 5)))
  (w #x440 0)
  (check "5.4.8 U0 written with LWS: nothing; 0s: the wake enables clear" (list (r #x440) (r #x450)) '(#x2A0 #x2A0))
  (w #x444 #xFFFFFFFF) (w #x448 #xFFFFFFFF) (w #x44C #xFFFFFFFF)
  (check "PORTPMSC, PORTLI, PORTHLPMC are not written" (list (r #x444) (r #x448) (r #x44C)) '(0 0 0))
  ;; ---- HCRST (5.4.1)
  (w #x78 4) (w #x1020 2) (w #x40 #xD)
  (w #x40 2)
  (check "5.4.1 HCRST: done in the write, every register at its reset value"
         (list (r #x40) (r #x44) (r #x78) (r #x1020) (r #x1024) (r #x1030) (r #x1034) (xhci-to-event *o*))
         (list 0 1 0 0 4000 0 0 +xhci-never+))
  ;; ---- run and halt, MFINDEX (5.4.1, 5.5.1)
  (w #x40 1)
  (check "5.4.1 RS set: HCHalted clear, a microframe of 500 ticks due" (list (r #x44) (xhci-to-event *o*)) '(0 500))
  (xhci-advance *o* 499)
  (check "499 ticks: MFINDEX 0" (r #x1000) 0)
  (xhci-advance *o* 2001)
  (check "5.5.1 2001 more: MFINDEX 5" (r #x1000) 5)
  (w #x40 0)
  (xhci-advance *o* 5000)
  (check "5.4.1 RS clear: HCHalted, MFINDEX holds" (list (r #x44) (r #x1000) (xhci-to-event *o*)) (list 1 5 +xhci-never+))
  (setup 0)
  (w #x40 #x40D)
  (xhci-advance *o* (* 16383 500))
  (check "5.5.1 16383 microframes: MFINDEX 3FFFh, no event" (list (r #x1000) (m #x400C)) '(#x3FFF 0))
  (uframe)
  (check "6.4.2.8 MFINDEX wraps with EWE: an MFINDEX Wrap Event, Success; IP, EINT, the line"
         (list (r #x1000) (event)) (list 0 (list 0 0 #x01000000 (ash 39 10))))
  (check "the event taken: IP clear, the line down" (list (r #x1020) (xhci-line *o*)) '(2 0))
  ;; ---- commands (4.6) and their events (6.4.2.2)
  (setup 0)
  (issue (ash 23 10))
  (check "4.9.3 a command written, the doorbell not rung: nothing" (list (r #x58) (m #x400C)) '(0 0))
  (ring)
  (check "4.6.2 No Op: a Command Completion Event, Success, the command's address" (m #x4000) #x2000)
  (check "4.17 IP and EHB set, EINT, the line; CRR, the pointer reading 0"
         (list (r #x1020) (r #x1038) (r #x44) (xhci-line *o*) (r #x58) (r #x5C)) '(3 #x4008 8 1 8 0))
  (check "6.4.2.2 the event's words" (event) (completion #x2000 1 0))
  (check "5.5.2.3.3 ERDP past it with EHB cleared, IP cleared: the line down, nothing pending" (list (r #x1038) (r #x1020) (xhci-line *o*))
         '(#x4010 2 0))
  (w #x44 8)
  (dotimes (k 5) (issue (ash 9 10)))
  (ring)
  (check "4.6.3 Enable Slot: slots 1 to 4 (MaxSlotsEn 4), then No Slots Available"
         (list (event) (event) (event) (event) (event))
         (list (completion #x2010 1 1) (completion #x2020 1 2) (completion #x2030 1 3) (completion #x2040 1 4) (completion #x2050 9 0)))
  (issue (logior (ash 2 24) (ash 10 10)))
  (issue (logior (ash 2 24) (ash 10 10)))
  (issue (ash 9 10))
  (ring)
  (check "4.6.4 Disable Slot 2: Success; again: Slot Not Enabled; Enable Slot: slot 2 again"
         (list (event) (event) (event)) (list (completion #x2060 1 2) (completion #x2070 11 2) (completion #x2080 1 2)))
  (issue (logior (ash 1 24) (ash 11 10)))
  (issue (logior (ash 9 24) (ash 11 10)))
  (issue (logior (ash 1 24) (ash 12 10)))
  (issue (logior (ash 3 24) (ash 17 10)))
  (issue (ash 1 10))
  (issue (ash 19 10))
  (ring)
  (check "4.6.5 Address Device, no device on any port: USB Transaction Error; slot 9: Slot Not Enabled"
         (list (event) (event)) (list (completion #x2090 4 1) (completion #x20A0 11 9)))
  (check "4.6.6, 4.6.11 Configure Endpoint, Reset Device on a slot only Enabled: Context State Error"
         (list (event) (event)) (list (completion #x20B0 19 1) (completion #x20C0 19 3)))
  (check "4.6 a Normal TRB, Negotiate Bandwidth (BNC 0) on the command ring: TRB Error"
         (list (event) (event)) (list (completion #x20D0 5 0) (completion #x20E0 5 0)))
  (issue (ash 23 10))
  (ring)
  (check "4.9.3 the Link TRB at the ring's end with TC: the next command at 2000h, its cycle bit 0"
         (list (m #x2000) (m #x200C) (event)) (list 0 (ash 23 10) (completion #x2000 1 0)))
  (w #x58 2) (w #x5C 0)
  (check "4.6.1.1 CS while the ring runs: CRR 0, Command Ring Stopped at the dequeue pointer"
         (list (r #x58) (event)) (list 0 (completion #x2010 24 0)))
  (issue (ash 23 10))
  (ring)
  (check "the ring started again: the command at the dequeue pointer" (event) (completion #x2010 1 0))
  (w #x58 #x2020) (w #x5C 0)
  (check "5.4.5 CRCR written while the ring runs, without CS or CA: nothing" (r #x58) 8)
  ;; ---- the doorbells (5.6)
  (issue (ash 23 10))
  (w #x2000 5)
  (w #x2004 0)
  (check "5.6 doorbell 0's target 5, a slot's doorbell: nothing (the next event's TRB still the first lap's, cycle 1)"
         (logand (m (+ #x4000 (* 16 *ei*) 12)) 1) 1)
  (w #x40 #xC)
  (ring)
  (check "5.4.1 RS clear: CRR 0, a doorbell does nothing" (list (r #x58) (logand (m (+ #x4000 (* 16 *ei*) 12)) 1)) '(0 1))
  ;; ---- a full event ring (4.9.4)
  (setup 0)
  (dotimes (k 14) (issue (ash 23 10)))
  (ring)
  (dotimes (k 2) (issue (ash 23 10)))
  (ring)
  (check "4.9.4 ERDP at the start: 14 events, then an Event Ring Full Error, then the event lost"
         (list (m #x40D8) (m #x40E8) (m #x40EC) (m #x40FC)) (list #x01000000 #x15000000 (logior (ash 37 10) 1) 0))
  (w #x1020 3)
  (w #x1038 #x40E8) (w #x103C 0)
  (check "5.5.2.3.3 ERDP to the full error's TRB, EHB cleared: an event left past it, IP again" (list (r #x1020) (r #x1038)) '(3 #x40E8))
  (w #x1020 3) (w #x1038 #x40F8) (w #x103C 0)
  (check "5.5.2.3.3 ERDP at the enqueue pointer: nothing left, no IP" (list (r #x1020) (r #x1038)) '(2 #x40F0))
  (issue (ash 23 10))
  (issue (ash 23 10))
  (ring)
  (check "6.5 the segment's end: the cycle state toggles, the next event at its start with cycle bit 0"
         (list (m #x40FC) (m #x4008) (m #x400C)) (list (logior (ash 33 10) 1) #x01000000 (ash 33 10)))
  ;; ---- interrupt moderation (4.17.2)
  (setup 100)
  (issue (ash 23 10))
  (ring)
  (check "4.17.2 IMODC 0: IP at once, IMODC loaded with IMODI" (list (r #x1020) (r #x1024)) (list 3 (logior (ash 100 16) 100)))
  (event)
  (issue (ash 23 10))
  (ring)
  (check "4.17.2 IMODC 100: the event pending, no IP, 100 ticks to it" (list (r #x1020) (xhci-to-event *o*)) '(2 100))
  (xhci-advance *o* 99)
  (check "99 ticks: still no IP" (list (r #x1020) (xhci-line *o*)) '(2 0))
  (xhci-advance *o* 1)
  (check "4.17.2 IMODC 0: IP, the line, IMODC loaded again" (list (r #x1020) (xhci-line *o*) (ldb (byte 16 16) (r #x1024))) '(3 1 100))
  (w #x1020 3)
  (issue (ash 23 10))
  (ring)
  (xhci-advance *o* 1000)
  (check "4.17.2 EHB still set: an event holds no IP" (list (r #x1020) (xhci-line *o*)) '(2 0))
  (w #x1038 (logior #x4010 8)) (w #x103C 0)
  (check "5.5.2.3.3 EHB cleared, ERDP short of the enqueue pointer: IP" (list (r #x1020) (r #x1038) (xhci-line *o*)) '(3 #x4018 1))
  (w #x40 #x9)
  (check "4.17 INTE clear: the line down, IP kept" (list (r #x1020) (xhci-line *o*)) '(3 0))
  ;; ---- refused, by name
  (setup 0)
  (issue (ash 9 10))
  (issue (logior (ash 1 24) (ash 11 10) (ash 1 9)))
  (issue (ash 23 10))
  (ring)
  (check "Address Device with BSR set: refused, the ring stopped there, running" (list (event) (r #x58) (m #x4018)) (list (completion #x2000 1 1) 8 0))
  (ring)
  (check "and again at the next doorbell" (m #x4018) 0)
  (setup 0)
  (issue (ash 21 10))
  (ring)
  (check "Get Port Bandwidth: refused, no event" (list (r #x58) (m #x400C)) '(8 0))
  (setup 0)
  (put #x2000 #x2000 0 0 (logior (ash 6 10) 1))
  (ring)
  (check "a command ring of one Link TRB to itself: refused after 16384 TRBs, nothing else" (list (r #x58) (r #x44) (m #x400C)) '(8 0 0))
  (setup 0)
  (put #x3000 #x4000 0 8 0)
  (w #x1034 0)
  (issue (ash 23 10))
  (ring)
  (check "an event ring segment of 8 TRBs: refused, no event ring; the event lost" (list (m #x400C) (r #x1020)) '(0 2))
  (setup 0)
  (w #x1038 #x5000) (w #x103C 0)
  (issue (ash 23 10))
  (ring)
  (check "ERDP outside the segment: the event lost" (list (m #x400C) (r #x1020)) '(0 2))
  ;; ---- a host system error (5.4.2)
  (setup 0)
  (w #x40 #xC)
  (w #x58 #x9001) (w #x5C 0)
  (w #x40 #xD)
  (xhci-set-memory *o* +mem+ #xFFFF #x8000)
  (ring)
  (check "5.4.2 the command ring outside the memory: HSE, RS clear, halted, the line (HSEE)"
         (list (r #x44) (r #x40) (r #x58) (xhci-line *o*) (xhci-to-event *o*)) (list 5 #xC 0 1 +xhci-never+))
  (w #x40 #xD)
  (check "no microframe until a reset" (list (r #x44) (xhci-to-event *o*)) (list 5 +xhci-never+))
  (w #x44 4)
  (check "a 1 written clears HSE: the line down" (list (r #x44) (xhci-line *o*)) '(1 0))
  (xhci-set-memory *o* +mem+ #xFFFF #x10000)
  (w #x40 2)
  (w #x40 1)
  (check "HCRST: running again" (list (r #x44) (xhci-to-event *o*)) '(0 500))
  (xhci-reset *o*)
  (check "a hardware reset: the registers at their reset values, the line down"
         (list (r #x40) (r #x44) (r #x1020) (r #x440) (xhci-line *o*) (xhci-to-event *o*)) (list 0 1 0 #x2A0 0 +xhci-never+))
  nil)

(xhci-main)
