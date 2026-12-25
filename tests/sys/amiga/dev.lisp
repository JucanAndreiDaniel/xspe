;;;; dev.lisp - unit tests for Amiga 500 Chip/Slow RAM, CIA-A/B, Paula, Agnus Blitter/Copper, Denise and Hunk loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

(defparameter *fail* 0)
(defun chk (name got want)
  (when (/= got want)
    (setq *fail* (+ *fail* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

(defun run-dev-tests ()
  (amiga-reset)
  ;; 1. Chip RAM & Slow RAM
  (ami-write32 #x001000 #xCAFEBABE)
  (chk "chip-ram" (ami-read32 #x001000) #xCAFEBABE)
  (ami-write32 #xC00100 #x12345678)
  (chk "slow-ram" (ami-read32 #xC00100) #x12345678)

  ;; 2. Paula SET/CLR DMACON, INTENA/INTREQ and IPL priority routing
  (ami-write16 #xDFF096 #x83C0)         ; SET DMAEN|BPLEN|COPEN|BLTEN
  (chk "dmacon-set" (ami-read16 #xDFF002) #x03C0)
  (ami-write16 #xDFF096 #x0040)         ; CLR BLTEN
  (chk "dmacon-clr" (ami-read16 #xDFF002) #x0380)
  (ami-write16 #xDFF09A #xC020)         ; SET INTEN|VERTB
  (ami-write16 #xDFF09C #x8020)         ; SET VERTB req
  (chk "paula-ipl3" (m68k-irq *cpu*) 3)
  (ami-write16 #xDFF09C #x0020)         ; CLR VERTB req
  (chk "paula-ipl0" (m68k-irq *cpu*) 0)

  ;; 3. CIA-A timer underflow -> Paula PORTS (Level 2)
  (ami-write16 #xDFF09A #xC008)         ; SET INTEN|PORTS
  (ami-write8 #xBFE401 30)              ; TALO = 30
  (ami-write8 #xBFE501 0)               ; TAHI = 0
  (ami-write8 #xBFED01 #x81)            ; ICR enable TA
  (ami-write8 #xBFEE01 #x11)            ; CRA start + force load
  (cia-step-line)                       ; 45 ticks >= 30 -> underflow!
  (chk "cia-ports-ipl2" (m68k-irq *cpu*) 2)
  (chk "cia-icr" (logand (ami-read8 #xBFED01) #x81) #x81)
  (ami-write16 #xDFF09C #x0008)

  ;; 4. Agnus Blitter: copy A->D (minterm F0h) and cookie-cut (CAh)
  (ami-write16 #x020000 #xA55A)
  (ami-write16 #x020002 #x1234)
  (ami-write16 #xDFF040 #x09F0)         ; USEA|USED, LF=F0h (D=A)
  (ami-write16 #xDFF042 #x0000)
  (ami-write16 #xDFF044 #xFFFF) (ami-write16 #xDFF046 #xFFFF)
  (ami-write16 #xDFF050 #x0002) (ami-write16 #xDFF052 #x0000) ; BLTAPT=020000h
  (ami-write16 #xDFF054 #x0002) (ami-write16 #xDFF056 #x0100) ; BLTDPT=020100h
  (ami-write16 #xDFF064 0) (ami-write16 #xDFF066 0)
  (ami-write16 #xDFF058 #x0042)         ; 1 row x 2 words
  (chk "blit-copy0" (ami-read16 #x020100) #xA55A)
  (chk "blit-copy1" (ami-read16 #x020102) #x1234)
  ;; Cookie-cut: A=0F0Fh, B=FFFFh, C=5555h -> (A&B)|(~A&C) = 0F0F | 5050 = 5F5Fh
  (ami-write16 #x020200 #x0F0F)
  (ami-write16 #x020210 #xFFFF)
  (ami-write16 #x020220 #x5555)
  (ami-write16 #xDFF040 #x0FCA)         ; USEA|B|C|D, LF=CAh
  (ami-write16 #xDFF050 #x0002) (ami-write16 #xDFF052 #x0200)
  (ami-write16 #xDFF04C #x0002) (ami-write16 #xDFF04E #x0210)
  (ami-write16 #xDFF048 #x0002) (ami-write16 #xDFF04A #x0220)
  (ami-write16 #xDFF054 #x0002) (ami-write16 #xDFF056 #x0230)
  (ami-write16 #xDFF058 #x0041)         ; 1 row x 1 word
  (chk "blit-cookie" (ami-read16 #x020230) #x5F5F)
  (chk "blits-cnt" *blits-run* 2)

  ;; 5. Copper raster split + Denise 1-bitplane scanline render
  (ami-write16 #x018000 #x0180) (ami-write16 #x018002 #x000F) ; MOVE COLOR00, blue
  (ami-write16 #x018004 #x6401) (ami-write16 #x018006 #xFF00) ; WAIT line 100
  (ami-write16 #x018008 #x0180) (ami-write16 #x01800A #x0F00) ; MOVE COLOR00, red
  (ami-write16 #x01800C #xFFFF) (ami-write16 #x01800E #xFFFE) ; END
  (ami-write16 #xDFF080 #x0001) (ami-write16 #xDFF082 #x8000) ; COP1LC = 018000h
  (ami-write16 #xDFF096 #x8380)         ; DMAEN|BPLEN|COPEN
  (ami-write16 #xDFF100 #x1200)         ; 1 bitplane
  (ami-write16 #xDFF182 #x0FFF)         ; COLOR01 = white
  (ami-write16 #xDFF0E0 #x0002) (ami-write16 #xDFF0E2 #x0400) ; BPL1PT = 020400h
  (ami-write8  #x020400 #x80)           ; pixel (0,0) = 1
  (copper-start-frame)
  (loop for vpos from 44 to 100 do
    (copper-step-line vpos)
    (denise-render-line vpos))
  (chk "denise-px0" (screen-pixel 0 0) #xFFFFFF)
  (chk "denise-bg-top" (screen-pixel 1 0) #x0000FF)
  (chk "denise-bg-split" (screen-pixel 1 (- 100 44)) #xFF0000)
  (chk "denise-id" (ami-read16 #xDFF07C) #x00FF)
  (chk "unmapped-zero" (wrap 32 *ami-unmapped*) 0)

  (format t "amiga_dev: ~D failures~%" *fail*))

(run-dev-tests)
