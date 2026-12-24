;;;; io.lisp - the registers at 04000000h: the keypad, the interrupts, the wait states, POSTFLG and HALTCNT, what each read gives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; GBATEK's "GBA I/O Map" *(unverified)*. A register is a halfword here: a
;;;; byte's write merges into its halfword and a word's is two halfwords. The
;;;; window decodes 04000000h-040003FEh and the internal memory control at
;;;; 04000800h, both again every 64 KiB; nothing else answers there: a read
;;;; gives the open bus, a write is lost ([SCARLETNX-AGB] board.c, from mGBA).
;;;;
;;;; What a read gives ([SCARLETNX-AGB] board.c, from mGBA's test suite's
;;;; io-read on the console): GBA-IO's registers that read back, with their
;;;; unused bits 0; those that read 0 (the sound's unused halfwords,
;;;; DMAxCNT_L, a few past the serial port and the interrupts); the open bus
;;;; for every other one, the write-only ones (scrolls, the affine
;;;; parameters, the windows' edges, MOSAIC, BLDY, the FIFOs, the DMA
;;;; addresses) and the unused ones, whose writes are lost.
;;;;
;;;; The display's registers are gpu.lisp's (the 2D engine's), but DISPSTAT
;;;; and VCOUNT; the sound's apu.lisp's (the FIFOs take each access whole, a
;;;; word, a halfword or a byte); the DMA channels' dma.lisp's, the timers'
;;;; timers.lisp's: GBA-IO-MAP sends the display's and the sound's writes
;;;; there a byte at a time. The serial port's are kept here as written until
;;;; it is described. Each access first runs the board's events due by now
;;;; (RUN-EVENTS), so a timer's count, a DMA's end or an interrupt lands
;;;; within the instruction where the console has it.
;;;;
;;;; KEYINPUT (130h): 0 A, 1 B, 2 Select, 3 Start, 4 Right, 5 Left, 6 Up, 7
;;;; Down, 8 R, 9 L, a bit 0 while its key is held. KEYCNT (132h): the keys of
;;;; the keypad's interrupt, bit 14 on, bit 15 all of them held (AND), else any
;;;; (OR). WAITCNT (204h): bus.lisp's wait states; bit 15, the cartridge's
;;;; type, reads 0 (a GBA cartridge). POSTFLG (300h): bit 0, 1 after the
;;;; BIOS's boot. HALTCNT (301h, written): bit 7 0 halts the CPU until an
;;;; interrupt IE and IF share, 1 stops it until the keypad's, the serial
;;;; port's or the cartridge's (the display and the sound off: not described,
;;;; it halts as Halt does).

(in-package :sys.gba)

(defmacro io-reg (byte) `(aref *io* (ash ,byte -1)))

;;; ---- the registers by their offsets ----------------------------------------------------------------
;;; A register with a :read and no :place is a chip's, whose writes GBA-IO-MAP sends to the chip. One that a
;;; chip keeps as last written has that as its :place, which a byte's write merges into, and the chip stores it.

(defdevice gba-io :size #x400 :width 16 :order :le :lanes t :rest (open-bus 16 off))

;; the display's
(defdevreg gba-io dispcnt  (#x000 :count 2) :access :ro :read (gba-gpu-io-read (* 2 i))) ; and the green swap
(defdevreg gba-io dispstat #x004 :place *dispstat*
  :fields ((vblank 0 1 :ro) (hblank 1 1 :ro) (match 2 1 :ro) (vblank-irq 3) (hblank-irq 4) (match-irq 5) (line 8 8))
  :write ((vcount-match)))
(defdevreg gba-io vcount   #x006 :access :ro :place *vcount*)
(defdevreg gba-io bg01cnt  (#x008 :count 2) :access :ro :read (logand (gba-gpu-io-read (+ #x008 (* 2 i))) #xDFFF)) ; they do not wrap
(defdevreg gba-io bg23cnt  (#x00C :count 2) :access :ro :read (gba-gpu-io-read (+ #x00C (* 2 i))))
(defdevreg gba-io win-in-out (#x048 :count 2) :access :ro :read (logand (gba-gpu-io-read (+ #x048 (* 2 i))) #x3F3F))
(defdevreg gba-io bldcnt   #x050 :access :ro :read (logand (gba-gpu-io-read #x050) #x3FFF))
(defdevreg gba-io bldalpha #x052 :access :ro :read (logand (gba-gpu-io-read #x052) #x1F1F))

;; the sound's: the lengths and the restarts are write-only
(defdevreg gba-io sound1cnt-l #x060 :access :ro :read (apu-read #x060))
(defdevreg gba-io sound1cnt-h #x062 :access :ro :read (logand (apu-read #x062) #xFFC0))
(defdevreg gba-io sound1cnt-x #x064 :access :ro :read (apu-read #x064))
(defdevreg gba-io sound2cnt-l #x068 :access :ro :read (logand (apu-read #x068) #xFFC0))
(defdevreg gba-io sound2cnt-h #x06C :access :ro :read (apu-read #x06C))
(defdevreg gba-io sound3cnt-l #x070 :access :ro :read (apu-read #x070))
(defdevreg gba-io sound3cnt-h #x072 :access :ro :read (logand (apu-read #x072) #xE000))
(defdevreg gba-io sound3cnt-x #x074 :access :ro :read (apu-read #x074))
(defdevreg gba-io sound4cnt-l #x078 :access :ro :read (logand (apu-read #x078) #xFF00))
(defdevreg gba-io sound4cnt-h #x07C :access :ro :read (apu-read #x07C))
(defdevreg gba-io soundcnt-l  #x080 :access :ro :read (apu-read #x080))
(defdevreg gba-io soundcnt-h  #x082 :access :ro :read (logand (apu-read #x082) #x770F))
(defdevreg gba-io soundcnt-x  #x084 :access :ro :read (apu-read #x084) :moves t)
(defdevreg gba-io soundbias   #x088 :access :ro :read (apu-read #x088))
(defdevreg gba-io wave-ram    (#x090 :count 8) :access :ro :read (apu-read (+ #x090 (* 2 i))))
(defdevreg gba-io sound12-zero (#x066 :count 3 :stride 4) :access :ro :read 0)
(defdevreg gba-io sound34-zero (#x076 :count 3 :stride 4) :access :ro :read 0)
(defdevreg gba-io soundcnt-zero (#x086 :count 2 :stride 4) :access :ro :read 0)

;; the DMA channels': their addresses read the open bus, a count 0; the bits 0-4 of a control are not there, nor
;; the cartridge's request but in channel 3's
(defdevreg gba-io dmasad-l (#x0B0 :count 4 :stride 12) :access :ro :place (dma-written (+ #x0B0 (* 12 i)))
  :read (open-bus 16 0) :write ((dma-write (+ #x0B0 (* 12 i)) v)))
(defdevreg gba-io dmasad-h (#x0B2 :count 4 :stride 12) :access :ro :place (dma-written (+ #x0B2 (* 12 i)))
  :read (open-bus 16 2) :write ((dma-write (+ #x0B2 (* 12 i)) v)))
(defdevreg gba-io dmadad-l (#x0B4 :count 4 :stride 12) :access :ro :place (dma-written (+ #x0B4 (* 12 i)))
  :read (open-bus 16 0) :write ((dma-write (+ #x0B4 (* 12 i)) v)))
(defdevreg gba-io dmadad-h (#x0B6 :count 4 :stride 12) :access :ro :place (dma-written (+ #x0B6 (* 12 i)))
  :read (open-bus 16 2) :write ((dma-write (+ #x0B6 (* 12 i)) v)))
(defdevreg gba-io dmacnt-l (#x0B8 :count 4 :stride 12) :access :ro :place (dma-written (+ #x0B8 (* 12 i)))
  :read 0 :write ((dma-write (+ #x0B8 (* 12 i)) v)))
(defdevreg gba-io dma012cnt-h (#x0BA :count 3 :stride 12) :access :ro :place (dma-written (+ #x0BA (* 12 i)))
  :read (logand (dma-read (+ #x0BA (* 12 i))) #xF7E0) :write ((dma-write (+ #x0BA (* 12 i)) v)))
(defdevreg gba-io dma3cnt-h #x0DE :access :ro :place (dma-written #x0DE)
  :read (logand (dma-read #x0DE) #xFFE0) :write ((dma-write #x0DE v)))

;; the timers': the count is read, the reload written
(defdevreg gba-io tmcnt (#x100 :count 8) :access :ro :place (timer-written (+ #x100 (* 2 i)))
  :read (timer-read (+ #x100 (* 2 i))) :moves t :write ((timer-write (+ #x100 (* 2 i)) v)))

;; the serial port's, kept as written: SIOMULTI0-3 (SIODATA32), SIOCNT, SIOMLT-SEND; RCNT 8000h is the general purpose mode
(defdevreg gba-io sio     (#x120 :count 6) :place (io-reg (+ #x120 (* 2 i))))
(defdevreg gba-io rcnt    #x134 :place (io-reg #x134) :reset #x8000)
(defdevreg gba-io joycnt  #x140 :place (io-reg #x140))
(defdevreg gba-io joy     (#x150 :count 5) :place (io-reg (+ #x150 (* 2 i)))) ; JOY-RECV, JOY-TRANS, JOYSTAT
(defdevreg gba-io rcnt-zero    #x136 :access :ro :read 0)
(defdevreg gba-io joycnt-zero  #x142 :access :ro :read 0)
(defdevreg gba-io joystat-zero #x15A :access :ro :read 0)

;; the keypad, the interrupts, the wait states
(defdevreg gba-io keyinput #x130 :var *keyinput* :access :ro :reset #x3FF)
(defdevreg gba-io keycnt   #x132 :place (io-reg #x132) :write ((keypad-irq-check)))
(defdevreg gba-io ie       #x200 :place (ldb (byte 16 0) *ie*) :reset 0)
(defdevreg gba-io iflags   #x202 :place (ldb (byte 16 0) *if*) :reset 0 :fields ((raised 0 16 :w1c)))
;; the same value again changes no access's cycles, and keeps what the recompiler worked out from them
(defdevreg gba-io waitcnt  #x204 :place (io-reg #x204) :keep #x5FFF
  :write ((unless (= old (logand v #x5FFF)) (waitcnt-set v) (unit-set v))))
(defdevreg gba-io ime      #x208 :place (ldb (byte 16 0) *ime*) :keep 1 :reset 0)
(defdevreg gba-io irq-zero (#x206 :count 2 :stride 4) :access :ro :read 0)

(define-device-access gba-io :parts (gba-io-part-read gba-io-part-write))

;; 04000300h: a byte each, as a byte written to HALTCNT alone halts
(defdevice gba-power :size 4 :width 8)
(defdevreg gba-power postflg 0 :place (io-reg #x300) :keep 1 :reset 1)
(defdevreg gba-power haltcnt 1 :access :wo
  :write ((when (and (logbitp 7 v) (once 2))
            (say 0 "gba: HALTCNT asks for the stop mode (" (hex v 2) "): it halts as Halt does, the display and the sound kept on"))
          (setq *halted* 1)))
(define-device-access gba-power :parts (gba-power-part-read gba-power-part-write))

;; 04000800h as the BIOS leaves it: 256 KiB of EWRAM, 2 wait states
(defdevice gba-memcnt :size 4 :width 16 :order :le :lanes t)
(defdevreg gba-memcnt memcnt-lo 0 :var *memcnt-lo* :reset #x0020 :write ((memory-control-written)))
(defdevreg gba-memcnt memcnt-hi 2 :var *memcnt-hi* :reset #x0D00 :write ((memory-control-written)))
(define-device-access gba-memcnt :parts (gba-memcnt-part-read gba-memcnt-part-write))

(defun memory-control-written ()
  "bits 24-27: 15 less EWRAM's wait states ([GBATEK] \"Undocumented I/O Registers\")"
  (when (and (/= (bit-field *memcnt-hi* 8 4) 13) (once 3))
    (board-say 0 "04000800h asks for " (udec (- 15 (bit-field *memcnt-hi* 8 4)))
               " wait states of the work RAM: that is not described, and it keeps 2"))
  nil)

(defun keypad-irq-check ()
  "the keypad's interrupt, when KEYCNT asks for it and its keys are held as it says"
  (let ((cnt (io-reg #x132)))
    (declare (type u16 cnt))
    (when (= (bit-at cnt 14) 1)
      (let ((held (logand (logxor *keyinput* #x3FF) cnt #x3FF)) (want (logand cnt #x3FF)))
        (declare (type u16 held want))
        (when (if (= (bit-at cnt 15) 1) (and (/= want 0) (= held want)) (/= held 0))
          (board-irq-raise +irq-keypad+)))))
  nil)

;;; ---- the window ------------------------------------------------------------------------------------
;;; GBA-IO-BUS is the 16-bit bus to it: a word is two halfwords, the board brought to now before each.

(defbusmap gba-io-map (:bits 24 :order :le :sizes (8 16 32) :aligned t
                       :default (:read (open-bus (* 8 bytes) a) :write nil)
                       :for ((gba-io-bus :width 16 :before (run-events))))
  (memory-control (:decode #xFFFC #x0800) :width 16 :read gba-memcnt-part-read :write gba-memcnt-part-write)
  (power          #x300 4    :width 8 :read gba-power-part-read :write gba-power-part-write)
  (display        #x000 4    :width 8 :write (isa.nds2d:e2d-io-write *gba-2d* 8 a v))
  (display-planes #x008 #x58 :width 8 :write (isa.nds2d:e2d-io-write *gba-2d* 8 a v))
  (sound          #x060 #x40 :width 8 :write (apu-write8 a v))
  (registers      #x000 #x400 :width 16 :read gba-io-part-read :write gba-io-part-write))

(defun io-read (width a)
  (declare (type u8 width) (type u32 a))
  (case width
    (8 (gba-io-bus-read8 a))
    (16 (gba-io-bus-read16 a))
    (t (gba-io-bus-read32 a))))

(defun io-write (width a v)
  (declare (type u8 width) (type u32 a v))
  (case width
    (8 (gba-io-bus-write8 a (logand v #xFF)))
    (16 (gba-io-bus-write16 a (logand v #xFFFF)))
    (t (gba-io-bus-write32 a v)))
  nil)

;;; ---- the keys --------------------------------------------------------------------------------------

;; the GBA's ten buttons (KEYINPUT 4000130h, active low: A B Select Start Right Left Up Down R L)
;; solved onto *HID-CONTROLS* (src/lib/hid.lisp)
(defhid-pad gba-pad
  (a      :button :place (40 0)    :bit 0 :low t)
  (b      :button :place (30 10)   :bit 1 :low t)
  (select :button :place (-10 -5)  :bit 2 :low t :role :select)
  (start  :button :place (10 -5)   :bit 3 :low t :role :start)
  (right  :button :place (-20 0)   :bit 4 :low t)
  (left   :button :place (-40 0)   :bit 5 :low t)
  (up     :button :place (-30 -10) :bit 6 :low t)
  (down   :button :place (-30 10)  :bit 7 :low t)
  (r      :button :place (30 -30)  :bit 8 :low t)
  (l      :button :place (-30 -30) :bit 9 :low t))

(defun board-keys-update ()
  "the keys from the abstract HID state (slot 0), once a frame"
  (let ((s (host-hid-sample 0)))
    (declare (type u64 s))
    (setq *keyinput* (hid-pad-buttons gba-pad s 0)))
  (keypad-irq-check)
  nil)

(defun io-reset ()
  "the registers as the BIOS leaves them for the cartridge ([SCARLETNX-AGB] board.c, from mGBA): the
   display in forced blank, the serial port in its general purpose mode (RCNT 8000h), the sound's bias at
   its middle (SOUNDBIAS 200h), the affine backgrounds unscaled, POSTFLG 1"
  (dotimes (i 512) (setf (aref *io* i) 0))
  (gba-io-registers-reset) (gba-power-registers-reset) (gba-memcnt-registers-reset)
  (gba-gpu-reset)
  (gba-gpu-io-write #x000 #x0080 #xFFFF)
  (gba-gpu-io-write #x020 #x0100 #xFFFF) (gba-gpu-io-write #x026 #x0100 #xFFFF)
  (gba-gpu-io-write #x030 #x0100 #xFFFF) (gba-gpu-io-write #x036 #x0100 #xFFFF)
  (waitcnt-set 0)
  (unit-set 0)
  nil)
