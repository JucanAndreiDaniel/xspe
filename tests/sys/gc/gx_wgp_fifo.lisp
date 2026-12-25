;;;; gx_wgp_fifo.lisp - Regression tests for GC WGP/CP FIFO wrap, redirect, display-list, and breakpoint paths into XFB.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.gc)

(defun w16 (pa v) (gc-write16 pa v))
(defun r16 (pa) (gc-read16 pa))
(defun w32 (pa v) (gc-write32 pa v))
(defun r32 (pa) (gc-read32 pa))
(defun rd-cp32 (lo) (logior (ash (r16 (+ lo 2)) 16) (r16 lo)))
(defun put-bp (pa reg val)
  (gc-write8 pa #x61)
  (gc-write8 (+ pa 1) reg)
  (gc-write8 (+ pa 2) (ldb (byte 8 16) val))
  (gc-write8 (+ pa 3) (ldb (byte 8 8) val))
  (gc-write8 (+ pa 4) (ldb (byte 8 0) val)))

(gc-reset)
(w32 #x0C003000 #xFFFFFFFF)

;; Setup VI for a 16x1 progressive XFB at 00180000h and poke two red EFB pixels
(w16 #x0C002000 #x0016)       ; VTR: ACV=1, EQU=6
(w16 #x0C002002 #x0005)       ; DCR: ENB=1, NIN=1
(w16 #x0C002048 #x0101)       ; WPL=1 (16 px), STD=1 (32B)
(w32 #x0C00201C #x00180000)   ; TFBL: 00180000h
(w32 #x0C002024 #x00180000)   ; BFBL: 00180000h
(isa.gx:gx-poke-color *gx* 0 0 #xFFFF0000)
(isa.gx:gx-poke-color *gx* 1 0 #xFFFF0000)

;; 1. CP_FIFO_END = base + size - 4 (SDK GXInitFifoBase) must mask to 32-byte boundary so wrap does NOT read 28B past end
(dotimes (i 96) (gc-write8 (+ #x00100000 i) 0))
;; Plant a poison DRAW command (0x80, 3 vertices) right past the 64-byte ring at 00100040h
(gc-write8 #x00100040 #x80)
(gc-write8 #x00100041 #x00)
(gc-write8 #x00100042 #x03)
;; Burst at 00100020h (tail of ring): BP COPY_FROM/SIZE/TO/STRIDE/SCALE/FILTER
(put-bp #x00100020 #x49 #x000000)
(put-bp #x00100025 #x4A #x000001)
(put-bp #x0010002A #x4B (ash #x00180000 -5))
(put-bp #x0010002F #x4D #x000001)
(put-bp #x00100034 #x4E #x000100)
;; Wrapped burst at 00100000h: BP COPY (XFB) + TOKEN 1234h
(put-bp #x00100000 #x52 #x004003)
(put-bp #x00100005 #x47 #x001234)
(w32 #x00180000 0)
(w16 #x0C000002 #x0000)
(w16 #x0C000020 #x0000) (w16 #x0C000022 #x0010) ; BASE = 00100000
(w16 #x0C000024 #x003C) (w16 #x0C000026 #x0010) ; END  = 0010003C (base + 64 - 4)
(w16 #x0C000038 #x0020) (w16 #x0C00003A #x0010) ; RPTR = 00100020
(w16 #x0C000034 #x0020) (w16 #x0C000036 #x0010) ; WPTR = 00100020
(w16 #x0C000030 #x0040) (w16 #x0C000032 #x0000) ; DIST = 64 (full wrapped ring)
(w16 #x0C000002 #x0001)                         ; GPReadEnable=1 -> drains [00100020..00100040) then [00100000..00100020)
(format t "wrap-end4: xfb=~8,'0X px=~8,'0X tok=~4,'0X copies=~D draws=~D gap=~D rp=~8,'0X~%"
        (r32 #x00180000) (xfb-pixel 0 0) (r16 #x0C00100E)
        (isa.gx:fl-copies *gx*) (isa.gx:fl-draws *gx*)
        (isa.gx:gx-gap-count *gx* isa.gx:+gap-opcode+) (rd-cp32 #x0C000038))

;; 2. GXRedirectWriteGatherPipe (BASE=0, END=04000000h->0 on GC, WPTR=00120000h, GPLinkEnable=0)
;;    must write bursts linearly to RAM without wrapping to 0 or injecting raw bytes into GX
(w32 #x00000000 #xCAFEBABE)
(dotimes (i 64) (gc-write8 (+ #x00120000 i) 0))
(w16 #x0C000002 #x0001)       ; GPLinkEnable=0
(w32 #x0C00300C #x00000000)   ; PI_FIFO_BASE = 0
(w32 #x0C003010 #x04000000)   ; PI_FIFO_END  = 04000000h (masks to 0 on GC)
(w32 #x0C003014 #x00120000)   ; PI_FIFO_WPTR = 00120000h
;; Stream 64 bytes starting with 0x90000301 (a bogus DRAW opcode if misrouted to GX)
(w32 #x0C008000 #x90000301)
(dotimes (i 7) (w32 #x0C008000 (+ #x00112230 i)))
(w32 #x0C008000 #x00223344)
(dotimes (i 7) (w32 #x0C008000 (+ #x00445560 i)))
(format t "redirect: wp=~8,'0X w0=~8,'0X w8=~8,'0X lo=~8,'0X draws=~D gap=~D~%"
        (r32 #x0C003014) (r32 #x00120000) (r32 #x00120020) (r32 #x00000000)
        (isa.gx:fl-draws *gx*) (isa.gx:gx-gap-count *gx* isa.gx:+gap-opcode+))

;; 3. 32-byte GXBeginDisplayList (BASE=END=00130000h) records to RAM and sets GC wrap bit 26 (04000000h)
(dotimes (i 32) (gc-write8 (+ #x00130000 i) 0))
(w32 #x0C00300C #x00130000)
(w32 #x0C003010 #x0013001C)   ; base + 32 - 4 -> masks to 00130000h
(w32 #x0C003014 #x00130000)
(gc-write8 #x0C008000 #x61)
(w32 #x0C008000 #x4700BEEF)
(dotimes (i 27) (gc-write8 #x0C008000 0))
(format t "dl32: wp=~8,'0X ram=~8,'0X tok=~4,'0X~%"
        (r32 #x0C003014) (r32 #x00130000) (r16 #x0C00100E))

;; 4. Unlinked <= 64 KiB ring wraparound drained when WPTR_HI written before WPTR_LO (wptr < rptr)
(dotimes (i 96) (gc-write8 (+ #x00140000 i) 0))
(put-bp #x00140040 #x52 #x004003) ; XFB copy at tail
(put-bp #x00140000 #x47 #x004321) ; token at head
(w32 #x00180000 0)
(w16 #x0C000002 #x0000)
(w16 #x0C000020 #x0000) (w16 #x0C000022 #x0014) ; BASE = 00140000
(w16 #x0C000024 #x005C) (w16 #x0C000026 #x0014) ; END  = 0014005C (96B ring)
(w16 #x0C000038 #x0040) (w16 #x0C00003A #x0014) ; RPTR = 00140040
(w16 #x0C000034 #x0040) (w16 #x0C000036 #x0014) ; WPTR = 00140040
(w16 #x0C000030 #x0000) (w16 #x0C000032 #x0000)
(w16 #x0C000002 #x0001)                         ; GPReadEnable=1, GPLinkEnable=0
(w16 #x0C000036 #x0014)                         ; HI first (unchanged)
(w16 #x0C000034 #x0020)                         ; LO second -> wrapped WPTR 00140020 < RPTR 00140040
(format t "wrap-lo: xfb=~8,'0X tok=~4,'0X rp=~8,'0X~%"
        (r32 #x00180000) (r16 #x0C00100E) (rd-cp32 #x0C000038))

;; 5. Linked mode honors GPReadEnable=0 (buffers in RAM) and GPBPEnable=1 (stops at BP and raises BPInt)
(dotimes (i 64) (gc-write8 (+ #x00150000 i) 0))
(w16 #x0C000002 #x0000)
(w32 #x0C00300C #x00150000) (w32 #x0C003010 #x0015003C) (w32 #x0C003014 #x00150000)
(w16 #x0C000020 #x0000) (w16 #x0C000022 #x0015)
(w16 #x0C000024 #x003C) (w16 #x0C000026 #x0015)
(w16 #x0C000038 #x0000) (w16 #x0C00003A #x0015)
(w16 #x0C000034 #x0000) (w16 #x0C000036 #x0015)
(w16 #x0C000030 #x0000) (w16 #x0C000032 #x0000)
(w16 #x0C00003C #x0020) (w16 #x0C00003E #x0015) ; BP = 00150020
;; Paused linked mode (GPLinkEnable=1, GPReadEnable=0): burst 1 buffered in RAM
(w16 #x0C000002 #x0010)
(gc-write8 #x0C008000 #x61) (w32 #x0C008000 #x47007777)
(dotimes (i 27) (gc-write8 #x0C008000 0))
(let ((tok-paused (r16 #x0C00100E))
      (rp-paused (rd-cp32 #x0C000038))
      (wp-paused (rd-cp32 #x0C000034)))
  ;; Enable GPReadEnable | BPEnable | GPLinkEnable | BPIntEnable -> drains burst 1, hits BP at 00150020
  (w16 #x0C000002 #x0033)
  (let ((tok-bp (r16 #x0C00100E))
        (sr-bp (r16 #x0C000000))
        (cp-bp (ldb (byte 1 11) (r32 #x0C003000))))
    ;; Burst 2 written while stopped at BP must wait in RAM
    (gc-write8 #x0C008000 #x61) (w32 #x0C008000 #x47009999)
    (dotimes (i 27) (gc-write8 #x0C008000 0))
    (let ((tok-held (r16 #x0C00100E)))
      ;; Clear BPEnable -> drains burst 2
      (w16 #x0C000002 #x0011)
      (format t "linked-bp: paused=~4,'0X/~8,'0X/~8,'0X bp=~4,'0X/~4,'0X/~D held=~4,'0X post=~4,'0X/~8,'0X~%"
              tok-paused rp-paused wp-paused tok-bp sr-bp cp-bp tok-held
              (r16 #x0C00100E) (rd-cp32 #x0C000038)))))

(format t "err: unmapped=~D unknown=~D~%" *gc-unmapped* *io-unknown-count*)
