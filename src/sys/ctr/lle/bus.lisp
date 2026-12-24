;;;; bus.lisp - Nintendo 3DS ARM9/ARM11 physical address decode and isa.a32 bus callbacks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ctr.lle)

(defun bus-nobody ()
  "an access that nothing answers"
  (setq *lle-unmapped* (+ *lle-unmapped* 1))
  0)

;;; ---- what both processors reach alike: devices, the video memory, the AXI WRAM and the FCRAM ---------------------------

;; a peek is the ARM11's table walk: no device answers it
(defbusmap both-bus (:bits 32 :sizes (8 16 32) :order :le :aligned :own :peek (8 16 32)
                     :default (:read (bus-nobody) :write (bus-nobody) :peek 0))
  (sha-0    #x10101000 #x100 :read (sha-read 0 a bytes) :write (sha-write 0 a v bytes))
  (dsp      #x10103000 #x1000 :map dsp-window)
  (dsp-203  #x10203000 #x1000 :map dsp-window)
  (hid      #x10146000 4 :read (hid-read off) :write :ignored)
  (gpio     #x10147000 #x40 :read (gpio-read off) :write (gpio-write off v))
  (mic      #x10162000 #x10 :read (mic-read off) :write (mic-write off v))
  (mic-145  #x10145000 #x10 :read (mic-read off) :write (mic-write off v))
  (ctrcard  #x10164000 #x40 :read (ctrcard-read off) :write (ctrcard-write off v))
  (nspi-0   #x10160000 #x20 :count 2 :stride #x800 :read (nspi-read 0 off) :write (nspi-write 0 off v))
  (nspi-1   #x10142000 #x20 :count 2 :stride #x800 :read (nspi-read 1 off) :write (nspi-write 1 off v))
  (nspi-2   #x10143000 #x20 :count 2 :stride #x800 :read (nspi-read 2 off) :write (nspi-write 2 off v))
  (i2c-0    #x10161000 #x10 :read (i2c-mmio-read 0 off) :write (i2c-mmio-write 0 off v))
  (i2c-1    #x10144000 #x10 :read (i2c-mmio-read 1 off) :write (i2c-mmio-write 1 off v))
  (i2c-2    #x10148000 #x10 :read (i2c-mmio-read 2 off) :write (i2c-mmio-write 2 off v))
  (y2r      #x10102000 #x100 :read (y2r-read off bytes) :write (y2r-write off bytes v))
  (y2r-111  #x10111000 #x100 :read (y2r-read off bytes) :write (y2r-write off bytes v))
  (cdma-0   #x10200000 #x1000 :read (cdma-read 0 off) :write (cdma-write 0 off v))
  (cdma-1   #x10206000 #x1000 :read (cdma-read 1 off) :write (cdma-write 1 off v))
  (lcd      #x10202000 #x1000 :read (lcd-read off) :write (lcd-write off v))
  (gpu      #x10400000 #x2000 :read (pdc-read off) :write (pdc-write off v))
  ;; I/O without a device gives 0, and is not counted as unmapped
  (io       #x10000000 #x8000000 :read 0 :write :ignored)
  (vram     #x18000000 #x600000 :ram +vram-base+)
  (axi-wram #x1FF80000 #x80000 :ram +axi-wram+)
  (fcram    #x20000000 #x8000000 :ram #x20000000)
  (fcram-new #x28000000 #x8000000 :ram #x28000000 :when (logbitp 2 *cfg11-socinfo*)))

;;; ---- the ARM9's bus: its devices, its TCMs where CP15 puts them, its own memory, then what the two share ----------

(defmacro cp15-9 (reg) `(aref (arm-cp15 *arm9*) ,reg))
(defmacro wram-9 (reg) "is a shared WRAM block's REG on, and the ARM9 its master?" `(= (logand ,reg #x83) #x80))
(defmacro wram-11 (reg) `(= (logand ,reg #x83) #x81))
(defmacro wram-bank (reg) `(ash (ldb (byte 3 2) ,reg) 15))

(defbusmap arm9-bus (:bits 32 :sizes (8 16 32) :order :le :aligned :own :default (:read (bus-nobody) :write (bus-nobody)))
  (cfg      #x10000000 #x1000 :map cfg9-window)
  (cfg-10   #x10010000 #x2000 :map cfg9-window)
  (cfg-140  #x10140000 #x2000 :map cfg9-window)
  (irq      #x10001000 #x1000 :map irq9-window)
  (timers   #x10003000 #x1000 :map irq9-window)
  (pxi      #x10008000 #x10 :read (pxi-read 1 a bytes) :write (pxi-write 1 a v bytes))
  (sha-1    #x1000A000 #x100 :read (sha-read 1 a bytes) :write (sha-write 1 a v bytes))
  (aes      #x10009000 #x200 :read (aes-read a bytes) :write (aes-write a v bytes))
  (rsa      #x1000B000 #x1000 :read (rsa-read a bytes) :write (rsa-write a v bytes))
  (ntrcard  #x10004000 #x20 :read (ntrcard-read off) :write (ntrcard-write off v))
  (tmio-0   #x10006000 #x200 :read (tmio-read 0 off bytes) :write (tmio-write 0 off v bytes))
  (tmio-1   #x10007000 #x200 :read (tmio-read 1 off bytes) :write (tmio-write 1 off v bytes))
  (ndma-all #x10002000 4 :read (ndma-all-read off) :write (ndma-all-write off v))
  (ndma     #x10002000 #x200 :read (ndma-read off) :write (ndma-write off v))
  (xdma     #x1000C000 #x1000 :read (cdma-read 2 off) :write (cdma-write 2 off v))
  ;; the OTP's reads come after the TCMs
  (io-low   #x10000000 #x12000 :map both-bus)
  (io-otp   #x10012000 #x100 :write :ignored)
  (io       #x10012100 #x7FEDF00 :map both-bus)
  ;; the DTCM lies over the ITCM, and neither goes round the top of the address space
  (dtcm     0 #x100000000 :ram +arm9-dtcm+ :mirror #x4000
            :window ((arm-tcm-base (cp15-9 +cp15-dtcm+))
                     (min (wrap 32 (arm-tcm-size (cp15-9 +cp15-dtcm+))) (- #x100000000 (arm-tcm-base (cp15-9 +cp15-dtcm+)))))
            :when (and (logbitp 16 (cp15-9 +cp15-control+)) (>= (ldb (byte 5 1) (cp15-9 +cp15-dtcm+)) 3)))
  (itcm     0 #x100000000 :ram +arm9-itcm+ :mirror #x8000
            :window (0 (wrap 32 (arm-tcm-size (cp15-9 +cp15-itcm+))))
            :when (and (logbitp 18 (cp15-9 +cp15-control+)) (>= (ldb (byte 5 1) (cp15-9 +cp15-itcm+)) 3)))
  (wram     #x08000000 #x100000 :ram +arm9-wram+)
  (wram-new #x08100000 #x80000 :ram (+ +arm9-wram+ #x100000)
            :when (and (logbitp 2 *cfg11-socinfo*) (logbitp 0 *cfg9-extmemcnt9*)))
  (otp      #x10012000 #x100 :rom +otp+ :when (not (logbitp 1 *cfg9-sysprot9*)))
  (boot9    #xFFFF0000 #x8000 :rom +boot9+)
  (boot9-hi #xFFFF8000 #x8000 :rom (+ +boot9+ #x8000) :when (not (logbitp 0 *cfg9-sysprot9*)))
  ;; the shared WRAM: 2 x 8 blocks of 32 KiB, each shows the bank of the DSP's memory that its register says
  (wram-code #x1FF00000 #x8000 :count 8 :ram +dsp-code+ :from (wram-bank (aref *cfg11-wram-code* i))
             :when (wram-9 (aref *cfg11-wram-code* i)))
  (wram-data #x1FF40000 #x8000 :count 8 :ram +dsp-data+ :from (wram-bank (aref *cfg11-wram-data* i))
             :when (wram-9 (aref *cfg11-wram-data* i)))
  (memory   #x18000000 #x18000000 :map both-bus))

;;; ---- the ARM11's bus, by physical address --------------------------------------------------------------------------

;; a peek is the table walk's: no device answers it, and it sees the boot ROM under the overlay
(defbusmap arm11-bus (:bits 32 :sizes (8 16 32) :order :le :aligned :own :peek (8 16 32)
                      :default (:read (bus-nobody) :write (bus-nobody) :peek 0))
  (mpcore   #x17E00000 #x2000 :read (mpcore-read a bytes) :write (mpcore-write a v bytes))
  (l2c      #x17E10000 #x1000 :read (l2c-read a bytes) :write (l2c-write a v bytes))
  (cfg      #x10000000 #x1000 :map cfg11-window)
  (cfg-10   #x10010000 #x2000 :map cfg11-window)
  (cfg-140  #x10140000 #x2000 :map cfg11-window)
  (pxi      #x10163000 #x10 :read (pxi-read 0 a bytes) :write (pxi-write 0 a v bytes))
  (io       #x10000000 #x8000000 :map both-bus)
  ;; the word that starts cores 2 and 3 lies over the boot ROM's first
  (overlay  #xFFFF0000 4 :value *cfg11-br-ovl-val* :access :ro :width 32 :part t :peek (mem-read 32 +boot11+ :le)
            :when (and (logbitp 2 *cfg11-socinfo*) (logbitp 0 *cfg11-br-ovl-cnt*)))
  (boot11   #xFFFF0000 #x8000 :rom +boot11+)
  (boot11-hi #xFFFF8000 #x8000 :rom (+ +boot11+ #x8000) :when (not (logbitp 0 *cfg9-sysprot11*)))
  (wram-code #x1FF00000 #x8000 :count 8 :ram +dsp-code+ :from (wram-bank (aref *cfg11-wram-code* i))
             :when (wram-11 (aref *cfg11-wram-code* i)))
  (wram-data #x1FF40000 #x8000 :count 8 :ram +dsp-data+ :from (wram-bank (aref *cfg11-wram-data* i))
             :when (wram-11 (aref *cfg11-wram-data* i)))
  (vram-flat #x1F000000 #x600000 :ram #x1F000000)
  (memory   #x18000000 #x18000000 :map both-bus))

(defun lle-va->pa11 (va)
  "Translate ARM11 virtual address VA using VMSA short-descriptor tables; -> PA or -1."
  (declare (type u32 va))
  (let* ((cpu (if (= *bus-master* 1) *arm11-1* *arm11-0*))
         (sctlr (aref (arm-cp15 cpu) +cp15-control+)))
    (declare (type arm cpu) (type u32 sctlr))
    (if (not (logbitp 0 sctlr))
        va
        (let* ((ttbcr (aref (arm-cp15 cpu) +cp15-ttbcr+))
               (n (logand ttbcr 7))
               (use-ttbr0 (or (= n 0) (= (ash va (- n 32)) 0)))
               (ttbr (if use-ttbr0
                         (logand (aref (arm-cp15 cpu) +cp15-ttbr0+)
                                 (wrap 32 (lognot (- (ash 1 (- 14 n)) 1))))
                         (logand (aref (arm-cp15 cpu) +cp15-ttbr1+) #xFFFFC000)))
               (l1 (arm11-bus-peek32 (logior ttbr (ash (ldb (byte 12 20) va) 2))))
               (l1-type (logand l1 3)))
          (declare (type u32 ttbcr n ttbr l1 l1-type))
          (cond
            ((= l1-type 2)
             (logior (logand l1 #xFFF00000) (logand va #x000FFFFF)))
            ((= l1-type 1)
             (let* ((l2 (arm11-bus-peek32 (logior (logand l1 #xFFFFFC00) (ash (ldb (byte 8 12) va) 2))))
                    (l2-type (logand l2 3)))
               (declare (type u32 l2 l2-type))
               (cond
                 ((= l2-type 1)
                  (logior (logand l2 #xFFFF0000) (logand va #x0000FFFF)))
                 ((>= l2-type 2)
                  (logior (logand l2 #xFFFFF000) (logand va #x00000FFF)))
                 (t -1))))
            (t -1))))))

;;; ---- either processor's access: the ARM9 by physical address, the ARM11 through its tables --------------------------

(defmacro on-bus (arm9 arm11)
  "the access ARM9, or ARM11 at the physical address PA, which nothing answers where the tables map no page"
  `(if (= arm9-p 1)
       ,arm9
       (let ((pa (lle-va->pa11 addr)))
         (declare (type s64 pa))
         (if (< pa 0)
             (bus-nobody)
             (let ((pa (wrap 32 pa))) (declare (type u32 pa)) ,arm11)))))

(defun lle-read8 (arm9-p addr)
  (declare (type u8 arm9-p) (type u32 addr))
  (on-bus (arm9-bus-read8 addr) (arm11-bus-read8 pa)))

(defun lle-read16 (arm9-p addr)
  (declare (type u8 arm9-p) (type u32 addr))
  (on-bus (arm9-bus-read16 addr) (arm11-bus-read16 pa)))

(defun lle-read32 (arm9-p addr)
  (declare (type u8 arm9-p) (type u32 addr))
  (on-bus (arm9-bus-read32 addr) (arm11-bus-read32 pa)))

(defun lle-write8 (arm9-p addr val)
  (declare (type u8 arm9-p val) (type u32 addr))
  (on-bus (arm9-bus-write8 addr val) (arm11-bus-write8 pa val))
  nil)

(defun lle-write16 (arm9-p addr val)
  (declare (type u8 arm9-p) (type u16 val) (type u32 addr))
  (on-bus (arm9-bus-write16 addr val) (arm11-bus-write16 pa val))
  nil)

(defun lle-write32 (arm9-p addr val)
  (declare (type u8 arm9-p) (type u32 addr val))
  (on-bus (arm9-bus-write32 addr val) (arm11-bus-write32 pa val))
  nil)

;;; ---- isa.a32 Bus Callbacks (XSPE_A32_BUS) ----------------------------------------------

(defun arm-bus-read8 (addr)
  (declare (type u32 addr))
  (lle-read8 (if (= *bus-master* 2) 1 0) addr))

(defun arm-bus-read16 (addr)
  (declare (type u32 addr))
  (lle-read16 (if (= *bus-master* 2) 1 0) addr))

(defun arm-bus-read32 (addr)
  (declare (type u32 addr))
  (lle-read32 (if (= *bus-master* 2) 1 0) addr))

(defun arm-bus-read64 (addr)
  (declare (type u32 addr))
  (let* ((m (if (= *bus-master* 2) 1 0))
         (lo (lle-read32 m addr))
         (hi (lle-read32 m (wrap 32 (+ addr 4)))))
    (declare (type u8 m) (type u32 lo hi))
    (logior lo (ash hi 32))))

(defun arm-bus-write8 (addr val)
  (declare (type u32 addr) (type u8 val))
  (lle-write8 (if (= *bus-master* 2) 1 0) addr val)
  nil)

(defun arm-bus-write16 (addr val)
  (declare (type u32 addr) (type u16 val))
  (lle-write16 (if (= *bus-master* 2) 1 0) addr val)
  nil)

(defun arm-bus-write32 (addr val)
  (declare (type u32 addr val))
  (lle-write32 (if (= *bus-master* 2) 1 0) addr val)
  nil)

(defun arm-bus-write64 (addr val)
  (declare (type u32 addr) (type u64 val))
  (let ((m (if (= *bus-master* 2) 1 0)))
    (declare (type u8 m))
    (lle-write32 m addr (logand val #xFFFFFFFF))
    (lle-write32 m (wrap 32 (+ addr 4)) (logand (ash val -32) #xFFFFFFFF)))
  nil)

(defun arm-cp15-written (c key v)
  (declare (type arm c) (type u32 key v) (ignore c key v))
  nil)
