;;;; iopk2.lisp - more of the IOP kernel as HLE: dmacman, vblank, thfpool, thvpool, modload, secrman, timrman, cdvdman,
;;;; ioman.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The libraries the games' modules import past the first ones (iopk.lisp,
;;;; iopthr.lisp, iopsif.lisp), each as ps2sdk's header and reimplementation
;;;; describe it [PS2SDK] (iop/system/dmacman, vblank, threadman/thfpool.c,
;;;; threadman/thvpool.c, heaplib, modload, timrman; iop/security/secrman;
;;;; iop/cdvd/cdvdman; iop/system/ioman), library numbers 11 to 18 and 20:
;;;;
;;;; - dmacman (11): the DMA controller's registers through iopcpu.lisp's
;;;;   register file: a channel's MADR, BCR, CHCR, TADR (channels 0-6 at
;;;;   #x1F801080, 7-12 at #x1F801500), DPCR/DPCR2/DPCR3 (a channel's
;;;;   priority in its nibble's bits 0-2, enabled by bit 3; the CPU at DPCR
;;;;   bit 28, USB at DPCR2 bit 24), DICR/DICR2; sceSetSliceDMA(ch, addr,
;;;;   size, count, dir): MADR addr & #xFFFFFF, BCR size | count << 16, CHCR
;;;;   dir | #x200 (and #x40000000 to memory); sceStartDMA sets CHCR's bit 24.
;;;; - vblank (12): WaitVblankStart and WaitVblankEnd wait for the next
;;;;   edge of the IOP's VBLANK lines (0 and 11), whose handlers are vblank's
;;;;   own, intrman entries a module may release and take: vblank.c sets its
;;;;   flag's bit at the edge and clears it at once.
;;;; - thfpool (13): fixed-size block pools in sysmem memory (from the top
;;;;   with attribute #x200), their free blocks a ring in the blocks' first
;;;;   words, taken from the front and given back at the back.
;;;; - thvpool (20): variable-size pools, each a heaplib heap laid out in
;;;;   the pool's memory (from the top with attribute #x200) as heaplib keeps
;;;;   it; AllocateVpl waits for a FreeVpl that makes room (thvpool's
;;;;   section below).
;;;; - modload (14): SetCheckKelfPathCallback taken; ReferModuleStatus(id,
;;;;   status) fills ModuleStatus (xmodload.h: the name, version, state
;;;;   flags as modload.c keeps them, id, entry, gp, text address, text, data
;;;;   and bss sizes); GetModuleIdList(ids, room, count) and
;;;;   GetModuleIdListByName(name, ids, room, count) list ids from ids[0], as
;;;;   [PLAY] does, newest first, as loadcore.c's RegisterModule links them,
;;;;   from the modules loaded here (the console's own ROM modules are the
;;;;   HLE's libraries, with no id); SearchModuleByName(name) the highest id
;;;;   of that name, or KE_UNKNOWN_MODULE (-202); a module whose entry
;;;;   answered NO_RESIDENT_END is gone.
;;;; - secrman (15): the memory card handlers kept; SecrAuthCard answers 1,
;;;;   what a console answers for its own card (the HLE's MCSERV stands for
;;;;   the cards).
;;;; - timrman (16): the counters of iopcnt.lisp as timrman.c hands them out:
;;;;   AllocHardTimer searches 2, 5, 4, 3, 0, 1 for a free one that takes the
;;;;   clock, the width and the prescale (5 is threadman's from the boot), its
;;;;   id the counter + 1 in bits 28-31 and its address >> 4; SetupHardTimer,
;;;;   SetTimerHandler and StartHardTimer write its MODE and TARGET; timrman's
;;;;   handler on the counter's line calls the one SetTimerHandler gave, whose
;;;;   result is the next target (0 stops the counter).
;;;; - cdvdman (17): reads of the disc's sectors to IOP memory at once,
;;;;   sceCdSync done, the disk type, ready, the status paused, the clock,
;;;;   sceCdSearchFile. cdvdman holds the CDVD line (2): a read's end raises
;;;;   it, and its handler calls the callback sceCdCallback gave with the
;;;;   read's code (1), in the interrupt, as cdvdman.c does.
;;;; - ioman (18): open, close, read, write, lseek of cdrom0: files through
;;;;   the disc (the HLE's FILEIO descriptors); AddDrv and DelDrv keep a
;;;;   module's device, whose files are not reached through ioman yet (an
;;;;   open of one answers -19, said once and counted).
;;;; A function the games do not import answers -1, said (iopk.lisp).

(in-package :sys.ps2)

(defconstant +tsw-vblank+ 9)

;;; ---- dmacman ---------------------------------------------------------------------------------

(defun iop-dma-ch-reg (ch r)
  "the register file's index of channel CH's register R (0 MADR, 1 BCR, 2 CHCR, 3 TADR), or 65"
  (declare (type (unsigned-byte 32) ch r))
  (cond ((< ch 7) (+ (* 4 ch) r))
        ((< ch 13) (+ 32 (* 4 (- ch 7)) r))
        (t 65)))

(defun iop-dma-nibble-reg (ch)
  "the register file's index of channel CH's priority nibble: DPCR (word 28), DPCR2 (60) or DPCR3 (64); 65 none"
  (declare (type (unsigned-byte 32) ch))
  (cond ((< ch 7) 28) ((< ch 13) 60) ((< ch 16) 64) ((= ch 67) 28) ((= ch 85) 60) (t 65)))

(defun iop-dma-nibble-shift (ch)
  "the shift of channel CH's priority nibble in its register (the CPU 28, USB 24)"
  (declare (type (unsigned-byte 32) ch))
  (cond ((< ch 7) (* 4 ch)) ((< ch 13) (* 4 (- ch 7))) ((< ch 16) (* 4 (- ch 13))) ((= ch 67) 28) ((= ch 85) 24) (t 0)))

(defun iop-dmacman (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)) (a3 (iop-gpr 7)))
    (declare (type (unsigned-byte 32) a0 a1 a2 a3))
    (case fn
      ((4 6 8 10) (let ((i (iop-dma-ch-reg a0 (ash (- fn 4) -1))))              ; dmac_ch_set_madr/bcr/chcr/tadr
                    (unless (= i 65) (iop-dma-write i a1)) (iop-return 0)))
      ((5 7 9 11) (let ((i (iop-dma-ch-reg a0 (ash (- fn 5) -1))))
                    (iop-return (if (= i 65) 0 (aref *iop-dma* i)))))
      ((14 16 18 20 22 24 26)                                                   ; dpcr dpcr2 dpcr3 dicr dicr2 157C 1578
       (iop-dma-write (case fn (14 28) (16 60) (18 64) (20 29) (22 61) (24 63) (t 62)) a0) (iop-return 0))
      ((15 17 19 21 23 25 27)
       (iop-return (aref *iop-dma* (case fn (15 28) (17 60) (19 64) (21 29) (23 61) (25 63) (t 62)))))
      (28 (if (or (>= a0 13) (= a0 6))                                           ; sceSetSliceDMA
              (iop-return 0)
              (progn (iop-dma-write (iop-dma-ch-reg a0 0) (logand a1 #xFFFFFF))
                     (iop-dma-write (iop-dma-ch-reg a0 1) (logior (logand a2 #xFFFF) (wrap 32 (ash a3 16))))
                     (let ((dir (iop-mem32 (+ (iop-gpr 29) 16))))
                       (iop-dma-write (iop-dma-ch-reg a0 2) (logior (logand dir 1) #x200 (if (= dir 0) #x40000000 0))))
                     (iop-return 1))))
      (32 (let ((i (iop-dma-ch-reg a0 2)))                                      ; sceStartDMA
            (unless (= i 65) (iop-dma-write i (logior (aref *iop-dma* i) #x1000000))) (iop-return 0)))
      ((33 34 35) (let ((r (iop-dma-nibble-reg a0)) (sh (iop-dma-nibble-shift a0)))   ; priority, enable, disable
                    (unless (= r 65)
                      (let ((v (aref *iop-dma* r)))
                        (iop-dma-write r (case fn
                                           (33 (logior (logand v (lognot (ash 7 sh))) (ash (logand a1 7) sh)))
                                           (34 (logior v (ash 8 sh)))
                                           (t (logand v (lognot (ash 8 sh))))))))
                    (iop-return 0)))
      (t (iop-not-there "dmacman" fn))))
  nil)

;;; ---- vblank ----------------------------------------------------------------------------------

(defun iop-vblank-intr (which)
  "vblank's handler of the VBLANK start (WHICH 0) or end (1) line, at its trap: the threads waiting for it ready;
   it returns 1, which keeps the line on"
  (declare (type (unsigned-byte 32) which))
  (loop for i from 1 below +iop-thr-max+ do
    (when (and (= (aref *ithr-status* i) +ths-wait+) (= (aref *ithr-wtype* i) +tsw-vblank+)
               (= (aref *ithr-wid* i) which))
      (iop-release i 0)))
  (iop-set-gpr 2 1)
  (mips-reset *iop* +iop-trap-return+)
  nil)

(defun iop-vblank (fn)
  (declare (type (unsigned-byte 16) fn))
  (case fn
    ((4 5) (if (= *iop-in-intr* 1)                                             ; WaitVblankStart, WaitVblankEnd
               (iop-return (wrap 32 +ke-illegal-context+))
               (iop-wait +tsw-vblank+ (- fn 4) 0)))
    (t (iop-not-there "vblank" fn)))
  nil)

;;; ---- thfpool ---------------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 32) (32)) *fpl-used* *fpl-mem* *fpl-bsize* *fpl-blocks* *fpl-size*
               *fpl-tail* *fpl-free* *fpl-attr* *fpl-option*))
(defsrv *fpl-used* 32) (defsrv *fpl-mem* 32) (defsrv *fpl-bsize* 32) (defsrv *fpl-blocks* 32) (defsrv *fpl-size* 32)
(defsrv *fpl-tail* 32) (defsrv *fpl-free* 32) (defsrv *fpl-attr* 32) (defsrv *fpl-option* 32)

(defun iop-fpl-give (k block)
  "BLOCK back to pool K's ring, at the back (thfpool.c's fpl_block_free)"
  (declare (type (unsigned-byte 32) k block))
  (let ((tail (aref *fpl-tail* k)))
    (if (= tail 0)
        (iop-mem-write32 block block)
        (progn (iop-mem-write32 block (iop-mem32 tail)) (iop-mem-write32 tail block)))
    (setf (aref *fpl-tail* k) block (aref *fpl-free* k) (+ (aref *fpl-free* k) 1)))
  nil)

(defun iop-thfpool (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)))
    (declare (type (unsigned-byte 32) a0 a1))
    (if (= *iop-in-intr* 1)
        (iop-return (wrap 32 +ke-illegal-context+))
        (case fn
          (4 (let* ((attr (iop-mem32 a0)) (bs (iop-mem32 (+ a0 8))) (n (iop-mem32 (+ a0 12)))  ; CreateFpl(param)
                    (k 32) (bsize (* 4 (ceiling bs 4))))
               (declare (type (unsigned-byte 32) attr bs n k bsize))
               (dotimes (j 32) (when (and (= k 32) (= (aref *fpl-used* j) 0)) (setq k j)))
               (cond ((/= (logand attr (lognot #x203)) 0) (iop-return (wrap 32 +ke-illegal-attr+)))
                     ((or (= bs 0) (= n 0)) (iop-return (wrap 32 -427)))
                     ((= k 32) (iop-return (wrap 32 +ke-no-memory+)))
                     (t (let ((mem (iop-alloc (ash (logand attr #x200) -9) (* bsize n) 0)))
                          (if (= mem 0)
                              (iop-return (wrap 32 +ke-no-memory+))
                              (progn
                                (setf (aref *fpl-used* k) 1 (aref *fpl-mem* k) mem (aref *fpl-bsize* k) bs
                                      (aref *fpl-blocks* k) n (aref *fpl-size* k) (* bsize n) (aref *fpl-tail* k) 0
                                      (aref *fpl-free* k) 0 (aref *fpl-attr* k) attr (aref *fpl-option* k) (iop-mem32 (+ a0 4)))
                                (dotimes (b n) (iop-fpl-give k (+ mem (* b bsize))))
                                (iop-return (+ k 1)))))))))
          (5 (if (or (= a0 0) (> a0 32) (= (aref *fpl-used* (- a0 1)) 0))       ; DeleteFpl
                 (iop-return (wrap 32 -412))
                 (progn (iop-free (aref *fpl-mem* (- a0 1))) (setf (aref *fpl-used* (- a0 1)) 0) (iop-return 0))))
          (7 (if (or (= a0 0) (> a0 32) (= (aref *fpl-used* (- a0 1)) 0))       ; pAllocateFpl
                 (iop-return (wrap 32 -412))
                 (let* ((k (- a0 1)) (tail (aref *fpl-tail* k)))
                   (if (= tail 0)
                       (iop-return (wrap 32 +ke-no-memory+))
                       (let ((head (iop-mem32 tail)))
                         (if (= head tail)
                             (setf (aref *fpl-tail* k) 0)
                             (iop-mem-write32 tail (iop-mem32 head)))
                         (setf (aref *fpl-free* k) (- (aref *fpl-free* k) 1))
                         (iop-return head))))))
          (9 (if (or (= a0 0) (> a0 32) (= (aref *fpl-used* (- a0 1)) 0))       ; FreeFpl(id, block)
                 (iop-return (wrap 32 -412))
                 (let ((k (- a0 1)))
                   (if (or (< a1 (aref *fpl-mem* k)) (>= a1 (+ (aref *fpl-mem* k) (aref *fpl-size* k))))
                       (iop-return (wrap 32 -426))
                       (progn (iop-fpl-give k a1) (iop-return 0))))))
          (t (iop-not-there "thfpool" fn)))))
  nil)

;;; ---- thvpool and heaplib ---------------------------------------------------------------------
;;;
;;; A variable-size pool is a heaplib heap of the pool's size in sysmem memory, laid out in the guest's
;;; memory as heaplib keeps it ([PS2SDK] heaplib.c, from SDK 1.3.4's module), so blocks land where a console's
;;; land and its sizes come out as a console's ([PS2AUTOTESTS] kernel/iop/vpool):
;;;   the heap: +0 its key (its address + 1), +4 its flags, +8 its chunk list (one chunk: thvpool never grows it)
;;;   the chunk, at +16: +0 its key (its address - 1), +4 its size, +8 the 8-byte units in use, +12 the free
;;;   fragment the last search ended at, +16 the first fragment; a fragment is its next fragment's address (the
;;;   chunk's, while in use) then its size in units, its first unit that header
;;; thvpool's own ([PS2SDK] thvpool.c): the size a pool's ReferVplStatus gives is its heap's free size at its
;;; creation; a heap sysmem could not give is no heap, whose sizes are -4, and the pool is made all the same. Its
;;; memory comes from the top with attribute #x200, as thfpool's.

(defconstant +tsw-vpl+ 6)
(defconstant +ke-unknown-vplid+ -411)
(defconstant +ke-illegal-memsize+ -427)

(declaim (type (simple-array (unsigned-byte 32) (32)) *vpl-used* *vpl-heap* *vpl-attr* *vpl-option* *vpl-size*))
(defsrv *vpl-used* 32) (defsrv *vpl-heap* 32) (defsrv *vpl-attr* 32) (defsrv *vpl-option* 32) (defsrv *vpl-size* 32)

(defun heap-chunk-prepare (c size)
  "heaplib's HeapPrepare: chunk C of SIZE bytes, one free fragment and the end's zero-size one (none below #x29)"
  (declare (type (unsigned-byte 32) c size))
  (when (>= size #x29)
    (let* ((units (ash (wrap 32 (- size 16)) -3)) (end (wrap 32 (+ c 8 (* 8 units)))))
      (declare (type (unsigned-byte 32) units end))
      (iop-mem-write32 c (wrap 32 (- c 1))) (iop-mem-write32 (+ c 4) size) (iop-mem-write32 (+ c 8) 0)
      (iop-mem-write32 (+ c 12) (+ c 16))
      (iop-mem-write32 (+ c 16) end) (iop-mem-write32 (+ c 20) (wrap 32 (- units 1)))
      (iop-mem-write32 end (+ c 16)) (iop-mem-write32 (wrap 32 (+ end 4)) 0)))
  nil)

(defun heap-frag-next (a) "fragment A's next" (declare (type (unsigned-byte 32) a)) (iop-mem32 a))

(defun heap-frag-units (a)
  "fragment A's size in 8-byte units"
  (declare (type (unsigned-byte 32) a))
  (iop-mem32 (wrap 32 (+ a 4))))

(defun heap-frag-end (a)
  "the address past fragment A"
  (declare (type (unsigned-byte 32) a))
  (wrap 32 (+ a (* 8 (heap-frag-units a)))))

(defun heap-chunk-ok (c)
  (declare (type (unsigned-byte 32) c))
  (and (/= c 0) (= (iop-mem32 c) (wrap 32 (- c 1)))))

(defun heap-chunk-alloc (c n)
  "heaplib's chunk allocation of N bytes in chunk C: the first fragment large enough, from the one after the last
   search's, cut at its top -> the block's address, or 0"
  (declare (type (unsigned-byte 32) c n))
  (if (not (heap-chunk-ok c))
      0
      (let* ((want (+ (ash (if (< n 8) 15 (wrap 32 (+ n 7))) -3) 1)) (last (iop-mem32 (+ c 12))) (prev last)
             (f (iop-mem32 prev)) (units 0))
        (declare (type (unsigned-byte 32) want last prev f units))
        (loop
          (setq units (heap-frag-units f))
          (when (>= (sext 32 units) (sext 32 want)) (return))
          (setq prev f)
          (when (= f last) (return-from heap-chunk-alloc 0))
          (setq f (iop-mem32 f)))
        (if (= units want)
            (iop-mem-write32 prev (iop-mem32 f))
            (progn (iop-mem-write32 (wrap 32 (+ f 4)) (wrap 32 (- units want)))
                   (setq f (heap-frag-end f))
                   (iop-mem-write32 (wrap 32 (+ f 4)) want)))
        (iop-mem-write32 (+ c 12) prev)
        (iop-mem-write32 f c)
        (iop-mem-write32 (+ c 8) (wrap 32 (+ (iop-mem32 (+ c 8)) (heap-frag-units f))))
        (wrap 32 (+ f 8)))))

(defun heap-chunk-free (c ptr)
  "heaplib's chunk free of the block at PTR in chunk C, joined to the free fragments beside it -> 0, or -4 (no
   chunk), -1 (no block of this chunk), -2 (outside it), -3 (it overlaps a free fragment)"
  (declare (type (unsigned-byte 32) c ptr))
  (cond ((not (heap-chunk-ok c)) (wrap 32 -4))
        ((= ptr 0) (wrap 32 -1))
        (t
         (let ((h (wrap 32 (- ptr 8))))
           (declare (type (unsigned-byte 32) h))
           (cond ((or (/= (iop-mem32 h) c) (<= (sext 32 (heap-frag-units h)) 0)) (wrap 32 -1))
                 ((or (< h (+ c 16)) (>= h (wrap 32 (+ c (iop-mem32 (+ c 4)))))) (wrap 32 -2))
                 (t
                  ;; the free fragment F before H in address order (heap_chunk_do_iterate's walk): 20 when H must
                  ;; also end before F's next, 21 when F is the last fragment and H past it, 3 a block freed twice
                  (let ((f (iop-mem32 (+ c 12))) (to 0))
                    (declare (type (unsigned-byte 32) f to))
                    (if (and (< f h) (< h (heap-frag-next f)))
                        (setq to 20)
                        (loop
                          (when (= h f) (setq to 3) (return))
                          (let ((f2 (heap-frag-next f)))
                            (declare (type (unsigned-byte 32) f2))
                            ;; heaplib's tests in its order: F not below its next and H below that: 20; F below
                            ;; its next, or at or past H: the next fragment; else 21
                            (cond ((and (>= f (heap-frag-next f)) (< h (heap-frag-next f))) (setq to 20) (return))
                                  ((or (< f (heap-frag-next f)) (>= f h))
                                   (setq f f2)
                                   (unless (or (>= f2 h) (>= h (heap-frag-next f2))) (setq to 20) (return)))
                                  (t (setq to 21) (return))))))
                    (cond ((= to 3) (wrap 32 -3))
                          ((and (= to 20) (< (heap-frag-next f) (heap-frag-end h))) (wrap 32 -3))
                          ((and (< f h) (< h (heap-frag-end f))) (wrap 32 -3))
                          (t
                           (iop-mem-write32 (+ c 8) (wrap 32 (- (iop-mem32 (+ c 8)) (heap-frag-units h))))
                           (let ((next (heap-frag-end h)))
                             (declare (type (unsigned-byte 32) next))
                             (if (or (/= next (heap-frag-next f)) (<= (sext 32 (heap-frag-units next)) 0))
                                 (iop-mem-write32 h (heap-frag-next f))
                                 (progn (iop-mem-write32 (wrap 32 (+ h 4))
                                                         (wrap 32 (+ (heap-frag-units h) (heap-frag-units next))))
                                        (iop-mem-write32 h (heap-frag-next (heap-frag-next f))))))
                           (if (= h (heap-frag-end f))
                               (progn (iop-mem-write32 (wrap 32 (+ f 4))
                                                       (wrap 32 (+ (heap-frag-units f) (heap-frag-units h))))
                                      (iop-mem-write32 f (heap-frag-next h)))
                               (iop-mem-write32 f h))
                           (iop-mem-write32 (+ c 12) f)
                           0)))))))))

(defun heap-free-size (heap)
  "heaplib's HeapTotalFreeSize: the bytes its chunk has free, past the headers -> that, or -4 with no heap"
  (declare (type (unsigned-byte 32) heap))
  (if (or (= heap 0) (/= (iop-mem32 heap) (wrap 32 (+ heap 1))))
      (wrap 32 -4)
      (let ((c (+ heap 16)))
        (wrap 32 (* 8 (- (ash (wrap 32 (- (iop-mem32 (+ c 4)) 16)) -3) (iop-mem32 (+ c 8)) 1))))))

(defun heap-create (size mode)
  "heaplib's CreateHeap(SIZE) with no growth, its memory from sysmem's MODE (0 the lowest, 1 the highest) -> the
   heap, or 0"
  (declare (type (unsigned-byte 32) size mode))
  (let* ((n (logand (wrap 32 (+ size 3)) #xFFFFFFFC)) (heap (iop-alloc mode n 0)))
    (declare (type (unsigned-byte 32) n heap))
    (unless (= heap 0)
      (iop-mem-write32 heap (+ heap 1)) (iop-mem-write32 (+ heap 4) mode)
      (iop-mem-write32 (+ heap 8) (+ heap 8)) (iop-mem-write32 (+ heap 12) (+ heap 8))
      (heap-chunk-prepare (+ heap 16) (wrap 32 (- n 16))))
    heap))

(defun heap-alloc (heap n)
  (declare (type (unsigned-byte 32) heap n))
  (if (or (= heap 0) (/= (iop-mem32 heap) (wrap 32 (+ heap 1)))) 0 (heap-chunk-alloc (+ heap 16) n)))

(defun heap-free (heap ptr)
  "heaplib's FreeHeapMemory -> 0, -4 with no heap, -1 when PTR is no block of it"
  (declare (type (unsigned-byte 32) heap ptr))
  (cond ((or (= heap 0) (/= (iop-mem32 heap) (wrap 32 (+ heap 1)))) (wrap 32 -4))
        ((= (heap-chunk-free (+ heap 16) ptr) 0) 0)
        (t (wrap 32 -1))))

(defun heap-delete (heap)
  (declare (type (unsigned-byte 32) heap))
  (when (and (/= heap 0) (= (iop-mem32 heap) (wrap 32 (+ heap 1))))
    (iop-mem-write32 heap 0) (iop-mem-write32 (+ heap 16) 0)
    (iop-free heap))
  nil)

(defun iop-vpl-waiters (k)
  "the threads waiting in AllocateVpl on pool K"
  (declare (type (unsigned-byte 32) k))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop for i from 1 below +iop-thr-max+ do
      (when (and (= (aref *ithr-status* i) +ths-wait+) (= (aref *ithr-wtype* i) +tsw-vpl+) (= (aref *ithr-wid* i) k))
        (setq n (+ n 1))))
    n))

(defun iop-thvpool (fn)
  (declare (type (unsigned-byte 16) fn))
  (let* ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (k (if (and (>= a0 1) (<= a0 32) (= (aref *vpl-used* (- a0 1)) 1)) a0 0))
         (heap (if (= k 0) 0 (aref *vpl-heap* (- k 1)))))
    (declare (type (unsigned-byte 32) a0 a1 k heap))
    (cond
      ((or (< fn 4) (= fn 10) (> fn 12)) (iop-not-there "thvpool" fn))
      ((/= *iop-in-intr* (if (or (= fn 8) (= fn 12)) 1 0)) (iop-return (wrap 32 +ke-illegal-context+)))
      ((= fn 4)                                                                  ; CreateVpl(param)
       (let ((attr (iop-mem32 a0)) (size (iop-mem32 (+ a0 8))) (j 32))
         (declare (type (unsigned-byte 32) attr size j))
         (dotimes (i 32) (when (and (= j 32) (= (aref *vpl-used* i) 0)) (setq j i)))
         (cond ((/= (logand attr (lognot #x201)) 0) (iop-return (wrap 32 +ke-illegal-attr+)))
               ((= size 0) (iop-return (wrap 32 +ke-illegal-memsize+)))
               ((= j 32) (iop-return (wrap 32 +ke-no-memory+)))
               (t (let ((h (heap-create size (ash (logand attr #x200) -9))))
                    (setf (aref *vpl-used* j) 1 (aref *vpl-heap* j) h (aref *vpl-attr* j) attr
                          (aref *vpl-option* j) (iop-mem32 (+ a0 4)) (aref *vpl-size* j) (heap-free-size h))
                    (iop-return (+ j 1)))))))
      ((= k 0) (iop-return (wrap 32 +ke-unknown-vplid+)))
      ((= fn 5)                                                                  ; DeleteVpl(id)
       (let ((n 0))
         (declare (type (unsigned-byte 32) n))
         (loop for i from 1 below +iop-thr-max+ do
           (when (and (= (aref *ithr-status* i) +ths-wait+) (= (aref *ithr-wtype* i) +tsw-vpl+)
                      (= (aref *ithr-wid* i) k))
             (iop-release i (wrap 32 +ke-wait-delete+)) (setq n (+ n 1))))
         (heap-delete heap)
         (setf (aref *vpl-used* (- k 1)) 0)
         (iop-return 0)
         (unless (= n 0) (iop-preempt))))
      ((<= fn 8)                                                  ; AllocateVpl, pAllocateVpl, ipAllocateVpl(id, size)
       (if (and (/= fn 8) (or (= a1 0) (< (sext 32 (aref *vpl-size* (- k 1))) (sext 32 a1))))
           (iop-return (wrap 32 +ke-illegal-memsize+))
           (let ((m (heap-alloc heap a1)))
             (declare (type (unsigned-byte 32) m))
             (cond ((/= m 0) (iop-return m))
                   ((/= fn 6) (iop-return (wrap 32 +ke-no-memory+)))
                   ;; it waits for a FreeVpl, the size it asks for in its v0 meanwhile
                   (t (iop-wait +tsw-vpl+ k a1))))))
      ((= fn 9)                                                                  ; FreeVpl(id, block)
       (if (/= (heap-free heap a1) 0)
           (iop-return (wrap 32 -1))
           (let ((w (iop-first-waiter +tsw-vpl+ k (logand (aref *vpl-attr* (- k 1)) 1))))
             (declare (type (unsigned-byte 32) w))
             (iop-return 0)
             (unless (= w 0)
               (let ((m (heap-alloc heap (aref *iop-ctx* (+ (* w 40) 2)))))
                 (declare (type (unsigned-byte 32) m))
                 (unless (= m 0) (iop-release w m) (iop-preempt)))))))
      (t                                                                         ; ReferVplStatus, iReferVplStatus
       (iop-mem-write32 a1 (aref *vpl-attr* (- k 1))) (iop-mem-write32 (+ a1 4) (aref *vpl-option* (- k 1)))
       (iop-mem-write32 (+ a1 8) (aref *vpl-size* (- k 1))) (iop-mem-write32 (+ a1 12) (heap-free-size heap))
       (iop-mem-write32 (+ a1 16) (iop-vpl-waiters k))
       (iop-return 0))))
  nil)

;;; ---- modload ---------------------------------------------------------------------------------

(defconstant +iop-mod-names+ #x9000)     ; the modules' names, 64 bytes each, in the kernel's RAM

(defun iop-mod-flags (i)
  "module I's state as modload keeps it: 1 loaded, 2 its entry running, 3 resident, #x13 resident and removable"
  (declare (type (unsigned-byte 32) i))
  (let ((v (aref *iop-mod-start* i)))
    (cond ((/= v #xFFFFFFFF) (if (= (logand v 3) 2) #x13 3))
          ((= *iop-mod-starting* (+ i 1)) 2)
          (t 1))))

(defun iop-mod-ids (name buf size countp)
  "GetModuleIdListByName (NAME a string) or GetModuleIdList (NAME 0): the ids of the modules there (those whose
   start ended without staying are gone), newest first as loadcore's list keeps them, at most SIZE into BUF from
   its first word, their count at COUNTP (0: none) -> the ids written"
  (declare (type (unsigned-byte 32) name buf size countp))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop for i from (- *iop-mods* 1) downto 0 do
      (when (and (/= (logand (aref *iop-mod-start* i) 3) 1)
                 (or (= name 0) (= (iop-strcmp name (+ +iop-mod-names+ (* 64 i))) 0)))
        (when (< n size) (iop-mem-write32 (+ buf (* 4 n)) (+ i 1)))
        (setq n (+ n 1))))
    (unless (= countp 0) (iop-mem-write32 countp n))
    (min n size)))

(defun iop-modload (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)) (a3 (iop-gpr 7)))
    (declare (type (unsigned-byte 32) a0 a1 a2 a3))
    (case fn
      (13 (iop-return 0))                                                       ; SetCheckKelfPathCallback
      (17 (if (or (= a0 0) (> a0 *iop-mods*) (= (logand (aref *iop-mod-start* (- a0 1)) 3) 1))
              (iop-return (wrap 32 -202))                                       ; ReferModuleStatus(id, status)
              (let ((i (- a0 1)))
                (guest-move (iop-cstr a1) (iop-flat (+ +iop-mod-names+ (* 64 i))) 56)
                (iop-mem-write32 (+ a1 56) (logior (logand (aref *iop-mod-version* i) #xFFFF)
                                                   (ash (iop-mod-flags i) 16)))
                (iop-mem-write32 (+ a1 60) a0) (iop-mem-write32 (+ a1 64) (aref *iop-mod-entry* i))
                (iop-mem-write32 (+ a1 68) (aref *iop-mod-gp* i)) (iop-mem-write32 (+ a1 72) (aref *iop-mod-base* i))
                (iop-mem-write32 (+ a1 76) (aref *iop-mod-text* i)) (iop-mem-write32 (+ a1 80) (aref *iop-mod-data* i))
                (iop-mem-write32 (+ a1 84) (aref *iop-mod-bss* i))
                (iop-mem-write32 (+ a1 88) 0) (iop-mem-write32 (+ a1 92) 0)
                (iop-return 0))))
      (16 (iop-return (iop-mod-ids 0 a0 a1 a2)))                               ; GetModuleIdList
      (18 (iop-return (iop-mod-ids a0 a1 a2 a3)))                              ; GetModuleIdListByName
      (22 (let ((r 0))                                                          ; SearchModuleByName(name)
            (declare (type (unsigned-byte 32) r))
            (dotimes (i *iop-mods*)
              (when (and (/= (logand (aref *iop-mod-start* i) 3) 1)
                         (= (iop-strcmp a0 (+ +iop-mod-names+ (* 64 i))) 0))
                (setq r (+ i 1))))
            (iop-return (if (= r 0) (wrap 32 -202) r))))
      (t (iop-not-there "modload" fn))))
  nil)

;;; ---- secrman ---------------------------------------------------------------------------------

(defun iop-secrman (fn)
  (declare (type (unsigned-byte 16) fn))
  (case fn
    ((4 5) (iop-return 0))                                                      ; the memory card's handlers
    (6 (iop-return 1))                                                          ; SecrAuthCard
    (t (iop-not-there "secrman" fn)))
  nil)

;;; ---- timrman ---------------------------------------------------------------------------------

;; [PS2SDK] timrman.c: each counter's users, timrman's copy of its mode (0 stopped), the mode SetupHardTimer
;; made (bit 31: made), the flags SetTimerHandler adds, its compare, handler and argument; 1 once timrman's
;; interrupt handler is on the counter's line
(declaim (type (simple-array (unsigned-byte 32) (6)) *tim-users* *tim-mode* *tim-config* *tim-flags* *tim-compare*
               *tim-handler* *tim-common* *tim-intr*)
         (type (unsigned-byte 32) *tim-calling*))
(defsrv *tim-users* 6) (defsrv *tim-mode* 6) (defsrv *tim-config* 6) (defsrv *tim-flags* 6) (defsrv *tim-compare* 6)
(defsrv *tim-handler* 6) (defsrv *tim-common* 6) (defsrv *tim-intr* 6)
(defparameter *tim-calling* 6)             ; the counter whose handler runs, 6 none

(defun iop-timrman-reset ()
  (dotimes (k 6)
    (setf (aref *tim-users* k) 0 (aref *tim-mode* k) 0 (aref *tim-config* k) 0 (aref *tim-flags* k) 0
          (aref *tim-handler* k) 0 (aref *tim-intr* k) 0))
  ;; counter 5 is threadman's (iopthr.lisp)
  (setf (aref *tim-users* 5) 1)
  (setq *tim-calling* 6)
  nil)

(defun iop-tim-sources (k)
  "the clocks counter K takes: 1 the system clock, 2 the pixel clock, 4 the hblanks, 8 hold"
  (declare (type (unsigned-byte 32) k))
  (case k (0 #xB) (1 #xD) (3 5) (t 1)))

(defun iop-tim-prescale-max (k)
  (declare (type (unsigned-byte 32) k))
  (case k (2 8) (4 256) (5 256) (t 1)))

(defun iop-tim-id (k)
  "a timer id: the counter + 1 in bits 28-31, its COUNT register's address >> 4 below"
  (declare (type (unsigned-byte 32) k))
  (logior (ash (+ k 1) 28) (ash (icnt-addr k) -4)))

(defun iop-tim-index (id)
  "timer id ID's counter, or 6"
  (declare (type (unsigned-byte 32) id))
  (let ((k (- (ash id -28) 1)))
    (if (and (>= (ash id -28) 1) (< k 6)) k 6)))

(defun iop-tim-line-off (k)
  (setq *iop-imask* (logand *iop-imask* (lognot (ash 1 (icnt-line k)))))
  (iop-intc-update)
  nil)

(defun iop-tim-set-mode (k mode)
  "timrman's SetTimerMode: its copy and the counter's MODE"
  (declare (type (unsigned-byte 32) k mode))
  (setf (aref *tim-mode* k) mode)
  (icnt-write k 4 (logand mode #xFFFF))
  nil)

(defun iop-timrman (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)) (a3 (iop-gpr 7)))
    (declare (type (unsigned-byte 32) a0 a1 a2 a3))
    (case fn
      (4 (if (= *iop-in-intr* 1)                                               ; AllocHardTimer(source, size, prescale)
             (iop-return (wrap 32 +ke-illegal-context+))
             (let ((k 6))
               (declare (type (unsigned-byte 32) k))
               ;; timrman's order of search: 2, 5, 4, 3, 0, 1
               (dotimes (j 6)
                 (let ((c (case j (0 2) (1 5) (2 4) (3 3) (4 0) (t 1))))
                   (when (and (= k 6) (= (aref *tim-users* c) 0) (/= (logand (iop-tim-sources c) a0) 0)
                              (= (if (< c 3) 16 32) a1) (>= (iop-tim-prescale-max c) a2))
                     (setq k c))))
               (if (= k 6)
                   (iop-return (wrap 32 -150))                                  ; KE_NO_TIMER
                   (progn (iop-tim-set-mode k 0) (iop-tim-line-off k)
                          (setf (aref *tim-users* k) 1 (aref *tim-config* k) 0 (aref *tim-flags* k) 0
                                (aref *tim-handler* k) 0)
                          (iop-return (iop-tim-id k)))))))
      (6 (let ((k (iop-tim-index a0)))                                         ; FreeHardTimer
           (cond ((= *iop-in-intr* 1) (iop-return (wrap 32 +ke-illegal-context+)))
                 ((or (= k 6) (= (aref *tim-users* k) 0)) (iop-return (wrap 32 -151)))
                 (t (iop-tim-set-mode k 0) (iop-tim-line-off k)
                    (when (= (aref *tim-intr* k) 1)
                      (setf (aref *iop-intr-func* (icnt-line k)) 0 (aref *tim-intr* k) 0))
                    (setf (aref *tim-users* k) 0 (aref *tim-config* k) 0 (aref *tim-flags* k) 0
                          (aref *tim-handler* k) 0)
                    (iop-return 0)))))
      (20 (let ((k (iop-tim-index a0)))                                        ; SetTimerHandler(id, compare, fn, arg)
            (cond ((= k 6) (iop-return (wrap 32 -151)))
                  ((/= (aref *tim-mode* k) 0) (iop-return (wrap 32 -156)))
                  (t (setf (aref *tim-compare* k) a1 (aref *tim-handler* k) a2 (aref *tim-common* k) a3
                           ;; zero return, the compare's interrupt, repeat
                           (aref *tim-flags* k) (if (= a2 0) 0 #x58))
                     (iop-return 0)))))
      (22 (let ((k (iop-tim-index a0)) (pre 0))                                 ; SetupHardTimer(id, source, mode, prescale)
            (declare (type (unsigned-byte 32) pre))
            (setq pre (case a3
                        (1 0)              ; ps2sdk's switch has no 1, which AllocHardTimer's own prescale 1 needs
                        (8 (if (>= k 3) #x2000 #x200))
                        (16 #x4000)
                        (256 #x6000)
                        (t #xFFFFFFFF)))
            (cond ((= *iop-in-intr* 1) (iop-return (wrap 32 +ke-illegal-context+)))
                  ((= k 6) (iop-return (wrap 32 -151)))
                  ((/= (aref *tim-mode* k) 0) (iop-return (wrap 32 -154)))
                  (t (setf (aref *tim-config* k) 0)
                     (when (= (aref *tim-intr* k) 0)
                       (iop-tim-line-off k)
                       (setf (aref *iop-intr-func* (icnt-line k)) +iop-trap-timrman+
                             (aref *iop-intr-arg* (icnt-line k)) k (aref *tim-intr* k) 1))
                     (cond ((not (or (= a2 0) (= a2 1) (= a2 3) (= a2 5) (= a2 7))) (iop-return (wrap 32 -405)))
                           ((not (or (= a1 1) (= a1 2) (= a1 4))) (iop-return (wrap 32 -152)))
                           ((= pre #xFFFFFFFF) (iop-return (wrap 32 -153)))
                           (t (setf (aref *tim-config* k)
                                    (logior a2 #x80000000 pre (if (= a1 1) 0 #x100)))
                              (iop-return 0)))))))
      (23 (let ((k (iop-tim-index a0)))                                         ; StartHardTimer
            (cond ((= k 6) (iop-return (wrap 32 -151)))
                  ((/= (aref *tim-mode* k) 0) (iop-return (wrap 32 -154)))
                  (t (iop-tim-set-mode k 0)
                     (unless (= (aref *tim-flags* k) 0) (icnt-write k 8 (aref *tim-compare* k)))
                     (iop-tim-set-mode k (logior (aref *tim-config* k) (aref *tim-flags* k)))
                     (unless (= (logand (aref *tim-mode* k) #x30) 0)
                       (setq *iop-imask* (logior *iop-imask* (ash 1 (icnt-line k))))
                       (iop-intc-update))
                     (iop-return 0)))))
      (24 (let ((k (iop-tim-index a0)))                                         ; StopHardTimer
            (cond ((= k 6) (iop-return (wrap 32 -151)))
                  ((= (aref *tim-mode* k) 0) (iop-return (wrap 32 -156)))
                  (t (unless (= (logand (aref *tim-mode* k) #x30) 0) (iop-tim-line-off k))
                     (iop-tim-set-mode k 0)
                     (iop-return 0)))))
      (t (iop-not-there "timrman" fn))))
  nil)

(defun iop-timrman-intr (k)
  "timrman's interrupt handler of counter K (a guest call of the interrupt, at its trap): with the target reached,
   the handler SetTimerHandler gave is called"
  (declare (type (unsigned-byte 32) k))
  (let ((m (icnt-read k 4)))
    (if (and (logbitp 11 m) (/= (aref *tim-handler* k) 0))
        (progn (setq *tim-calling* k)
               (iop-call-guest (aref *tim-handler* k) (aref *tim-common* k) 0 0 +iop-cont-timer+))
        (iop-timrman-intr-end k 0))))

(defun iop-timer-handler-returned (v)
  "the handler of *TIM-CALLING* returned V: the counter's next target, or 0 stops it"
  (declare (type (unsigned-byte 32) v))
  (let ((k *tim-calling*))
    (setq *tim-calling* 6)
    (unless (= v 0) (icnt-write k 8 v))
    (iop-timrman-intr-end k (if (= v 0) 1 0))))

(defun iop-timrman-intr-end (k stop)
  "timrman's handler returns: 0 with the counter stopped (STOP 1, or stopped meanwhile), else 1"
  (declare (type (unsigned-byte 32) k stop))
  (if (or (= stop 1) (= (aref *tim-mode* k) 0))
      (progn (iop-tim-set-mode k 0) (iop-set-gpr 2 0))
      (iop-set-gpr 2 1))
  ;; back to the interrupt's return trap, as a jr ra of the handler
  (mips-reset *iop* +iop-trap-return+)
  nil)

;;; ---- cdvdman ---------------------------------------------------------------------------------

(declaim (type (unsigned-byte 32) *cd-callback* *cd-cmdfunc*))
(defparameter *cd-callback* 0)             ; sceCdCallback's function
(defparameter *cd-cmdfunc* 0)              ; the command whose end the callback is told (1 a read), 0 none
(defconstant +iop-cdvd-line+ 2)

(defun iop-cdvdman-intr ()
  "cdvdman's handler of the CDVD line (a guest call of the interrupt, at its trap): the command's end told to the
   callback, which runs in the interrupt ([PS2SDK] cdvdman.c's cdvdman_intr_cb)"
  (let ((code *cd-cmdfunc*))
    (setq *cd-cmdfunc* 0)
    (if (or (= code 0) (= *cd-callback* 0))
        (iop-cdvdman-intr-end)
        (iop-call-guest *cd-callback* code 0 0 +iop-cont-cdcb+)))
  nil)

(defun iop-cdvdman-intr-end ()
  "cdvdman's handler returns 1, as a jr ra to the interrupt's return trap"
  (iop-set-gpr 2 1)
  (mips-reset *iop* +iop-trap-return+)
  nil)

(defun iop-cdvdman (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)))
    (declare (type (unsigned-byte 32) a0 a1 a2))
    (case fn
      (6 (if (< (cd-read a0 a1 (iop-cstr a2)) 0)                                ; sceCdRead(lsn, sectors, buf, mode)
             (progn (say 0 "iop: sceCdRead of " (udec a1) " sectors at " (udec a0) " failed: it answers 0")
                    (iop-return 0))
             ;; read at once; its end is the CDVD line's interrupt
             (progn (setq *cd-cmdfunc* 1) (iop-intc-raise +iop-cdvd-line+) (iop-return 1))))
      ((8 11) (iop-return 0))                                                   ; sceCdGetError, sceCdSync: done
      (10 (let ((name (iop-cstr a1)))                                           ; sceCdSearchFile(file, name)
            (if (= (cd-lookup name (cstr-len name 256)) 0)
                (progn (iop-mem-write32 a0 *iso-file-lba*) (iop-mem-write32 (+ a0 4) *iso-file-size*)
                       (iop-return 1))
                (iop-return 0))))
      (12 (iop-return *disc-type*))                                             ; sceCdGetDiskType
      (13 (iop-return 2))                                                       ; sceCdDiskReady: ready
      ((15 39) (iop-return 1))                                                  ; sceCdStop, sceCdBreak
      (24 (iop-cd-clock a0) (iop-return 1))                                     ; sceCdReadClock
      (28 (iop-return #x0A))                                                    ; sceCdStatus: paused, spinning
      (37 (let ((old *cd-callback*)) (setq *cd-callback* a0) (iop-return old))) ; sceCdCallback, with none running
      (50 (cond ((/= a0 #xFFFFFFF7)                                            ; sceCdSC(code, param)
                 (setq *iop-hle-missing* (+ *iop-hle-missing* 1))
                 (say 0 "iop: cdvdman's sceCdSC of code " (hex a0 8) " has no HLE: it returns -1")
                 (iop-return #xFFFFFFFF))
                ;; -9: cdvdman's module version ([PS2SDK] cdvdman.c), the one the IOP's image brought
                ((/= *img-cdvdman* 0) (iop-return *img-cdvdman*))
                (t (setq *iop-hle-missing* (+ *iop-hle-missing* 1))
                   (say 0 "iop: sceCdSC asks cdvdman's version, and the IOP runs the console's own cdvdman, "
                        "whose version the kit has not: it returns -1")
                   (iop-return #xFFFFFFFF))))
      (t (iop-not-there "cdvdman" fn))))
  nil)

(defun iop-cd-clock (a)
  "sceCdReadClock's {status, second, minute, hour, 0, day, month, year} in BCD: the EE's (cdvd's) answer"
  (declare (type (unsigned-byte 32) a))
  ;; the same clock the EE's sceCdReadClock answers (iop.lisp's IOP-CDVD)
  (iop-mem-write32 a 0)
  (iop-mem-write32 (+ a 4) #x01010000)
  nil)

;;; ---- ioman -----------------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 32) (16)) *iodrv-table*) (type (unsigned-byte 32) *iodrvs*))
(defsrv *iodrv-table* 16)
(defparameter *iodrvs* 0)
(declaim (type (unsigned-byte 32) *ioman-refused*))
(defparameter *ioman-refused* 0)          ; opens of a device ioman does not reach

(defun iop-ioman (fn)
  (declare (type (unsigned-byte 16) fn))
  (let ((a0 (iop-gpr 4)) (a1 (iop-gpr 5)) (a2 (iop-gpr 6)))
    (declare (type (unsigned-byte 32) a0 a1 a2))
    (case fn
      (4 (let ((name (iop-cstr a0)))                                            ; open(name, flags)
           (if (bytes= name "cdrom")
               (iop-return (wrap 32 (fio-open name)))
               (progn (setq *ioman-refused* (+ *ioman-refused* 1))
                      (when (= *ioman-refused* 1)
                        (say 0 "iop: ioman's open of " (text name (cstr-len name 200))
                             ": no device of that name is reached through ioman here: it answers -19 (said once,"
                             " counted)"))
                      (iop-return (wrap 32 -19))))))
      (5 (setf (aref *fd-used* (logand a0 31)) 0) (iop-return 0))               ; close
      (6 (iop-return (wrap 32 (fio-read (logand a0 31) (iop-cstr a1) a2))))     ; read(fd, buf, n)
      (7 (iop-return a2))                                                       ; write: taken
      (8 (iop-return (fio-seek (logand a0 31) (sext 32 a1) a2)))                ; lseek(fd, offset, whence)
      (20 (if (>= *iodrvs* 16)                                                  ; AddDrv(device)
              (iop-return #xFFFFFFFF)
              (progn (setf (aref *iodrv-table* *iodrvs*) a0) (setq *iodrvs* (+ *iodrvs* 1))
                     (let ((n (iop-cstr (iop-mem32 a0))))
                       (say 1 "iop: device " (text n (cstr-len n 32)) " added; its files are not reached yet"))
                     (iop-return 0))))
      (21 (iop-return 0))                                                       ; DelDrv
      (t (iop-not-there "ioman" fn))))
  nil)
