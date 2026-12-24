;;;; ahci.lisp - an AHCI SATA host bus adapter: its registers, ports, command lists, received FISes, PRDTs, interrupts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AHCI131] (Serial ATA AHCI 1.3.1), the sections named below; the FISes'
;;;; bytes as [FBSDAHCI] (FreeBSD's dev/storage/ahci/ahci.c, ahci_setup_fis and the
;;;; D2H FIS it reads) gives them, the PIO Setup FIS's as [QEMU-PC]
;;;; (hw/ide/ahci.c, read for facts). The HBA is the one ICH9 has at PCI
;;;; 00:1F.2 on QEMU's q35 machine (pci.lisp in this area: its
;;;; configuration space, BAR5 the registers below).
;;;;
;;;; The HBA derives from the baseline device (src/dev/dev): its register
;;;; file holds the ABAR's words at their offsets, the machine maps BAR5 to
;;;; AHCI-READ and AHCI-WRITE (a word's byte offset, the byte lanes a write
;;;; touches). Its line 0 is INTA# (pci.lisp).
;;;;
;;;;   000h  CAP: 6 ports (NP 5), 32 command slots (NCS 31), Gen 1 (ISS 1),
;;;;         AHCI only (SAM), PIO multiple DRQ blocks (PMD), 64-bit
;;;;         addressing (S64A). No NCQ, staggered spin-up, port
;;;;         multiplier, command completion coalescing, enclosure
;;;;         management, aggressive power management (3.1.1)
;;;;   004h  GHC: AE read only 1 (SAM), IE, HR (3.1.2); MRSM 0: one MSI vector
;;;;   008h  IS: a port's bit while its PxIS has a bit its PxIE enables
;;;;         ([QEMU-PC]'s ahci_check_irq: written 1, it is set again while
;;;;         the port's cause stays) (3.1.3)
;;;;   00Ch  PI 3Fh; 010h VS 1.3.1 (00010301h); 014h-028h (CCC, EM, CAP2,
;;;;         BOHC) 0: none of their features
;;;;   100h  port 0's registers, then one set every 80h (3.3)
;;;;
;;;; - A port (3.3): PxCLB 1 KiB aligned, PxFB 256 bytes aligned and their
;;;;   upper halves; PxIS (its bits RWC; PCS and PRCS show PxSERR.DIAG.X and
;;;;   .N); PxIE (its bits RW); PxCMD: ST, FRE, CLO, ATAPI, DLAE, ALPE,
;;;;   ASP, ICC written, SUD and POD read 1 (no staggered spin-up or cold
;;;;   presence), CR follows ST, FR follows FRE, CCS the slot taken last;
;;;;   PxTFD the device's Status and Error; PxSIG the signature of its
;;;;   first D2H Register FIS after a COMRESET; PxSSTS 113h with a device (a
;;;;   Gen 1 link, active), 0 with none; PxSCTL written; PxSERR RWC;
;;;;   PxSACT written; PxCI; PxSNTF RWC. 
;;;; - COMRESET (10.4.2, 5.3.2.2): PxSCTL.DET written 1: PxTFD.STS 7Fh,
;;;;   PxSSTS.DET 0; written 0 again (or GHC.HR, or the HBA's reset): the
;;;;   device's hardware reset (src/dev/storage/ata), its D2H Register FIS with its
;;;;   signature (no interrupt bit) into PxSIG and PxTFD, posted when FRE is
;;;;   set, PxSSTS 113h, PxSERR.DIAG.N and .X set (a PhyRdy and a connect
;;;;   change). DET 4 takes the port offline: PxSSTS.DET 4.
;;;; - GHC.HR (10.4.3): GHC.IE, IS and every port's registers but PxCLB,
;;;;   PxCLBU, PxFB, PxFBU at reset, a COMRESET on each port; HR reads 0 at
;;;;   once (the reset completes in the write).
;;;; - Commands (5.3, 5.5, 4.2.2, 4.2.3). With PxCMD.ST set and the port
;;;;   not stopped by an error, each slot set in PxCI runs in the write that
;;;;   sets it (or that sets ST), from PxCMD.CCS on: its command header (32
;;;;   bytes at PxCLB + 32 x slot: CFL, A, W, R, C, PRDTL; PRDBC written at
;;;;   the end; the table at CTBA, 128 bytes aligned), its H2D Register FIS
;;;;   (27h) at the table's start, ACMD at 40h, the PRDT at 80h (16 bytes an
;;;;   entry: DBA, DBAU, DBC 21:0 the bytes less 1 of an even count, I
;;;;   bit 31). The FIS with C set loads the device's task file (the 48-bit
;;;;   FIFO: each register's expansion byte first) and its command
;;;;   (src/dev/storage/ata runs it); with C clear it is a Device Control FIS: SRST
;;;;   set and cleared again is the software reset (10.4.1), whose clear
;;;;   brings the device's D2H Register FIS with its signature; the header's
;;;;   C bit completes such a FIS at once, PxTFD.STS.BSY clear.
;;;; - The device's FISes, from the ATA protocol it runs ([ATA6] 9; a SATA
;;;;   device sends a FIS where the parallel one raises INTRQ or DRQ): a DRQ
;;;;   block of PIO data (or the packet a PACKET command waits for) is a PIO
;;;;   Setup FIS (5Fh: Status, Error, the task file, the transfer count, the
;;;;   E_Status the block ends with; its D bit (byte 1 bit 5) set for data
;;;;   to the host *(unverified: the Serial ATA specification is not on the
;;;;   server, and [QEMU-PC] leaves the bit 0)*; its I bit when the device raised its
;;;;   interrupt for the block), posted at PxFB + 20h, PxTFD from it, PxIS.PSS
;;;;   when I is set; the HBA then moves the block between the device and the
;;;;   PRDT (or sends ACMD's 12 bytes). A DMA phase moves the device's data
;;;;   through the PRDT. The end of a command with an interrupt is a D2H
;;;;   Register FIS (34h, I set) posted at PxFB + 40h, PxTFD from it,
;;;;   PxIS.DHRS; a PIO data-in command, whose device sends no FIS at its
;;;;   end, gets one too, as [QEMU-PC]'s ahci_cmd_done posts it. A PRD's last byte with its I bit sets
;;;;   PxIS.DPS. PRDBC counts the bytes moved.
;;;; - Errors (6.1, 6.2.2). A Status with ERR sets PxIS.TFES, a fatal error:
;;;;   the slot stays set in PxCI and the port runs nothing more (CR clear)
;;;;   until ST is written 0 (which clears PxCI) and 1 again. A device with
;;;;   more data than the PRDT holds: PxIS.OFS (non-fatal), the rest of it
;;;;   dropped. A command list, table, PRDT or received FIS area outside
;;;;   the memory, or a PRD's region: PxIS.HBFS or HBDS, fatal, and
;;;;   configuration STS's Received Master-Abort, said once.
;;;; - Interrupts (10.7): IS.IPS[x] while PxIS AND PxIE is not 0; the HBA's
;;;;   interrupt is GHC.IE AND (IS not 0): INTA# or one MSI message
;;;;   (pci.lisp, src/dev/bus/pci).
;;;; - Memory (AHCI-SET-MEMORY, as src/dev/storage/nvme's): a bus address below the
;;;;   limit is the flat address MEM + (address AND MASK).
;;;; Not described: NCQ (CAP.SNCQ 0; the FPDMA commands are the device's to
;;;; abort), port multipliers, FIS-based switching, staggered spin-up, cold
;;;; presence detect, command completion coalescing, enclosure management,
;;;; link power management (ICC and ALPE are kept, the link stays active),
;;;; asynchronous notification, BIOS/OS handoff, device sleep, the
;;;; Index-Data Pair (BAR4).

(in-package :dev.storage.ahci)

(defconstant +ahci-ports+ 6)
(defconstant +cap+ #x8004DF05)            ; S64A, ISS Gen 1, SAM, PMD, NCS 31, NP 5
(defconstant +vs+ #x00010301)
(defconstant +p0+ #x100)
;; a port's registers ([AHCI131] 3.3)
(defconstant +pclb+ #x00)
(defconstant +pclbu+ #x04)
(defconstant +pfb+ #x08)
(defconstant +pfbu+ #x0C)
(defconstant +pis+ #x10)
(defconstant +pie+ #x14)
(defconstant +pcmd+ #x18)
(defconstant +ptfd+ #x20)
(defconstant +psig+ #x24)
(defconstant +pssts+ #x28)
(defconstant +psctl+ #x2C)
(defconstant +pserr+ #x30)
(defconstant +psact+ #x34)
(defconstant +pci+ #x38)
(defconstant +psntf+ #x3C)
;; PxIS (3.3.5)
(defconstant +is-dhrs+ #x1)
(defconstant +is-pss+ #x2)
(defconstant +is-dps+ #x20)
(defconstant +is-pcs+ #x40)
(defconstant +is-prcs+ #x400000)
(defconstant +is-ofs+ #x1000000)
(defconstant +is-hbds+ #x10000000)
(defconstant +is-hbfs+ #x20000000)
(defconstant +is-tfes+ #x40000000)
(defconstant +is-rwc+ #xFD8000AF)        ; the bits a 1 written clears (PCS, PRCS, UFS read only)
(defconstant +ie-rw+ #xFDC000FF)
;; PxCMD (3.3.7)
(defconstant +cmd-st+ #x1)
(defconstant +cmd-clo+ #x8)
(defconstant +cmd-fre+ #x10)
(defconstant +cmd-fr+ #x4000)
(defconstant +cmd-cr+ #x8000)
(defconstant +cmd-rw+ #xFF000011)        ; ICC, ASP, ALPE, DLAE, ATAPI (31:24), FRE, ST
(defconstant +cmd-fixed+ #x6)            ; POD, SUD: 1 (no cold presence detect, no staggered spin-up)
;; PxSERR.DIAG (3.3.12)
(defconstant +serr-n+ #x10000)
(defconstant +serr-x+ #x4000000)
;; the received FIS structure (4.2.1)
(defconstant +rx-ps+ #x20)
(defconstant +rx-d2h+ #x40)
;; ATA Status
(defconstant +st-bsy+ #x80)
(defconstant +st-drq+ #x08)
(defconstant +st-err+ #x01)

;; the reasons refused, a bit each of the HBA's DEV-REFUSED
(defconstant +rf-memory+ 0)
(defconstant +rf-fis+ 1)
(defconstant +rf-overflow+ 2)
(defconstant +rf-width+ 3)
(defconstant +rf-pmp+ 4)
(defconstant +rf-bar-off+ 5)
(defconstant +rf-power-state+ 6)

(defstruct (ahci (:include dev) (:conc-name ahci-))
  (cfg (make-pci-cfg) :type pci-cfg)      ; the configuration space (pci.lisp)
  (irq (make-pci-irq) :type pci-irq)      ; its INTx and MSI
  (c0 (make-ata) :type ata)               ; each port's device: Device 0 of a channel of its own (src/dev/storage/ata)
  (c1 (make-ata) :type ata)
  (c2 (make-ata) :type ata)
  (c3 (make-ata) :type ata)
  (c4 (make-ata) :type ata)
  (c5 (make-ata) :type ata)
  (stopped 0 :type u32)                   ; ports in the fatal error state, a bit each
  (srst 0 :type u32)                      ; ports whose last Device Control FIS set SRST, a bit each
  (offline 0 :type u32)                   ; ports with PxSCTL.DET 1 or 4: no link, a bit each
  (mem 0 :type u32)                       ; the flat address of bus address 0
  (mask 0 :type u32)                      ; a bus address's bits that select a byte of memory
  (limit 0 :type u64)                     ; the bus addresses below this are memory
  (hbase 0 :type u64)                     ; bus addresses from HBASE below HLIMIT: the wide space at the same address
  (hlimit 0 :type u64)
  (fault 0 :type u32)                     ; 1: an access of the command under way fell outside memory
  (scratch 0 :type u32)                   ; 4 KiB in the flat space: data the PRDT has no room for
  ;; the command under way
  (ctba 0 :type u64)
  (prdtl 0 :type u32)                     ; PRDT entries
  (prdi 0 :type u32)                      ; the entry the data is at
  (prdoff 0 :type u32)                    ; and the bytes of its region moved
  (moved 0 :type u32)                     ; PRDBC
  (over 0 :type u32)                      ; 1: the device had more data than the PRDT
  (commands 0 :type u64))                 ; commands run, every port

(defun ahci-port (h p)
  "the channel whose Device 0 is port P's device"
  (declare (type ahci h) (type u32 p))
  (case p (0 (ahci-c0 h)) (1 (ahci-c1 h)) (2 (ahci-c2 h)) (3 (ahci-c3 h)) (4 (ahci-c4 h)) (t (ahci-c5 h))))

(defmacro preg (h p r)
  "port P's register at offset R (a place)"
  `(dev-reg ,h (+ +p0+ (* ,p #x80) ,r)))

(defun present-p (h p)
  "port P has a device and a link"
  (declare (type ahci h) (type u32 p))
  (and (/= (ata-kind (ahci-port h p) 0) +ata-none+) (not (logbitp p (ahci-offline h)))))

;;; ---- memory -------------------------------------------------------------------------------------

(defun ahci-set-memory (h flat mask limit)
  "the HBA's memory: bus address A below LIMIT is the flat address FLAT + (A AND MASK)"
  (declare (type ahci h) (type u32 flat mask) (type u64 limit))
  (setf (ahci-mem h) flat (ahci-mask h) mask (ahci-limit h) limit)
  nil)

(defun ahci-set-high-memory (h base limit)
  "the HBA's memory above the flat window: bus address A from BASE below LIMIT is the wide space's A (a machine's RAM
   above 4 GiB: the Q35's); LIMIT 0 none"
  (declare (type ahci h) (type u64 base limit))
  (setf (ahci-hbase h) base (ahci-hlimit h) limit)
  nil)

(defun in-mem-p (h a n)
  (declare (type ahci h) (type u64 a n))
  (and (< a (ahci-limit h)) (<= n (- (ahci-limit h) a))))

(defun high-p (h a n)
  "bus address A's N bytes are the wide space's (AHCI-SET-HIGH-MEMORY)"
  (declare (type ahci h) (type u64 a n))
  (and (>= a (ahci-hbase h)) (< a (ahci-hlimit h)) (<= n (- (ahci-hlimit h) a))))

(defun flat (h a)
  (declare (type ahci h) (type u64 a))
  (wrap 32 (+ (ahci-mem h) (logand (wrap 32 a) (ahci-mask h)))))

(defun master-abort (h a)
  "bus address A answered by no memory: configuration STS's Received Master-Abort, said once"
  (declare (type ahci h) (type u64 a))
  (pci-cfg-set-status (ahci-cfg h) #x2000)
  (setf (ahci-fault h) 1)
  (dev-refuse h +rf-memory+ "ahci: bus address " (hex a 16) " is outside the memory (bus addresses below "
              (hex (ahci-limit h) 16) "): a master abort")
  nil)

(defun rd32 (h a)
  "the word at bus address A, 0 with a master abort when it is not memory"
  (declare (type ahci h) (type u64 a))
  (cond ((in-mem-p h a 4) (mem-read 32 (flat h a) :le))
        ((high-p h a 4) (wmem-read 32 a :le))
        (t (master-abort h a) 0)))

(defun wr32 (h a v)
  (declare (type ahci h) (type u64 a) (type u32 v))
  (cond ((in-mem-p h a 4) (mem-write 32 (flat h a) v :le))
        ((high-p h a 4) (wmem-write 32 a v :le))
        (t (master-abort h a)))
  nil)

(defun rd8 (h a)
  (declare (type ahci h) (type u64 a))
  (cond ((in-mem-p h a 1) (mem-read 8 (flat h a)))
        ((high-p h a 1) (wmem-read 8 a))
        (t (master-abort h a) 0)))

(defun addr64 (h p r)
  "the 64-bit address in port P's register pair at R"
  (declare (type ahci h) (type u32 p r))
  (logior (preg h p r) (ash (preg h p (+ r 4)) 32)))

;;; ---- interrupts ---------------------------------------------------------------------------------

(defun irq-update (h)
  "IS from each port's PxIS AND PxIE; the HBA's interrupt GHC.IE AND (IS not 0): INTA# or its MSI ([AHCI131] 10.7)"
  (declare (type ahci h))
  (let ((is (dev-reg h 8)))
    (declare (type u32 is))
    (dotimes (p +ahci-ports+)
      (when (/= (logand (preg h p +pis+) (preg h p +pie+)) 0)
        (setq is (logior is (ash 1 p)))))
    (setf (dev-reg h 8) is)
    (let ((up (if (and (logbitp 1 (dev-reg h 4)) (/= is 0)) 1 0)) (q (ahci-irq h)))
      (declare (type u32 up))
      (pci-irq-levels q up)
      (pci-cfg-int-status (ahci-cfg h) (pci-irq-status q))
      (unless (= (dev-irq h) (pci-irq-line q)) (say 3 "ahci: INTx line " (udec (pci-irq-line q)) " IS " (hex is 2)))
      (setf (dev-irq h) (pci-irq-line q))))
  nil)

(defun port-event (h p bits)
  "PxIS's BITS set, the interrupt updated"
  (declare (type ahci h) (type u32 p bits))
  (setf (preg h p +pis+) (logior (preg h p +pis+) bits))
  (irq-update h))

(defun ahci-line (h) "INTA#: 1 while asserted" (declare (type ahci h)) (dev-irq h))

;;; ---- the device's registers, as the FISes carry them --------------------------------------------

(defun tf (h p reg)
  "register REG (1-8) of port P's device, read with no side effect (no Status read: 8 is Alternate Status)"
  (declare (type ahci h) (type u32 p reg))
  (ata-read (ahci-port h p) reg 1))

(defun tf-hob (h p reg)
  "the previous content of register REG (2-5) of the 48-bit FIFO"
  (declare (type ahci h) (type u32 p reg))
  (let ((c (ahci-port h p)))
    (ata-write c 8 1 #x80)
    (let ((v (ata-read c reg 1)))
      (declare (type u32 v))
      (ata-write c 8 1 0)
      v)))

(defun set-tfd (h p st err)
  "PxTFD: Status ST, Error ERR; ERR set in ST is a task file error (PxIS.TFES)"
  (declare (type ahci h) (type u32 p st err))
  (setf (preg h p +ptfd+) (logior (logand st #xFF) (ash (logand err #xFF) 8)))
  nil)

(defun fis-regs (h p base)
  "the task file's LBA, Device, Count and their expansion bytes into a FIS at bus address BASE (bytes 4-13)"
  (declare (type ahci h) (type u32 p) (type u64 base))
  (wr32 h (+ base 4) (logior (tf h p 3) (ash (tf h p 4) 8) (ash (tf h p 5) 16) (ash (tf h p 6) 24)))
  (wr32 h (+ base 8) (logior (tf-hob h p 3) (ash (tf-hob h p 4) 8) (ash (tf-hob h p 5) 16)))
  (wr32 h (+ base 12) (logior (tf h p 2) (ash (tf-hob h p 2) 8)))
  nil)

(defun post-d2h (h p st err i)
  "a D2H Register FIS (34h) from port P's device: Status ST, Error ERR, its I bit I; posted at PxFB + 40h with FRE
   set, PxTFD from it, PxIS.DHRS with I ([AHCI131] 5.3.2.7, 5.3.2.8)"
  (declare (type ahci h) (type u32 p st err i))
  (when (logbitp 4 (preg h p +pcmd+))
    (let ((base (+ (addr64 h p +pfb+) +rx-d2h+)))
      (declare (type u64 base))
      (wr32 h base (logior #x34 (ash i 14) (ash st 16) (ash err 24)))
      (fis-regs h p base)
      (wr32 h (+ base 16) 0)))
  (set-tfd h p st err)
  (port-event h p (logior (if (= i 1) +is-dhrs+ 0) (if (logbitp 0 st) +is-tfes+ 0)))
  nil)

(defun post-pio (h p st err i dir n est)
  "a PIO Setup FIS (5Fh) from port P's device: Status ST, Error ERR, I, the direction DIR (1 to the host), a transfer
   of N bytes, the E_Status EST the block ends with; posted at PxFB + 20h with FRE set, PxTFD from EST, PxIS.PSS with
   I ([AHCI131] 5.3.6; [QEMU-PC]'s ahci_write_fis_pio)"
  (declare (type ahci h) (type u32 p st err i dir n est))
  (when (logbitp 4 (preg h p +pcmd+))
    (let ((base (+ (addr64 h p +pfb+) +rx-ps+)))
      (declare (type u64 base))
      (wr32 h base (logior #x5F (ash dir 13) (ash i 14) (ash st 16) (ash err 24)))
      (fis-regs h p base)
      (wr32 h (+ base 12) (logior (logand (rd32 h (+ base 12)) #xFFFF) (ash est 24)))
      (wr32 h (+ base 16) (logand n #xFFFF))))
  (set-tfd h p est err)
  (port-event h p (logior (if (= i 1) +is-pss+ 0) (if (logbitp 0 est) +is-tfes+ 0)))
  nil)

;;; ---- the PRDT -------------------------------------------------------------------------------------

(defun prd-dba (h i) (declare (type ahci h) (type u32 i))
  (let ((e (+ (ahci-ctba h) #x80 (* 16 i))))
    (declare (type u64 e))
    (logior (logand (rd32 h e) #xFFFFFFFE) (ash (rd32 h (+ e 4)) 32))))

(defun prd-dw3 (h i) (declare (type ahci h) (type u32 i)) (rd32 h (+ (ahci-ctba h) #x80 (* 16 i) 12)))

(defun prd-room (h)
  "the bytes left in the region of the PRD the data is at (0 past the table)"
  (declare (type ahci h))
  (if (>= (ahci-prdi h) (ahci-prdtl h))
      0
      (- (+ (logand (prd-dw3 h (ahci-prdi h)) #x3FFFFF) 1) (ahci-prdoff h))))

(defun prd-advance (h p n)
  "N bytes of the current region moved: PRDBC; at the region's end the next PRD, PxIS.DPS for one with I"
  (declare (type ahci h) (type u32 p n))
  (setf (ahci-prdoff h) (+ (ahci-prdoff h) n) (ahci-moved h) (+ (ahci-moved h) n))
  (when (= (prd-room h) 0)
    (when (logbitp 31 (prd-dw3 h (ahci-prdi h))) (port-event h p +is-dps+))
    (setf (ahci-prdi h) (+ (ahci-prdi h) 1) (ahci-prdoff h) 0))
  nil)

(defun prd-at (h)
  "the bus address of the current region's next byte"
  (declare (type ahci h))
  (+ (prd-dba h (ahci-prdi h)) (ahci-prdoff h)))

(defun prd-flat (h p n)
  "the flat address of the next N bytes of the current region (N no more than its room), 0 with a host bus data error
   when they are not memory"
  (declare (type ahci h) (type u32 p n))
  (let ((a (+ (prd-dba h (ahci-prdi h)) (ahci-prdoff h))))
    (declare (type u64 a))
    (if (in-mem-p h a n)
        (flat h a)
        (progn (master-abort h a) (port-event h p +is-hbds+) 0))))

(defun overflow (h p)
  "the device has more data than the PRDT: PxIS.OFS, the rest dropped ([AHCI131] 3.3.5), said once"
  (declare (type ahci h) (type u32 p))
  (when (= (ahci-over h) 0)
    (setf (ahci-over h) 1)
    (dev-refuse h +rf-overflow+ "ahci: port " (udec p) "'s device has more data than the PRDT holds ("
                (udec (ahci-moved h)) " bytes): PxIS.OFS, the rest dropped")
    (port-event h p +is-ofs+))
  nil)

(defun put8 (h p b)
  "a byte from the device to the next place of the PRDT"
  (declare (type ahci h) (type u32 p b))
  (if (= (prd-room h) 0)
      (overflow h p)
      (let ((a (prd-at h)))
        (declare (type u64 a))
        (if (high-p h a 1)
            (wmem-write 8 a b)
            (let ((ea (prd-flat h p 1)))
              (declare (type u32 ea))
              (unless (= ea 0) (mem-write 8 ea b))))
        (prd-advance h p 1)))
  nil)

(defun take8 (h p)
  "the next byte of the PRDT, for the device (0 past it)"
  (declare (type ahci h) (type u32 p))
  (if (= (prd-room h) 0)
      (progn (overflow h p) 0)
      (let* ((a (prd-at h))
             (b (if (high-p h a 1)
                    (wmem-read 8 a)
                    (let ((ea (prd-flat h p 1))) (declare (type u32 ea)) (if (= ea 0) 0 (mem-read 8 ea))))))
        (declare (type u64 a) (type u32 b))
        (prd-advance h p 1)
        b)))

(defun dma-run (h p in)
  "the device's DMA phase through the PRDT, region by region (IN 1: to memory); the rest past the table dropped"
  (declare (type ahci h) (type u32 p in))
  (let ((c (ahci-port h p)))
    (loop while (and (/= (ata-dma-dir c) +ata-dma-none+) (= (ahci-fault h) 0)) do
      (let ((room (prd-room h)))
        (declare (type u32 room))
        (if (= room 0)
            (progn (overflow h p)
                   (if (= in 1)
                       (ata-dma-in c (ahci-scratch h) 4096)
                       (progn (dotimes (i 4096) (mem-write 8 (+ (ahci-scratch h) i) 0))
                              (ata-dma-out c (ahci-scratch h) 4096))))
            (let ((a (prd-at h)) (sc (ahci-scratch h)))
              (declare (type u64 a) (type u32 sc))
              (if (high-p h a 1)
                  ;; the wide space through the scratch page: at most to the region's end, a page at a time
                  (let ((n (min room 4096 (- (ahci-hlimit h) a))))
                    (declare (type u32 n))
                    (if (= in 1)
                        (let ((k (ata-dma-in c sc n)))
                          (declare (type u32 k))
                          (dotimes (i k) (wmem-write 8 (+ a i) (mem-read 8 (+ sc i))))
                          (prd-advance h p k))
                        (progn
                          (dotimes (i n) (mem-write 8 (+ sc i) (wmem-read 8 (+ a i))))
                          (prd-advance h p (ata-dma-out c sc n)))))
                  (let* ((n (min room #x100000)) (ea (prd-flat h p n)))
                    (declare (type u32 n ea))
                    (unless (= ea 0)
                      (let ((k (if (= in 1) (ata-dma-in c ea n) (ata-dma-out c ea n))))
                        (declare (type u32 k))
                        (prd-advance h p k))))))))))
  nil)

;;; ---- running a command --------------------------------------------------------------------------

(defun load-tf (h p fis)
  "the H2D Register FIS at bus address FIS into port P's device's task file: each register's expansion byte first (the
   48-bit FIFO), Device with DEV 0"
  (declare (type ahci h) (type u32 p) (type u64 fis))
  (let ((c (ahci-port h p)) (w0 (rd32 h fis)) (w1 (rd32 h (+ fis 4))) (w2 (rd32 h (+ fis 8))) (w3 (rd32 h (+ fis 12))))
    (declare (type u32 w0 w1 w2 w3))
    (ata-write c 1 1 (ldb (byte 8 24) w2)) (ata-write c 1 1 (ldb (byte 8 24) w0))        ; Features
    (ata-write c 2 1 (ldb (byte 8 8) w3)) (ata-write c 2 1 (ldb (byte 8 0) w3))          ; Count
    (ata-write c 3 1 (ldb (byte 8 0) w2)) (ata-write c 3 1 (ldb (byte 8 0) w1))          ; LBA Low
    (ata-write c 4 1 (ldb (byte 8 8) w2)) (ata-write c 4 1 (ldb (byte 8 8) w1))          ; LBA Mid
    (ata-write c 5 1 (ldb (byte 8 16) w2)) (ata-write c 5 1 (ldb (byte 8 16) w1))        ; LBA High
    (ata-write c 6 1 (logand (ldb (byte 8 24) w1) #xEF)))                                ; Device, DEV 0
  nil)

(defun pio-block (h p acmd write cmd)
  "the DRQ block port P's device offers for its command CMD: its PIO Setup FIS, then the block moved (a PACKET
   command's packet from ACMD; data to the PRDT, or from it, as the interrupt reason's I/O bit says for a PACKET
   command and WRITE 1 for another; a word at a time until DRQ clears or the device raises INTRQ for the next
   block)"
  (declare (type ahci h) (type u32 p write cmd) (type u64 acmd))
  (let* ((c (ahci-port h p)) (i (ata-line c)) (st (ata-read c 7 1)) (err (tf h p 1))
         (reason (tf h p 2)) (packet (and (= cmd #xA0) (= (logand reason 3) 1)))
         (in (if (= cmd #xA0) (if (logbitp 1 reason) 1 0) (- 1 write)))
         (n 0))
    (declare (type u32 i st err reason in n))
    (if packet
        (progn (dotimes (k 6)
                 (ata-write c 0 2 (logior (rd8 h (+ acmd (* 2 k))) (ash (rd8 h (+ acmd (* 2 k) 1)) 8))))
               (post-pio h p st err i 0 12 (tf h p 8)))
        (progn
          (loop while (and (logbitp 3 (tf h p 8)) (= (ata-line c) 0) (= (ahci-fault h) 0)) do
            (if (= in 1)
                (let ((v (ata-read c 0 2)))
                  (declare (type u32 v))
                  (put8 h p (logand v #xFF)) (put8 h p (ash v -8)))
                (let ((lo (take8 h p)))
                  (declare (type u32 lo))
                  (ata-write c 0 2 (logior lo (ash (take8 h p) 8)))))
            (setq n (+ n 2)))
          (post-pio h p st err i in n (tf h p 8)))))
  nil)

(defun run-fis (h p fis write)
  "the command in the H2D Register FIS at bus address FIS run on port P's device to its end -> 1, or 0 when it ends
   with an error (ERR) or a fault"
  (declare (type ahci h) (type u32 p write) (type u64 fis))
  (let ((c (ahci-port h p)) (going 1) (cmd (ldb (byte 8 16) (rd32 h fis))))
    (declare (type u32 going cmd))
    (load-tf h p fis)
    (say 3 "ahci: port " (udec p) " command " (hex cmd 2) " packet " (hex (rd32 h (+ fis #x40)) 8) " "
         (hex (rd32 h (+ fis #x44)) 8) " " (hex (rd32 h (+ fis #x48)) 8) " write " (udec write) " FIS " (hex (rd32 h fis) 8) " " (hex (rd32 h (+ fis 4)) 8) " " (hex (rd32 h (+ fis 8)) 8)
         " " (hex (rd32 h (+ fis 12)) 8))
    (ata-write c 7 1 cmd)
    (loop while (and (= going 1) (= (ahci-fault h) 0)) do
      (let ((st (tf h p 8)))
        (declare (type u32 st))
        (cond ((logbitp 3 st)
               (let ((dir (ata-dma-dir c)))
                 (declare (type u32 dir))
                 (if (/= dir +ata-dma-none+)
                     (dma-run h p (if (= dir +ata-dma-in+) 1 0))
                     (pio-block h p (+ fis #x40) write cmd))))
              ((= (ata-line c) 1)                                    ; the end, with an interrupt
               (let ((s (ata-read c 7 1)))
                 (declare (type u32 s))
                 (post-d2h h p s (tf h p 1) 1))
               (setq going 0))
              ;; a PIO data-in end: the device sends no FIS, but QEMU's HBA posts a D2H Register FIS with
              ;; its I bit after each command (ahci_cmd_done); Visopsys 0.92 waits for its DHRS
              (t (post-d2h h p (tf h p 8) (tf h p 1) 1) (setq going 0)))))
    (say 3 "ahci: port " (udec p) " end: TFD " (hex (preg h p +ptfd+) 4) " IS " (hex (preg h p +pis+) 8) " fault "
         (udec (ahci-fault h)))
    (if (or (= (ahci-fault h) 1) (logbitp 0 (preg h p +ptfd+))) 0 1)))

(defun run-control (h p fis)
  "a Device Control FIS (C clear): its Control byte to the device ([AHCI131] 10.4.1); SRST cleared after set brings the
   device's D2H Register FIS with its signature"
  (declare (type ahci h) (type u32 p) (type u64 fis))
  (let* ((c (ahci-port h p)) (ctl (logand (ldb (byte 8 24) (rd32 h (+ fis 12))) #x84)))
    (declare (type u32 ctl))
    (ata-write c 8 1 ctl)
    (if (logbitp 2 ctl)
        (progn (setf (ahci-srst h) (logior (ahci-srst h) (ash 1 p)))
               (set-tfd h p +st-bsy+ 0))
        (when (logbitp p (ahci-srst h))
          (setf (ahci-srst h) (logand (ahci-srst h) (wrap 32 (lognot (ash 1 p)))))
          (signature h p)))
    1))

(defun run-slot (h p slot)
  "command slot SLOT of port P: its header, its FIS, its data -> 1 done, 0 an error ([AHCI131] 5.3.2.10-5.3.12)"
  (declare (type ahci h) (type u32 p slot))
  (let* ((hdr (+ (addr64 h p +pclb+) (* 32 slot))) (dw0 (rd32 h hdr))
         (ctba (logior (logand (rd32 h (+ hdr 8)) #xFFFFFF80) (ash (rd32 h (+ hdr 12)) 32)))
         (fis-w0 (rd32 h ctba)) (ok 1))
    (declare (type u64 hdr ctba) (type u32 dw0 fis-w0 ok))
    (setf (ahci-ctba h) ctba (ahci-prdtl h) (ash dw0 -16) (ahci-prdi h) 0 (ahci-prdoff h) 0 (ahci-moved h) 0
          (ahci-over h) 0 (ahci-commands h) (+ (ahci-commands h) 1))
    (when (/= (ldb (byte 4 12) dw0) 0)
      (dev-refuse h +rf-pmp+ "ahci: a command header with a port multiplier port (" (udec (ldb (byte 4 12) dw0))
                  "): no port multiplier is described, the FIS goes to the port's device"))
    (cond ((= (ahci-fault h) 1) (setq ok 0))
          ((/= (logand fis-w0 #xFF) #x27)
           (dev-refuse h +rf-fis+ "ahci: a command FIS of type " (hex (logand fis-w0 #xFF) 2)
                       "h, not an H2D Register FIS (27h): the command ends with a task file error")
           (set-tfd h p (logior #x40 +st-err+) 4)
           (port-event h p +is-tfes+)
           (setq ok 0))
          ((logbitp 15 fis-w0) (setq ok (run-fis h p ctba (ldb (byte 1 6) dw0))))
          (t (setq ok (run-control h p ctba))
             (when (logbitp 10 dw0)                                  ; C: clear BSY upon R_OK
               (set-tfd h p (logand (preg h p +ptfd+) (wrap 32 (lognot (logior +st-bsy+ +st-drq+)))) (ash (preg h p +ptfd+) -8)))))
    (wr32 h (+ hdr 4) (ahci-moved h))
    (when (= (ahci-fault h) 1)
      (port-event h p +is-hbfs+)
      (setf (ahci-fault h) 0)
      (setq ok 0))
    ok))

(defun port-run (h p)
  "port P's command list: each slot set in PxCI from CCS on, while ST is set and no error stopped the port"
  (declare (type ahci h) (type u32 p))
  (loop while (and (logbitp 0 (preg h p +pcmd+)) (not (logbitp p (ahci-stopped h))) (/= (preg h p +pci+) 0)
                   (present-p h p) (pci-cfg-master-p (ahci-cfg h))) do
    (let ((slot (ldb (byte 5 8) (preg h p +pcmd+))))
      (declare (type u32 slot))
      (loop until (logbitp slot (preg h p +pci+)) do (setq slot (logand (+ slot 1) 31)))
      (setf (preg h p +pcmd+) (logior (logand (preg h p +pcmd+) (wrap 32 (lognot #x1F00))) (ash slot 8)))
      (if (= (run-slot h p slot) 1)
          (setf (preg h p +pci+) (logand (preg h p +pci+) (wrap 32 (lognot (ash 1 slot)))))
          (setf (ahci-stopped h) (logior (ahci-stopped h) (ash 1 p))))))
  nil)

;;; ---- resets -------------------------------------------------------------------------------------

(defun signature (h p)
  "port P's device's D2H Register FIS after a reset: its signature into PxSIG and PxTFD, posted with FRE, no I bit"
  (declare (type ahci h) (type u32 p))
  (setf (preg h p +psig+) (logior (tf h p 2) (ash (tf h p 3) 8) (ash (tf h p 4) 16) (ash (tf h p 5) 24)))
  (post-d2h h p (tf h p 8) (tf h p 1) 0)
  nil)

(defun comreset (h p)
  "the end of a COMRESET on port P ([AHCI131] 10.4.2): the device's hardware reset, its signature FIS, the link up
   (PxSSTS 113h), PxSERR.DIAG.N and .X; no device: PxSSTS 0, PxSIG FFFFFFFFh, PxTFD 7Fh"
  (declare (type ahci h) (type u32 p))
  (setf (ahci-offline h) (logand (ahci-offline h) (wrap 32 (lognot (ash 1 p)))))
  (if (= (ata-kind (ahci-port h p) 0) +ata-none+)
      (setf (preg h p +pssts+) 0 (preg h p +psig+) #xFFFFFFFF (preg h p +ptfd+) #x7F)
      (progn (ata-reset (ahci-port h p))
             (setf (ahci-srst h) (logand (ahci-srst h) (wrap 32 (lognot (ash 1 p)))))
             (setf (preg h p +pssts+) #x113
                   (preg h p +pserr+) (logior (preg h p +pserr+) +serr-n+ +serr-x+))
             (serr-to-is h p)
             (signature h p)))
  nil)

(defun serr-to-is (h p)
  "PxIS.PCS and PRCS: PxSERR.DIAG.X and .N ([AHCI131] 3.3.5)"
  (declare (type ahci h) (type u32 p))
  (let ((e (preg h p +pserr+)) (is (logand (preg h p +pis+) (wrap 32 (lognot (logior +is-pcs+ +is-prcs+))))))
    (declare (type u32 e is))
    (setf (preg h p +pis+) (logior is (if (logbitp 26 e) +is-pcs+ 0) (if (logbitp 16 e) +is-prcs+ 0))))
  (irq-update h))

(defun port-reset (h p)
  "port P's registers at reset but PxCLB, PxCLBU, PxFB, PxFBU ([AHCI131] 10.4.3), then a COMRESET"
  (declare (type ahci h) (type u32 p))
  (setf (preg h p +pis+) 0 (preg h p +pie+) 0 (preg h p +psctl+) 0 (preg h p +pserr+) 0 (preg h p +psact+) 0
        (preg h p +pci+) 0 (preg h p +psntf+) 0)
  (setf (preg h p +pcmd+) +cmd-fixed+ (ahci-stopped h) (logand (ahci-stopped h) (wrap 32 (lognot (ash 1 p)))))
  (comreset h p))

(defun hba-reset (h)
  "GHC.HR ([AHCI131] 10.4.3): GHC.IE, IS, the ports at reset, a COMRESET on each"
  (declare (type ahci h))
  (setf (dev-reg h 4) #x80000000 (dev-reg h 8) 0)
  (dotimes (p +ahci-ports+) (port-reset h p))
  (irq-update h))

(defun ahci-reset (h)
  "the HBA at power-on: its configuration space (pci.lisp), its registers, every port's device reset"
  (declare (type ahci h))
  (when (= (ahci-scratch h) 0) (setf (ahci-scratch h) (stage-alloc 4096)))
  (dev-reset h)
  (cfg-reset h)
  (setf (dev-reg h 0) +cap+ (dev-reg h #xC) (- (ash 1 +ahci-ports+) 1) (dev-reg h #x10) +vs+)
  (dotimes (p +ahci-ports+)
    (setf (preg h p +pclb+) 0 (preg h p +pclbu+) 0 (preg h p +pfb+) 0 (preg h p +pfbu+) 0))
  (setf (ahci-offline h) 0 (ahci-fault h) 0)
  (hba-reset h))

;;; ---- the devices --------------------------------------------------------------------------------

(defun ahci-set-drive (h p path len)
  "an ATAPI DVD-ROM drive on port P, its disc the ISO named by the LEN bytes at flat PATH -> 1, 0 when it cannot be
   opened (no disc then)"
  (declare (type ahci h) (type u32 p path len))
  (ata-set-drive (ahci-port h p) 0 path len))

(defun ahci-set-disk (h p path len)
  "an ATA disk on port P over the image named by the LEN bytes at flat PATH -> 1, 0 when it cannot be opened"
  (declare (type ahci h) (type u32 p path len))
  (ata-set-disk (ahci-port h p) 0 path len))

(defun ahci-set-overlay (h p base)
  "the disk's write overlay on port P at BASE in the wide space (src/dev/storage/ata)"
  (declare (type ahci h) (type u32 p) (type u64 base))
  (ata-set-overlay (ahci-port h p) 0 base))

(defun ahci-store (h p k path len rw)
  "where the writes of the disk on port P go, after AHCI-SET-OVERLAY (ATA-STORE)"
  (declare (type ahci h) (type u32 p k path len rw))
  (ata-store (ahci-port h p) 0 k path len rw))

;;; ---- what a write does ---------------------------------------------------------------------------

(defun cmd-written (h p old v)
  "PxCMD written, V stored over OLD: what ST and CLO do ([AHCI131] 3.3.7)"
  (declare (type ahci h) (type u32 p old v))
  (when (and (logbitp 0 old) (not (logbitp 0 v)))                     ; ST 1 to 0: PxCI, PxSACT, CCS cleared
    (setf (preg h p +pci+) 0 (preg h p +psact+) 0 (ahci-stopped h) (logand (ahci-stopped h) (wrap 32 (lognot (ash 1 p)))))
    (setf (preg h p +pcmd+) (logand (preg h p +pcmd+) (wrap 32 (lognot #x1F00)))))
  (when (logbitp 3 v)                                                 ; CLO: BSY and DRQ cleared
    (set-tfd h p (logand (preg h p +ptfd+) (wrap 32 (lognot (logior +st-bsy+ +st-drq+)))) (ash (preg h p +ptfd+) -8)))
  (when (and (logbitp 0 v) (not (logbitp 0 old))) (port-run h p))
  nil)

(defun sctl-written (h p old v)
  "PxSCTL written: DET 1 starts a COMRESET (PxTFD.STS 7Fh, no link), 0 from 1 ends it, 4 takes the port offline"
  (declare (type ahci h) (type u32 p old v))
  (let ((was (logand old 15)) (det (logand v 15)))
    (declare (type u32 was det))
    (cond ((= det 1) (setf (ahci-offline h) (logior (ahci-offline h) (ash 1 p))
                           (preg h p +pssts+) 0 (preg h p +ptfd+) #x7F))
          ((= det 4) (setf (ahci-offline h) (logior (ahci-offline h) (ash 1 p)) (preg h p +pssts+) 4))
          ((and (= det 0) (/= was 0)) (comreset h p))))
  nil)

;;; ---- the registers ------------------------------------------------------------------------------

;; the ABAR (3.1), its words kept in the HBA's register file; 0x100 + 0x80 x P is port P's set (3.3)
(defdevice abar :size #x1000 :lanes t :state (ahci h :declared t))
(defdevreg abar cap 0 :access :ro :place (dev-reg h 0))
(defdevreg abar ghc 4 :access :ro :place (dev-reg h 4)        ; IE kept, AE reads 1 (SAM), HR reads 0 at once
  :write ((setf (dev-reg h 4) (logior #x80000000 (logand v 2)))
          (if (logbitp 0 written) (hba-reset h) (irq-update h))))
(defdevreg abar is 8 :place (dev-reg h 8) :fields ((ips 0 32 :w1c)) :write ((irq-update h)))
(defdevreg abar pi #xC :access :ro :place (dev-reg h #xC))
(defdevreg abar vs #x10 :access :ro :place (dev-reg h #x10))
;; CCC_CTL, CCC_PORTS, EM_LOC, EM_CTL, CAP2, BOHC: none of their features
(defdevreg abar unused (#x14 :count 6) :access :ro :place (dev-reg h (+ #x14 (* 4 i))))

(defdevreg abar pclb (#x100 :count 6 :stride #x80) :place (preg h i +pclb+) :keep #xFFFFFC00)
(defdevreg abar pclbu (#x104 :count 6 :stride #x80) :place (preg h i +pclbu+))
(defdevreg abar pfb (#x108 :count 6 :stride #x80) :place (preg h i +pfb+) :keep #xFFFFFF00)
(defdevreg abar pfbu (#x10C :count 6 :stride #x80) :place (preg h i +pfbu+))
(defdevreg abar pis (#x110 :count 6 :stride #x80) :place (preg h i +pis+)
  :fields ((dhrs 0 1 :w1c) (pss 1 1 :w1c) (dss 2 1 :w1c) (sdbs 3 1 :w1c) (ufs 4 1 :ro) (dps 5 1 :w1c) (pcs 6 1 :ro)
           (dmps 7 1 :w1c) (b8 8 14 :ro) (prcs 22 1 :ro) (ipms 23 1 :w1c) (ofs 24 1 :w1c) (b25 25 1 :ro) (infs 26 1 :w1c)
           (ifs 27 1 :w1c) (hbds 28 1 :w1c) (hbfs 29 1 :w1c) (tfes 30 1 :w1c) (cpds 31 1 :w1c))
  :write ((irq-update h)))
(defdevreg abar pie (#x114 :count 6 :stride #x80) :place (preg h i +pie+) :keep #xFDC000FF :write ((irq-update h)))
(defdevreg abar pcmd (#x118 :count 6 :stride #x80) :place (preg h i +pcmd+)
  ;; CR follows ST and the port not stopped, FR follows FRE
  :fields ((st 0) (b1 1 3 :ro) (fre 4) (b5 5 19 :ro) (icc 24 8))
  :read (let ((v (preg h i +pcmd+)))
          (declare (type u32 v))
          (logior (logand v (wrap 32 (lognot (logior +cmd-cr+ +cmd-fr+))))
                  (if (and (logbitp 0 v) (not (logbitp i (ahci-stopped h)))) +cmd-cr+ 0)
                  (if (logbitp 4 v) +cmd-fr+ 0)))
  :write ((cmd-written h i old v)))
(defdevreg abar p1c (#x11C :count 6 :stride #x80) :access :ro :place (preg h i #x1C))   ; reserved
(defdevreg abar ptfd (#x120 :count 6 :stride #x80) :access :ro :place (preg h i +ptfd+))
(defdevreg abar psig (#x124 :count 6 :stride #x80) :access :ro :place (preg h i +psig+))
(defdevreg abar pssts (#x128 :count 6 :stride #x80) :access :ro :place (preg h i +pssts+))
(defdevreg abar psctl (#x12C :count 6 :stride #x80) :place (preg h i +psctl+) :keep #xFFF :write ((sctl-written h i old v)))
(defdevreg abar pserr (#x130 :count 6 :stride #x80) :place (preg h i +pserr+) :fields ((diag-err 0 32 :w1c))
  :write ((serr-to-is h i)))
(defdevreg abar psact (#x134 :count 6 :stride #x80) :place (preg h i +psact+) :fields ((ds 0 32 :w1s)))
(defdevreg abar pci (#x138 :count 6 :stride #x80) :access :ro :place (preg h i +pci+)   ; stored only while ST is set
  :write ((when (logbitp 0 (preg h i +pcmd+))
            (setf (preg h i +pci+) (logior old written))
            (port-run h i))))
(defdevreg abar psntf (#x13C :count 6 :stride #x80) :place (preg h i +psntf+) :fields ((pmn 0 32 :w1c)))
(define-device-access abar)

(defun ahci-read (h off)
  "the ABAR word at byte offset OFF"
  (declare (type ahci h) (type u32 off))
  (cond ((not (bar-on-p h)) #xFFFFFFFF)
        ((< off #x1000) (abar-read h off))
        (t 0)))

(defun ahci-write (h off v mask)
  "the ABAR word at byte offset OFF written V in the byte lanes MASK"
  (declare (type ahci h) (type u32 off v mask))
  (cond ((not (bar-on-p h))
         (dev-refuse h +rf-bar-off+ "ahci: a write of the ABAR with memory space off or the function in D3hot is"
                     " dropped"))
        ((< off #x1000) (abar-write h off v mask)))
  nil)
