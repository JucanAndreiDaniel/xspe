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
;;;; - vblank (12): an edge's handlers (0 the VBLANK start, line 0; 1
;;;;   its end, line 11), RegisterVblankHandler's in the order of their
;;;;   priorities, a new one after those of its priority, 16 entries for the
;;;;   two of which vblank's own take 2 (priority 128); ReleaseVblankHandler.
;;;;   At the edge, vblank's handler of the line calls each with its
;;;;   argument, in the interrupt, and takes off a handler that returns 0;
;;;;   vblank's own entry readies WaitVblankStart's and WaitVblank's threads
;;;;   at the start, WaitVblankEnd's and WaitNonVblank's at the end
;;;;   (vblank.c's event flag: the start and end bits set and cleared at
;;;;   once, the VBLANK bit set from the start to the end and the non-VBLANK
;;;;   bit from the end to the start). vblank's handlers are intrman entries
;;;;   a module may release and take.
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
;;;;   id the counter + 1 in bits 28-31 and its address >> 4; ReferHardTimer
;;;;   shares a running counter (refcounted by FreeHardTimer); SetTimerMode,
;;;;   GetTimerMode, GetTimerStatus, SetTimerCounter, GetTimerCounter,
;;;;   SetTimerCompare, GetTimerCompare, SetHoldMode, GetHoldMode, GetHoldReg,
;;;;   GetHardTimerIntrCode, GetTimersTable, GetTimerReadFunc, SetupHardTimer,
;;;;   SetTimerHandler, SetOverflowHandler, StartHardTimer and StopHardTimer;
;;;;   timrman's handler on the counter's line calls the overflow and compare
;;;;   handlers (0 stops the counter; compare's non-zero result is the next
;;;;   target).
;;;; - cdvdman (17): reads of the disc's sectors to IOP memory at once,
;;;;   sceCdSync done, the disk type, ready, the status paused, the clock,
;;;;   sceCdSearchFile. cdvdman holds the CDVD line (2): a read's end raises
;;;;   it, and its handler calls the callback sceCdCallback gave with the
;;;;   read's code (1), in the interrupt, as cdvdman.c does.
;;;; - ioman (18): open, close, read, write, lseek of cdrom0: files and rom0:ROMVER through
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

(defiop "dmacman" ("dmac_ch_set_madr" "dmac_ch_set_bcr" "dmac_ch_set_chcr" "dmac_ch_set_tadr")
  (let ((i (iop-dma-ch-reg ch (ash (- fn 4) -1))))
    (unless (= i 65) (iop-dma-write i val))
    0))

(defiop "dmacman" ("dmac_ch_get_madr" "dmac_ch_get_bcr" "dmac_ch_get_chcr" "dmac_ch_get_tadr")
  (let ((i (iop-dma-ch-reg ch (ash (- fn 5) -1))))
    (if (= i 65) 0 (aref *iop-dma* i))))

(defiop "dmacman" ("dmac_set_dpcr" "dmac_set_dpcr2" "dmac_set_dpcr3" "dmac_set_dicr" "dmac_set_dicr2" "dmac_set_BF80157C" "dmac_set_BF801578")
  (iop-dma-write (case fn (14 28) (16 60) (18 64) (20 29) (22 61) (24 63) (t 62)) val)
  0)

(defiop "dmacman" ("dmac_get_dpcr" "dmac_get_dpcr2" "dmac_get_dpcr3" "dmac_get_dicr" "dmac_get_dicr2" "dmac_get_BF80157C" "dmac_get_BF801578")
  (aref *iop-dma* (case fn (15 28) (17 60) (19 64) (21 29) (23 61) (25 63) (t 62))))

(defiop "dmacman" ("sceSetSliceDMA")
  (if (or (>= ch 13) (= ch 6))
      0
      (progn (iop-dma-write (iop-dma-ch-reg ch 0) (logand addr #xFFFFFF))
             (iop-dma-write (iop-dma-ch-reg ch 1) (logior (logand size #xFFFF) (wrap 32 (ash count 16))))
             (iop-dma-write (iop-dma-ch-reg ch 2) (logior (logand dir 1) #x200 (if (= dir 0) #x40000000 0)))
             1)))

(defiop "dmacman" ("sceStartDMA")
  (let ((i (iop-dma-ch-reg ch 2)))
    (unless (= i 65) (iop-dma-write i (logior (aref *iop-dma* i) #x1000000)))
    0))

(defiop "dmacman" ("sceSetDMAPriority" "sceEnableDMAChannel" "sceDisableDMAChannel")
  (let ((r (iop-dma-nibble-reg ch)) (sh (iop-dma-nibble-shift ch)))
    (unless (= r 65)
      (let ((v (aref *iop-dma* r)))
        (iop-dma-write r (case fn
                           (33 (logior (logand v (lognot (ash 7 sh))) (ash (logand prio 7) sh)))
                           (34 (logior v (ash 8 sh)))
                           (t (logand v (lognot (ash 8 sh)))))))))
  0)

(define-iop-lib-dispatch iop-dmacman 11 "dmacman")

;;; ---- vblank ----------------------------------------------------------------------------------

;; vblank's handler lists, as [PS2SDK] vblank.c keeps them: an edge's (0 the VBLANK start, 1 its end) in the order of
;; their priorities, a new one after those of its priority; 16 entries for the two, two of them vblank's own (priority
;; 128 each), which ready the threads waiting for the edge. An entry's function +vbl-own+ is vblank's own.
(defconstant +vbl-max+ 16)
(defconstant +vbl-own+ #xFFFFFFFF)
(defconstant +iop-cont-vblank+ 10)        ; a module's handler, called by vblank's of a VBLANK line (iopcpu.lisp)
(declaim (type (simple-array (unsigned-byte 32) (32)) *vbl-func* *vbl-arg* *vbl-prio*)
         (type (simple-array (unsigned-byte 8) (2)) *vbl-n*)
         (type (unsigned-byte 8) *vbl-edge* *vbl-pos* *vbl-level*))
(defparameter *vbl-func* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)) ; edge * 16 + i
(defparameter *vbl-arg* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *vbl-prio* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *vbl-n* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *vbl-edge* 0)                ; the edge whose list runs
(defparameter *vbl-pos* 0)                 ; the entry of it being called
(defparameter *vbl-level* 0)               ; 1 between a VBLANK's start and its end, 2 after its end, 0 before any

(defun iop-vblank-reset ()
  "vblank's start: each list holds vblank's own entry alone"
  (dotimes (e 2)
    (setf (aref *vbl-n* e) 1 (aref *vbl-func* (* e 16)) +vbl-own+ (aref *vbl-arg* (* e 16)) 0
          (aref *vbl-prio* (* e 16)) 128))
  (setq *vbl-edge* 0 *vbl-pos* 0 *vbl-level* 0)
  nil)

(defun iop-vblank-find (edge func)
  "the index in EDGE's list of the entry of FUNC, or 16"
  (declare (type (unsigned-byte 32) edge func))
  (let ((r 16))
    (declare (type (unsigned-byte 32) r))
    (dotimes (i (aref *vbl-n* edge) r)
      (when (and (= r 16) (= (aref *vbl-func* (+ (* edge 16) i)) func)) (setq r i)))))

(defun iop-vblank-remove (edge i)
  "entry I of EDGE's list taken out, those after it moved up"
  (declare (type (unsigned-byte 32) edge i))
  (let ((b (* edge 16)) (n (aref *vbl-n* edge)))
    (loop for j from i below (- n 1) do
      (setf (aref *vbl-func* (+ b j)) (aref *vbl-func* (+ b j 1))
            (aref *vbl-arg* (+ b j)) (aref *vbl-arg* (+ b j 1))
            (aref *vbl-prio* (+ b j)) (aref *vbl-prio* (+ b j 1))))
    (setf (aref *vbl-n* edge) (- n 1)))
  nil)

(defun iop-vblank-register (edge prio func arg)
  "RegisterVblankHandler(edge, priority, handler, arg): 0, KE_ILLEGAL_CONTEXT in an interrupt, KE_NO_MEMORY with
   the 16 entries taken, KE_FOUND_HANDLER with HANDLER already on the edge's list. An edge other than 0 is the end
   (vblank.c's test); the priority compares signed"
  (declare (type (unsigned-byte 32) edge prio func arg))
  (let ((e (if (= edge 0) 0 1)))
    (cond ((= *iop-in-intr* 1) (wrap 32 +ke-illegal-context+))
          ((>= (+ (aref *vbl-n* 0) (aref *vbl-n* 1)) +vbl-max+) (wrap 32 +ke-no-memory+))
          ((< (iop-vblank-find e func) 16) (wrap 32 +ke-found-handler+))
          (t (let* ((b (* e 16)) (n (aref *vbl-n* e)) (at n))
               (declare (type (unsigned-byte 32) b n at))
               ;; before the first entry of a greater priority
               (dotimes (i n)
                 (when (and (= at n) (< (sext 32 prio) (sext 32 (aref *vbl-prio* (+ b i))))) (setq at i)))
               (dotimes (d (- n at))           ; those from AT move down one, the last first
                 (let ((j (- n d)))
                   (declare (type (unsigned-byte 32) j))
                   (setf (aref *vbl-func* (+ b j)) (aref *vbl-func* (+ b j -1))
                         (aref *vbl-arg* (+ b j)) (aref *vbl-arg* (+ b j -1))
                         (aref *vbl-prio* (+ b j)) (aref *vbl-prio* (+ b j -1)))))
               (setf (aref *vbl-func* (+ b at)) func (aref *vbl-arg* (+ b at)) arg (aref *vbl-prio* (+ b at)) prio
                     (aref *vbl-n* e) (+ n 1))
               0)))))

(defun iop-vblank-release (edge func)
  "ReleaseVblankHandler(edge, handler): 0, KE_ILLEGAL_CONTEXT in an interrupt, KE_NOTFOUND_HANDLER with HANDLER
   not on the edge's list"
  (declare (type (unsigned-byte 32) edge func))
  (let* ((e (if (= edge 0) 0 1)) (i (iop-vblank-find e func)))
    (cond ((= *iop-in-intr* 1) (wrap 32 +ke-illegal-context+))
          ((or (= i 16) (= func +vbl-own+)) (wrap 32 +ke-notfound-handler+))
          (t (iop-vblank-remove e i) 0))))

(defun iop-vblank-step ()
  "the entries of *VBL-EDGE*'s list from *VBL-POS*: vblank's own readies the threads waiting for the edge, a
   module's is called with its argument (IOP-VBLANK-RETURNED goes on); after the last, vblank's handler returns 1,
   which keeps the line on"
  (let ((e *vbl-edge*))
    (loop
      (when (>= *vbl-pos* (aref *vbl-n* e))
        (iop-set-gpr 2 1)
        (mips-reset *iop* +iop-trap-return+)
        (return))
      (let ((k (+ (* e 16) *vbl-pos*)))
        (if (= (aref *vbl-func* k) +vbl-own+)
            (progn
              ;; WaitVblankStart and WaitVblank (wait 0) at the start, WaitVblankEnd and WaitNonVblank (1) at the end
              (loop for i from 1 below +iop-thr-max+ do
                (when (and (= (aref *ithr-status* i) +ths-wait+) (= (aref *ithr-wtype* i) +tsw-vblank+)
                           (= (aref *ithr-wid* i) e))
                  (iop-release i 0)))
              (setq *vbl-level* (+ e 1) *vbl-pos* (+ *vbl-pos* 1)))
            (progn
              (iop-call-guest (aref *vbl-func* k) (aref *vbl-arg* k) 0 0 +iop-cont-vblank+)
              (return))))))
  nil)

(defun iop-vblank-intr (which)
  "vblank's handler of the VBLANK start (WHICH 0) or end (1) line, at its trap: the edge's list runs. The first
   start's setting of the system status flag's bit #x200 is not modelled: the HLE has no such flag"
  (declare (type (unsigned-byte 32) which))
  (setq *vbl-edge* which *vbl-pos* 0)
  (iop-vblank-step))

(defun iop-vblank-returned (v)
  "a module's handler returned V: 0 takes it off its list, as vblank.c does; then the next entry"
  (declare (type (unsigned-byte 32) v))
  (if (= v 0)
      (iop-vblank-remove *vbl-edge* *vbl-pos*)
      (setq *vbl-pos* (+ *vbl-pos* 1)))
  (iop-vblank-step))

(defiop "vblank" ("WaitVblankStart" "WaitVblankEnd" "WaitVblank" "WaitNonVblank") :outcomes (:go :blocked)
  (cond ((= *iop-in-intr* 1) (iop-return (wrap 32 +ke-illegal-context+)))
        ;; WaitVblank in a VBLANK, WaitNonVblank after one: its event flag's bit is set, no wait
        ((or (and (= fn 6) (= *vbl-level* 1)) (and (= fn 7) (= *vbl-level* 2))) (iop-return 0))
        (t (iop-wait +tsw-vblank+ (if (or (= fn 4) (= fn 6)) 0 1) 0))))

(defiop "vblank" ("RegisterVblankHandler")
  (iop-vblank-register edge prio func arg))

(defiop "vblank" ("ReleaseVblankHandler")
  (iop-vblank-release edge func))

(define-iop-lib-dispatch iop-vblank 12 "vblank")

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

(defiop "thfpool" ("CreateFpl")
  (if (= *iop-in-intr* 1)
      +ke-illegal-context+
      (let* ((attr (iop-mem32 param)) (bs (iop-mem32 (+ param 8))) (n (iop-mem32 (+ param 12)))
             (k 32) (bsize (* 4 (ceiling bs 4))))
        (declare (type (unsigned-byte 32) attr bs n k bsize))
        (dotimes (j 32) (when (and (= k 32) (= (aref *fpl-used* j) 0)) (setq k j)))
        (cond ((/= (logand attr (lognot #x203)) 0) +ke-illegal-attr+)
              ((or (= bs 0) (= n 0)) -427)
              ((= k 32) +ke-no-memory+)
              (t (let ((mem (iop-alloc (ash (logand attr #x200) -9) (* bsize n) 0)))
                   (if (= mem 0)
                       +ke-no-memory+
                       (progn
                         (setf (aref *fpl-used* k) 1 (aref *fpl-mem* k) mem (aref *fpl-bsize* k) bs
                               (aref *fpl-blocks* k) n (aref *fpl-size* k) (* bsize n) (aref *fpl-tail* k) 0
                               (aref *fpl-free* k) 0 (aref *fpl-attr* k) attr (aref *fpl-option* k) (iop-mem32 (+ param 4)))
                         (dotimes (b n) (iop-fpl-give k (+ mem (* b bsize))))
                         (+ k 1)))))))))

(defiop "thfpool" ("DeleteFpl")
  (cond ((= *iop-in-intr* 1) +ke-illegal-context+)
        ((or (= id 0) (> id 32) (= (aref *fpl-used* (- id 1)) 0)) -412)
        (t (iop-free (aref *fpl-mem* (- id 1))) (setf (aref *fpl-used* (- id 1)) 0) 0)))

(defiop "thfpool" ("pAllocateFpl")
  (cond ((= *iop-in-intr* 1) +ke-illegal-context+)
        ((or (= id 0) (> id 32) (= (aref *fpl-used* (- id 1)) 0)) -412)
        (t (let* ((k (- id 1)) (tail (aref *fpl-tail* k)))
             (if (= tail 0)
                 +ke-no-memory+
                 (let ((head (iop-mem32 tail)))
                   (if (= head tail)
                       (setf (aref *fpl-tail* k) 0)
                       (iop-mem-write32 tail (iop-mem32 head)))
                   (setf (aref *fpl-free* k) (- (aref *fpl-free* k) 1))
                   head))))))

(defiop "thfpool" ("FreeFpl")
  (cond ((= *iop-in-intr* 1) +ke-illegal-context+)
        ((or (= id 0) (> id 32) (= (aref *fpl-used* (- id 1)) 0)) -412)
        (t (let ((k (- id 1)))
             (if (or (< block (aref *fpl-mem* k)) (>= block (+ (aref *fpl-mem* k) (aref *fpl-size* k))))
                 -426
                 (progn (iop-fpl-give k block) 0))))))

(define-iop-lib-dispatch iop-thfpool 13 "thfpool")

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

(defun iop-vpl-valid (id)
  (declare (type (unsigned-byte 32) id))
  (if (and (>= id 1) (<= id 32) (= (aref *vpl-used* (- id 1)) 1)) id 0))

(defiop "thvpool" ("CreateVpl")
  (if (/= *iop-in-intr* 0)
      +ke-illegal-context+
      (let ((attr (iop-mem32 param)) (size (iop-mem32 (+ param 8))) (j 32))
        (declare (type (unsigned-byte 32) attr size j))
        (dotimes (i 32) (when (and (= j 32) (= (aref *vpl-used* i) 0)) (setq j i)))
        (cond ((/= (logand attr (lognot #x201)) 0) +ke-illegal-attr+)
              ((= size 0) +ke-illegal-memsize+)
              ((= j 32) +ke-no-memory+)
              (t (let ((h (heap-create size (ash (logand attr #x200) -9))))
                   (setf (aref *vpl-used* j) 1 (aref *vpl-heap* j) h (aref *vpl-attr* j) attr
                         (aref *vpl-option* j) (iop-mem32 (+ param 4)) (aref *vpl-size* j) (heap-free-size h))
                   (+ j 1)))))))

(defiop "thvpool" ("DeleteVpl")
  (let ((k (iop-vpl-valid id)))
    (declare (type (unsigned-byte 32) k))
    (cond ((/= *iop-in-intr* 0) (iop-return (wrap 32 +ke-illegal-context+)))
          ((= k 0) (iop-return (wrap 32 +ke-unknown-vplid+)))
          (t (let ((n 0))
               (declare (type (unsigned-byte 32) n))
               (loop for i from 1 below +iop-thr-max+ do
                 (when (and (= (aref *ithr-status* i) +ths-wait+) (= (aref *ithr-wtype* i) +tsw-vpl+)
                            (= (aref *ithr-wid* i) k))
                   (iop-release i (wrap 32 +ke-wait-delete+)) (setq n (+ n 1))))
               (heap-delete (aref *vpl-heap* (- k 1)))
               (setf (aref *vpl-used* (- k 1)) 0)
               (iop-return 0)
               (unless (= n 0) (iop-preempt)))))))

(defiop "thvpool" ("AllocateVpl" "pAllocateVpl" "ipAllocateVpl") :outcomes (:go :blocked)
  (let ((k (iop-vpl-valid id)))
    (declare (type (unsigned-byte 32) k))
    (cond ((/= *iop-in-intr* (if (= fn 8) 1 0)) (iop-return (wrap 32 +ke-illegal-context+)))
          ((= k 0) (iop-return (wrap 32 +ke-unknown-vplid+)))
          ((and (/= fn 8) (or (= size 0) (< (sext 32 (aref *vpl-size* (- k 1))) (sext 32 size))))
           (iop-return (wrap 32 +ke-illegal-memsize+)))
          (t (let ((m (heap-alloc (aref *vpl-heap* (- k 1)) size)))
               (declare (type (unsigned-byte 32) m))
               (cond ((/= m 0) (iop-return m))
                     ((/= fn 6) (iop-return (wrap 32 +ke-no-memory+)))
                     ;; it waits for a FreeVpl, the size it asks for in its v0 meanwhile
                     (t (iop-wait +tsw-vpl+ k size))))))))

(defiop "thvpool" ("FreeVpl")
  (let ((k (iop-vpl-valid id)))
    (declare (type (unsigned-byte 32) k))
    (cond ((/= *iop-in-intr* 0) (iop-return (wrap 32 +ke-illegal-context+)))
          ((= k 0) (iop-return (wrap 32 +ke-unknown-vplid+)))
          ((/= (heap-free (aref *vpl-heap* (- k 1)) block) 0) (iop-return (wrap 32 -1)))
          (t (let ((w (iop-first-waiter +tsw-vpl+ k (logand (aref *vpl-attr* (- k 1)) 1))))
               (declare (type (unsigned-byte 32) w))
               (iop-return 0)
               (unless (= w 0)
                 (let ((m (heap-alloc (aref *vpl-heap* (- k 1)) (aref *iop-ctx* (+ (* w 40) 2)))))
                   (declare (type (unsigned-byte 32) m))
                   (unless (= m 0) (iop-release w m) (iop-preempt)))))))))

(defiop "thvpool" ("ReferVplStatus" "iReferVplStatus")
  (let ((k (iop-vpl-valid id)))
    (declare (type (unsigned-byte 32) k))
    (cond ((/= *iop-in-intr* (if (= fn 12) 1 0)) +ke-illegal-context+)
          ((= k 0) +ke-unknown-vplid+)
          (t (iop-mem-write32 info (aref *vpl-attr* (- k 1)))
             (iop-mem-write32 (+ info 4) (aref *vpl-option* (- k 1)))
             (iop-mem-write32 (+ info 8) (aref *vpl-size* (- k 1)))
             (iop-mem-write32 (+ info 12) (heap-free-size (aref *vpl-heap* (- k 1))))
             (iop-mem-write32 (+ info 16) (iop-vpl-waiters k))
             0))))

(define-iop-lib-dispatch iop-thvpool 20 "thvpool")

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

(defiop "modload" ("SetCheckKelfPathCallback") 0)

(defiop "modload" ("GetModuleIdList")
  (iop-mod-ids 0 buf size countp))

(defiop "modload" ("ReferModuleStatus")
  (if (or (= id 0) (> id *iop-mods*) (= (logand (aref *iop-mod-start* (- id 1)) 3) 1))
      -202
      (let ((i (- id 1)))
        (guest-move (iop-cstr status) (iop-flat (+ +iop-mod-names+ (* 64 i))) 56)
        (iop-mem-write32 (+ status 56) (logior (logand (aref *iop-mod-version* i) #xFFFF)
                                               (ash (iop-mod-flags i) 16)))
        (iop-mem-write32 (+ status 60) id) (iop-mem-write32 (+ status 64) (aref *iop-mod-entry* i))
        (iop-mem-write32 (+ status 68) (aref *iop-mod-gp* i)) (iop-mem-write32 (+ status 72) (aref *iop-mod-base* i))
        (iop-mem-write32 (+ status 76) (aref *iop-mod-text* i)) (iop-mem-write32 (+ status 80) (aref *iop-mod-data* i))
        (iop-mem-write32 (+ status 84) (aref *iop-mod-bss* i))
        (iop-mem-write32 (+ status 88) 0) (iop-mem-write32 (+ status 92) 0)
        0)))

(defiop "modload" ("GetModuleIdListByName")
  (iop-mod-ids name buf size countp))

(defiop "modload" ("SearchModuleByName")
  (let ((r 0))
    (declare (type (unsigned-byte 32) r))
    (dotimes (i *iop-mods*)
      (when (and (/= (logand (aref *iop-mod-start* i) 3) 1)
                 (= (iop-strcmp name (+ +iop-mod-names+ (* 64 i))) 0))
        (setq r (+ i 1))))
    (if (= r 0) -202 r)))

(define-iop-lib-dispatch iop-modload 14 "modload")

;;; ---- secrman ---------------------------------------------------------------------------------

(defiop "secrman" ("SecrSetMcCommandHandler" "SecrSetMcDevIDHandler") 0)
(defiop "secrman" ("SecrAuthCard") 1)

(define-iop-lib-dispatch iop-secrman 15 "secrman")

;;; ---- timrman ---------------------------------------------------------------------------------

;; [PS2SDK] timrman.c: each counter's users, timrman's copy of its mode (0 stopped), the mode SetupHardTimer
;; made (bit 31: made), the flags SetTimerHandler / SetOverflowHandler add, its compare, timeup/overflow
;; handlers and arguments; 1 once timrman's interrupt handler is on the counter's line
(defconstant +iop-tim-read-funcs+ #x500)  ; 6 x 16-byte R3000A stubs for GetTimerReadFunc (#x500..#x55F)
(defconstant +iop-tim-table+ #x600)       ; 6 x 44-byte struct Timer mirror for GetTimersTable (#x600..#x707)

(declaim (type (simple-array (unsigned-byte 32) (6)) *tim-users* *tim-mode* *tim-config* *tim-flags* *tim-compare*
               *tim-handler* *tim-common* *tim-ovfl-flags* *tim-ovfl-handler* *tim-ovfl-common* *tim-intr*)
         (type (unsigned-byte 32) *tim-calling* *tim-intr-mode* *tim-intr-phase* *tim-intr-stop*))
(defsrv *tim-users* 6) (defsrv *tim-mode* 6) (defsrv *tim-config* 6) (defsrv *tim-flags* 6) (defsrv *tim-compare* 6)
(defsrv *tim-handler* 6) (defsrv *tim-common* 6) (defsrv *tim-ovfl-flags* 6) (defsrv *tim-ovfl-handler* 6)
(defsrv *tim-ovfl-common* 6) (defsrv *tim-intr* 6)
(defparameter *tim-calling* 6)             ; the counter whose handler runs, 6 none
(defparameter *tim-intr-mode* 0)           ; hardware status word read at iop-timrman-intr
(defparameter *tim-intr-phase* 0)          ; 1 overflow handler in flight, 2 compare handler in flight
(defparameter *tim-intr-stop* 0)           ; 1 if a handler returned 0 to stop the counter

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

(defun iop-tim-sync-table ()
  "mirror timrman's 6 struct Timer entries into guest IOP RAM at +IOP-TIM-TABLE+ (44 bytes each, [PS2SDK] timrman.c)"
  (dotimes (k 6)
    (let ((base (+ +iop-tim-table+ (* 44 k))))
      (declare (type (unsigned-byte 32) base))
      (iop-mem-write32 (+ base 0)  (logior #xA0000000 (icnt-addr k)))
      (iop-mem-write32 (+ base 4)  (logior (iop-tim-sources k)
                                           (ash (if (< k 3) 16 32) 8)
                                           (ash (iop-tim-prescale-max k) 16)))
      (iop-mem-write32 (+ base 8)  (logior (icnt-line k)
                                           (ash (logand (aref *tim-users* k) #xFF) 8)
                                           (ash (logand (aref *tim-intr* k) #xFF) 16)))
      (iop-mem-write32 (+ base 12) (aref *tim-mode* k))
      (iop-mem-write32 (+ base 16) (aref *tim-config* k))
      (iop-mem-write32 (+ base 20) (logior (logand (aref *tim-flags* k) #xFFFF)
                                           (ash (logand (aref *tim-ovfl-flags* k) #xFFFF) 16)))
      (iop-mem-write32 (+ base 24) (aref *tim-compare* k))
      (iop-mem-write32 (+ base 28) (aref *tim-handler* k))
      (iop-mem-write32 (+ base 32) (aref *tim-common* k))
      (iop-mem-write32 (+ base 36) (aref *tim-ovfl-handler* k))
      (iop-mem-write32 (+ base 40) (aref *tim-ovfl-common* k))))
  nil)

(defun iop-timrman-reset ()
  (dotimes (k 6)
    (setf (aref *tim-users* k) 0 (aref *tim-mode* k) 0 (aref *tim-config* k) 0 (aref *tim-flags* k) 0
          (aref *tim-compare* k) 0 (aref *tim-handler* k) 0 (aref *tim-common* k) 0
          (aref *tim-ovfl-flags* k) 0 (aref *tim-ovfl-handler* k) 0 (aref *tim-ovfl-common* k) 0
          (aref *tim-intr* k) 0)
    ;; R3000A count-read stub for GetTimerReadFunc: lui v0, 0xBF80; lhu/lw v0, off(v0); jr ra; nop
    (let ((fn (+ +iop-tim-read-funcs+ (* 16 k)))
          (off (logand (icnt-addr k) #xFFFF)))
      (declare (type (unsigned-byte 32) fn off))
      (iop-mem-write32 (+ fn 0)  #x3C02BF80)
      (iop-mem-write32 (+ fn 4)  (logior (if (< k 3) #x94420000 #x8C420000) off))
      (iop-mem-write32 (+ fn 8)  #x03E00008)
      (iop-mem-write32 (+ fn 12) 0)))
  ;; counter 5 is threadman's (iopthr.lisp)
  (setf (aref *tim-users* 5) 1)
  (setq *tim-calling* 6 *tim-intr-mode* 0 *tim-intr-phase* 0 *tim-intr-stop* 0)
  (iop-tim-sync-table)
  nil)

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

(defiop "timrman" ("GetTimersTable")
  (iop-tim-sync-table)
  +iop-tim-table+)

(defiop "timrman" ("AllocHardTimer")
  (if (= *iop-in-intr* 1)
      +ke-illegal-context+
      (let ((k 6))
        (declare (type (unsigned-byte 32) k))
        ;; timrman's order of search: 2, 5, 4, 3, 0, 1
        (dotimes (j 6)
          (let ((c (case j (0 2) (1 5) (2 4) (3 3) (4 0) (t 1))))
            (when (and (= k 6) (= (aref *tim-users* c) 0) (/= (logand (iop-tim-sources c) source) 0)
                       (= (if (< c 3) 16 32) size) (>= (iop-tim-prescale-max c) prescale))
              (setq k c))))
        (if (= k 6)
            -150                                                                ; KE_NO_TIMER
            (progn (iop-tim-set-mode k 0) (iop-tim-line-off k)
                   (setf (aref *tim-users* k) 1 (aref *tim-config* k) 0 (aref *tim-flags* k) 0
                         (aref *tim-handler* k) 0 (aref *tim-ovfl-flags* k) 0 (aref *tim-ovfl-handler* k) 0)
                   (iop-tim-id k))))))

(defiop "timrman" ("ReferHardTimer")
  (if (= *iop-in-intr* 1)
      +ke-illegal-context+
      (let ((k 6))
        (declare (type (unsigned-byte 32) k))
        (dotimes (c 6)
          (when (and (= k 6) (> (aref *tim-users* c) 0) (/= (aref *tim-mode* c) 0)
                     (/= (logand (iop-tim-sources c) source) 0)
                     (= (if (< c 3) 16 32) size)
                     (= (logand (aref *tim-mode* c) modemask) mode))
            (setq k c)))
        (if (= k 6)
            -150                                                                ; KE_NO_TIMER
            (progn (setf (aref *tim-users* k) (+ (aref *tim-users* k) 1))
                   (iop-tim-id k))))))

(defiop "timrman" ("FreeHardTimer")
  (let ((k (iop-tim-index id)))
    (cond ((= *iop-in-intr* 1) +ke-illegal-context+)
          ((or (= k 6) (= (aref *tim-users* k) 0)) -151)
          (t (setf (aref *tim-users* k) (- (aref *tim-users* k) 1))
             (when (= (aref *tim-users* k) 0)
               (iop-tim-set-mode k 0) (iop-tim-line-off k)
               (when (= (aref *tim-intr* k) 1)
                 (setf (aref *iop-intr-func* (icnt-line k)) 0 (aref *tim-intr* k) 0))
               (setf (aref *tim-config* k) 0 (aref *tim-flags* k) 0 (aref *tim-handler* k) 0
                     (aref *tim-ovfl-flags* k) 0 (aref *tim-ovfl-handler* k) 0))
             0))))

(defiop "timrman" ("SetTimerMode")
  (let ((k (iop-tim-index id)))
    (unless (= k 6) (iop-tim-set-mode k mode)))
  0)

(defiop "timrman" ("GetTimerStatus")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (icnt-read k 4))))

(defiop "timrman" ("SetTimerCounter")
  (let ((k (iop-tim-index id)))
    (unless (= k 6) (icnt-write k 0 count)))
  0)

(defiop "timrman" ("GetTimerCounter")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (icnt-read k 0))))

(defiop "timrman" ("SetTimerCompare")
  (let ((k (iop-tim-index id)))
    (unless (= k 6) (icnt-write k 8 compare)))
  0)

(defiop "timrman" ("GetTimerCompare")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (icnt-read k 8))))

(defiop "timrman" ("SetHoldMode")
  (when (< holdnum 4)
    (let ((sh (* holdnum 4)))
      (declare (type (unsigned-byte 32) sh))
      (setq *icnt-hold-mode*
            (logior (logand *icnt-hold-mode* (lognot (ash #xF sh)))
                    (ash (logand mode #xF) sh)))))
  0)

(defiop "timrman" ("GetHoldMode")
  (if (< holdnum 4) (logand (ash *icnt-hold-mode* (- (* holdnum 4))) #xF) 0))

(defiop "timrman" ("GetHoldReg")
  (if (< holdnum 4) (aref *icnt-hold-reg* holdnum) 0))

(defiop "timrman" ("GetHardTimerIntrCode")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (icnt-line k))))

(defiop "timrman" ("GetTimerMode")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (aref *tim-mode* k))))

(defiop "timrman" ("GetTimerReadFunc")
  (let ((k (iop-tim-index id)))
    (if (= k 6) -151 (+ +iop-tim-read-funcs+ (* 16 k)))))

(defiop "timrman" ("SetTimerHandler")
  (let ((k (iop-tim-index id)))
    (cond ((= k 6) -151)
          ((/= (aref *tim-mode* k) 0) -156)
          (t (setf (aref *tim-compare* k) compare (aref *tim-handler* k) handler (aref *tim-common* k) arg
                   ;; zero return, the compare's interrupt, repeat
                   (aref *tim-flags* k) (if (= handler 0) 0 #x58))
             0))))

(defiop "timrman" ("SetOverflowHandler")
  (let ((k (iop-tim-index id)))
    (cond ((= k 6) -151)
          ((/= (aref *tim-mode* k) 0) -156)
          (t (setf (aref *tim-ovfl-handler* k) handler (aref *tim-ovfl-common* k) arg
                   ;; overflow interrupt, repeat
                   (aref *tim-ovfl-flags* k) (if (= handler 0) 0 #x60))
             0))))

(defiop "timrman" ("SetupHardTimer")
  (let ((k (iop-tim-index id)) (pre 0))
    (declare (type (unsigned-byte 32) pre))
    (setq pre (case prescale
                (1 0)              ; ps2sdk's switch has no 1, which AllocHardTimer's own prescale 1 needs
                (8 (if (>= k 3) #x2000 #x200))
                (16 #x4000)
                (256 #x6000)
                (t #xFFFFFFFF)))
    (cond ((= *iop-in-intr* 1) +ke-illegal-context+)
          ((= k 6) -151)
          ((/= (aref *tim-mode* k) 0) -154)
          (t (setf (aref *tim-config* k) 0)
             (when (= (aref *tim-intr* k) 0)
               (iop-tim-line-off k)
               (setf (aref *iop-intr-func* (icnt-line k)) +iop-trap-timrman+
                     (aref *iop-intr-arg* (icnt-line k)) k (aref *tim-intr* k) 1))
             (cond ((not (or (= mode 0) (= mode 1) (= mode 3) (= mode 5) (= mode 7))) -405)
                   ((not (or (= source 1) (= source 2) (= source 4))) -152)
                   ((= pre #xFFFFFFFF) -153)
                   (t (setf (aref *tim-config* k)
                            (logior mode #x80000000 pre (if (= source 1) 0 #x100)))
                      0))))))

(defiop "timrman" ("StartHardTimer")
  (let ((k (iop-tim-index id)))
    (cond ((= k 6) -151)
          ((/= (aref *tim-mode* k) 0) -154)
          ((= (aref *tim-config* k) 0) -155)
          (t (iop-tim-set-mode k 0)
             (unless (= (aref *tim-flags* k) 0) (icnt-write k 8 (aref *tim-compare* k)))
             (iop-tim-set-mode k (logior (aref *tim-config* k) (aref *tim-flags* k) (aref *tim-ovfl-flags* k)))
             (unless (= (logand (aref *tim-mode* k) #x30) 0)
               (setq *iop-imask* (logior *iop-imask* (ash 1 (icnt-line k))))
               (iop-intc-update))
             0))))

(defiop "timrman" ("StopHardTimer")
  (let ((k (iop-tim-index id)))
    (cond ((= k 6) -151)
          ((= (aref *tim-mode* k) 0) -156)
          (t (unless (= (logand (aref *tim-mode* k) #x30) 0) (iop-tim-line-off k))
             (iop-tim-set-mode k 0)
             0))))

(define-iop-lib-dispatch iop-timrman 16 "timrman")

(defun iop-timrman-intr (k)
  "timrman's interrupt handler of counter K (a guest call of the interrupt, at its trap): runs the overflow handler
   (SetOverflowHandler) on overflow and/or the compare handler (SetTimerHandler) on target"
  (declare (type (unsigned-byte 32) k))
  (let ((m (icnt-read k 4)))
    (setq *tim-calling* k *tim-intr-mode* m *tim-intr-stop* 0)
    (cond ((and (logbitp 12 m) (/= (aref *tim-ovfl-handler* k) 0))
           (setq *tim-intr-phase* 1)
           (iop-call-guest (aref *tim-ovfl-handler* k) (aref *tim-ovfl-common* k) 0 0 +iop-cont-timer+))
          ((and (logbitp 11 m) (/= (aref *tim-handler* k) 0))
           (setq *tim-intr-phase* 2)
           (iop-call-guest (aref *tim-handler* k) (aref *tim-common* k) 0 0 +iop-cont-timer+))
          (t (setq *tim-calling* 6)
             (iop-timrman-intr-end k 0)))))

(defun iop-timer-handler-returned (v)
  "the overflow or compare handler of *TIM-CALLING* returned V: 0 stops it; compare's non-zero V is the next target"
  (declare (type (unsigned-byte 32) v))
  (let ((k *tim-calling*) (phase *tim-intr-phase*))
    (declare (type (unsigned-byte 32) k phase))
    (if (= phase 1)
        (progn
          (when (= v 0) (setq *tim-intr-stop* 1))
          (if (and (logbitp 11 *tim-intr-mode*) (/= (aref *tim-handler* k) 0))
              (progn (setq *tim-intr-phase* 2)
                     (iop-call-guest (aref *tim-handler* k) (aref *tim-common* k) 0 0 +iop-cont-timer+))
              (progn (setq *tim-calling* 6)
                     (iop-timrman-intr-end k *tim-intr-stop*))))
        (progn
          (if (= v 0) (setq *tim-intr-stop* 1) (icnt-write k 8 v))
          (setq *tim-calling* 6)
          (iop-timrman-intr-end k *tim-intr-stop*)))))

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

(defiop "cdvdman" ("sceCdRead")
  (if (< (cd-read lsn sectors (iop-cstr buf)) 0)
      (progn (say 0 "iop: sceCdRead of " (udec sectors) " sectors at " (udec lsn) " failed: it answers 0")
             0)
      ;; read at once; its end is the CDVD line's interrupt
      (progn (setq *cd-cmdfunc* 1) (iop-intc-raise +iop-cdvd-line+) 1)))

(defiop "cdvdman" ("sceCdGetError" "sceCdSync") 0)

(defiop "cdvdman" ("sceCdSearchFile")
  (let ((name (iop-cstr namep)))
    (if (= (cd-lookup name (cstr-len name 256)) 0)
        (progn (iop-mem-write32 file *iso-file-lba*) (iop-mem-write32 (+ file 4) *iso-file-size*) 1)
        0)))

(defiop "cdvdman" ("sceCdGetDiskType") *disc-type*)
(defiop "cdvdman" ("sceCdDiskReady") 2)

;; sceCdTrayReq(param, traychk): a check (2) gives "not changed" (0: the disc stays in, no tray here,
;; cdvdman.c's mediactl); open (0) and close (1) answer done, the disc still in (unverified)
(defiop "cdvdman" ("sceCdTrayReq")
  (when (= param 2) (iop-mem-write32 traychk 0))
  1)

(defiop "cdvdman" ("sceCdStop" "sceCdBreak") 1)

;; sceCdRI(buffer, status): S-command #x12, the console's i.LINK ID, 8 bytes ([PS2SDK] cdvdman.c), and status
;; 0. The kit's own fixed ID: 08 00 46 (Sony's IEEE OUI, unverified), then 00 00 00 00 01
(defiop "cdvdman" ("sceCdRI")
  (dotimes (i 8) (iop-bus-write 8 (+ buf i) (case i (0 #x08) (2 #x46) (7 1) (t 0))))
  (iop-mem-write32 status 0)
  1)

(defiop "cdvdman" ("sceCdReadClock")
  (iop-cd-clock clock)
  1)

(defiop "cdvdman" ("sceCdStatus") #x0A)

(defiop "cdvdman" ("sceCdCallback")
  (let ((old *cd-callback*))
    (setq *cd-callback* cb)
    old))

(defiop "cdvdman" ("sceCdSC")
  (cond ((/= code #xFFFFFFF7)
         (setq *iop-hle-missing* (+ *iop-hle-missing* 1))
         (say 0 "iop: cdvdman's sceCdSC of code " (hex code 8) " has no HLE: it returns -1")
         #xFFFFFFFF)
        ;; -9: cdvdman's module version ([PS2SDK] cdvdman.c), the one the IOP's image brought
        ((/= *img-cdvdman* 0) *img-cdvdman*)
        (t (setq *iop-hle-missing* (+ *iop-hle-missing* 1))
           (say 0 "iop: sceCdSC asks cdvdman's version, and the IOP runs the console's own cdvdman, "
                "whose version the kit has not: it returns -1")
           #xFFFFFFFF)))

;; sceCdRM(buffer, status): the console's model name, 16 bytes ([PS2SDK] cdvdman.c, S-command #x17 twice).
;; The kit's: "SCPH-7000" and the region's digit (J 0, A 1, E 4, H 6, C 9), zeros after, status 0, as a
;; console of ROMVER's 2.20 would be (unverified)
(defiop "cdvdman" ("sceCdRM")
  (let ((d (case (boot-region) (74 48) (65 49) (69 52) (72 54) (t 57))))
    (dotimes (i 16)
      (iop-bus-write 8 (+ buf i) (case i (0 83) (1 67) (2 80) (3 72) (4 45) (5 55) ((6 7 8) 48) (9 d) (t 0))))
    (iop-mem-write32 status 0)
    1))

(define-iop-lib-dispatch iop-cdvdman 17 "cdvdman")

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

(defiop "ioman" ("io_open")
  (let ((name (iop-cstr namep)))
    (if (or (bytes= name "cdrom") (bytes= name "rom0:ROMVER"))
        (fio-open name)
        (progn (setq *ioman-refused* (+ *ioman-refused* 1))
               (when (= *ioman-refused* 1)
                 (say 0 "iop: ioman's open of " (text name (cstr-len name 200))
                      ": no device of that name is reached through ioman here: it answers -19 (said once,"
                      " counted)"))
               -19))))

(defiop "ioman" ("io_close")
  (setf (aref *fd-used* (logand fd 31)) 0)
  0)

(defiop "ioman" ("io_read")
  (fio-read (logand fd 31) (iop-cstr buf) n))

(defiop "ioman" ("io_write")
  n)

(defiop "ioman" ("io_lseek")
  (fio-seek (logand fd 31) (sext 32 offset) whence))

(defiop "ioman" ("io_AddDrv")
  (if (>= *iodrvs* 16)
      #xFFFFFFFF
      (progn (setf (aref *iodrv-table* *iodrvs*) dev) (setq *iodrvs* (+ *iodrvs* 1))
             (let ((n (iop-cstr (iop-mem32 dev))))
               (say 1 "iop: device " (text n (cstr-len n 32)) " added; its files are not reached yet"))
             0)))

(defiop "ioman" ("io_DelDrv") 0)

(define-iop-lib-dispatch iop-ioman 18 "ioman")
