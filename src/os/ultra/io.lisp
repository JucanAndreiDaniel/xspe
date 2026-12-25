;;;; io.lisp - libultra PI/EPi, VI, AI, SI/Controller/EEPROM/Controller Pak PFS/Rumble, and SP/DP HLE.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Clean-room implementation of N64 libultra peripheral and RCP managers
;;;; ([ULTRALIB] src/io/*.c, src/io/*.s; [ZELDARET-OOT]; [N64BREW]).
;;;; All hardware registers are accessed through the board-independent
;;;; ULTRA-HW-IO-READ32 / ULTRA-HW-IO-WRITE32 and ULTRA-HW-* hooks so this
;;;; layer drives real RCP device models when wired to src/sys/n64 and stays
;;;; self-contained in standalone CPU+OS tests.

(in-package :os.ultra)

;;; ---- IO manager state ----------------------------------------------------------------------------

(declaim (type u32 *os-pi-cmdq* *os-vi-mode-va* *os-vi-event-mq* *os-vi-event-msg*
               *os-vi-retrace-count* *os-vi-cur-fb* *os-vi-next-fb* *os-vi-features*
               *os-vi-xscale* *os-vi-yscale*)
         (type u8 *os-vi-black* *os-vi-fade* *os-vi-repeat-line* *os-cont-max*
               *os-pi-mgr-on* *os-vi-mgr-on*)
         (type u16 *os-vi-fade-factor*))
(defparameter *os-pi-mgr-on* 0)
(defparameter *os-pi-cmdq* 0)
(defparameter *os-vi-mgr-on* 0)
(defparameter *os-vi-mode-va* 0)
(defparameter *os-vi-event-mq* 0)
(defparameter *os-vi-event-msg* 0)
(defparameter *os-vi-retrace-count* 1)
(defparameter *os-vi-cur-fb* 0)
(defparameter *os-vi-next-fb* 0)
(defparameter *os-vi-features* 0)
(defparameter *os-vi-xscale* #x3F800000 "1.0f in IEEE 754 binary32")
(defparameter *os-vi-yscale* #x3F800000 "1.0f in IEEE 754 binary32")
(defparameter *os-vi-black* 0)
(defparameter *os-vi-fade* 0)
(defparameter *os-vi-fade-factor* 0)
(defparameter *os-vi-repeat-line* 0)
(defparameter *os-cont-max* +maxcontrollers+)

;; Low-RDRAM reserved scratch for osCartRomInit / osDriveRomInit static handles
;; (clear of osTvType..osAppNMIBuffer at 0x300..0x35B and 6105 osMemSize at 0x3F0).
(defconstant +os-cart-handle-va+ #x80000360)
(defconstant +os-drive-handle-va+ #x80000378)

(defun ultra-io-reset ()
  "Reset PI/VI/SI manager HLE state."
  (setq *os-pi-mgr-on* 0 *os-pi-cmdq* 0 *os-vi-mgr-on* 0 *os-vi-mode-va* 0
        *os-vi-event-mq* 0 *os-vi-event-msg* 0 *os-vi-retrace-count* 1
        *os-vi-cur-fb* 0 *os-vi-next-fb* 0 *os-vi-features* 0
        *os-vi-xscale* #x3F800000 *os-vi-yscale* #x3F800000
        *os-vi-black* 0 *os-vi-fade* 0 *os-vi-fade-factor* 0
        *os-vi-repeat-line* 0 *os-cont-max* +maxcontrollers+)
  nil)

;;; ---- PI / EPi (Cartridge ROM / SRAM / Flash DMA & I/O) -------------------------------------------

(defun ultra-pi-apply-handle (cpu h-va)
  "Program PI domain 1/2 timing registers from OSPiHandle at H-VA when valid."
  (declare (type mips cpu) (type u32 h-va))
  (when (/= h-va 0)
    (let ((hpa (ultra-vtop-ram cpu h-va #x14)))
      (declare (type u32 hpa))
      (when (/= hpa #xFFFFFFFF)
        (let ((dom (ospihandle-domain hpa)))
          (declare (type u8 dom))
          (if (= dom +pi-domain1+)
              (progn
                (ultra-hw-io-write32 +pa-pi-dom1-lat+ (ospihandle-latency hpa))
                (ultra-hw-io-write32 +pa-pi-dom1-pwd+ (ospihandle-pulse hpa))
                (ultra-hw-io-write32 +pa-pi-dom1-pgs+ (ospihandle-pagesize hpa))
                (ultra-hw-io-write32 +pa-pi-dom1-rls+ (ospihandle-relduration hpa)))
              (progn
                (ultra-hw-io-write32 +pa-pi-dom2-lat+ (ospihandle-latency hpa))
                (ultra-hw-io-write32 +pa-pi-dom2-pwd+ (ospihandle-pulse hpa))
                (ultra-hw-io-write32 +pa-pi-dom2-pgs+ (ospihandle-pagesize hpa))
                (ultra-hw-io-write32 +pa-pi-dom2-rls+ (ospihandle-relduration hpa))))))))
  nil)

(defun ultra-pi-raw-dma (cpu dir cart-addr dram-va size)
  "Issue a raw PI DMA between CART-ADDR and DRAM-VA of SIZE bytes (DIR: 0 OS_READ, 1 OS_WRITE) -> 0 or -1."
  (declare (type mips cpu) (type u32 dir cart-addr dram-va size))
  (when (= size 0) (return-from ultra-pi-raw-dma 0))
  (let ((dram-pa (ultra-vtop cpu dram-va))
        (cpa (logand cart-addr #x1FFFFFFF)))
    (declare (type u32 dram-pa cpa))
    (when (= dram-pa #xFFFFFFFF) (return-from ultra-pi-raw-dma #xFFFFFFFF))
    (ultra-hw-io-write32 +pa-pi-dram+ (logand dram-pa #x00FFFFFE))
    (ultra-hw-io-write32 +pa-pi-cart+ (logand cpa #xFFFFFFFE))
    (if (= dir +os-read+)
        (ultra-hw-io-write32 +pa-pi-wr-len+ (wrap 32 (- size 1)))
        (ultra-hw-io-write32 +pa-pi-rd-len+ (wrap 32 (- size 1))))
    0))

(defun ultra-pi-cart-base (cpu h-va dev-addr)
  "Combine OSPiHandle.baseAddress (if H-VA is valid) with DEV-ADDR into a physical cartridge bus address."
  (declare (type mips cpu) (type u32 h-va dev-addr))
  (let ((base #x10000000))
    (declare (type u32 base))
    (when (/= h-va 0)
      (let ((hpa (ultra-vtop-ram cpu h-va #x14)))
        (declare (type u32 hpa))
        (when (/= hpa #xFFFFFFFF)
          (setq base (logand (ospihandle-baseaddress hpa) #x1FFFFFFF)))))
    (logior base (logand dev-addr #x1FFFFFFF))))

;; [ULTRALIB] src/io/pigetstat.s: lui r, 0xA460; lw v0, 0x10(r); jr ra; nop
(defultra "osPiGetStatus" :ret :u32 :args () :install :inline
  :patterns (((lui 8 #xA460) (lw 2 #x0010 8) (jr 31) (sll 0 0 0))
             ((lui 2 #xA460) (lw 2 #x0010 2) (jr 31) (sll 0 0 0)))
  (ultra-charge 4)
  (ultra-hw-io-read32 +pa-pi-status+))

(defultra "osCreatePiManager" :ret :void
  :args ((pri :i32) (cmdq :addr) (cmdbuf :addr) (cmdcnt :i32))
  (declare (ignore pri))
  (setq *os-pi-mgr-on* 1 *os-pi-cmdq* cmdq)
  (let ((mpa (ultra-vtop-ram cpu cmdq +osmq-size+)))
    (declare (type u32 mpa))
    (when (/= mpa #xFFFFFFFF)
      (set-osmq-mtqueue mpa 0)
      (set-osmq-fullqueue mpa 0)
      (set-osmq-validcount mpa 0)
      (set-osmq-first mpa 0)
      (set-osmq-msgcount mpa (wrap 32 cmdcnt))
      (set-osmq-msg mpa cmdbuf)))
  (ultra-charge 40)
  nil)

(defultra "osPiRawStartDma" :ret :i32
  :args ((dir :i32) (dev-addr :u32) (dram-va :addr) (nbytes :u32))
  (ultra-charge (+ 20 (ash nbytes -3)))
  (ultra-pi-raw-dma cpu (wrap 32 dir) (logior #x10000000 (logand dev-addr #x1FFFFFFF)) dram-va nbytes))

(defultra "osPiStartDma" :ret :i32
  :args ((mb-va :addr) (pri :i32) (dir :i32) (dev-addr :u32) (vaddr :addr) (nbytes :u32) (mq-va :addr))
  (let ((mbpa (ultra-vtop-ram cpu mb-va +osiomesg-size+)))
    (declare (type u32 mbpa))
    (when (/= mbpa #xFFFFFFFF)
      (set-osiomesg-type mbpa (if (= (wrap 32 dir) +os-read+) 11 12))
      (set-osiomesg-pri mbpa (wrap 8 pri))
      (set-osiomesg-status mbpa 0)
      (set-osiomesg-retqueue mbpa mq-va)
      (set-osiomesg-dramaddr mbpa vaddr)
      (set-osiomesg-devaddr mbpa dev-addr)
      (set-osiomesg-size mbpa nbytes))
    (let ((r (ultra-pi-raw-dma cpu (wrap 32 dir) (logior #x10000000 (logand dev-addr #x1FFFFFFF)) vaddr nbytes)))
      (declare (type u32 r))
      (when (and (= r 0) (/= mq-va 0))
        (ultra-send-mesg-raw cpu mq-va mb-va +os-mesg-noblock+ 0))
      (ultra-charge (+ 32 (ash nbytes -3)))
      r)))

(defultra "osPiRawReadIo" :ret :i32 :args ((dev-addr :u32) (data-va :addr))
  (let ((dpa (ultra-vtop-ram cpu data-va 4)))
    (declare (type u32 dpa))
    (ultra-charge 12)
    (if (= dpa #xFFFFFFFF)
        #xFFFFFFFF
        (progn
          (ultra-wr32 dpa (ultra-hw-io-read32 (logior #x10000000 (logand dev-addr #x1FFFFFFC))))
          0))))

(defultra "osPiRawWriteIo" :ret :i32 :args ((dev-addr :u32) (data :u32))
  (ultra-hw-io-write32 (logior #x10000000 (logand dev-addr #x1FFFFFFC)) data)
  (ultra-charge 12)
  0)

(defultra "osEPiRawStartDma" :ret :i32
  :args ((h-va :addr) (dir :i32) (dev-addr :u32) (dram-va :addr) (size :u32))
  (ultra-pi-apply-handle cpu h-va)
  (ultra-charge (+ 24 (ash size -3)))
  (ultra-pi-raw-dma cpu (wrap 32 dir) (ultra-pi-cart-base cpu h-va dev-addr) dram-va size))

(defultra "osEPiStartDma" :ret :i32 :args ((h-va :addr) (mb-va :addr) (flag :i32))
  (declare (ignore flag))
  (let ((mbpa (ultra-vtop-ram cpu mb-va +osiomesg-size+)))
    (declare (type u32 mbpa))
    (if (= mbpa #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (let* ((ty (osiomesg-type mbpa))
               (dir (if (= ty 12) +os-write+ +os-read+))
               (dram-va (osiomesg-dramaddr mbpa))
               (dev-addr (osiomesg-devaddr mbpa))
               (sz (osiomesg-size mbpa))
               (mq-va (osiomesg-retqueue mbpa)))
          (declare (type u16 ty) (type u32 dir dram-va dev-addr sz mq-va))
          (set-osiomesg-pihandle mbpa h-va)
          (ultra-pi-apply-handle cpu h-va)
          (let ((r (ultra-pi-raw-dma cpu dir (ultra-pi-cart-base cpu h-va dev-addr) dram-va sz)))
            (declare (type u32 r))
            (when (and (= r 0) (/= mq-va 0))
              (ultra-send-mesg-raw cpu mq-va mb-va +os-mesg-noblock+ 0))
            (ultra-charge (+ 32 (ash sz -3)))
            r)))))

(defultra "osEPiRawReadIo" :ret :i32 :args ((h-va :addr) (dev-addr :u32) (data-va :addr))
  (ultra-pi-apply-handle cpu h-va)
  (let ((dpa (ultra-vtop-ram cpu data-va 4)))
    (declare (type u32 dpa))
    (ultra-charge 14)
    (if (= dpa #xFFFFFFFF)
        #xFFFFFFFF
        (progn
          (ultra-wr32 dpa (ultra-hw-io-read32 (logand (ultra-pi-cart-base cpu h-va dev-addr) #xFFFFFFFC)))
          0))))

(defultra "osEPiRawWriteIo" :ret :i32 :args ((h-va :addr) (dev-addr :u32) (data :u32))
  (ultra-pi-apply-handle cpu h-va)
  (ultra-hw-io-write32 (logand (ultra-pi-cart-base cpu h-va dev-addr) #xFFFFFFFC) data)
  (ultra-charge 14)
  0)

(defultra "osEPiReadIo" :ret :i32 :args ((h-va :addr) (dev-addr :u32) (data-va :addr))
  (ultra-pi-apply-handle cpu h-va)
  (let ((dpa (ultra-vtop-ram cpu data-va 4)))
    (declare (type u32 dpa))
    (ultra-charge 18)
    (if (= dpa #xFFFFFFFF)
        #xFFFFFFFF
        (progn
          (ultra-wr32 dpa (ultra-hw-io-read32 (logand (ultra-pi-cart-base cpu h-va dev-addr) #xFFFFFFFC)))
          0))))

(defultra "osEPiWriteIo" :ret :i32 :args ((h-va :addr) (dev-addr :u32) (data :u32))
  (ultra-pi-apply-handle cpu h-va)
  (ultra-hw-io-write32 (logand (ultra-pi-cart-base cpu h-va dev-addr) #xFFFFFFFC) data)
  (ultra-charge 18)
  0)

(defun ultra-init-pi-handle (pa type base dom bsd)
  "Populate the core 20-byte header of an OSPiHandle at physical RDRAM PA."
  (declare (type u32 pa base bsd) (type u8 type dom))
  (set-ospihandle-next pa 0)
  (set-ospihandle-type pa type)
  (set-ospihandle-latency pa (wrap 8 (logand bsd #xFF)))
  (set-ospihandle-pulse pa (wrap 8 (logand (ash bsd -8) #xFF)))
  (set-ospihandle-pagesize pa (wrap 8 (logand (ash bsd -16) #x0F)))
  (set-ospihandle-relduration pa (wrap 8 (logand (ash bsd -20) #x03)))
  (set-ospihandle-domain pa dom)
  (set-ospihandle-baseaddress pa base)
  (set-ospihandle-speed pa 0)
  nil)

(defultra "osCartRomInit" :ret :addr :args ()
  (let ((pa (logand +os-cart-handle-va+ #x1FFFFFFF))
        (bsd (ultra-hw-io-read32 #x10000000)))
    (declare (type u32 pa bsd))
    (ultra-init-pi-handle pa +device-type-cart+ #xB0000000 +pi-domain1+ bsd))
  (ultra-charge 24)
  +os-cart-handle-va+)

(defultra "osDriveRomInit" :ret :addr :args ()
  (let ((pa (logand +os-drive-handle-va+ #x1FFFFFFF)))
    (declare (type u32 pa))
    (ultra-init-pi-handle pa +device-type-bulk+ #xA6000000 +pi-domain1+ #x80371240))
  (ultra-charge 24)
  +os-drive-handle-va+)

;;; ---- VI (Video Interface) ------------------------------------------------------------------------

(defun ultra-vi-apply-mode (cpu mode-va)
  "Write OSViMode registers at MODE-VA to the physical VI MMIO interface."
  (declare (type mips cpu) (type u32 mode-va))
  (let ((mpa (ultra-vtop-ram cpu mode-va +osvimode-size+)))
    (declare (type u32 mpa))
    (when (/= mpa #xFFFFFFFF)
      (ultra-hw-io-write32 +pa-vi-ctrl+ (if (= *os-vi-black* 1) 0 (osvimode-ctrl mpa)))
      (ultra-hw-io-write32 +pa-vi-width+ (osvimode-width mpa))
      (ultra-hw-io-write32 +pa-vi-burst+ (osvimode-burst mpa))
      (ultra-hw-io-write32 +pa-vi-v-sync+ (osvimode-vsync mpa))
      (ultra-hw-io-write32 +pa-vi-h-sync+ (osvimode-hsync mpa))
      (ultra-hw-io-write32 +pa-vi-leap+ (osvimode-leap mpa))
      (ultra-hw-io-write32 +pa-vi-h-video+ (osvimode-hstart mpa))
      (ultra-hw-io-write32 +pa-vi-x-scale+ (osvimode-xscale mpa))
      (ultra-hw-io-write32 +pa-vi-y-scale+ (osvimode-f0-yscale mpa))
      (ultra-hw-io-write32 +pa-vi-v-video+ (osvimode-f0-vstart mpa))
      (ultra-hw-io-write32 +pa-vi-v-burst+ (osvimode-f0-vburst mpa))
      (ultra-hw-io-write32 +pa-vi-v-intr+ (osvimode-f0-vintr mpa))))
  nil)

(defultra "osCreateViManager" :ret :void :args ((pri :i32))
  (declare (ignore pri))
  (setq *os-vi-mgr-on* 1)
  (ultra-charge 40)
  nil)

(defultra "osViSetMode" :ret :void :args ((mode-va :addr))
  (setq *os-vi-mode-va* mode-va)
  (ultra-vi-apply-mode cpu mode-va)
  (ultra-charge 24)
  nil)

(defultra "osViSetEvent" :ret :void :args ((mq-va :addr) (msg :addr) (retrace-count :u32))
  (setq *os-vi-event-mq* mq-va
        *os-vi-event-msg* msg
        *os-vi-retrace-count* (max retrace-count 1))
  (setf (aref *os-event-mq* +os-event-vi+) mq-va
        (aref *os-event-msg* +os-event-vi+) msg)
  (ultra-charge 12)
  nil)

(defultra "osViSwapBuffer" :ret :void :args ((fb-va :addr))
  (setq *os-vi-cur-fb* (if (= *os-vi-next-fb* 0) fb-va *os-vi-next-fb*)
        *os-vi-next-fb* fb-va)
  (let ((pa (ultra-vtop cpu fb-va)))
    (declare (type u32 pa))
    (unless (= pa #xFFFFFFFF)
      (ultra-hw-io-write32 +pa-vi-origin+ (logand pa #x00FFFFFF))))
  (ultra-charge 12)
  nil)

(defultra "osViGetCurrentFramebuffer" :ret :addr :args ()
  (ultra-charge 6)
  (if (/= *os-vi-cur-fb* 0)
      *os-vi-cur-fb*
      (logior #x80000000 (logand (ultra-hw-io-read32 +pa-vi-origin+) #x00FFFFFF))))

(defultra "osViGetNextFramebuffer" :ret :addr :args ()
  (ultra-charge 6)
  *os-vi-next-fb*)

(defultra "osViGetCurrentLine" :ret :u32 :args ()
  (ultra-charge 6)
  (ultra-hw-io-read32 +pa-vi-v-current+))

(defultra "osViGetCurrentField" :ret :u32 :args ()
  (ultra-charge 6)
  (ultra-hw-vi-field))

(defultra "osViGetStatus" :ret :u32 :args ()
  (ultra-charge 6)
  (ultra-hw-io-read32 +pa-vi-ctrl+))

(defultra "osViSetSpecialFeatures" :ret :void :args ((func :u32))
  (let ((ctrl (ultra-hw-io-read32 +pa-vi-ctrl+)))
    (declare (type u32 ctrl))
    (when (/= (logand func +os-vi-gamma-on+) 0) (setq ctrl (logior ctrl #x0008)))
    (when (/= (logand func +os-vi-gamma-off+) 0) (setq ctrl (logand ctrl (wrap 32 (lognot #x0008)))))
    (when (/= (logand func +os-vi-gamma-dither-on+) 0) (setq ctrl (logior ctrl #x0004)))
    (when (/= (logand func +os-vi-gamma-dither-off+) 0) (setq ctrl (logand ctrl (wrap 32 (lognot #x0004)))))
    (when (/= (logand func +os-vi-divot-on+) 0) (setq ctrl (logior ctrl #x0010)))
    (when (/= (logand func +os-vi-divot-off+) 0) (setq ctrl (logand ctrl (wrap 32 (lognot #x0010)))))
    (when (/= (logand func +os-vi-dither-filter-on+) 0) (setq ctrl (logior ctrl #x10000)))
    (when (/= (logand func +os-vi-dither-filter-off+) 0) (setq ctrl (logand ctrl (wrap 32 (lognot #x10000)))))
    (setq *os-vi-features* ctrl)
    (ultra-hw-io-write32 +pa-vi-ctrl+ ctrl))
  (ultra-charge 16)
  nil)

(defultra "osViBlack" :ret :void :args ((active :u8))
  (setq *os-vi-black* (if (= active 0) 0 1))
  (if (= *os-vi-black* 1)
      (ultra-hw-io-write32 +pa-vi-ctrl+ 0)
      (when (/= *os-vi-mode-va* 0) (ultra-vi-apply-mode cpu *os-vi-mode-va*)))
  (ultra-charge 10)
  nil)

(defultra "osViFade" :ret :void :args ((active :u8) (factor :u16))
  (setq *os-vi-fade* (if (= active 0) 0 1)
        *os-vi-fade-factor* factor)
  (ultra-charge 8)
  nil)

(defultra "osViRepeatLine" :ret :void :args ((active :u8))
  (setq *os-vi-repeat-line* (if (= active 0) 0 1))
  (ultra-charge 8)
  nil)

(defultra "osViSetXScale" :ret :void :args ((value :f32))
  (setq *os-vi-xscale* value)
  (let* ((scaled (fmul :f32 :rne value #x44800000)) ; * 1024.0f (2.10 fixed point)
         (fixed (logand (wrap 32 (fcvt-to-int :f32 :rtz scaled 0 4095)) #xFFF)))
    (declare (type u32 scaled fixed))
    (ultra-hw-io-write32 +pa-vi-x-scale+ fixed))
  (ultra-charge 14)
  nil)

(defultra "osViSetYScale" :ret :void :args ((value :f32))
  (setq *os-vi-yscale* value)
  (let* ((scaled (fmul :f32 :rne value #x44800000)) ; * 1024.0f
         (fixed (logand (wrap 32 (fcvt-to-int :f32 :rtz scaled 0 4095)) #xFFF)))
    (declare (type u32 scaled fixed))
    (ultra-hw-io-write32 +pa-vi-y-scale+ fixed))
  (ultra-charge 14)
  nil)

;;; ---- AI (Audio Interface) ------------------------------------------------------------------------

;; [ULTRALIB] src/io/aigetstat.s: lui r, 0xA450; lw v0, 0x0C(r); jr ra; nop
(defultra "osAiGetStatus" :ret :u32 :args () :install :inline
  :patterns (((lui 8 #xA450) (lw 2 #x000C 8) (jr 31) (sll 0 0 0))
             ((lui 2 #xA450) (lw 2 #x000C 2) (jr 31) (sll 0 0 0)))
  (ultra-charge 4)
  (ultra-hw-io-read32 +pa-ai-status+))

;; [ULTRALIB] src/io/aigetlen.s: lui r, 0xA450; lw v0, 0x04(r); jr ra; nop
(defultra "osAiGetLength" :ret :u32 :args () :install :inline
  :patterns (((lui 8 #xA450) (lw 2 #x0004 8) (jr 31) (sll 0 0 0))
             ((lui 2 #xA450) (lw 2 #x0004 2) (jr 31) (sll 0 0 0)))
  (ultra-charge 4)
  (ultra-hw-io-read32 +pa-ai-len+))

(defultra "osAiSetFrequency" :ret :i32 :args ((freq :u32))
  (ultra-charge 24)
  (if (= freq 0)
      #xFFFFFFFF
      (let* ((clk (ultra-hw-vi-clock))
             (dac (floor (+ clk (ash freq -1)) freq))
             (dac-reg (if (> dac 0) (- dac 1) 0)))
        (declare (type u32 clk dac dac-reg))
        (if (< dac-reg 132)
            #xFFFFFFFF
            (let ((bit-reg (min 15 (let ((b (floor (+ dac-reg 1) 66))) (if (> b 0) (- b 1) 0)))))
              (declare (type u32 bit-reg))
              (ultra-hw-io-write32 +pa-ai-dacrate+ (logand dac-reg #x3FFF))
              (ultra-hw-io-write32 +pa-ai-bitrate+ (logand bit-reg #xF))
              (floor clk (+ dac-reg 1)))))))

(defultra "osAiSetNextBuffer" :ret :i32 :args ((vaddr :addr) (nbytes :u32))
  (ultra-charge 18)
  (if (/= (logand (ultra-hw-io-read32 +pa-ai-status+) #x80000000) 0)
      #xFFFFFFFF
      (let ((pa (ultra-vtop cpu vaddr)))
        (declare (type u32 pa))
        (if (= pa #xFFFFFFFF)
            #xFFFFFFFF
            (progn
              (ultra-hw-io-write32 +pa-ai-dram+ (logand pa #x00FFFFF8))
              (ultra-hw-io-write32 +pa-ai-control+ 1)
              (ultra-hw-io-write32 +pa-ai-len+ (logand nbytes #x0003FFF8))
              0)))))

;;; ---- SI / Controllers / EEPROM / Controller Pak (PFS) / Motor (Rumble) ---------------------------

(defun ultra-cont-fill-status (cpu status-va)
  "Write OSContStatus[4] array at STATUS-VA from board pad/pak hooks -> bitpattern of connected pads."
  (declare (type mips cpu) (type u32 status-va))
  (let ((bits 0))
    (declare (type u8 bits))
    (dotimes (port *os-cont-max*)
      (let ((spa (ultra-vtop-ram cpu (wrap 32 (+ status-va (* port +oscontstatus-size+))) +oscontstatus-size+)))
        (declare (type u32 spa))
        (when (/= spa #xFFFFFFFF)
          (if (= (ultra-hw-pad-present port) 1)
              (let ((pak (ultra-hw-pak-type port)))
                (declare (type u8 pak))
                (setq bits (logior bits (ash 1 port)))
                (set-oscontstatus-type spa +cont-type-normal+)
                (set-oscontstatus-status spa (if (/= pak 0) +cont-card-on+ +cont-card-pull+))
                (set-oscontstatus-errno spa 0))
              (progn
                (set-oscontstatus-type spa 0)
                (set-oscontstatus-status spa 0)
                (set-oscontstatus-errno spa +cont-no-response-error+))))))
    bits))

(defultra "osContInit" :ret :i32 :args ((mq-va :addr) (bitpat-va :addr) (status-va :addr))
  (declare (ignore mq-va))
  (let ((bits (ultra-cont-fill-status cpu status-va)))
    (declare (type u8 bits))
    (when (/= bitpat-va 0)
      (let ((bpa (ultra-vtop-ram cpu bitpat-va 1)))
        (declare (type u32 bpa))
        (unless (= bpa #xFFFFFFFF) (ultra-wr8 bpa bits)))))
  (ultra-charge 48)
  0)

(defultra "osContStartQuery" :ret :i32 :args ((mq-va :addr))
  (when (/= mq-va 0) (ultra-send-mesg-raw cpu mq-va 0 +os-mesg-noblock+ 0))
  (ultra-charge 24)
  0)

(defultra "osContGetQuery" :ret :void :args ((status-va :addr))
  (ultra-cont-fill-status cpu status-va)
  (ultra-charge 20)
  nil)

(defultra "osContStartReadData" :ret :i32 :args ((mq-va :addr))
  (when (/= mq-va 0) (ultra-send-mesg-raw cpu mq-va 0 +os-mesg-noblock+ 0))
  (ultra-charge 24)
  0)

(defultra "osContGetReadData" :ret :void :args ((pad-va :addr))
  (dotimes (port *os-cont-max*)
    (let ((ppa (ultra-vtop-ram cpu (wrap 32 (+ pad-va (* port +oscontpad-size+))) +oscontpad-size+)))
      (declare (type u32 ppa))
      (when (/= ppa #xFFFFFFFF)
        (if (= (ultra-hw-pad-present port) 1)
            (progn
              (set-oscontpad-button ppa (ultra-hw-pad-buttons port))
              (set-oscontpad-stick-x ppa (wrap 8 (ultra-hw-pad-x port)))
              (set-oscontpad-stick-y ppa (wrap 8 (ultra-hw-pad-y port)))
              (set-oscontpad-errno ppa 0))
            (progn
              (set-oscontpad-button ppa 0)
              (set-oscontpad-stick-x ppa 0)
              (set-oscontpad-stick-y ppa 0)
              (set-oscontpad-errno ppa +cont-no-response-error+))))))
  (ultra-charge 24)
  nil)

(defultra "osContReset" :ret :i32 :args ((mq-va :addr) (status-va :addr))
  (declare (ignore mq-va))
  (ultra-cont-fill-status cpu status-va)
  (ultra-charge 36)
  0)

(defultra "osContSetCh" :ret :i32 :args ((ch :u8))
  (setq *os-cont-max* (min +maxcontrollers+ (max 1 ch)))
  (ultra-charge 8)
  0)

;;; ---- EEPROM --------------------------------------------------------------------------------------

(defultra "osEepromProbe" :ret :i32 :args ((mq-va :addr))
  (declare (ignore mq-va))
  (ultra-charge 24)
  (let ((sz (ultra-hw-eeprom-size)))
    (declare (type u32 sz))
    (cond ((>= sz 2048) +eeprom-type-16k+)
          ((>= sz 512) +eeprom-type-4k+)
          (t 0))))

(defultra "osEepromRead" :ret :i32 :args ((mq-va :addr) (addr :u8) (buf-va :addr))
  (declare (ignore mq-va))
  (let ((bpa (ultra-vtop-ram cpu buf-va +eeprom-block-size+)))
    (declare (type u32 bpa))
    (ultra-charge 32)
    (if (or (= (ultra-hw-eeprom-size) 0) (= bpa #xFFFFFFFF))
        #xFFFFFFFF
        (ultra-hw-eeprom-read addr bpa))))

(defultra "osEepromWrite" :ret :i32 :args ((mq-va :addr) (addr :u8) (buf-va :addr))
  (declare (ignore mq-va))
  (let ((bpa (ultra-vtop-ram cpu buf-va +eeprom-block-size+)))
    (declare (type u32 bpa))
    (ultra-charge 32)
    (if (or (= (ultra-hw-eeprom-size) 0) (= bpa #xFFFFFFFF))
        #xFFFFFFFF
        (ultra-hw-eeprom-write addr bpa))))

(defultra "osEepromLongRead" :ret :i32 :args ((mq-va :addr) (addr :u8) (buf-va :addr) (nbytes :i32))
  (declare (ignore mq-va))
  (let ((n (sext 32 nbytes)))
    (declare (type s32 n))
    (cond ((or (= (ultra-hw-eeprom-size) 0) (<= n 0))
           (ultra-charge 16)
           (if (= n 0) 0 #xFFFFFFFF))
          (t
           (let ((blocks (ash (+ n 7) -3)) (err 0))
             (declare (type u32 blocks err))
             (dotimes (i blocks)
               (let ((bpa (ultra-vtop-ram cpu (wrap 32 (+ buf-va (* i 8))) 8)))
                 (declare (type u32 bpa))
                 (if (= bpa #xFFFFFFFF)
                     (setq err #xFFFFFFFF)
                     (when (/= (ultra-hw-eeprom-read (wrap 32 (+ addr i)) bpa) 0)
                       (setq err #xFFFFFFFF)))))
             (ultra-charge (+ 24 (* blocks 16)))
             err)))))

(defultra "osEepromLongWrite" :ret :i32 :args ((mq-va :addr) (addr :u8) (buf-va :addr) (nbytes :i32))
  (declare (ignore mq-va))
  (let ((n (sext 32 nbytes)))
    (declare (type s32 n))
    (cond ((or (= (ultra-hw-eeprom-size) 0) (<= n 0))
           (ultra-charge 16)
           (if (= n 0) 0 #xFFFFFFFF))
          (t
           (let ((blocks (ash (+ n 7) -3)) (err 0))
             (declare (type u32 blocks err))
             (dotimes (i blocks)
               (let ((bpa (ultra-vtop-ram cpu (wrap 32 (+ buf-va (* i 8))) 8)))
                 (declare (type u32 bpa))
                 (if (= bpa #xFFFFFFFF)
                     (setq err #xFFFFFFFF)
                     (when (/= (ultra-hw-eeprom-write (wrap 32 (+ addr i)) bpa) 0)
                       (setq err #xFFFFFFFF)))))
             (ultra-charge (+ 24 (* blocks 16)))
             err)))))

;;; ---- Controller Pak filesystem (PFS) & Rumble Pak (Motor) ----------------------------------------
;;; Controller Pak layout (32 KiB = 128 pages of 256 bytes, [N64BREW] "Controller Pak"):
;;;   Page 0 (0x000..0x0FF): ID sector copies at 0x20, 0x60, 0x80, 0xC0; label at 0x00
;;;   Page 1 (0x100..0x1FF): Inode table (128 x u16be; entry 0 low byte = sum of entries 5..127)
;;;   Page 2 (0x200..0x2FF): Inode backup table
;;;   Pages 3-4 (0x300..0x4FF): 16 directory entries x 32 bytes each:
;;;     +0x00 game_code (u32), +0x04 company_code (u16), +0x06 start_page (u16),
;;;     +0x08 status (u8), +0x09 reserved (u8), +0x0A data_sum (u16),
;;;     +0x0C ext_name[4], +0x10 game_name[16]
;;;   Pages 5..127 (0x500..0x7FFF): file data pages

(declaim (type (simple-array u8 (256)) *pfs-page-buf*)
         (type (simple-array u8 (32)) *pfs-sec-buf*))
(defparameter *pfs-page-buf* (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pfs-sec-buf* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))

(defun ultra-pfs-read-sector (port offset)
  "Read 32 bytes of Controller Pak PORT at OFFSET into *PFS-SEC-BUF* without clobbering guest RDRAM."
  (declare (type u8 port) (type u16 offset))
  (let ((saved (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)))
    (dotimes (i 8) (setf (aref saved i) (ultra-rd32 (+ #x390 (* i 4)))))
    (let ((r (ultra-hw-pak-read32 port offset #x390)))
      (declare (type s32 r))
      (dotimes (i 32) (setf (aref *pfs-sec-buf* i) (ultra-rd8 (+ #x390 i))))
      (dotimes (i 8) (ultra-wr32 (+ #x390 (* i 4)) (aref saved i)))
      r)))

(defun ultra-pfs-write-sector (port offset)
  "Write *PFS-SEC-BUF* (32 bytes) to Controller Pak PORT at OFFSET without clobbering guest RDRAM."
  (declare (type u8 port) (type u16 offset))
  (let ((saved (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)))
    (dotimes (i 8) (setf (aref saved i) (ultra-rd32 (+ #x390 (* i 4)))))
    (dotimes (i 32) (ultra-wr8 (+ #x390 i) (aref *pfs-sec-buf* i)))
    (let ((r (ultra-hw-pak-write32 port offset #x390)))
      (declare (type s32 r))
      (dotimes (i 8) (ultra-wr32 (+ #x390 (* i 4)) (aref saved i)))
      r)))

(defun ultra-pfs-read-page (port page)
  "Read 256-byte page PAGE from Controller Pak PORT into *PFS-PAGE-BUF*."
  (declare (type u8 port) (type u32 page))
  (dotimes (s 8)
    (ultra-pfs-read-sector port (wrap 16 (+ (* page 256) (* s 32))))
    (dotimes (i 32) (setf (aref *pfs-page-buf* (+ (* s 32) i)) (aref *pfs-sec-buf* i))))
  0)

(defun ultra-pfs-write-page (port page)
  "Write *PFS-PAGE-BUF* (256 bytes) to page PAGE of Controller Pak PORT."
  (declare (type u8 port) (type u32 page))
  (dotimes (s 8)
    (dotimes (i 32) (setf (aref *pfs-sec-buf* i) (aref *pfs-page-buf* (+ (* s 32) i))))
    (ultra-pfs-write-sector port (wrap 16 (+ (* page 256) (* s 32)))))
  0)

(defun ultra-pfs-inode-get (idx)
  (declare (type u32 idx))
  (logior (ash (aref *pfs-page-buf* (* idx 2)) 8)
          (aref *pfs-page-buf* (+ (* idx 2) 1))))

(defun ultra-pfs-inode-set (idx val)
  (declare (type u32 idx) (type u16 val))
  (setf (aref *pfs-page-buf* (* idx 2)) (wrap 8 (ash val -8))
        (aref *pfs-page-buf* (+ (* idx 2) 1)) (wrap 8 val))
  nil)

(defun ultra-pfs-sync-inodes (port)
  "Recompute inode table checksum (entry 0 low byte) and write *PFS-PAGE-BUF* to pages 1 and 2."
  (declare (type u8 port))
  (let ((sum 0))
    (declare (type u32 sum))
    (loop for p from +pfs-first-data-page+ below +pfs-total-pages+ do
      (setq sum (logand (+ sum (aref *pfs-page-buf* (* p 2)) (aref *pfs-page-buf* (+ (* p 2) 1))) #xFF)))
    (setf (aref *pfs-page-buf* 0) 0
          (aref *pfs-page-buf* 1) (wrap 8 sum)))
  (ultra-pfs-write-page port 1)
  (ultra-pfs-write-page port 2)
  0)

(defultra "osPfsInitPak" :ret :i32 :args ((mq-va :addr) (pfs-va :addr) (channel :i32))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (ch (wrap 8 (logand channel 3))))
    (declare (type u32 ppa) (type u8 ch))
    (ultra-charge 64)
    (cond ((= ppa #xFFFFFFFF) (ultra-decline) 0)
          ((= (ultra-hw-pad-present ch) 0) +pfs-err-contrfail+)
          ((/= (ultra-hw-pak-type ch) 1) +pfs-err-nopack+)
          (t
           (ultra-pfs-read-sector ch #x20)
           (set-ospfs-status ppa +pfs-initialized+)
           (set-ospfs-queue ppa mq-va)
           (set-ospfs-channel ppa ch)
           (dotimes (i 32) (ultra-wr8 (+ ppa +ospfs-id-off+ i) (aref *pfs-sec-buf* i)))
           (ultra-pfs-read-sector ch #x00)
           (dotimes (i 32) (ultra-wr8 (+ ppa +ospfs-label-off+ i) (aref *pfs-sec-buf* i)))
           (set-ospfs-version ppa 0)
           (set-ospfs-dir-size ppa +pfs-max-files+)
           (set-ospfs-inode-table ppa 1)
           (set-ospfs-minode-table ppa 2)
           (set-ospfs-dir-table ppa 3)
           (set-ospfs-inode-start-page ppa +pfs-first-data-page+)
           (set-ospfs-banks ppa 1)
           (set-ospfs-activebank ppa 0)
           0))))

(defultra "osPfsFreeBlocks" :ret :i32 :args ((pfs-va :addr) (out-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (opa (ultra-vtop-ram cpu out-va 4)))
    (declare (type u32 ppa opa))
    (ultra-charge 48)
    (cond ((or (= ppa #xFFFFFFFF) (= opa #xFFFFFFFF)) +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let ((ch (wrap 8 (logand (ospfs-channel ppa) 3)))
                 (free-pages 0))
             (declare (type u8 ch) (type u32 free-pages))
             (ultra-pfs-read-page ch 1)
             (loop for p from +pfs-first-data-page+ below +pfs-total-pages+ do
               (when (= (ultra-pfs-inode-get p) +pfs-not-used+)
                 (setq free-pages (+ free-pages 1))))
             (ultra-wr32 opa (* free-pages +pfs-page-size+))
             0)))))

(defun ultra-pfs-match-dir (cpu ppa ch company-code game-code game-va ext-va)
  "Find matching directory slot (0..15) on Controller Pak CH, or -1 if not found."
  (declare (type mips cpu) (type u32 ppa game-code game-va ext-va) (type u8 ch) (type u16 company-code)
           (ignore ppa))
  (let ((gpa (if (/= game-va 0) (ultra-vtop-ram cpu game-va 16) #xFFFFFFFF))
        (epa (if (/= ext-va 0) (ultra-vtop-ram cpu ext-va 4) #xFFFFFFFF)))
    (declare (type u32 gpa epa))
    (dotimes (slot +pfs-max-files+)
      (ultra-pfs-read-sector ch (wrap 16 (+ #x300 (* slot 32))))
      (let* ((gc (logior (ash (aref *pfs-sec-buf* 0) 24) (ash (aref *pfs-sec-buf* 1) 16)
                         (ash (aref *pfs-sec-buf* 2) 8) (aref *pfs-sec-buf* 3)))
             (cc (logior (ash (aref *pfs-sec-buf* 4) 8) (aref *pfs-sec-buf* 5)))
             (sp (logior (ash (aref *pfs-sec-buf* 6) 8) (aref *pfs-sec-buf* 7))))
        (declare (type u32 gc) (type u16 cc sp))
        (when (and (/= sp 0) (= gc game-code) (= cc company-code))
          (let ((ok 1))
            (declare (type u8 ok))
            (when (/= gpa #xFFFFFFFF)
              (dotimes (i 16)
                (when (/= (aref *pfs-sec-buf* (+ 16 i)) (ultra-rd8 (+ gpa i))) (setq ok 0))))
            (when (/= epa #xFFFFFFFF)
              (dotimes (i 4)
                (when (/= (aref *pfs-sec-buf* (+ 12 i)) (ultra-rd8 (+ epa i))) (setq ok 0))))
            (when (= ok 1) (return-from ultra-pfs-match-dir slot)))))))
  -1)

(defultra "osPfsFindFile" :ret :i32
  :args ((pfs-va :addr) (company-code :u16) (game-code :u32) (game-va :addr) (ext-va :addr) (fno-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (fpa (ultra-vtop-ram cpu fno-va 4)))
    (declare (type u32 ppa fpa))
    (ultra-charge 64)
    (cond ((or (= ppa #xFFFFFFFF) (= fpa #xFFFFFFFF)) +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let* ((ch (wrap 8 (logand (ospfs-channel ppa) 3)))
                  (slot (ultra-pfs-match-dir cpu ppa ch company-code game-code game-va ext-va)))
             (declare (type u8 ch) (type s32 slot))
             (if (< slot 0)
                 +pfs-err-invalid+
                 (progn (ultra-wr32 fpa (wrap 32 slot)) 0)))))))

(defultra "osPfsReadWriteFile" :ret :i32
  :args ((pfs-va :addr) (file-no :i32) (flag :u8) (offset :i32) (nbytes :i32) (data-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (fno (sext 32 file-no))
        (off (sext 32 offset))
        (len (sext 32 nbytes)))
    (declare (type u32 ppa) (type s32 fno off len))
    (ultra-charge (+ 48 (if (> len 0) (ash len -2) 0)))
    (cond ((or (= ppa #xFFFFFFFF) (< fno 0) (>= fno +pfs-max-files+) (< off 0) (<= len 0))
           +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let ((ch (wrap 8 (logand (ospfs-channel ppa) 3)))
                 (dpa (ultra-vtop-ram cpu data-va (wrap 32 len))))
             (declare (type u8 ch) (type u32 dpa))
             (if (= dpa #xFFFFFFFF)
                 +pfs-err-invalid+
                 (progn
                   (ultra-pfs-read-sector ch (wrap 16 (+ #x300 (* fno 32))))
                   (let ((pg (logior (ash (aref *pfs-sec-buf* 6) 8) (aref *pfs-sec-buf* 7))))
                     (declare (type u32 pg))
                     (if (or (< pg +pfs-first-data-page+) (>= pg +pfs-total-pages+))
                         +pfs-err-invalid+
                         (progn
                           (ultra-pfs-read-page ch 1)
                           ;; Walk inode chain to starting page
                           (let ((skip (ash off -8)) (rem-off (logand off 255)) (done 0) (guard 0))
                             (declare (type u32 skip rem-off done guard))
                             (loop while (and (> skip 0) (< guard 128) (>= pg +pfs-first-data-page+) (< pg +pfs-total-pages+)) do
                               (setq pg (ultra-pfs-inode-get pg) skip (- skip 1) guard (+ guard 1)))
                             (loop while (and (< done (wrap 32 len)) (< guard 256)
                                              (>= pg +pfs-first-data-page+) (< pg +pfs-total-pages+)) do
                               (let ((chunk (min (- (wrap 32 len) done) (- 256 rem-off)))
                                     (next-pg (ultra-pfs-inode-get pg)))
                                 (declare (type u32 chunk next-pg))
                                 (if (= flag +os-read+)
                                     (progn
                                       (dotimes (b chunk)
                                         (let* ((poff (+ rem-off b))
                                                (sec (logand poff #xE0)))
                                           (declare (type u32 poff sec))
                                           (when (or (= b 0) (= (logand poff 31) 0))
                                             (ultra-pfs-read-sector ch (wrap 16 (+ (* pg 256) sec))))
                                           (ultra-wr8 (+ dpa done b) (aref *pfs-sec-buf* (logand poff 31))))))
                                     (progn
                                       ;; Read-modify-write sectors on OS_WRITE
                                       (dotimes (s 8)
                                         (let ((s-lo (* s 32)) (s-hi (+ (* s 32) 32)))
                                           (declare (type u32 s-lo s-hi))
                                           (when (and (< rem-off s-hi) (> (+ rem-off chunk) s-lo))
                                             (ultra-pfs-read-sector ch (wrap 16 (+ (* pg 256) s-lo)))
                                             (let ((lo (max rem-off s-lo)) (hi (min (+ rem-off chunk) s-hi)))
                                               (declare (type u32 lo hi))
                                               (loop for p from lo below hi do
                                                 (setf (aref *pfs-sec-buf* (- p s-lo))
                                                       (ultra-rd8 (+ dpa done (- p rem-off))))))
                                             (ultra-pfs-write-sector ch (wrap 16 (+ (* pg 256) s-lo))))))))
                                 (setq done (+ done chunk) rem-off 0 pg next-pg guard (+ guard 1))))
                             (if (= done (wrap 32 len)) 0 +pfs-err-bad-data+))))))))))))

(defultra "osPfsAllocateFile" :ret :i32
  :args ((pfs-va :addr) (company-code :u16) (game-code :u32) (game-va :addr) (ext-va :addr)
         (length :i32) (fno-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (fpa (ultra-vtop-ram cpu fno-va 4))
        (len (sext 32 length)))
    (declare (type u32 ppa fpa) (type s32 len))
    (ultra-charge 96)
    (cond ((or (= ppa #xFFFFFFFF) (= fpa #xFFFFFFFF) (<= len 0)) +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let ((ch (wrap 8 (logand (ospfs-channel ppa) 3)))
                 (need-pages (ash (+ len 255) -8)))
             (declare (type u8 ch) (type u32 need-pages))
             (if (>= (ultra-pfs-match-dir cpu ppa ch company-code game-code game-va ext-va) 0)
                 +pfs-err-exist+
                 ;; Find a free directory slot
                 (let ((free-slot -1))
                   (declare (type s32 free-slot))
                   (dotimes (slot +pfs-max-files+)
                     (when (< free-slot 0)
                       (ultra-pfs-read-sector ch (wrap 16 (+ #x300 (* slot 32))))
                       (when (= (logior (ash (aref *pfs-sec-buf* 6) 8) (aref *pfs-sec-buf* 7)) 0)
                         (setq free-slot slot))))
                   (if (< free-slot 0)
                       +pfs-dir-full+
                       ;; Count and allocate free pages in inode table
                       (progn
                         (ultra-pfs-read-page ch 1)
                         (let ((free-cnt 0))
                           (declare (type u32 free-cnt))
                           (loop for p from +pfs-first-data-page+ below +pfs-total-pages+ do
                             (when (= (ultra-pfs-inode-get p) +pfs-not-used+) (setq free-cnt (+ free-cnt 1))))
                           (if (< free-cnt need-pages)
                               +pfs-data-full+
                               (let ((first-pg 0) (prev-pg 0) (left need-pages))
                                 (declare (type u32 first-pg prev-pg left))
                                 (loop for p from +pfs-first-data-page+ below +pfs-total-pages+ do
                                   (when (and (> left 0) (= (ultra-pfs-inode-get p) +pfs-not-used+))
                                     (if (= first-pg 0)
                                         (setq first-pg p)
                                         (ultra-pfs-inode-set prev-pg (wrap 16 p)))
                                     (setq prev-pg p left (- left 1))))
                                 (ultra-pfs-inode-set prev-pg +pfs-eof+)
                                 (ultra-pfs-sync-inodes ch)
                                 ;; Write 32-byte directory entry
                                 (dotimes (i 32) (setf (aref *pfs-sec-buf* i) 0))
                                 (setf (aref *pfs-sec-buf* 0) (wrap 8 (ash game-code -24))
                                       (aref *pfs-sec-buf* 1) (wrap 8 (ash game-code -16))
                                       (aref *pfs-sec-buf* 2) (wrap 8 (ash game-code -8))
                                       (aref *pfs-sec-buf* 3) (wrap 8 game-code)
                                       (aref *pfs-sec-buf* 4) (wrap 8 (ash company-code -8))
                                       (aref *pfs-sec-buf* 5) (wrap 8 company-code)
                                       (aref *pfs-sec-buf* 6) (wrap 8 (ash first-pg -8))
                                       (aref *pfs-sec-buf* 7) (wrap 8 first-pg)
                                       (aref *pfs-sec-buf* 8) 2) ; DIR_STATUS_OCCUPIED
                                 (let ((epa (if (/= ext-va 0) (ultra-vtop-ram cpu ext-va 4) #xFFFFFFFF))
                                       (gpa (if (/= game-va 0) (ultra-vtop-ram cpu game-va 16) #xFFFFFFFF)))
                                   (declare (type u32 epa gpa))
                                   (when (/= epa #xFFFFFFFF)
                                     (dotimes (i 4) (setf (aref *pfs-sec-buf* (+ 12 i)) (ultra-rd8 (+ epa i)))))
                                   (when (/= gpa #xFFFFFFFF)
                                     (dotimes (i 16) (setf (aref *pfs-sec-buf* (+ 16 i)) (ultra-rd8 (+ gpa i))))))
                                 (ultra-pfs-write-sector ch (wrap 16 (+ #x300 (* free-slot 32))))
                                 (ultra-wr32 fpa (wrap 32 free-slot))
                                 0))))))))))))

(defultra "osPfsDeleteFile" :ret :i32
  :args ((pfs-va :addr) (company-code :u16) (game-code :u32) (game-va :addr) (ext-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+)))
    (declare (type u32 ppa))
    (ultra-charge 72)
    (cond ((= ppa #xFFFFFFFF) +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let* ((ch (wrap 8 (logand (ospfs-channel ppa) 3)))
                  (slot (ultra-pfs-match-dir cpu ppa ch company-code game-code game-va ext-va)))
             (declare (type u8 ch) (type s32 slot))
             (if (< slot 0)
                 +pfs-err-invalid+
                 (progn
                   (ultra-pfs-read-sector ch (wrap 16 (+ #x300 (* slot 32))))
                   (let ((pg (logior (ash (aref *pfs-sec-buf* 6) 8) (aref *pfs-sec-buf* 7)))
                         (guard 0))
                     (declare (type u32 pg guard))
                     (ultra-pfs-read-page ch 1)
                     (loop while (and (>= pg +pfs-first-data-page+) (< pg +pfs-total-pages+) (< guard 128)) do
                       (let ((nxt (ultra-pfs-inode-get pg)))
                         (declare (type u32 nxt))
                         (ultra-pfs-inode-set pg +pfs-not-used+)
                         (setq pg nxt guard (+ guard 1))))
                     (ultra-pfs-sync-inodes ch))
                   (dotimes (i 32) (setf (aref *pfs-sec-buf* i) 0))
                   (ultra-pfs-write-sector ch (wrap 16 (+ #x300 (* slot 32))))
                   0)))))))

(defultra "osPfsFileState" :ret :i32 :args ((pfs-va :addr) (file-no :i32) (state-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (spa (ultra-vtop-ram cpu state-va +ospfsstate-size+))
        (fno (sext 32 file-no)))
    (declare (type u32 ppa spa) (type s32 fno))
    (ultra-charge 48)
    (cond ((or (= ppa #xFFFFFFFF) (= spa #xFFFFFFFF) (< fno 0) (>= fno +pfs-max-files+)) +pfs-err-invalid+)
          ((= (logand (ospfs-status ppa) +pfs-initialized+) 0) +pfs-err-invalid+)
          (t
           (let ((ch (wrap 8 (logand (ospfs-channel ppa) 3))))
             (declare (type u8 ch))
             (ultra-pfs-read-sector ch (wrap 16 (+ #x300 (* fno 32))))
             (let ((pg (logior (ash (aref *pfs-sec-buf* 6) 8) (aref *pfs-sec-buf* 7))))
               (declare (type u32 pg))
               (if (or (< pg +pfs-first-data-page+) (>= pg +pfs-total-pages+))
                   +pfs-err-invalid+
                   (let ((gc (logior (ash (aref *pfs-sec-buf* 0) 24) (ash (aref *pfs-sec-buf* 1) 16)
                                     (ash (aref *pfs-sec-buf* 2) 8) (aref *pfs-sec-buf* 3)))
                         (cc (logior (ash (aref *pfs-sec-buf* 4) 8) (aref *pfs-sec-buf* 5)))
                         (pages 0) (guard 0))
                     (declare (type u32 gc pages guard) (type u16 cc))
                     (set-ospfsstate-game-code spa gc)
                     (set-ospfsstate-company-code spa cc)
                     (dotimes (i 4) (ultra-wr8 (+ spa +ospfsstate-ext-off+ i) (aref *pfs-sec-buf* (+ 12 i))))
                     (dotimes (i 16) (ultra-wr8 (+ spa +ospfsstate-game-off+ i) (aref *pfs-sec-buf* (+ 16 i))))
                     (ultra-pfs-read-page ch 1)
                     (loop while (and (>= pg +pfs-first-data-page+) (< pg +pfs-total-pages+) (< guard 128)) do
                       (setq pages (+ pages 1) pg (ultra-pfs-inode-get pg) guard (+ guard 1)))
                     (set-ospfsstate-file-size spa (* pages +pfs-page-size+))
                     0))))))))

(defultra "osMotorInit" :ret :i32 :args ((mq-va :addr) (pfs-va :addr) (channel :i32))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+))
        (ch (wrap 8 (logand channel 3))))
    (declare (type u32 ppa) (type u8 ch))
    (ultra-charge 36)
    (cond ((= ppa #xFFFFFFFF) +pfs-err-invalid+)
          ((= (ultra-hw-pad-present ch) 0) +pfs-err-contrfail+)
          ((= (ultra-hw-pak-type ch) 0) +pfs-err-nopack+)
          ((/= (ultra-hw-pak-type ch) 2) +pfs-err-device+)
          (t
           (set-ospfs-status ppa +pfs-motor-initialized+)
           (set-ospfs-queue ppa mq-va)
           (set-ospfs-channel ppa ch)
           (ultra-hw-rumble ch 0)
           0))))

(defultra "osMotorStart" :ret :i32 :args ((pfs-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+)))
    (declare (type u32 ppa))
    (ultra-charge 16)
    (if (or (= ppa #xFFFFFFFF) (= (logand (ospfs-status ppa) +pfs-motor-initialized+) 0))
        +pfs-err-invalid+
        (ultra-hw-rumble (wrap 8 (logand (ospfs-channel ppa) 3)) 1))))

(defultra "osMotorStop" :ret :i32 :args ((pfs-va :addr))
  (let ((ppa (ultra-vtop-ram cpu pfs-va +ospfs-size+)))
    (declare (type u32 ppa))
    (ultra-charge 16)
    (if (or (= ppa #xFFFFFFFF) (= (logand (ospfs-status ppa) +pfs-motor-initialized+) 0))
        +pfs-err-invalid+
        (ultra-hw-rumble (wrap 8 (logand (ospfs-channel ppa) 3)) 0))))

;;; ---- SP / DP (RCP task loading & RDP command buffer control) -------------------------------------

(defun ultra-sp-copy-task (cpu tp-va)
  "Copy OSTask (64 bytes) to DMEM 0x0FC0 and DMA ucode_boot to IMEM 0x0000."
  (declare (type mips cpu) (type u32 tp-va))
  (let ((tpa (ultra-vtop-ram cpu tp-va +ostask-size+)))
    (declare (type u32 tpa))
    (when (= tpa #xFFFFFFFF) (return-from ultra-sp-copy-task 0))
    ;; Copy 64-byte OSTask header into SP DMEM 0x0FC0..0x0FFF via physical SP DMA or MMIO
    (dotimes (i 16)
      (ultra-hw-io-write32 (+ +pa-sp-dmem+ #x0FC0 (* i 4)) (ultra-rd32 (+ tpa (* i 4)))))
    ;; DMA ucode_boot into IMEM 0x0000
    (let* ((boot-va (ostask-ucode-boot tpa))
           (boot-sz (ostask-ucode-boot-size tpa))
           (boot-pa (ultra-vtop cpu boot-va)))
      (declare (type u32 boot-va boot-sz boot-pa))
      (when (and (/= boot-pa #xFFFFFFFF) (> boot-sz 0))
        (ultra-hw-io-write32 +pa-sp-mem-addr+ #x1000) ; IMEM 0x000
        (ultra-hw-io-write32 +pa-sp-dram-addr+ (logand boot-pa #x00FFFFF8))
        (ultra-hw-io-write32 +pa-sp-rd-len+ (wrap 32 (- (logand (+ boot-sz 7) #xFFF8) 1)))))
    (ultra-hw-io-write32 +pa-sp-pc+ 0)
    1))

(defultra "osSpTaskLoad" :ret :void :args ((tp-va :addr))
  (when (= (ultra-sp-copy-task cpu tp-va) 0) (ultra-decline))
  (ultra-charge 48)
  nil)

(defultra "osSpTaskStartGo" :ret :void :args ((tp-va :addr))
  (declare (ignore tp-va))
  ;; Clear HALT (bit 0), BROKE (bit 2), SIG0 (bit 9), SIG1 (bit 11), SIG2 (bit 13); set INTR_ON_BREAK (bit 8)
  ;; Wait: SP_STATUS write bits (src/sys/n64/sp.lisp):
  ;;   bit 0: clr halt, bit 2: clr broke, bit 8: set intr-on-break,
  ;;   bit 9: clr sig0, bit 11: clr sig1, bit 13: clr sig2 -> #x2B05
  (ultra-hw-io-write32 +pa-sp-status+ #x00002B05)
  (ultra-charge 16)
  nil)

(defultra "osSpTaskYield" :ret :void :args ()
  ;; Set SIG0 (SP_STATUS write bit 10 = #x0400) to request microcode yield
  (ultra-hw-io-write32 +pa-sp-status+ #x00000400)
  (ultra-charge 8)
  nil)

(defultra "osSpTaskYielded" :ret :u32 :args ((tp-va :addr))
  (let* ((st (ultra-hw-io-read32 +pa-sp-status+))
         (yielded (if (/= (logand st #x0100) 0) +os-task-yielded+ 0))) ; SIG1 = bit 8
    (declare (type u32 st yielded))
    (when (/= yielded 0)
      (let ((tpa (ultra-vtop-ram cpu tp-va +ostask-size+)))
        (declare (type u32 tpa))
        (unless (= tpa #xFFFFFFFF)
          (set-ostask-flags tpa (logior (ostask-flags tpa) +os-task-yielded+)))))
    (ultra-charge 10)
    yielded))

;; [ULTRALIB] src/io/dpgetstat.s: lui r, 0xA410; lw v0, 0x0C(r); jr ra; nop
(defultra "osDpGetStatus" :ret :u32 :args () :install :inline
  :patterns (((lui 8 #xA410) (lw 2 #x000C 8) (jr 31) (sll 0 0 0))
             ((lui 2 #xA410) (lw 2 #x000C 2) (jr 31) (sll 0 0 0)))
  (ultra-charge 4)
  (ultra-hw-io-read32 +pa-dpc-status+))

(defultra "osDpSetStatus" :ret :void :args ((status :u32))
  (ultra-hw-io-write32 +pa-dpc-status+ status)
  (ultra-charge 6)
  nil)

(defultra "osDpSetNextBuffer" :ret :i32 :args ((buf-va :addr) (size :u64))
  (let ((pa (ultra-vtop cpu buf-va))
        (sz (wrap 32 size)))
    (declare (type u32 pa sz))
    (ultra-charge 18)
    (if (= pa #xFFFFFFFF)
        #xFFFFFFFF
        (progn
          (ultra-hw-io-write32 +pa-dpc-start+ (logand pa #x00FFFFF8))
          (ultra-hw-io-write32 +pa-dpc-end+ (logand (wrap 32 (+ pa sz)) #x00FFFFF8))
          0))))

(defultra "osDpGetCounters" :ret :void :args ((arr-va :addr))
  (let ((apa (ultra-vtop-ram cpu arr-va 16)))
    (declare (type u32 apa))
    (when (/= apa #xFFFFFFFF)
      (ultra-wr32 (+ apa 0) (ultra-hw-io-read32 +pa-dpc-clock+))
      (ultra-wr32 (+ apa 4) (ultra-hw-io-read32 +pa-dpc-bufbusy+))
      (ultra-wr32 (+ apa 8) (ultra-hw-io-read32 +pa-dpc-pipebusy+))
      (ultra-wr32 (+ apa 12) (ultra-hw-io-read32 +pa-dpc-tmem+))))
  (ultra-charge 16)
  nil)
