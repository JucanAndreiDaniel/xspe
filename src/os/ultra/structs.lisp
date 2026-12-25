;;;; structs.lisp - big-endian N64 libultra ABI struct layouts and OS constants.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Exact MIPS-O32 big-endian structure layouts and constants derived from
;;;; [ULTRALIB] (include/PR/os_*.h, ultra64.h) and [ZELDARET-OOT]
;;;; (include/ultra64/*.h). All pointers are 32-bit guest virtual addresses
;;;; (u32); 64-bit fields (OSTime, GPR/FPR slots in __OSThreadContext) are
;;;; 8-byte aligned.

(in-package :os.ultra)

;;; ---- OS thread states & priorities ([ULTRALIB] os_thread.h) -------------------------------------

(defconstant +os-state-stopped+ 1)
(defconstant +os-state-runnable+ 2)
(defconstant +os-state-running+ 4)
(defconstant +os-state-waiting+ 8)

(defconstant +os-priority-idle+ 0)
(defconstant +os-priority-appmax+ 127)
(defconstant +os-priority-pimgr+ 150)
(defconstant +os-priority-vimgr+ 254)
(defconstant +os-priority-rmon+ 250)
(defconstant +os-priority-max+ 255)

;;; ---- OS message queue flags & event IDs ([ULTRALIB] os_message.h) --------------------------------

(defconstant +os-mesg-noblock+ 0)
(defconstant +os-mesg-block+ 1)

(defconstant +os-event-sw1+ 0)
(defconstant +os-event-sw2+ 1)
(defconstant +os-event-cart+ 2)
(defconstant +os-event-counter+ 3)
(defconstant +os-event-sp+ 4)
(defconstant +os-event-si+ 5)
(defconstant +os-event-ai+ 6)
(defconstant +os-event-vi+ 7)
(defconstant +os-event-pi+ 8)
(defconstant +os-event-dp+ 9)
(defconstant +os-event-cpu-break+ 10)
(defconstant +os-event-sp-break+ 11)
(defconstant +os-event-fault+ 12)
(defconstant +os-event-threadstatus+ 13)
(defconstant +os-event-prenmi+ 14)
(defconstant +os-num-events+ 15)

;;; ---- OS interrupt masks ([ULTRALIB] os_internal.h, rcp.h) ----------------------------------------
;;; OSIntMask packs CPU SR.IM (bits 15..8) in bits 15..8 and RCP MI_MASK (bits 5..0) shifted left 16
;;; in bits 21..16.

(defconstant +os-im-none+ #x00000001)
(defconstant +os-im-sw1+ #x00000501)
(defconstant +os-im-sw2+ #x00000601)
(defconstant +os-im-cart+ #x00000C01)
(defconstant +os-im-prenmi+ #x00001401)
(defconstant +os-im-rcp+ #x00000401)
(defconstant +os-im-counter+ #x00008401)
(defconstant +os-im-cpu+ #x0000FF01)
(defconstant +os-im-sp+ #x00010401)
(defconstant +os-im-si+ #x00020401)
(defconstant +os-im-ai+ #x00040401)
(defconstant +os-im-vi+ #x00080401)
(defconstant +os-im-pi+ #x00100401)
(defconstant +os-im-dp+ #x00200401)
(defconstant +os-im-all+ #x003FFF01)
(defconstant +sr-imask+ #x0000FF00)
(defconstant +sr-ie+ #x00000001)
(defconstant +sr-cu1+ #x20000000)
(defconstant +sr-fr+ #x04000000)
(defconstant +rcp-imask-shift+ 16)

;;; ---- PI / VI / Cont / EEPROM / PFS / SP / DP constants -------------------------------------------

(defconstant +os-read+ 0)
(defconstant +os-write+ 1)
(defconstant +os-mesg-pri-normal+ 0)
(defconstant +os-mesg-pri-high+ 1)
(defconstant +pi-domain1+ 0)
(defconstant +pi-domain2+ 1)
(defconstant +device-type-cart+ 0)
(defconstant +device-type-bulk+ 1)
(defconstant +device-type-64dd+ 2)
(defconstant +device-type-sram+ 3)

(defconstant +os-tv-pal+ 0)
(defconstant +os-tv-ntsc+ 1)
(defconstant +os-tv-mpal+ 2)

;; VI special feature bits (osViSetSpecialFeatures)
(defconstant +os-vi-gamma-on+ #x0001)
(defconstant +os-vi-gamma-off+ #x0002)
(defconstant +os-vi-gamma-dither-on+ #x0004)
(defconstant +os-vi-gamma-dither-off+ #x0008)
(defconstant +os-vi-divot-on+ #x0010)
(defconstant +os-vi-divot-off+ #x0020)
(defconstant +os-vi-dither-filter-on+ #x0040)
(defconstant +os-vi-dither-filter-off+ #x0080)

;; Controller & EEPROM & PFS constants ([ULTRALIB] os_cont.h, os_pfs.h)
(defconstant +maxcontrollers+ 4)
(defconstant +cont-type-normal+ #x0005)
(defconstant +cont-card-on+ #x01)
(defconstant +cont-card-pull+ #x02)
(defconstant +cont-addr-crc-er+ #x04)
(defconstant +cont-no-response-error+ #x08)

(defconstant +eeprom-type-4k+ 1)
(defconstant +eeprom-type-16k+ 2)
(defconstant +eeprom-block-size+ 8)

(defconstant +pfs-err-nopack+ 1)
(defconstant +pfs-err-new-pack+ 2)
(defconstant +pfs-err-inconsistent+ 3)
(defconstant +pfs-err-contrfail+ 4)
(defconstant +pfs-err-invalid+ 5)
(defconstant +pfs-err-bad-data+ 6)
(defconstant +pfs-data-full+ 7)
(defconstant +pfs-dir-full+ 8)
(defconstant +pfs-err-exist+ 9)
(defconstant +pfs-err-id-fatal+ 10)
(defconstant +pfs-err-device+ 11)
(defconstant +pfs-initialized+ #x1)
(defconstant +pfs-motor-initialized+ #x8)
(defconstant +pfs-page-size+ 256)
(defconstant +pfs-max-files+ 16)
(defconstant +pfs-first-data-page+ 5)
(defconstant +pfs-total-pages+ 128)
(defconstant +pfs-eof+ 1)
(defconstant +pfs-not-used+ 3)

;; SP task types & flags ([ULTRALIB] sptask.h)
(defconstant +m-gfxtask+ 1)
(defconstant +m-audtask+ 2)
(defconstant +m-vidtask+ 3)
(defconstant +m-jpgtask+ 4)
(defconstant +os-task-yielded+ #x0001)
(defconstant +os-task-dp-wait+ #x0002)
(defconstant +os-task-loadable+ #x0004)
(defconstant +sp-ucode-size+ #x1000)
(defconstant +sp-ucode-data-size+ #x0800)

;; Physical RCP MMIO base addresses ([N64BREW] "Memory map")
(defconstant +pa-sp-dmem+ #x04000000)
(defconstant +pa-sp-imem+ #x04001000)
(defconstant +pa-sp-mem-addr+ #x04040000)
(defconstant +pa-sp-dram-addr+ #x04040004)
(defconstant +pa-sp-rd-len+ #x04040008)
(defconstant +pa-sp-wr-len+ #x0404000C)
(defconstant +pa-sp-status+ #x04040010)
(defconstant +pa-sp-dma-busy+ #x04040018)
(defconstant +pa-sp-pc+ #x04080000)
(defconstant +pa-dpc-start+ #x04100000)
(defconstant +pa-dpc-end+ #x04100004)
(defconstant +pa-dpc-current+ #x04100008)
(defconstant +pa-dpc-status+ #x0410000C)
(defconstant +pa-dpc-clock+ #x04100010)
(defconstant +pa-dpc-bufbusy+ #x04100014)
(defconstant +pa-dpc-pipebusy+ #x04100018)
(defconstant +pa-dpc-tmem+ #x0410001C)
(defconstant +pa-mi-mode+ #x04300000)
(defconstant +pa-mi-intr+ #x04300008)
(defconstant +pa-mi-mask+ #x0430000C)
(defconstant +pa-vi-ctrl+ #x04400000)
(defconstant +pa-vi-origin+ #x04400004)
(defconstant +pa-vi-width+ #x04400008)
(defconstant +pa-vi-v-intr+ #x0440000C)
(defconstant +pa-vi-v-current+ #x04400010)
(defconstant +pa-vi-burst+ #x04400014)
(defconstant +pa-vi-v-sync+ #x04400018)
(defconstant +pa-vi-h-sync+ #x0440001C)
(defconstant +pa-vi-leap+ #x04400020)
(defconstant +pa-vi-h-video+ #x04400024)
(defconstant +pa-vi-v-video+ #x04400028)
(defconstant +pa-vi-v-burst+ #x0440002C)
(defconstant +pa-vi-x-scale+ #x04400030)
(defconstant +pa-vi-y-scale+ #x04400034)
(defconstant +pa-ai-dram+ #x04500000)
(defconstant +pa-ai-len+ #x04500004)
(defconstant +pa-ai-control+ #x04500008)
(defconstant +pa-ai-status+ #x0450000C)
(defconstant +pa-ai-dacrate+ #x04500010)
(defconstant +pa-ai-bitrate+ #x04500014)
(defconstant +pa-pi-dram+ #x04600000)
(defconstant +pa-pi-cart+ #x04600004)
(defconstant +pa-pi-rd-len+ #x04600008)
(defconstant +pa-pi-wr-len+ #x0460000C)
(defconstant +pa-pi-status+ #x04600010)
(defconstant +pa-pi-dom1-lat+ #x04600014)
(defconstant +pa-pi-dom1-pwd+ #x04600018)
(defconstant +pa-pi-dom1-pgs+ #x0460001C)
(defconstant +pa-pi-dom1-rls+ #x04600020)
(defconstant +pa-pi-dom2-lat+ #x04600024)
(defconstant +pa-pi-dom2-pwd+ #x04600028)
(defconstant +pa-pi-dom2-pgs+ #x0460002C)
(defconstant +pa-pi-dom2-rls+ #x04600030)

;; OS boot info addresses in low RDRAM ([ULTRALIB] os_internal.h, boot.lisp)
(defconstant +pa-os-tv-type+ #x00000300)
(defconstant +pa-os-rom-type+ #x00000304)
(defconstant +pa-os-rom-base+ #x00000308)
(defconstant +pa-os-reset-type+ #x0000030C)
(defconstant +pa-os-cic-id+ #x00000310)
(defconstant +pa-os-version+ #x00000314)
(defconstant +pa-os-mem-size+ #x00000318)

;; Region allocator sentinel ([ULTRALIB] region.h)
(defconstant +buf-free-wo-next+ #xFFFF)

;;; ---- OSThread (0x1B0 bytes; context at 0x020..0x1AF) ---------------------------------------------

(def-ultra-struct osthread #x1B0
  (next     #x000 32)
  (priority #x004 32)
  (queue    #x008 32)
  (tlnext   #x00C 32)
  (state    #x010 16)
  (flags    #x012 16)
  (id       #x014 32)
  (fp       #x018 32)
  (thprof   #x01C 32)
  ;; __OSThreadContext (0x020..0x1AF): GPR 1..25 at 0x020..0x0E0, GPR 28..31 at 0x0E8..0x100
  (ctx-at   #x020 64)
  (ctx-v0   #x028 64)
  (ctx-v1   #x030 64)
  (ctx-a0   #x038 64)
  (ctx-a1   #x040 64)
  (ctx-a2   #x048 64)
  (ctx-a3   #x050 64)
  (ctx-t0   #x058 64)
  (ctx-t1   #x060 64)
  (ctx-t2   #x068 64)
  (ctx-t3   #x070 64)
  (ctx-t4   #x078 64)
  (ctx-t5   #x080 64)
  (ctx-t6   #x088 64)
  (ctx-t7   #x090 64)
  (ctx-s0   #x098 64)
  (ctx-s1   #x0A0 64)
  (ctx-s2   #x0A8 64)
  (ctx-s3   #x0B0 64)
  (ctx-s4   #x0B8 64)
  (ctx-s5   #x0C0 64)
  (ctx-s6   #x0C8 64)
  (ctx-s7   #x0D0 64)
  (ctx-t8   #x0D8 64)
  (ctx-t9   #x0E0 64)
  (ctx-gp   #x0E8 64)
  (ctx-sp   #x0F0 64)
  (ctx-s8   #x0F8 64)
  (ctx-ra   #x100 64)
  (ctx-lo   #x108 64)
  (ctx-hi   #x110 64)
  (ctx-sr   #x118 32)
  (ctx-pc   #x11C 32)
  (ctx-cause #x120 32)
  (ctx-badvaddr #x124 32)
  (ctx-rcp  #x128 32)
  (ctx-fpcsr #x12C 32))

(defconstant +osthread-ctx-fp0+ #x130 "first of 16 64-bit FPR pairs (fp0, fp2, ..., fp30) in OSThreadContext")

;;; ---- OSMesgQueue (0x18 bytes) --------------------------------------------------------------------

(def-ultra-struct osmq #x18
  (mtqueue    #x00 32)
  (fullqueue  #x04 32)
  (validcount #x08 32)
  (first      #x0C 32)
  (msgcount   #x10 32)
  (msg        #x14 32))

;;; ---- OSTimer (0x20 bytes) ------------------------------------------------------------------------

(def-ultra-struct ostimer #x20
  (next     #x00 32)
  (prev     #x04 32)
  (interval #x08 64)
  (value    #x10 64)
  (mq       #x18 32)
  (msg      #x1C 32))

;;; ---- OSIoMesg (0x18 bytes) -----------------------------------------------------------------------

(def-ultra-struct osiomesg #x18
  (type     #x00 16)
  (pri      #x02 8)
  (status   #x03 8)
  (retqueue #x04 32)
  (dramaddr #x08 32)
  (devaddr  #x0C 32)
  (size     #x10 32)
  (pihandle #x14 32))

;;; ---- OSPiHandle (0x74 bytes) ---------------------------------------------------------------------

(def-ultra-struct ospihandle #x74
  (next        #x00 32)
  (type        #x04 8)
  (latency     #x05 8)
  (pagesize    #x06 8)
  (relduration #x07 8)
  (pulse       #x08 8)
  (domain      #x09 8)
  (baseaddress #x0C 32)
  (speed       #x10 32))

;;; ---- OSViMode (0x50 bytes) -----------------------------------------------------------------------

(def-ultra-struct osvimode #x50
  (type       #x00 8)
  (ctrl       #x04 32)
  (width      #x08 32)
  (burst      #x0C 32)
  (vsync      #x10 32)
  (hsync      #x14 32)
  (leap       #x18 32)
  (hstart     #x1C 32)
  (xscale     #x20 32)
  (vcurrent   #x24 32)
  (f0-origin  #x28 32)
  (f0-yscale  #x2C 32)
  (f0-vstart  #x30 32)
  (f0-vburst  #x34 32)
  (f0-vintr   #x38 32)
  (f1-origin  #x3C 32)
  (f1-yscale  #x40 32)
  (f1-vstart  #x44 32)
  (f1-vburst  #x48 32)
  (f1-vintr   #x4C 32))

;;; ---- OSContStatus (0x04 bytes) & OSContPad (0x06 bytes) ------------------------------------------

(def-ultra-struct oscontstatus #x04
  (type   #x00 16)
  (status #x02 8)
  (errno  #x03 8))

(def-ultra-struct oscontpad #x06
  (button  #x00 16)
  (stick-x #x02 8)
  (stick-y #x03 8)
  (errno   #x04 8))

;;; ---- OSPfs (0x68 bytes) & OSPfsState (0x20 bytes) ------------------------------------------------

(def-ultra-struct ospfs #x68
  (status           #x00 32)
  (queue            #x04 32)
  (channel          #x08 32)
  (version          #x4C 32)
  (dir-size         #x50 32)
  (inode-table      #x54 32)
  (minode-table     #x58 32)
  (dir-table        #x5C 32)
  (inode-start-page #x60 32)
  (banks            #x64 8)
  (activebank       #x65 8))

(defconstant +ospfs-id-off+ #x0C)
(defconstant +ospfs-label-off+ #x2C)

(def-ultra-struct ospfsstate #x20
  (file-size    #x00 32)
  (game-code    #x04 32)
  (company-code #x08 16))

(defconstant +ospfsstate-ext-off+ #x0A)
(defconstant +ospfsstate-game-off+ #x0E)

;;; ---- OSTask (0x40 bytes) -------------------------------------------------------------------------

(def-ultra-struct ostask #x40
  (type            #x00 32)
  (flags           #x04 32)
  (ucode-boot      #x08 32)
  (ucode-boot-size #x0C 32)
  (ucode           #x10 32)
  (ucode-size      #x14 32)
  (ucode-data      #x18 32)
  (ucode-data-size #x1C 32)
  (dram-stack      #x20 32)
  (dram-stack-size #x24 32)
  (output-buff     #x28 32)
  (output-buff-sz  #x2C 32)
  (data-ptr        #x30 32)
  (data-size       #x34 32)
  (yield-data-ptr  #x38 32)
  (yield-data-size #x3C 32))

;;; ---- OSRegion (0x14 bytes) -----------------------------------------------------------------------

(def-ultra-struct osregion #x14
  (start-buf #x00 32)
  (end-addr  #x04 32)
  (buf-size  #x08 32)
  (buf-count #x0C 32)
  (free-list #x10 16)
  (align-sz  #x12 16))
