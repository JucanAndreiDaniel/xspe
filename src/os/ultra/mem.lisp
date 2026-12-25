;;;; mem.lisp - libultra cache ops, virtual/physical translation, TLB management, and OSRegion allocator.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Clean-room implementation of N64 libultra memory and MMU services
;;;; ([ULTRALIB] src/os/virtualtophysical.s, physicaltovirtual.s,
;;;; writebackdcache.s, writebackdcacheall.s, invaldcache.s, invalicache.s,
;;;; maptlb.s, unmaptlb.s, unmaptlball.s, settlbasid.s, getmemsize.c,
;;;; createregion.c, malloc.c, free.c, getregionbufcount.c,
;;;; getregionbufsize.c; [ZELDARET-OOT]).

(in-package :os.ultra)

;;; ---- virtual / physical translation (verified canonical patterns) --------------------------------

;; [ULTRALIB] src/os/virtualtophysical.s: KSEG0/KSEG1 mask 0x1FFFFFFF, else TLB probe
(defultra "osVirtualToPhysical" :ret :u32 :args ((vaddr :addr)) :install :inline
  :pattern ((lui 1 #x8000) (sltu 1 4 1) (bne 1 0 28) (sll 0 0 0)
            (lui 1 #xC000) (sltu 1 4 1) (beq 1 0 16) (sll 0 0 0)
            (lui 1 #x1FFF) (ori 1 1 #xFFFF) (and 2 4 1) (jr 31) (sll 0 0 0))
  (ultra-charge 10)
  (ultra-vtop cpu vaddr))

;; [ULTRALIB] src/os/physicaltovirtual.s: or v0, a0, 0x80000000; jr ra; nop
(defultra "osPhysicalToVirtual" :ret :addr :args ((paddr :u32)) :install :inline
  :pattern ((lui 1 #x8000) (or 2 4 1) (jr 31) (sll 0 0 0))
  (ultra-charge 4)
  (logior #x80000000 paddr))

;;; ---- cache operations ----------------------------------------------------------------------------
;;; In HLE mode VR4300 cache lines are not modelled (src/sys/n64/README.md); cache writebacks and
;;; invalidations are coherent no-ops that charge realistic instruction counts.

;; [ULTRALIB] src/os/writebackdcacheall.s: 8 KiB D-cache, 16-byte lines, cache 0x01 (Index Writeback Inv)
(defultra "osWritebackDCacheAll" :ret :void :args () :install :inline
  :pattern ((lui 8 #x8000) (addiu 9 0 #x2000) (addu 9 9 8) (addiu 9 9 -16)
            (cache 1 0 8) (sltu 1 8 9) (bne 1 0 -12) (addiu 8 8 16) (jr 31) (sll 0 0 0))
  (ultra-charge 1540)
  nil)

(defultra "osWritebackDCache" :ret :void :args ((vaddr :addr) (nbytes :i32))
  (declare (ignore vaddr))
  (let ((n (sext 32 nbytes)))
    (declare (type s32 n))
    (ultra-charge (if (<= n 0) 6 (+ 12 (* 3 (min 512 (ash (+ n 15) -4)))))))
  nil)

(defultra "osInvalDCache" :ret :void :args ((vaddr :addr) (nbytes :i32))
  (declare (ignore vaddr))
  (let ((n (sext 32 nbytes)))
    (declare (type s32 n))
    (ultra-charge (if (<= n 0) 6 (+ 12 (* 3 (min 512 (ash (+ n 15) -4)))))))
  nil)

(defultra "osInvalICache" :ret :void :args ((vaddr :addr) (nbytes :i32))
  (declare (ignore vaddr))
  (let ((n (sext 32 nbytes)))
    (declare (type s32 n))
    (ultra-charge (if (<= n 0) 6 (+ 12 (* 3 (min 512 (ash (+ n 31) -5)))))))
  nil)

;;; ---- VR4300 TLB management -----------------------------------------------------------------------

(defun ultra-tlb-entrylo (paddr global-bit)
  "Encode physical address PADDR (-1 = invalid) into a VR4300 EntryLo0/EntryLo1 word (C=3 cached, D=1, V=1)."
  (declare (type u32 paddr) (type u8 global-bit))
  (if (= paddr #xFFFFFFFF)
      global-bit
      (logior (logand (ash paddr -6) #x3FFFFFC0) #x1E global-bit)))

(defultra "osMapTLB" :ret :void
  :args ((index :i32) (pm :u32) (vaddr :addr) (evenpaddr :u32) (oddpaddr :u32) (asid :i32))
  (let* ((saved-hi (vr4300-cop0-read cpu 10))
         (g (if (= (sext 32 asid) -1) 1 0))
         (hi (logior (logand vaddr #xFFFFE000) (if (= g 1) 0 (logand asid #xFF))))
         (lo0 (ultra-tlb-entrylo evenpaddr g))
         (lo1 (ultra-tlb-entrylo oddpaddr g)))
    (declare (type u64 saved-hi) (type u8 g) (type u32 hi lo0 lo1))
    (vr4300-cop0-write cpu 0 (logand index 31))
    (vr4300-cop0-write cpu 5 pm)
    (vr4300-cop0-write cpu 10 (wrap 64 (sext 32 hi)))
    (vr4300-cop0-write cpu 2 lo0)
    (vr4300-cop0-write cpu 3 lo1)
    (vr4300-tlb-write cpu (wrap 8 (logand index 31)))
    (vr4300-cop0-write cpu 10 saved-hi))
  (ultra-charge 24)
  nil)

;; [ULTRALIB] src/os/unmaptlb.s: save EntryHi, write Index=a0, EntryHi=0x80000000, EntryLo0=0, EntryLo1=0, tlbwi, restore EntryHi
(defultra "osUnmapTLB" :ret :void :args ((index :i32))
  :pattern ((mfc0 8 10) (mtc0 4 0) (lui 9 #x8000) (mtc0 9 10) (mtc0 0 2) (mtc0 0 3)
            (sll 0 0 0) (tlbwi) (sll 0 0 0) (sll 0 0 0) (sll 0 0 0) (sll 0 0 0)
            (mtc0 8 10) (jr 31) (sll 0 0 0))
  (let ((saved-hi (vr4300-cop0-read cpu 10)))
    (declare (type u64 saved-hi))
    (vr4300-cop0-write cpu 0 (logand index 31))
    (vr4300-cop0-write cpu 10 #xFFFFFFFF80000000)
    (vr4300-cop0-write cpu 2 0)
    (vr4300-cop0-write cpu 3 0)
    (vr4300-tlb-write cpu (wrap 8 (logand index 31)))
    (vr4300-cop0-write cpu 10 saved-hi))
  (ultra-charge 15)
  nil)

;; [ULTRALIB] src/os/unmaptlball.s: unmaps entries 0..30 (entry 31 reserved for RDB)
(defultra "osUnmapTLBAll" :ret :void :args ()
  (let ((saved-hi (vr4300-cop0-read cpu 10)))
    (declare (type u64 saved-hi))
    (vr4300-cop0-write cpu 10 #xFFFFFFFF80000000)
    (vr4300-cop0-write cpu 2 0)
    (vr4300-cop0-write cpu 3 0)
    (dotimes (i 31)
      (vr4300-cop0-write cpu 0 i)
      (vr4300-tlb-write cpu i))
    (vr4300-cop0-write cpu 10 saved-hi))
  (ultra-charge 160)
  nil)

;; [ULTRALIB] src/os/settlbasid.s: mtc0 a0, EntryHi (10); jr ra; nop
(defultra "osSetTLBASID" :ret :void :args ((asid :i32)) :install :inline
  :pattern ((mtc0 4 10) (jr 31) (sll 0 0 0))
  (vr4300-cop0-write cpu 10 (logand asid #xFF))
  (ultra-charge 3)
  nil)

(defultra "osGetMemSize" :ret :u32 :args ()
  (ultra-charge 12)
  (ultra-hw-mem-size))

;;; ---- OSRegion fixed-block allocator ([ULTRALIB] src/os/createregion.c, malloc.c, free.c) ---------

(defun ultra-align-up (val align)
  "Round VAL up to the next multiple of power-of-two ALIGN."
  (declare (type u32 val align))
  (wrap 32 (logand (+ val (- align 1)) (wrap 32 (lognot (- align 1))))))

(defultra "osCreateRegion" :ret :addr
  :args ((start :addr) (length :u32) (buf-size :u32) (align-size :u32))
  (let* ((al (if (= align-size 0) 8 align-size))
         (bs (ultra-align-up (max buf-size 2) al))
         (hdr-end (ultra-align-up (wrap 32 (+ start +osregion-size+)) al))
         (end-va (wrap 32 (+ start length)))
         (rpa (ultra-vtop-ram cpu start +osregion-size+)))
    (declare (type u32 al bs hdr-end end-va rpa))
    (cond ((= rpa #xFFFFFFFF) (ultra-decline) 0)
          ((or (<= length +osregion-size+) (>= hdr-end end-va) (= bs 0))
           (ultra-charge 16)
           0)
          (t
           (let* ((avail (- end-va hdr-end))
                  (cnt (min (floor avail bs) #xFFFE))
                  (bpa (ultra-vtop-ram cpu hdr-end (* cnt bs))))
             (declare (type u32 avail cnt bpa))
             (cond ((or (= cnt 0) (= bpa #xFFFFFFFF))
                    (ultra-charge 16)
                    0)
                   (t
                    (set-osregion-start-buf rpa hdr-end)
                    (set-osregion-end-addr rpa (wrap 32 (+ hdr-end (* cnt bs))))
                    (set-osregion-buf-size rpa bs)
                    (set-osregion-buf-count rpa cnt)
                    (set-osregion-free-list rpa 0)
                    (set-osregion-align-sz rpa (wrap 16 al))
                    ;; Thread the singly-linked free list through the first u16 of each block
                    (dotimes (i cnt)
                      (ultra-wr16 (+ bpa (* i bs))
                                  (if (= (+ i 1) cnt) +buf-free-wo-next+ (wrap 16 (+ i 1)))))
                    (ultra-charge (+ 24 (* cnt 4)))
                    start)))))))

(defultra "osMalloc" :ret :addr :args ((region :addr))
  (let ((rpa (ultra-vtop-ram cpu region +osregion-size+)))
    (declare (type u32 rpa))
    (if (= rpa #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (let ((head (osregion-free-list rpa)))
          (declare (type u16 head))
          (ultra-charge 14)
          (if (= head +buf-free-wo-next+)
              0
              (let* ((bs (osregion-buf-size rpa))
                     (addr (wrap 32 (+ (osregion-start-buf rpa) (* head bs))))
                     (bpa (ultra-vtop-ram cpu addr 2)))
                (declare (type u32 bs addr bpa))
                (if (= bpa #xFFFFFFFF)
                    0
                    (progn
                      (set-osregion-free-list rpa (ultra-rd16 bpa))
                      addr))))))))

(defultra "osFree" :ret :void :args ((region :addr) (addr :addr))
  (let ((rpa (ultra-vtop-ram cpu region +osregion-size+)))
    (declare (type u32 rpa))
    (when (/= rpa #xFFFFFFFF)
      (let ((start (osregion-start-buf rpa))
            (end (osregion-end-addr rpa))
            (bs (osregion-buf-size rpa)))
        (declare (type u32 start end bs))
        (when (and (> bs 0) (>= addr start) (< addr end) (= (mod (- addr start) bs) 0))
          (let ((idx (wrap 16 (floor (- addr start) bs)))
                (bpa (ultra-vtop-ram cpu addr 2)))
            (declare (type u16 idx) (type u32 bpa))
            (unless (= bpa #xFFFFFFFF)
              (ultra-wr16 bpa (osregion-free-list rpa))
              (set-osregion-free-list rpa idx)))))))
  (ultra-charge 14)
  nil)

(defultra "osGetRegionBufCount" :ret :i32 :args ((region :addr))
  (let ((rpa (ultra-vtop-ram cpu region +osregion-size+)))
    (declare (type u32 rpa))
    (ultra-charge 6)
    (if (= rpa #xFFFFFFFF) 0 (osregion-buf-count rpa))))

(defultra "osGetRegionBufSize" :ret :i32 :args ((region :addr))
  (let ((rpa (ultra-vtop-ram cpu region +osregion-size+)))
    (declare (type u32 rpa))
    (ultra-charge 6)
    (if (= rpa #xFFFFFFFF) 0 (osregion-buf-size rpa))))
