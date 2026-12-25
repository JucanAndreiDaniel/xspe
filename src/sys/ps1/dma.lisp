;;;; dma.lisp - the DMA controller: seven channels between RAM and the devices, at 1F801080h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "DMA Channels": channel n has MADR (1F801080h + 10h n), BCR and
;;;; CHCR; DPCR (1F8010F0h, a master enable bit per channel, bit 4n+3) and
;;;; DICR (1F8010F4h) are shared. Channels: 0 MDEC in, 1 MDEC out, 2 GPU,
;;;; 3 CD-ROM, 4 SPU, 5 PIO, 6 OTC (the GPU's ordering table, cleared
;;;; backwards). A transfer starts when CHCR.24 is set (SyncMode 0 also
;;;; needs bit 28, which then clears), with its channel enabled in DPCR:
;;;; SyncMode 0 moves BCR words (0 = 10000h), 1 BS x BA words in blocks, 2
;;;; a linked list (a node's header: the next node in bits 0-23, its word
;;;; count in 24-31; the end marker has bit 23 set).
;;;;
;;;; Here a transfer moves its words at once (the devices are always ready:
;;;; no DREQ is modelled but the MDEC's data in, below), and completes after one cycle per word (at least
;;;; *DMA-MIN-CYCLES*), the SPU's after the access time its Delay/Size register gives (bus.lisp,
;;;; DMA-WORD-CYCLES): then CHCR.24 clears and, when DICR enables it
;;;; (bits 16+n and 23), flag 24+n sets; DICR.31 = bit 15 OR (bit 23 AND
;;;; flags), and its 0-to-1 transition raises IRQ3. MADR ends as the
;;;; manual says: unchanged in SyncMode 0, past the data in 1, the end
;;;; marker in 2.
;;;;
;;;; Who waits for the completion ("CPU Operation during DMA"): "Any read
;;;; access from RAM or I/O registers ... will stall the CPU until the DMA
;;;; is finished", and "the CPU operation resumes during periods when DMA
;;;; gets interrupted (ie. after SyncMode 1 blocks, after SyncMode 2 list
;;;; entries) (or in SyncMode 0 with Chopping enabled)", and it "can be
;;;; kept running when accessing only cache, scratchpad, COP0 and GTE".
;;;; So a burst (SyncMode 0 without chopping, CHCR.8) completes at its
;;;; event and holds the CPU's next read of RAM or a port, and its next
;;;; fetch that is no cache hit, until then (bus.lisp DMA-WAIT): the
;;;; instructions before run from the cache meanwhile. A console reads CHCR
;;;; 00000002h in the instruction after it started an OTC transfer of 8000h
;;;; words ([PS1TESTS] dma/otc-test, testOtcControlBitsAfterTransfer): that
;;;; load waits. The other transfers complete at an event, with the CPU
;;;; running: their periods, in which a console's CPU waits, are not
;;;; described.

(in-package :sys.ps1)

(declaim (type (simple-array (unsigned-byte 32) (7)) *dma-chcr*)
         (type (simple-array (unsigned-byte 64) (7)) *dma-done-at*)
         (type u32 *dma-min-cycles*))
(defparameter *dma-chcr* (make-array 7 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *dma-done-at* (make-array 7 :element-type '(unsigned-byte 64) :initial-element #xFFFFFFFFFFFFFFFF))
(defparameter *dma-min-cycles* 64)

;; the registers: the window's offsets are from 1F801080h
(defdevice dma :size #x80)
(defdevreg dma madr     (#x00 :count 7 :stride #x10) :var *dma-madr* :keep #xFFFFFF)
(defdevreg dma bcr      (#x04 :count 7 :stride #x10) :var *dma-bcr*)
(defdevreg dma chcr     (#x08 :count 6 :stride #x10) :place (aref *dma-chcr* i) :keep #x717F0703
  :write ((dma-chcr-written i (devreg dma chcr i))))
;; channel 6 (OTC) has its own bits, and its step is down (bit 1)
(defdevreg dma otc-chcr #x68 :place (aref *dma-chcr* 6) :keep #x51000000
  :write ((dma-chcr-written 6 (logior (devreg dma otc-chcr) 2))))
(defdevreg dma dpcr     #x70 :var *dpcr* :reset #x07654321
  :write ((dotimes (c 7) (dma-kick c))))
(defdevreg dma dicr     #x74 :var *dicr*
  :fields ((unknown 0 7) (force 15) (enable 16 7) (irq-enable 23) (flags 24 7 :w1c) (master 31 1 :ro))
  :write ((dicr-written old)))
(defdevreg dma x78      #x78 :access :ro :read #x7FFAC68B)
(defdevreg dma x7c      #x7C :access :ro :read #x00FFFFF7)
(define-device-access dma :read dma-read :write dma-write)

;; the devices' ends of the channels (defined in their files)
(declaim (notinline cdrom-dma-read mdec-dma-write mdec-dma-read spu-dma-write spu-dma-read))
(defun cdrom-dma-read () 0)            ; a word of the CD-ROM's data FIFO
(defun mdec-dma-write (w) (declare (type u32 w) (ignore w)) nil)
(defun mdec-dma-read () 0)
(defun spu-dma-write (w) (declare (type u32 w) (ignore w)) nil)
(defun spu-dma-read () 0)
;; the cycles a word of channel CH's transfer takes, TO-DEV 1 into the device (bus.lisp)
(declaim (notinline dma-word-cycles))
(defun dma-word-cycles (ch to-dev) (declare (type u8 ch to-dev) (ignore ch to-dev)) 1)

(defun dicr-master (d)
  "DICR.31 of the word D"
  (declare (type u32 d))
  (if (or (logbitp 15 d) (and (logbitp 23 d) (/= (logand d #x7F000000) 0))) 1 0))

(defun dicr-written (old)
  "DICR was written over OLD: bit 31 follows, and its rise raises the interrupt"
  (declare (type u32 old))
  (setq *dicr* (logior (logand *dicr* #x7FFFFFFF) (ash (dicr-master *dicr*) 31)))
  (when (and (= (dicr-master old) 0) (= (dicr-master *dicr*) 1)) (irq-raise +irq-dma+))
  nil)

(defun dma-finish (ch)
  "channel CH's transfer completes"
  (declare (type u8 ch))
  (setf (aref *dma-chcr* ch) (logand (aref *dma-chcr* ch) (lognot #x11000000)))
  (when (and (logbitp (+ 16 ch) *dicr*) (logbitp 23 *dicr*))
    (let ((old (dicr-master *dicr*)))
      (setq *dicr* (logior *dicr* (ash 1 (+ 24 ch))))
      (setq *dicr* (logior (logand *dicr* #x7FFFFFFF) (ash (dicr-master *dicr*) 31)))
      (when (and (= old 0) (= (dicr-master *dicr*) 1)) (irq-raise +irq-dma+))))
  nil)

(declaim (type u32 *dma-retry*))
(defparameter *dma-retry* 0)            ; channels whose device became ready: tried again at the event

(defun dma-schedule ()
  (let ((m (if (= *dma-retry* 0) ev-never *now*)))
    (declare (type u64 m))
    (dotimes (ch 7) (setq m (min m (aref *dma-done-at* ch))))
    (sched-at ev-dma m))
  nil)

(defun dma-retry (ch)
  "channel CH's device can now serve a transfer that waited (the MDEC's output)"
  (declare (type u8 ch))
  (setq *dma-retry* (logior *dma-retry* (ash 1 ch)))
  (dma-schedule))

(defun dma-event ()
  (dotimes (ch 7)
    (when (<= (aref *dma-done-at* ch) *now*)
      (setf (aref *dma-done-at* ch) ev-never)
      (dma-finish ch)))
  (let ((r *dma-retry*))
    (setq *dma-retry* 0)
    (dotimes (ch 7)
      (when (logbitp ch r) (dma-kick ch))))
  (dma-schedule))

(defmacro ram-word (a) `(ram-read32 (logand ,a #x1FFFFC)))

;;; ---- the GPU's drawing time ------------------------------------------------------------------
;;;
;;; The GPU draws in the time [BEETLEPSX] charges (psxgpu GPU-WORK, two units a CPU cycle) while its commands complete
;;; at once here: GPUSTAT.26 stays low from a command until that time has passed after the drawing before it, as a
;;; console's goes low while it draws ([PSXSPX] "GPU Status Register", "Ready Bits": bit 26 "is busy with command
;;; execution"). GP1(00h) and GP1(01h) end it, as [BEETLEPSX] does.

(declaim (type u64 *gpu-busy-until* *gpu-work-seen*))
(defparameter *gpu-busy-until* 0)       ; the cycle the drawing ends
(defparameter *gpu-work-seen* 0)        ; GPU-WORK when it was last added

(defun gpu-drawing-time ()
  "the drawing time the GPU's last words took, added to its busy time"
  (let ((w (gpu-work *gpu*)))
    (declare (type u64 w))
    (unless (= w *gpu-work-seen*)
      (setq *gpu-busy-until* (+ (max *now* *gpu-busy-until*) (ash (+ (- w *gpu-work-seen*) 1) -1))
            *gpu-work-seen* w)))
  nil)

;; the binary defines it again (show.lisp) to land GPU-owned VRAM before CPU reads or RMW transfers
(declaim (notinline ps1-vram-readback))
(defun ps1-vram-readback (x y w h)
  "ensure VRAM rectangle (X, Y, W, H) is CPU-readable before GP0(C0h)/GP0(80h)/masked-GP0(A0h); nothing without a presenter"
  (declare (type u32 x y w h) (ignore x y w h))
  nil)

(declaim (type u32 *ps1-rd-x* *ps1-rd-y* *ps1-rd-w* *ps1-rd-h*))
(defparameter *ps1-rd-x* 0)
(defparameter *ps1-rd-y* 0)
(defparameter *ps1-rd-w* 0)
(defparameter *ps1-rd-h* 0)

(defun ps1-gp0-write (w)
  "GP0 command/data word (1F801810h or DMA channel 2): land GPU-owned VRAM before GP0(80h) copy
   and mask-checked GP0(A0h) upload, and record the GP0(C0h) readback rectangle for ps1-gpu-read"
  (declare (type u32 w))
  (with-time-bucket-void (:draw)
    (when (= (gpu-mode *gpu*) 0)
      (let ((cnt (gpu-count *gpu*)))
        (declare (type u32 cnt))
        (when (> cnt 0)
          (let ((op (ash (aref (gpu-fifo *gpu*) 0) -29)))
            (declare (type u32 op))
            (cond
              ;; GP0(80h) MoveImage (4th word): land source rect (and dest rect when mask-bit test is on)
              ((and (= op 4) (= cnt 3))
               (let* ((w1 (aref (gpu-fifo *gpu*) 1))
                      (w2 (aref (gpu-fifo *gpu*) 2))
                      (sx (ldb (byte 10 0) w1)) (sy (ldb (byte 9 16) w1))
                      (dx (ldb (byte 10 0) w2)) (dy (ldb (byte 9 16) w2))
                      (ww (+ (logand (- (ldb (byte 16 0) w) 1) #x3FF) 1))
                      (hh (+ (logand (- (ldb (byte 16 16) w) 1) #x1FF) 1))
                      (gfx (gpu-gfx *gpu*)))
                 (declare (type u32 w1 w2 sx sy dx dy ww hh))
                 (ps1-vram-readback sx sy ww hh)
                 (when (= (gs mask-bit test) 1)
                   (ps1-vram-readback dx dy ww hh))))
              ;; GP0(A0h) LoadImage (3rd word): when mask-bit test is on, land dest rect for STP check
              ((and (= op 5) (= cnt 2))
               (let ((gfx (gpu-gfx *gpu*)))
                 (when (= (gs mask-bit test) 1)
                   (let* ((w1 (aref (gpu-fifo *gpu*) 1))
                          (dx (ldb (byte 10 0) w1)) (dy (ldb (byte 9 16) w1))
                          (ww (+ (logand (- (ldb (byte 16 0) w) 1) #x3FF) 1))
                          (hh (+ (logand (- (ldb (byte 16 16) w) 1) #x1FF) 1)))
                     (declare (type u32 w1 dx dy ww hh))
                     (ps1-vram-readback dx dy ww hh)))))
              ;; GP0(C0h) StoreImage (3rd word): record download rect for ps1-gpu-read
              ((and (= op 6) (= cnt 2))
               (let* ((w1 (aref (gpu-fifo *gpu*) 1))
                      (rx (ldb (byte 10 0) w1)) (ry (ldb (byte 9 16) w1))
                      (ww (+ (logand (- (ldb (byte 16 0) w) 1) #x3FF) 1))
                      (hh (+ (logand (- (ldb (byte 16 16) w) 1) #x1FF) 1)))
                 (declare (type u32 w1 rx ry ww hh))
                 (setq *ps1-rd-x* rx *ps1-rd-y* ry *ps1-rd-w* ww *ps1-rd-h* hh))))))))
    (gp0-write *gpu* w))
  nil)

(defun ps1-gpu-read ()
  "GPUREAD (1F801810h or DMA channel 2): land any GPU-owned VRAM overlapping an active GP0(C0h)
   download (including after an intervening GP0 draw), then read"
  (when (and (logbitp 27 (gpu-status *gpu*)) (> *ps1-rd-w* 0) (> *ps1-rd-h* 0))
    (ps1-vram-readback *ps1-rd-x* *ps1-rd-y* *ps1-rd-w* *ps1-rd-h*))
  (gpu-read *gpu*))

(defun dma-device-write (ch w)
  "word W from RAM to channel CH's device"
  (declare (type u8 ch) (type u32 w))
  (case ch
    (0 (mdec-dma-write w))
    (2 (host-ps1-gpu-record 0 w) (ps1-gp0-write w) (gpu-drawing-time))
    (4 (spu-dma-write w))
    (t nil))
  nil)

(defun dma-device-read (ch)
  "a word from channel CH's device to RAM"
  (declare (type u8 ch))
  (case ch
    (1 (mdec-dma-read))
    (2 (ps1-gpu-read))
    (3 (cdrom-dma-read))
    (4 (spu-dma-read))
    (t 0)))

(defun dma-run (ch)
  "channel CH's transfer, all of it -> the words moved"
  (declare (type u8 ch))
  (with-time-bucket-id ((case ch (2 +tb-draw+) ((0 1) +tb-media+) (4 +tb-audio+) (t +tb-none+)))
    (let* ((chcr (aref *dma-chcr* ch)) (to-dev (logbitp 0 chcr))
           (step (if (logbitp 1 chcr) -4 4)) (sync (bit-field chcr 9 2))
           (addr (logand (aref *dma-madr* ch) #xFFFFFC)) (bcr (aref *dma-bcr* ch)) (moved 0))
      (declare (type u32 addr) (type u64 moved) (type s32 step))
      (if (= sync 2)
          ;; a linked list: nodes until the end marker (bit 23 of the next pointer)
          (let ((guard 0))
            (declare (type u32 guard))
            (loop
              (let* ((hdr (ram-word addr)) (n (ash hdr -24)))
                (dotimes (k n)
                  (dma-device-write ch (ram-word (+ addr 4 (* 4 k)))))
                (setq moved (+ moved n 1) guard (+ guard 1))
                (when (or (logbitp 23 hdr) (> guard #x100000))
                  (setf (aref *dma-madr* ch) (logand hdr #xFFFFFF))
                  (return))
                (setq addr (logand hdr #x1FFFFC)))))
          (let ((words (if (= sync 0)
                           (if (= (logand bcr #xFFFF) 0) #x10000 (logand bcr #xFFFF))
                           (* (if (= (logand bcr #xFFFF) 0) #x10000 (logand bcr #xFFFF))
                              (if (= (ash bcr -16) 0) #x10000 (ash bcr -16))))))
            (declare (type u32 words))
            (if (= ch 6)
                ;; OTC: each entry links to the one before it; the last holds the end marker
                (dotimes (k words)
                  (ram-write32 (logand addr #x1FFFFC) (if (= k (- words 1)) #xFFFFFF (logand (- addr 4) #xFFFFFF)))
                  (setq addr (wrap 24 (- addr 4))))
                (if (and (= ch 0) (= sync 1))
                    (let* ((bs (if (= (logand bcr #xFFFF) 0) #x10000 (logand bcr #xFFFF)))
                           (ba (if (= (ash bcr -16) 0) #x10000 (ash bcr -16))) (done 0))
                      (declare (type u32 bs ba done))
                      (loop while (and (< done ba) (mdec-dreq0)) do
                        (dotimes (k bs)
                          (dma-device-write ch (ram-word addr))
                          (setq addr (wrap 24 (+ addr step))))
                        (setq done (+ done 1)))
                      (setq words (* done bs))
                      (when (< done ba)
                        (setq *dma-partial* 1)
                        (setf (aref *dma-madr* ch) addr (aref *dma-bcr* ch) (logior (ash (- ba done) 16) (logand bcr #xFFFF)))))
                    (dotimes (k words)
                      (if to-dev
                          (dma-device-write ch (ram-word addr))
                          (ram-write32 (logand addr #x1FFFFC) (dma-device-read ch)))
                      (setq addr (wrap 24 (+ addr step))))))
            (setq moved words)
            (when (and (= sync 1) (= *dma-partial* 0))
              (setf (aref *dma-madr* ch) addr (aref *dma-bcr* ch) (logand bcr #xFFFF)))))
      moved)))

(declaim (notinline mdec-dma-ready mdec-dreq0))
(defun mdec-dma-ready (words) (declare (type u32 words) (ignore words)) t)   ; mdec.lisp
(defun mdec-dreq0 () t)                                                    ; mdec.lisp

;; SyncMode 1 into the MDEC moves a block while the MDEC asks for data in ([PSXSPX] "MDEC Status Register":
;; DREQ0, off once "Last word received"): a transfer whose blocks outnumber the command's parameters (a count of
;; 0, 10000h blocks) stops there, busy, MADR and BCR where it is, and goes on when a command is written
(declaim (type u8 *dma-partial*))
(defparameter *dma-partial* 0)

(defun dma-words (ch)
  "the words channel CH's block transfer moves"
  (declare (type u8 ch))
  (let ((bcr (aref *dma-bcr* ch)))
    (* (if (= (logand bcr #xFFFF) 0) #x10000 (logand bcr #xFFFF))
       (if (= (bit-field (aref *dma-chcr* ch) 9 2) 0) 1 (if (= (ash bcr -16) 0) #x10000 (ash bcr -16))))))

(defun dma-start-p (ch)
  "channel CH's transfer can start: enabled, started, and its device asks
   for it (MDEC out: its FIFO holds the whole transfer)"
  (declare (type u8 ch))
  (let ((c (aref *dma-chcr* ch)))
    (and (logbitp (+ 3 (* 4 ch)) *dpcr*) (logbitp 24 c)
         (or (/= (bit-field c 9 2) 0) (logbitp 28 c))
         (= (aref *dma-done-at* ch) ev-never)
         (or (/= ch 1) (mdec-dma-ready (dma-words 1))))))

(defun dma-burst-p (ch)
  "channel CH's transfer is a burst that nothing interrupts: SyncMode 0 without chopping (CHCR.8)"
  (declare (type u8 ch))
  (let ((c (aref *dma-chcr* ch)))
    (and (= (bit-field c 9 2) 0) (not (logbitp 8 c)))))

(defun dma-kick (ch)
  "start channel CH's transfer if it is due; it completes at its event, and a burst holds the CPU's reads of RAM
   and the ports until then (*DMA-BUSY-UNTIL*, bus.lisp DMA-WAIT)"
  (declare (type u8 ch))
  (when (dma-start-p ch)
    (setf (aref *dma-chcr* ch) (logand (aref *dma-chcr* ch) (lognot #x10000000)))
    (setq *dma-partial* 0)
    (let* ((burst (dma-burst-p ch)) (n (dma-run ch))
           (cycles (max *dma-min-cycles* (* n (dma-word-cycles ch (if (logbitp 0 (aref *dma-chcr* ch)) 1 0))))))
      (declare (type u64 n cycles))
      (unless (= *dma-partial* 1)                     ; still busy: on at the MDEC's next command
        (setf (aref *dma-done-at* ch) (+ *now* cycles))
        (when burst (setq *dma-busy-until* (max *dma-busy-until* (+ *now* cycles))))
        (dma-schedule))))
  nil)

(defun dma-chcr-written (ch c)
  "CHCR of channel CH was written, and C is what it keeps"
  (declare (type u8 ch) (type u32 c))
  (when (and (logbitp 24 c) (/= (aref *dma-done-at* ch) ev-never))
    ;; started while its last transfer's end is pending: those words moved, and the program came to
    ;; this store through loads, which wait for that end ([PSXSPX] "CPU Operation during DMA")
    (setf (aref *dma-done-at* ch) ev-never)
    (dma-finish ch)
    (dma-schedule))
  (setf (aref *dma-chcr* ch) c)          ; after the end, which clears the start bits
  (dma-kick ch))
