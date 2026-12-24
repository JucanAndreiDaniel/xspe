;;;; nvme.lisp - tests of the NVMe controller's description: configuration, registers, queues, commands, interrupts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A controller of the test's own, its memory at flat 200000h (bus
;;;; addresses 0-3FFFFh), its namespace a 64 KiB image of PAT's bytes
;;;; (evaluated, a reference host file; lowered, the test's argument names
;;;; it: tests.cmake writes it). Each value is from [NVME14] (NVM Express
;;;; 1.4), the section in the label:
;;;;  - the configuration space's reset values, BAR0's size, the power
;;;;    states, the MSI-X and PCI Express capabilities (2.1-2.5);
;;;;  - CAP, VS, CC, CSTS, AQA: a start refused, a start, a write refused
;;;;    while enabled or narrower than a register (3.1, 7.6.1);
;;;;  - Identify: the controller, the namespace, the active list, the
;;;;    descriptors, PRP2 for the second page, the CNS and NSID errors (5.15);
;;;;  - features: Number of Queues, Arbitration, Select, Save, the
;;;;    Temperature Threshold, Interrupt Vector Configuration (5.13, 5.21);
;;;;  - Create and Delete I/O queues and their errors (5.3-5.6);
;;;;  - Read, Write, Write Zeroes, Flush; PRP lists, a chained one, the PRP
;;;;    and range errors, MDTS, data outside memory (4.3, 6);
;;;;  - pin-based interrupts with INTMS/INTMC and CMD.ID, MSI-X messages,
;;;;    masking and pending bits (7.5);
;;;;  - a full completion queue, the phase tag's wrap (4.1, 4.6);
;;;;  - Asynchronous Event Requests: the doorbell errors, masking, the
;;;;    limit, Abort, the temperature's SMART event (5.1, 5.2);
;;;;  - the error, SMART and firmware log pages (5.14);
;;;;  - shutdown, a Controller Reset, a fatal error, a Function Level Reset
;;;;    (3.1.5, 7.3).

(in-package :dev.storage.nvme)

(declaim (type nvme *o*)
         (type u32 *fails* *p0* *n0* *at* *ah* *aph* *it* *ih* *iph* *dw0* *dw2* *dw3* *nreads* *errs*))
(defparameter *o* (make-nvme))
(defparameter *fails* 0)
(defparameter *p0* 0)
(defparameter *n0* 0)
(defparameter *at* 0)                    ; the admin SQ's tail, the host's
(defparameter *ah* 0)                    ; the admin CQ's head, the host's, and the phase it expects
(defparameter *aph* 1)
(defparameter *it* 0)                    ; I/O SQ 1's tail, CQ 1's head and phase
(defparameter *ih* 0)
(defparameter *iph* 1)
(defparameter *dw0* 0)                   ; the last completion's words
(defparameter *dw2* 0)
(defparameter *dw3* 0)
(defparameter *nreads* 0)                ; Read commands completed
(defparameter *errs* 0)                  ; commands completed with an error

(defconstant +mem+ #x200000)             ; the test's memory: bus address 0 here
(defconstant +asq+ #x0000)               ; 8 entries
(defconstant +acq+ #x1000)               ; 8 entries
(defconstant +isq+ #x2000)               ; I/O SQ 1: 16 entries
(defconstant +icq+ #x3000)               ; I/O CQ 1: 4 entries
(defconstant +idb+ #x4000)               ; Identify's page
(defconstant +list+ #x5000)              ; PRP lists
(defconstant +data+ #x8000)              ; data, to 3FFFFh
(defconstant +blocks+ 128)               ; the image: 64 KiB

(defun pat (o)
  "the image's byte at offset O: A-Z, a-z, 0-9, again and again"
  (declare (type u64 o))
  (let ((k (mod o 62)))
    (declare (type u64 k))
    (cond ((< k 26) (+ 65 k)) ((< k 52) (+ 97 (- k 26))) (t (+ 48 (- k 52))))))

(defun chk (what got want)
  (declare (type u64 got want))
  (host-write-string (if (= got want) "ok " "FAIL ")) (host-write-string what) (host-write-string ": ")
  (host-write-hex got 2)
  (unless (= got want)
    (host-write-string " want ") (host-write-hex want 2)
    (setq *fails* (+ *fails* 1)))
  (host-newline))

;;; ---- access helpers --------------------------------------------------------------------------------

(defun cr (off) (declare (type u32 off)) (nvme-cfg-read *o* off))
(defun cw (off v) (declare (type u32 off v)) (nvme-cfg-write *o* off v #xFFFFFFFF))
(defun r (off) (declare (type u32 off)) (nvme-read *o* off))
(defun w (off v) (declare (type u32 off v)) (nvme-write *o* off v #xFFFFFFFF))
(defun mput (a v) (declare (type u32 a v)) (mem-write 32 (+ +mem+ a) v :le))
(defun mget (a) (declare (type u32 a)) (mem-read 32 (+ +mem+ a) :le))
(defun mget16 (a) (declare (type u32 a)) (mem-read 16 (+ +mem+ a) :le))
(defun mget8 (a) (declare (type u32 a)) (mem-read 8 (+ +mem+ a)))
(defun mfill (a n v) (declare (type u32 a n v)) (dotimes (k (floor n 4)) (mput (+ a (* 4 k)) v)))

(defun bad-disk (a off n)
  "the bytes of the N at bus address A that are not the image's from offset OFF"
  (declare (type u32 a n) (type u64 off))
  (let ((bad 0))
    (declare (type u32 bad))
    (dotimes (i n) (unless (= (mget8 (+ a i)) (pat (+ off i))) (setq bad (+ bad 1))))
    bad))

(defun sqe (q slot opc cid nsid p1 p2 c10 c11 c12)
  "a command at SLOT of the submission queue at bus address Q: CDW0's low 16 bits OPC, its CID, NSID, PRP1, PRP2,
   CDW10 to 12 (the others 0)"
  (declare (type u32 q slot opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (let ((a (+ q (* 64 slot))))
    (declare (type u32 a))
    (mfill a 64 0)
    (mput a (logior opc (ash cid 16)))
    (mput (+ a 4) nsid)
    (mput (+ a 24) (ldb (byte 32 0) p1)) (mput (+ a 28) (ldb (byte 32 32) p1))
    (mput (+ a 32) (ldb (byte 32 0) p2)) (mput (+ a 36) (ldb (byte 32 32) p2))
    (mput (+ a 40) c10) (mput (+ a 44) c11) (mput (+ a 48) c12)))

(defun admin (opc cid nsid p1 p2 c10 c11 c12)
  "an admin command at the admin SQ's tail, its doorbell rung"
  (declare (type u32 opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (sqe +asq+ *at* opc cid nsid p1 p2 c10 c11 c12)
  (setq *at* (mod (+ *at* 1) 8))
  (w #x1000 *at*))

(defun acqe (ack)
  "the admin completion at the host's head -> 1 when posted (its phase the one expected), its words in *DW0*, *DW2*,
   *DW3*, the host's head moved; its doorbell rung when ACK is 1"
  (declare (type u32 ack))
  (let ((a (+ +acq+ (* 16 *ah*))))
    (declare (type u32 a))
    (setq *dw0* (mget a) *dw2* (mget (+ a 8)) *dw3* (mget (+ a 12)))
    (if (= (ldb (byte 1 16) *dw3*) *aph*)
        (progn (setq *ah* (+ *ah* 1))
               (when (= *ah* 8) (setq *ah* 0 *aph* (logxor *aph* 1)))
               (when (= ack 1) (w #x1004 *ah*))
               1)
        0)))

(defun sf () "the last completion's status field" (ash *dw3* -17))

(defun acmd (opc cid nsid p1 p2 c10 c11 c12)
  "an admin command and its completion -> its status field, or FFFFh with none posted"
  (declare (type u32 opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (admin opc cid nsid p1 p2 c10 c11 c12)
  (if (= (acqe 1) 1) (progn (unless (= (sf) 0) (setq *errs* (+ *errs* 1))) (sf)) #xFFFF))

(defun acmd-dw0 (opc cid nsid p1 p2 c10 c11 c12)
  "an admin command and its completion -> its status field above bit 32, Dword 0 below"
  (declare (type u32 opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (let ((st (acmd opc cid nsid p1 p2 c10 c11 c12)))
    (declare (type u32 st))
    (logior (ash st 32) *dw0*)))

(defun io (opc cid nsid p1 p2 c10 c11 c12)
  "a command at I/O SQ 1's tail, its doorbell rung"
  (declare (type u32 opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (sqe +isq+ *it* opc cid nsid p1 p2 c10 c11 c12)
  (setq *it* (mod (+ *it* 1) 16))
  (w #x1008 *it*))

(defun icqe ()
  "I/O CQ 1's completion at the host's head -> 1 when posted, its words read, the head moved and rung"
  (let ((a (+ +icq+ (* 16 *ih*))))
    (declare (type u32 a))
    (setq *dw0* (mget a) *dw2* (mget (+ a 8)) *dw3* (mget (+ a 12)))
    (if (= (ldb (byte 1 16) *dw3*) *iph*)
        (progn (setq *ih* (+ *ih* 1))
               (when (= *ih* 4) (setq *ih* 0 *iph* (logxor *iph* 1)))
               (w #x100C *ih*)
               1)
        0)))

(defun icmd (opc cid nsid p1 p2 c10 c11 c12)
  "an I/O command and its completion -> its status field, or FFFFh with none posted"
  (declare (type u32 opc cid nsid c10 c11 c12) (type u64 p1 p2))
  (io opc cid nsid p1 p2 c10 c11 c12)
  (if (= (icqe) 1)
      (progn (if (= (sf) 0)
                 (when (= (logand opc #xFF) 2) (setq *nreads* (+ *nreads* 1)))
                 (setq *errs* (+ *errs* 1)))
             (sf))
      #xFFFF))

(defun line () "INTA#: the baseline's line 0" (logand (dev-irq *o*) 1))

(defun msgs ()
  "the vectors of the messages waiting in src/dev/bus/pci's queue (each entry's data 40h + its vector), a bit each;
   taken"
  (let ((bits 0))
    (declare (type u32 bits))
    (dotimes (k (pci-msg-count)) (setq bits (logior bits (ash 1 (logand (wrap 32 (- (pci-msg-data k) #x40)) 31)))))
    (pci-msg-consume (pci-msg-count))
    bits))

(defun rd (cid slba nlb p1 p2)
  "Read NLB + 1 blocks from SLBA to PRP1, PRP2 -> its status field"
  (declare (type u32 cid slba nlb) (type u64 p1 p2))
  (icmd 2 cid 1 p1 p2 slba 0 nlb))

;;; ---- the configuration space ([NVME14] 2) ------------------------------------------------------------

(defun test-config ()
  (chk "2.1.1 ID: the machine's" (cr 0) #xB2B2A1A1)
  (chk "2.1.2, 2.1.3 CMD 0, STS.CL" (cr 4) #x00100000)
  (chk "2.1.5 the class code: 010802h" (cr 8) #x01080200)
  (chk "2.1.10 MLBAR: 64-bit memory" (cr #x10) 4)
  (cw #x10 #xFFFFFFFF)
  (chk "2.1.10 BAR0 sized: 16 KiB (BA 31:14)" (cr #x10) #xFFFFC004)
  (cw #x10 #xFEB00000)
  (chk "2.1.10 BAR0 placed" (cr #x10) #xFEB00004)
  (chk "2.1.17 SS: the machine's" (cr #x2C) #xD4D4C3C3)
  (chk "2.1.19, 2.1.20 CAP 40h; IPIN INTA#" (logior (ash (cr #x34) 16) (cr #x3C)) #x400100)
  (chk "2.2 PMCAP: next 50h, version 3; PMCS NSFRST" (logior (ash (cr #x40) 32) (cr #x44)) #x0003500100000008)
  (chk "2.4 MSI-X: next 60h, 17 vectors, table at 2000h, PBA at 3000h" (logior (ash (cr #x50) 32) (cr #x54))
       #x0010601100002000)
  (chk "2.4.4 MPBA" (cr #x58) #x3000)
  (chk "2.5 PXID, PXCAP: an endpoint, version 2; PXDCAP FLRC, RER" (logior (ash (cr #x60) 32) (cr #x64))
       #x0002001010008000)
  (chk "2.5.4 PXDC: MRRS 512 bytes, ERO" (cr #x68) #x2010)
  (chk "2.5.6, 2.5.8 one 2.5 GT/s lane" (logior (ash (cr #x6C) 32) (cr #x70)) #x0000001100110000)
  (chk "2.5.9 PXDCAP2: CTDS" (cr #x84) #x10)
  (chk "no extended capability" (cr #x100) 0)
  (chk "2.1.2 MSE 0: BAR0 does not answer" (r 0) #xFFFFFFFF)
  (cw 4 #xFFFF)
  (chk "2.1.2 CMD's writable bits: IOSE, MSE, BME, SEE, ID" (cr 4) #x00100507)
  (cw 4 6)
  (chk "MSE and BME" (cr 4) #x00100006)
  (cw #x44 3)
  (chk "2.2.3 D3hot: BAR0 does not answer" (r 0) #xFFFFFFFF)
  (cw #x44 1)
  (chk "2.2.2 D1 not supported: the state stays D3hot" (cr #x44) #xB)
  (cw #x44 0)
  (chk "D0: BAR0 answers" (r 0) #x0F0107FF))

;;; ---- the registers, the start ([NVME14] 3.1, 7.6.1) -----------------------------------------------------

(defun test-registers ()
  (chk "3.1.1 CAP: MQES 7FFh, CQR, TO 15; CSS NVM, MPSMAX 4" (logior (ash (r 4) 32) (r 0)) #x004000200F0107FF)
  (chk "3.1.2 VS 1.4" (r 8) #x10400)
  (chk "3.1.5, 3.1.6 CC and CSTS 0" (logior (r #x14) (r #x1C)) 0)
  (chk "3.1.7 NSSR not supported" (r #x20) 0)
  (w #x14 1)
  (chk "7.6.1 a start with AQA 0: CSTS.CFS" (r #x1C) 2)
  (w #x14 0)
  (chk "7.3.2 EN cleared: CC and CSTS 0" (logior (r #x14) (r #x1C)) 0)
  (nvme-write *o* #x24 7 #xFF)
  (chk "3 a write narrower than 32 bits: dropped" (r #x24) 0)
  (w #x24 #xFFFFFFFF)
  (chk "3.1.8 AQA's sizes, 12 bits each" (r #x24) #x0FFF0FFF)
  (w #x24 #x70007)
  (w #x28 #x123)
  (chk "3.1.9 ASQ: bits 11:0 reserved" (r #x28) 0)
  (w #x28 +asq+) (w #x2C 0) (w #x30 +acq+) (w #x34 0)
  (mfill +acq+ 128 0) (mfill +icq+ 64 0)
  (w #x14 #x00460001)
  (chk "7.6.1 the start: CSTS.RDY" (r #x1C) 1)
  (w #x24 #x30003)
  (chk "3.1.5 AQA written while EN is 1: dropped" (r #x24) #x70007)
  (w #x14 #x00460081)
  (chk "3.1.5 MPS changed while EN is 1: kept" (r #x14) #x00460001))

;;; ---- Identify ([NVME14] 5.15) -----------------------------------------------------------------------------

(defun test-identify ()
  (mfill +idb+ 4096 #xEEEEEEEE)
  (admin 6 1 0 +idb+ 0 1 0 0)
  (chk "7.5.1 a completion, pin-based: INTA# and STS.IS" (logior (ash (line) 32) (cr 4)) #x100180006)
  (let ((p (acqe 0)))
    (declare (type u32 p))
    (chk "4.6 Identify controller: posted with phase 1, SQHD 1, SQID 0, CID 1, success"
         (logior (ash p 32) (ash *dw2* 16) (ldb (byte 16 16) *dw3*)) #x100010001))
  (chk "4.6 its Dword 3's CID" (ldb (byte 16 0) *dw3*) 1)
  (w #x1004 *ah*)
  (chk "7.5.1 the entry acknowledged: INTA# down" (logior (ash (line) 32) (cr 4)) #x00100006)
  (chk "5.15.2.2 VID, SSVID" (mget +idb+) #xC3C3A1A1)
  (chk "SN: the UUID's first bytes in hex" (mget (+ +idb+ 4)) #x31303030)
  (chk "MN" (mget (+ +idb+ 24)) #x65707378)
  (chk "MDTS 5, CNTLID 0" (logior (ash (mget8 (+ +idb+ 77)) 16) (mget16 (+ +idb+ 78))) #x50000)
  (chk "VER" (mget (+ +idb+ 80)) #x10400)
  (chk "CNTRLTYPE: an I/O controller" (mget8 (+ +idb+ 111)) 1)
  (chk "ACL 3, AERL 3, FRMW 03h, LPA 04h" (mget (+ +idb+ 258)) #x04030303)
  (chk "ELPE 3, NPSS 0" (mget16 (+ +idb+ 262)) 3)
  (chk "WCTEMP, CCTEMP" (mget (+ +idb+ 266)) #x01750157)
  (chk "SQES, CQES" (mget16 (+ +idb+ 512)) #x4466)
  (chk "NN 1" (mget (+ +idb+ 516)) 1)
  (chk "ONCS: Write Zeroes, Save and Select" (mget16 (+ +idb+ 520)) #x18)
  (chk "VWC: no cache, Flush takes FFFFFFFFh" (mget8 (+ +idb+ 525)) 6)
  (chk "SGLS 0" (mget (+ +idb+ 536)) 0)
  (chk "7.9 SUBNQN: nqn." (mget (+ +idb+ 768)) #x2E6E716E)
  (chk "the UUID's text" (logior (ash (mget (+ +idb+ 800)) 8) (mget8 (+ +idb+ 808))) #x313030302D)
  (chk "the NQN ends: 36 characters, a NUL" (logior (ash (mget8 (+ +idb+ 835)) 8) (mget8 (+ +idb+ 836))) #x6600)
  (chk "PSD0: 25 W, 16 us, 4 us" (logior (ash (mget16 (+ +idb+ 2048)) 32) (mget (+ +idb+ 2052))) #x9C400000010)
  (chk "the rest zero" (mget (+ +idb+ 4092)) 0)
  ;; the namespace
  (chk "5.15.2.1 Identify namespace" (acmd 6 2 1 +idb+ 0 0 0 0) 0)
  (chk "NSZE: 128 blocks" (mget +idb+) +blocks+)
  (chk "NCAP, NUSE" (logior (ash (mget (+ +idb+ 8)) 32) (mget (+ +idb+ 16))) #x8000000080)
  (chk "NLBAF 0, FLBAS 0, LBAF0: 512 bytes" (logior (ash (mget16 (+ +idb+ 25)) 32) (mget (+ +idb+ 128))) #x90000)
  (chk "NSATTR: write protected, no overlay" (mget8 (+ +idb+ 99)) 1)
  (chk "EUI64, big endian" (logior (ash (mget (+ +idb+ 120)) 32) (mget (+ +idb+ 124))) #x3322110077665544)
  (chk "5.15.2.3 the active list after NSID 0" (acmd 6 3 0 +idb+ 0 2 0 0) 0)
  (chk "NSID 1, the end" (logior (ash (mget +idb+) 32) (mget (+ +idb+ 4))) #x100000000)
  (chk "the list after NSID 1: empty" (acmd 6 4 1 +idb+ 0 2 0 0) 0)
  (chk "its first entry 0" (mget +idb+) 0)
  (chk "the list after FFFFFFFEh: Invalid Namespace or Format, More, DNR" (acmd 6 5 #xFFFFFFFE +idb+ 0 2 0 0) #x600B)
  (chk "5.15.2.4 the descriptors" (acmd 6 6 1 +idb+ 0 3 0 0) 0)
  (chk "EUI-64: type 1, 8 bytes" (logior (ash (mget +idb+) 32) (mget (+ +idb+ 4))) #x80133221100)
  (chk "then the UUID: type 3, 16 bytes" (logior (ash (mget (+ +idb+ 12)) 32) (mget (+ +idb+ 16))) #x100303020100)
  (chk "then the end" (mget (+ +idb+ 32)) 0)
  (chk "6.1.5 NSID 0: Invalid Namespace or Format" (acmd 6 7 0 +idb+ 0 0 0 0) #x600B)
  (chk "NSID FFFFFFFFh, no namespace management" (acmd 6 8 #xFFFFFFFF +idb+ 0 0 0 0) #x600B)
  (chk "NSID 2, past NN" (acmd 6 9 2 +idb+ 0 0 0 0) #x600B)
  (chk "CNS 04h not supported: Invalid Field" (acmd 6 10 0 +idb+ 0 4 0 0) #x6002)
  ;; PRP2 for the second page
  (mfill +data+ 8192 0)
  (chk "4.3 PRP1 with an offset, PRP2 the next page" (acmd 6 11 0 (+ +data+ #x800) (+ +data+ #x1000) 1 0 0) 0)
  (chk "the first half after PRP1's offset" (mget (+ +data+ #x800)) #xC3C3A1A1)
  (chk "the second half at PRP2: PSD0" (mget16 (+ +data+ #x1000)) #x9C4)
  (chk "nothing past it" (mget (+ +data+ #x1800)) 0)
  (chk "4.3 PRP2 with an offset: PRP Offset Invalid" (acmd 6 12 0 (+ +data+ #x800) (+ +data+ #x1004) 1 0 0) #x6013)
  (chk "4.3 PRP1 not dword aligned" (acmd 6 13 0 (+ +idb+ 2) 0 1 0 0) #x6013)
  (chk "4.2 SGLs (PSDT 01b): Invalid Field" (acmd #x4006 14 0 +idb+ 0 1 0 0) #x6002)
  (chk "4.12 a fused command: Invalid Field" (acmd #x0106 15 0 +idb+ 0 1 0 0) #x6002)
  (chk "5 an admin opcode not described (Format NVM): Invalid Command Opcode" (acmd #x80 16 1 0 0 0 0 0) #x6001))

;;; ---- features ([NVME14] 5.13, 5.21) -----------------------------------------------------------------------

(defun test-features ()
  (chk "5.21.1.7 Number of Queues" (acmd 9 20 0 0 0 7 #x30003 0) 0)
  (chk "16 of each allocated" *dw0* #xF000F)
  (chk "65535 asked: Invalid Field" (acmd 9 21 0 0 0 7 #xFFFF0003 0) #x6002)
  (chk "5.21.1.1 Arbitration's default: no burst limit" (acmd-dw0 #xA 22 0 0 0 1 0 0) 7)
  (acmd 9 23 0 0 0 1 #x010203FF 0)
  (chk "Arbitration set, its reserved bits dropped" (acmd-dw0 #xA 24 0 0 0 1 0 0) #x01020307)
  (chk "5.13.1 Select default" (acmd-dw0 #xA 25 0 0 0 #x101 0 0) 7)
  (chk "Select saved: nothing saved, the default" (acmd-dw0 #xA 26 0 0 0 #x201 0 0) 7)
  (chk "Select capabilities: changeable" (acmd-dw0 #xA 27 0 0 0 #x301 0 0) 4)
  (chk "Select 4: reserved" (acmd #xA 28 0 0 0 #x401 0 0) #x6002)
  (chk "5.21 Save: Feature Identifier Not Saveable" (acmd 9 29 0 0 0 #x80000001 7 0) #x610D)
  (chk "5.21.1.2 power state 1: not supported" (acmd 9 30 0 0 0 2 1 0) #x6002)
  (chk "5.21.1.6 no volatile write cache: Invalid Field" (acmd #xA 31 0 0 0 6 0 0) #x6002)
  (chk "5.21.1.4 the over threshold: WCTEMP" (acmd-dw0 #xA 32 0 0 0 4 0 0) #x157)
  (chk "the under threshold: 0" (acmd-dw0 #xA 33 0 0 0 4 #x100000 0) 0)
  (chk "sensor 1 not implemented" (acmd #xA 34 0 0 0 4 #x10000 0) #x6002)
  (chk "TMPSEL Fh: every implemented sensor, none" (acmd 9 96 0 0 0 4 #xF012C 0) 0)
  (chk "the composite's over threshold unchanged" (acmd-dw0 #xA 97 0 0 0 4 0 0) #x157)
  (chk "5.21.1.5 Error Recovery, NSID 0: Invalid Namespace" (acmd #xA 35 0 0 0 5 0 0) #x600B)
  (chk "Error Recovery's capabilities: namespace specific, changeable" (acmd-dw0 #xA 36 1 0 0 #x305 0 0) 6)
  (chk "DULBE: not supported" (acmd 9 37 1 0 0 5 #x10000 0) #x6002)
  (chk "5.21.1.9 vector 0: not coalesced" (acmd-dw0 #xA 38 0 0 0 9 0 0) #x10000)
  (chk "vector 17: Invalid Field" (acmd #xA 39 0 0 0 9 17 0) #x6002)
  (chk "5.21.1.12 Autonomous Power State Transition: not supported" (acmd 9 40 0 0 0 #xC 0 0) #x6002))

;;; ---- I/O queues ([NVME14] 5.3-5.6) ------------------------------------------------------------------------

(defun test-queues ()
  (chk "5.3 Create I/O CQ 1: 4 entries, vector 1, interrupts on" (acmd 5 40 0 +icq+ 0 #x30001 #x10003 0) 0)
  (chk "CQ 1 again: Invalid Queue Identifier" (acmd 5 41 0 +icq+ 0 #x30001 #x10003 0) #x6101)
  (chk "CQ 0" (acmd 5 42 0 +icq+ 0 #x30000 #x10003 0) #x6101)
  (chk "CQ 17" (acmd 5 43 0 +icq+ 0 #x30011 #x10003 0) #x6101)
  (chk "size 0: Invalid Queue Size" (acmd 5 44 0 +icq+ 0 2 #x10003 0) #x6102)
  (chk "2049 entries, past MQES" (acmd 5 45 0 +icq+ 0 #x8000002 #x10003 0) #x6102)
  (chk "not contiguous (CAP.CQR): Invalid Field" (acmd 5 46 0 +icq+ 0 #x30002 #x10002 0) #x6002)
  (chk "vector 17: Invalid Interrupt Vector" (acmd 5 47 0 +icq+ 0 #x30002 #x110003 0) #x6108)
  (chk "not page aligned: PRP Offset Invalid" (acmd 5 48 0 (+ +icq+ #x800) 0 #x30002 #x10003 0) #x6013)
  (chk "5.4 Create I/O SQ 1 on CQ 1: 16 entries" (acmd 1 49 0 +isq+ 0 #xF0001 #x10001 0) 0)
  (chk "SQ 2 on CQ 2, not created: Completion Queue Invalid" (acmd 1 50 0 +isq+ 0 #xF0002 #x20001 0) #x6100)
  (chk "SQ 2 on CQ 0: Invalid Queue Identifier" (acmd 1 51 0 +isq+ 0 #xF0002 1 0) #x6101)
  (chk "5.21.1.7 Number of Queues after a creation: Command Sequence Error" (acmd 9 52 0 0 0 7 #x30003 0) #x600C)
  (chk "5.21.1.9 vector 1 of CQ 1: Coalescing Disable" (acmd 9 53 0 0 0 9 #x10001 0) 0)
  (chk "read back" (acmd-dw0 #xA 54 0 0 0 9 1 0) #x10001)
  (chk "vector 5 of no I/O queue: Invalid Field" (acmd 9 55 0 0 0 9 5 0) #x6002))

;;; ---- the NVM commands ([NVME14] 6) ----------------------------------------------------------------------

(defun test-io ()
  (mfill +data+ 4096 0)
  (io 2 60 1 +data+ 0 2 0 1)
  (chk "7.5.1 an entry unacknowledged on CQ 1, vector 1: INTA# is IS bit 0's, down"
       (logior (ash (line) 32) (cr 4)) #x00100006)
  (chk "6.9 Read 2 blocks from LBA 2: posted" (icqe) 1)
  (chk "its status" (sf) 0)
  (setq *nreads* (+ *nreads* 1))
  (chk "4.6 SQHD 1, SQID 1" *dw2* #x10001)
  (chk "the data" (bad-disk +data+ 1024 1024) 0)
  (chk "nothing past it" (mget (+ +data+ 1024)) 0)
  (chk "6.1.5 NSID 0: Invalid Namespace or Format" (icmd 2 61 0 +data+ 0 0 0 0) #x600B)
  (chk "NSID FFFFFFFFh on a Read: Invalid Field" (icmd 2 62 #xFFFFFFFF +data+ 0 0 0 0) #x6002)
  (chk "NSID 2" (icmd 2 63 2 +data+ 0 0 0 0) #x600B)
  (chk "6.8 Flush, NSID FFFFFFFFh" (icmd 0 64 #xFFFFFFFF 0 0 0 0 0) 0)
  (chk "Flush, NSID 1" (icmd 0 65 1 0 0 0 0 0) 0)
  (chk "6.9 the namespace's last two blocks" (rd 58 126 1 +data+ 0) 0)
  (chk "their data" (bad-disk +data+ 64512 1024) 0)
  (chk "4.6.1.2.1 past the namespace: LBA Out of Range" (rd 66 127 1 +data+ 0) #x6080)
  (chk "Identify MDTS: 257 blocks, Invalid Field" (rd 67 0 256 +data+ 0) #x6002)
  (chk "6 Dataset Management not supported: Invalid Command Opcode" (icmd 9 68 1 +data+ 0 0 0 0) #x6001)
  (chk "Compare" (icmd 5 69 1 +data+ 0 0 0 0) #x6001))

(defun test-prp ()
  ;; a list: PRP1 half a page, then 4.5 pages from a list
  (mfill +data+ 32768 0)
  (mput +list+ (+ +data+ #x1000)) (mput (+ +list+ 4) 0)
  (mput (+ +list+ 8) (+ +data+ #x2000)) (mput (+ +list+ 12) 0)
  (mput (+ +list+ 16) (+ +data+ #x3000)) (mput (+ +list+ 20) 0)
  (mput (+ +list+ 24) (+ +data+ #x4000)) (mput (+ +list+ 28) 0)
  (mput (+ +list+ 32) (+ +data+ #x5000)) (mput (+ +list+ 36) 0)
  (chk "4.3 Read 40 blocks: PRP1 at a half page, a PRP list" (rd 70 0 39 (+ +data+ #x800) +list+) 0)
  (chk "the first half page" (bad-disk (+ +data+ #x800) 0 2048) 0)
  (chk "the list's pages" (logior (bad-disk (+ +data+ #x1000) 2048 4096) (bad-disk (+ +data+ #x2000) 6144 4096)
                                  (bad-disk (+ +data+ #x3000) 10240 4096) (bad-disk (+ +data+ #x4000) 14336 4096)) 0)
  (chk "the last half page" (bad-disk (+ +data+ #x5000) 18432 2048) 0)
  (chk "nothing past it" (logior (mget (+ +data+ #x5800)) (mget (+ +data+ #x7FC))) 0)
  ;; a list whose page ends after one entry: its last entry points to the next page of the list
  (mfill +data+ 32768 0)
  (mput (+ +list+ #xFF0) (+ +data+ #x1000)) (mput (+ +list+ #xFF4) 0)
  (mput (+ +list+ #xFF8) (+ +list+ #x2000)) (mput (+ +list+ #xFFC) 0)
  (mput (+ +list+ #x2000) (+ +data+ #x2000)) (mput (+ +list+ #x2004) 0)
  (mput (+ +list+ #x2008) (+ +data+ #x3000)) (mput (+ +list+ #x200C) 0)
  (chk "4.3 Read 32 blocks, the list chained at a page's last entry" (rd 71 0 31 +data+ (+ +list+ #xFF0)) 0)
  (chk "the 4 pages" (logior (bad-disk +data+ 0 4096) (bad-disk (+ +data+ #x1000) 4096 4096)
                             (bad-disk (+ +data+ #x2000) 8192 4096) (bad-disk (+ +data+ #x3000) 12288 4096)) 0)
  (mput (+ +list+ 8) (+ +data+ #x2010))
  (chk "4.3 a list entry with an offset: PRP Offset Invalid" (rd 72 0 39 (+ +data+ #x800) +list+) #x6013)
  (chk "a list pointer not qword aligned" (rd 73 0 39 (+ +data+ #x800) (+ +list+ 4)) #x6013)
  (mput (+ +list+ 8) #x80000)
  (chk "4.6.1.2.1 a page outside memory: Data Transfer Error, More, no DNR" (rd 74 0 39 (+ +data+ #x800) +list+) #x2004)
  (chk "2.1.3 Received Master-Abort" (cr 4) #x20100006)
  (cw 4 #x20000006)
  (chk "a 1 clears it" (cr 4) #x00100006)
  (chk "PRP1 outside memory" (rd 75 0 0 #x40000 0) #x2004)
  (cw 4 #x20000006))

(defun test-write ()
  (mfill +data+ 1024 #x5A5A5A5A)
  (chk "6.15 Write without an overlay: Attempted Write to Read Only Range" (icmd 1 80 1 +data+ 0 5 0 1) #x6182)
  (nvme-set-overlay *o* #x4000000000)
  (chk "5.15.2.1 Identify namespace again" (acmd 6 81 1 +idb+ 0 0 0 0) 0)
  (chk "NSATTR with the overlay: 0" (mget8 (+ +idb+ 99)) 0)
  (chk "6.15 Write 2 blocks to LBA 5" (icmd 1 82 1 +data+ 0 5 0 1) 0)
  (mfill (+ +data+ 4096) 1024 0)
  (chk "read back" (rd 83 5 1 (+ +data+ 4096) 0) 0)
  (chk "the blocks written" (logior (ash (mget (+ +data+ 4096)) 32) (mget (+ +data+ 5116))) #x5A5A5A5A5A5A5A5A)
  (chk "LBA 7 the image's still" (progn (rd 84 7 0 (+ +data+ 4096) 0) (bad-disk (+ +data+ 4096) 3584 512)) 0)
  (chk "6.17 Write Zeroes, LBA 6" (icmd 8 85 1 0 0 6 0 0) 0)
  (chk "read back: zeros, LBA 5 written still"
       (progn (rd 86 5 1 (+ +data+ 4096) 0) (logior (mget (+ +data+ 4096)) (ash (mget (+ +data+ 4608)) 32)))
       #x5A5A5A5A)
  (chk "the overlay's blocks" (nvme-written *o*) 2)
  (chk "Write Zeroes past the namespace" (icmd 8 87 1 0 0 128 0 0) #x6080))

;;; ---- interrupts ([NVME14] 7.5) --------------------------------------------------------------------------

(defun test-pin ()
  (admin #xA 90 0 0 0 1 0 0)
  (chk "7.5.1 INTA# up" (line) 1)
  (w #xC 1)
  (chk "3.1.3 INTMS masks vector 0: INTA# down, STS.IS clear" (logior (ash (line) 32) (r #xC) (cr 4))
       #x00100007)
  (chk "a read at no multiple of 4 has no register: the word, which INTMS does not keep" (r #xD) 0)
  (w #x10 1)
  (chk "3.1.4 INTMC unmasks it" (logior (ash (line) 32) (r #xC)) #x100000000)
  (cw 4 #x406)
  (chk "2.1.2 CMD.ID: INTA# down, STS.IS still set" (logior (ash (line) 32) (cr 4)) #x00180406)
  (cw 4 6)
  (acqe 1)
  (chk "acknowledged" (line) 0))

(defun test-msix ()
  (w #x2000 #xFEE00000) (w #x2008 #x40)
  (w #x2010 #xFEE00003) (w #x2014 0) (w #x2018 #x41) (w #x201C #xFFFFFFFF)
  (chk "the table's entry 1: the address dword aligned, Vector Control's Mask only"
       (logior (ash (r #x2010) 32) (r #x201C)) #xFEE0000000000001)
  (w #x201C 0)
  (cw #x50 #x80000000)
  (chk "2.4.2 MXE" (cr #x50) #x80106011)
  (chk "6.9 a Read, MSI-X" (rd 100 0 0 +data+ 0) 0)
  (chk "7.5.2 vector 1's message: one, from the controller" (logior (ash (pci-msg-count) 16) (pci-msg-source 0))
       #x10008)
  (chk "its address and data" (logior (ash (pci-msg-address 0) 8) (pci-msg-data 0)) #xFEE0000041)
  (pci-msg-consume 1)
  (chk "taken; no INTA# with MSI-X" (logior (pci-msg-count) (line)) 0)
  (chk "an admin command: vector 0 masked at reset" (acmd #xA 101 0 0 0 1 0 0) 0)
  (chk "7.5.2 its pending bit, no message" (logior (ash (r #x3000) 8) (msgs)) #x100)
  (w #x200C 0)
  (chk "unmasked: the message, the pending bit cleared" (logior (ash (r #x3000) 8) (msgs)) 1)
  (cw #x50 #xC0000000)
  (rd 102 0 0 +data+ 0)
  (chk "2.4.2 Function Mask: vector 1 pending" (logior (ash (r #x3000) 8) (msgs)) #x200)
  (cw #x50 #x80000000)
  (chk "the function unmasked: sent" (logior (ash (r #x3000) 8) (msgs)) 2)
  ;; bus mastering off: a doorbell is kept, its command runs when BME is set (2.1.2)
  (cw 4 2)
  (io 2 103 1 +data+ 0 0 0 0)
  (chk "2.1.2 BME 0: the command waits, no completion" (icqe) 0)
  (cw 4 6)
  (chk "BME set: it runs, its message sent" (msgs) 2)
  (chk "its completion posted" (icqe) 1)
  (chk "its status" (sf) 0)
  ;; D3hot blocks interrupts (2.2.3): the message pending until D0
  (cw 4 2)
  (io 2 104 1 +data+ 0 0 0 0)
  (cw #x44 3)
  (cw 4 6)
  (chk "2.2.3 D3hot: the command done, its message held" (msgs) 0)
  (cw #x44 0)
  (chk "D0: the pending message sent" (msgs) 2)
  (chk "its completion posted" (icqe) 1)
  (chk "its status" (sf) 0)
  (setq *nreads* (+ *nreads* 2))
  (w #xC 2)
  (chk "3.1.3 INTMS with MSI-X: undefined, dropped" (r #xC) 0))

;;; ---- a full completion queue, the phase tag ([NVME14] 4.1, 4.6) ----------------------------------------------

(defun test-full ()
  ;; CQ 1 has 4 entries: 3 can be posted before the host acknowledges any
  (let ((h *ih*) (posted 0))
    (declare (type u32 h posted))
    (dotimes (k 4) (sqe +isq+ (mod (+ *it* k) 16) 2 (+ 110 k) 1 +data+ 0 0 0 0))
    (setq *it* (mod (+ *it* 4) 16))
    (w #x1008 *it*)
    (msgs)
    (dotimes (k 4)
      (let ((a (+ +icq+ (* 16 (mod (+ h k) 4)))) (ph (if (< (+ h k) 4) *iph* (logxor *iph* 1))))
        (declare (type u32 a ph))
        (when (= (ldb (byte 1 16) (mget (+ a 12))) ph) (setq posted (+ posted 1)))))
    (chk "4.1 4 Reads, CQ 1 of 4 entries: 3 posted" posted 3)
    (dotimes (k 3) (icqe))
    (chk "the third's CID" (ldb (byte 16 0) *dw3*) 112)
    (chk "the head doorbell frees the queue: the fourth posted" (icqe) 1)
    (chk "its CID, SQHD" (logior (ash (ldb (byte 16 0) *dw3*) 16) (ldb (byte 16 0) *dw2*)) (logior (ash 113 16) *it*))
    (setq *nreads* (+ *nreads* 4))))

(defun test-wrap ()
  ;; a CQ head written past the entries posted (4.1: an entry taken from an empty queue) is dropped
  (w #x100C (mod (+ *ih* 1) 4))
  (let ((p0 *iph*) (h0 *ih*))
    (declare (type u32 p0 h0))
    (chk "4.1 the head past the tail dropped: a Read posted" (rd 120 0 0 +data+ 0) 0)
    (chk "4.6 its phase tag, the pass's" (ldb (byte 1 16) *dw3*) p0)
    (dotimes (k 3) (rd (+ 121 k) 0 0 +data+ 0))
    ;; CQ 1 has 4 entries: four completions later the host's head is at the same slot, one pass on
    (chk "4.6 the same slot one pass later: the phase tag inverted"
         (logior (ash (logxor *ih* h0) 8) (logxor *iph* p0)) 1)
    (chk "a Read posted with it" (rd 124 0 0 +data+ 0) 0)
    (chk "its phase tag" (ldb (byte 1 16) *dw3*) (logxor p0 1))))

;;; ---- Asynchronous Event Requests ([NVME14] 5.1, 5.2) -----------------------------------------------------

(defun test-events ()
  (admin #xC 130 0 0 0 0 0 0)
  (chk "5.2 an Asynchronous Event Request: no completion yet" (acqe 1) 0)
  (w #x1028 1)
  (chk "4.1 a doorbell of no queue (SQ 5): its event" (acqe 1) 1)
  (chk "figure 144: the error log, Write to Invalid Doorbell Register, Error status" *dw0* #x10000)
  (chk "the request's CID" (ldb (byte 16 0) *dw3*) 130)
  (admin #xC 131 0 0 0 0 0 0)
  (admin #xC 132 0 0 0 0 0 0)
  (w #x1008 16)
  (chk "5.2 Invalid Doorbell Write Value: the error type masked, kept" (acqe 1) 0)
  (chk "the doorbell dropped: SQ 1 still runs" (rd 133 0 0 +data+ 0) 0)
  (chk "5.14.1.1 the error log read, RAE clear" (acmd 2 134 #xFFFFFFFF +data+ 0 #x3F0001 0 0) 0)
  (chk "5.2 the event waiting goes to the next request" (acqe 1) 1)
  (chk "Invalid Doorbell Write Value, CID" (logior (ash *dw0* 16) (ldb (byte 16 0) *dw3*))
       (logior (ash #x10100 16) 131))
  (admin #xC 135 0 0 0 0 0 0)
  (admin #xC 136 0 0 0 0 0 0)
  (admin #xC 137 0 0 0 0 0 0)
  (chk "AERL 3: a fifth request, Asynchronous Event Request Limit Exceeded" (acmd #xC 138 0 0 0 0 0 0) #x6105)
  (chk "5.1 Abort a request: it completes first" (progn (admin 8 139 0 0 0 (logior 0 (ash 137 16)) 0 0) (acqe 1)) 1)
  (chk "Command Abort Requested, More, no DNR; its CID" (logior (ash (sf) 16) (ldb (byte 16 0) *dw3*))
       (logior (ash #x2007 16) 137))
  (setq *errs* (+ *errs* 1))
  (chk "then the Abort" (acqe 1) 1)
  (chk "its status, Dword 0 bit 0 clear" (logior (ash (sf) 16) *dw0*) 0)
  (chk "an Abort of no command: bit 0 set" (acmd-dw0 8 140 0 0 0 (ash 999 16) 0 0) 1)
  ;; the temperature
  (chk "5.21.1.11 SMART critical warnings: the temperature's on" (acmd 9 141 0 0 0 #xB 2 0) 0)
  (chk "no event below the threshold" (acqe 1) 0)
  (chk "5.21.1.4 the over threshold set to 300 K, below 323 K" (acmd 9 142 0 0 0 4 300 0) 0)
  (chk "its SMART event: the SMART log, Temperature Threshold" (acqe 1) 1)
  (chk "Dword 0, the oldest request's CID" (logior (ash *dw0* 16) (ldb (byte 16 0) *dw3*))
       (logior (ash #x20101 16) 132))
  (chk "the threshold read back" (acmd-dw0 #xA 143 0 0 0 4 0 0) 300))

;;; ---- log pages ([NVME14] 5.14) -----------------------------------------------------------------------------

(defun test-logs ()
  (mfill +data+ 1024 #xEEEEEEEE)
  (chk "5.14.1.2 the SMART log, RAE clear" (acmd 2 150 #xFFFFFFFF +data+ 0 #x7F0002 0 0) 0)
  (chk "critical warning: temperature; 323 K; spare 100%, threshold 10%" (mget +data+) #x64014302)
  (chk "data units read: 1 thousand rounded up" (mget (+ +data+ 32)) 1)
  (chk "host read commands" (mget (+ +data+ 64)) *nreads*)
  (chk "host write commands, data units written" (logior (ash (mget (+ +data+ 80)) 32) (mget (+ +data+ 48)))
       #x100000001)
  (chk "power cycles" (mget (+ +data+ 112)) 1)
  (chk "error log entries" (mget (+ +data+ 176)) *errs*)
  (chk "the warning still set: a threshold set again sends no event" (progn (acmd 9 151 0 0 0 4 290 0) (acqe 1))
       0)
  (mfill +data+ 1024 #xEEEEEEEE)
  (chk "4.6.1.2.1 a Read past the namespace" (rd 152 200 0 +data+ 0) #x6080)
  (let ((ph (ldb (byte 1 16) *dw3*)))
    (declare (type u32 ph))
    (chk "5.14.1.1 the error log, 2 entries" (acmd 2 153 0 +data+ 0 #x1F0001 0 0) 0)
    (chk "the newest: its count" (mget +data+) *errs*)
    (chk "SQID 1, CID 152" (mget (+ +data+ 8)) (logior 1 (ash 152 16)))
    (chk "its status field and phase, Parameter Error Location FFFFh" (mget (+ +data+ 12))
         (logior #xFFFF0000 (ash #x6080 1) ph)))
  (chk "its LBA, NSID" (logior (ash (mget (+ +data+ 16)) 32) (mget (+ +data+ 24))) #xC800000001)
  (chk "the second: the one before" (mget (+ +data+ 64)) (- *errs* 1))
  (chk "past the 2 asked: not written" (mget (+ +data+ 128)) #xEEEEEEEE)
  (chk "an offset: the second entry first" (acmd 2 154 0 +data+ 0 #xF0001 0 64) 0)
  (chk "its count" (mget +data+) (- *errs* 1))
  (chk "5.14 an offset past the page: Invalid Field" (acmd 2 155 0 +data+ 0 #xF0001 0 260) #x6002)
  (chk "an offset not dword aligned" (acmd 2 156 0 +data+ 0 #xF0001 0 2) #x6002)
  (chk "NSID 1: no log per namespace" (acmd 2 157 1 +data+ 0 #xF0001 0 0) #x6002)
  (chk "log page 05h: not supported" (acmd 2 158 0 +data+ 0 #xF0005 0 0) #x6002)
  (chk "a length past MDTS (128 KiB): Invalid Field" (acmd 2 158 0 +data+ 0 #xFFFF0001 1 0) #x6002)
  (chk "5.14.1.3 the firmware slot log" (acmd 2 159 0 +data+ 0 #x7F0003 0 0) 0)
  (chk "AFI: slot 1; FRS1" (logior (ash (mget +data+) 32) (mget (+ +data+ 8))) #x0000000120302E31))

;;; ---- deleting queues, resets ([NVME14] 5.5, 5.6, 7.3) ------------------------------------------------------

(defun test-delete ()
  (chk "5.5 CQ 1 with SQ 1 on it: Invalid Queue Deletion" (acmd 4 160 0 0 0 1 0 0) #x610C)
  (chk "5.6 SQ 0: Invalid Queue Identifier" (acmd 0 161 0 0 0 0 0 0) #x6101)
  (chk "SQ 1 deleted" (acmd 0 162 0 0 0 1 0 0) 0)
  (chk "SQ 1 again" (acmd 0 163 0 0 0 1 0 0) #x6101)
  (chk "CQ 1 deleted" (acmd 4 164 0 0 0 1 0 0) 0)
  (chk "CQ 1 again" (acmd 4 165 0 0 0 1 0 0) #x6101))

(defun test-resets ()
  (w #x14 #x00464001)
  (chk "3.1.5 a normal shutdown: CSTS.SHST complete" (r #x1C) 9)
  (admin 6 170 0 +idb+ 0 1 0 0)
  (chk "after the shutdown no command runs" (acqe 1) 0)
  (w #x14 #x00460001)
  (chk "SHN written 00b again: SHST 00b" (r #x1C) 1)
  (w #x14 0)
  (chk "7.3.2 a Controller Reset: CC, CSTS 0, AQA, ASQ, ACQ kept"
       (logior (ash (r #x24) 32) (r #x14) (r #x1C) (r #x28) (r #x30)) #x0007000700001000)
  (chk "the MSI-X table kept" (r #x2010) #xFEE00000)
  (setq *at* 0 *ah* 0 *aph* 1)
  (mfill +acq+ 128 0)
  (w #x14 #x00460001)
  (chk "started again: the admin queues from slot 0" (acmd 6 171 0 +idb+ 0 1 0 0) 0)
  (chk "the I/O queues gone" (acmd 0 172 0 0 0 1 0 0) #x6101)
  (chk "Number of Queues allowed again" (acmd 9 173 0 0 0 7 0 0) 0)
  ;; a fatal error: the admin CQ outside memory
  (w #x14 0)
  (w #x30 #x80000)
  (setq *at* 0)
  (w #x14 #x00460001)
  (admin 6 174 0 +idb+ 0 1 0 0)
  (chk "3.1.6 a completion with nowhere to go: CSTS.CFS, Received Master-Abort"
       (logior (ash (r #x1C) 32) (cr 4)) #x320100006)
  (w #x14 0)
  (chk "the Controller Reset clears it" (r #x1C) 0)
  ;; a Function Level Reset
  (cw #x68 #x8000)
  (chk "2.5.4 a Function Level Reset: CMD, BAR0, MSI-X back to reset, IFLR reads 0"
       (logior (ash (cr 4) 32) (cr #x10)) #x0010000000000004)
  (chk "PXDC, MXC" (logior (ash (cr #x68) 32) (cr #x50)) #x0000201000106011)
  (cw 4 6)
  (chk "the MSI-X table: entry 1 masked, its address 0" (logior (ash (r #x201C) 32) (r #x2010)) #x100000000)
  (chk "the controller reset: AQA 0" (r #x24) 0))

(define-entry main "main" ()
  (host-wmem-reserve 40)
  (setq *p0* (stage-alloc 4096))
  (let ((n0 (host-arg 0 *p0* 4096)))
    (if (< n0 0)
        (host-write-string "FAIL the test needs one argument: the namespace's image")
        (progn
          (setq *n0* (logand n0 #xFFFFFFFF))
          (pci-msg-reset)
          (pci-irq-set-source (nvme-irq *o*) #x0008)
          (nvme-set-ids *o* #xA1A1 #xB2B2 #xC3C3 #xD4D4)
          (nvme-reset *o*)
          (nvme-set-memory *o* +mem+ #x3FFFF #x40000)
          (chk "the namespace's image opens" (nvme-set-namespace *o* *p0* *n0*) 1)
          (let ((u (stage-alloc 16)))
            (declare (type u32 u))
            (dotimes (k 16) (mem-write 8 (+ u k) k))
            (nvme-set-uuid *o* u))
          (nvme-set-eui64 *o* #x0011223344556677)
          (test-config)
          (test-registers)
          (test-identify)
          (test-features)
          (test-queues)
          (test-pin)
          (test-io)
          (test-prp)
          (test-write)
          (test-msix)
          (test-full)
          (test-wrap)
          (test-events)
          (test-logs)
          (test-delete)
          (test-resets)
          (chk "commands refused as not described" (nvme-unknown *o*) 7)
          (host-write-string "failures: ") (host-write-udec *fails*))))
  (host-newline))

;; evaluated (ctil --eval, ECL): the image as a reference host file, named by the test's argument
(defun ref-setup ()
  (let ((disk (make-array 65536 :element-type '(unsigned-byte 8))))
    (dotimes (i 65536) (setf (aref disk i) (pat i)))
    (ref-host-file-put "nvme-disk.img" disk)
    (setq *ref-host-args* (list "nvme-disk.img"))))

#-ctil (progn (ref-setup) (main))
