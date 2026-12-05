;;;; mfc.lisp - the SPU's Memory Flow Controller: DMA and tag groups.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The SPU enqueues a command by writing MFC_LSA, MFC_EAH, MFC_EAL,
;;;; MFC_Size and MFC_TagID, then the opcode to MFC_Cmd (chan.lisp). The
;;;; command enters the 16-entry queue and its tag group (0..31) becomes busy;
;;;; when it completes the group is free again, which MFC_RdTagStat reports.
;;;; The queue is drained as soon as a command is enqueued (DMA is
;;;; synchronous and in order). Main memory is reached only through
;;;; mem-read / mem-write (src/core/mem.lisp); the effective address is EAL
;;;; (the PS3's 32-bit space; EAH is kept).
;;;;
;;;; List stall-and-notify: a list stops after an element with the flag
;;;; that is not its last. Its tag group's bit is set in
;;;; MFC_RdListStallStat, the event SPU_EVENT_SN becomes pending, and the
;;;; rest of the list stays in the queue, its tag group busy, until
;;;; MFC_WrListStallAck names the group. Behind a stalled list wait the
;;;; later commands of its tag group, all of them (the order a fence or a
;;;; barrier bit asks for), and an MFC barrier command with every command
;;;; behind it; the commands of other groups are performed. RPCS3's
;;;; SPUThread.cpp [RPCS3] (facts only).
;;;;
;;;; A malformed command (bad size or alignment) records itself in mfc-error
;;;; and halts the SPU (the hardware raises a DMA error interrupt instead).
;;;; TODO: asynchronous completion; sndsig to another SPU's signal
;;;; registers; PPU proxy queue.

;; command opcodes (b = barrier +1, f = fence +2, s = start +8 on the base)

(in-package :isa.spu)

(defconstant +mfc-put+ #x20)
(defconstant +mfc-putl+ #x24)
(defconstant +mfc-putr+ #x30)
(defconstant +mfc-putrl+ #x34)
(defconstant +mfc-get+ #x40)
(defconstant +mfc-getl+ #x44)
(defconstant +mfc-sndsig+ #xA0)
(defconstant +mfc-putlluc+ #xB0)
(defconstant +mfc-putllc+ #xB4)
(defconstant +mfc-putqlluc+ #xB8)
(defconstant +mfc-barrier+ #xC0)
(defconstant +mfc-eieio+ #xC8)
(defconstant +mfc-sync+ #xCC)
(defconstant +mfc-getllar+ #xD0)

;; MFC_RdAtomicStat values
(defconstant +mfc-putllc-success+ 0)
(defconstant +mfc-putllc-failure+ 1)
(defconstant +mfc-putlluc-success+ 2)
(defconstant +mfc-getllar-success+ 4)

;; SPU_RdEventStat bits
(defconstant +spu-event-tg+ #x1)     ; tag group status update
(defconstant +spu-event-sn+ #x2)     ; list stall-and-notify
(defconstant +spu-event-mb+ #x10)    ; inbound mailbox written
(defconstant +spu-event-le+ #x80)    ; outbound mailbox available
(defconstant +spu-event-s2+ #x100)   ; signal notification 2
(defconstant +spu-event-s1+ #x200)   ; signal notification 1
(defconstant +spu-event-lr+ #x400)   ; lock-line reservation lost

(defun mfc-size-ok (lsa ea size)
  "a valid transfer: 1, 2, 4 or 8 bytes naturally aligned with the same
   offset in both quadwords, or a multiple of 16 up to 16 KiB, both aligned"
  (cond ((= size 0) t)
        ((or (= size 1) (= size 2) (= size 4) (= size 8))
         (and (= (logand lsa (1- size)) 0)
              (= (logand lsa 15) (logand ea 15))))
        (t (and (= (logand size 15) 0) (<= size 16384)
                (= (logand lsa 15) 0) (= (logand ea 15) 0)))))

(defun mfc-transfer (cpu get lsa ea size)
  "copy SIZE bytes between LS address LSA and main memory at EA"
  (declare (type spu cpu) (type (unsigned-byte 32) lsa ea size))
  (dotimes (i size)
    (if get
        (setf (ls-byte (+ lsa i)) (mem-read 8 (+ ea i)))
        (mem-write 8 (+ ea i) (ls-byte (+ lsa i)))))
  (when get (spu-mem-wrote cpu lsa size))
  nil)

(defun mfc-fail (cpu cmd)
  (setf (spu-mfc-error cpu) (logior #x100 cmd))  ; nonzero even for opcode 0
  (spu-halt cpu))

;; in a queue entry's tag: a list that stalled, the entry what is left of it
(defconstant +mfc-stalled+ #x80)

(defun mfc-list (cpu get tag lsa list size q)
  "a list command, queue entry Q: SIZE/8 elements at LS address LIST, each a
   word with the stall-and-notify flag (bit 31) and the transfer size (bits
   0..14) and a word with the EA; element n goes to LSA (advanced by each
   size rounded up to 16) with the low four bits of its EA. After an
   element with the flag that is not the last, the list stalls: entry Q
   becomes the rest of it"
  (let ((base (logand lsa +spu-qmask+)) (count (floor size 8)))
    (dotimes (n count)
      (let* ((at (logand (+ list (* 8 n)) +spu-lslr+))
             (w0 (ls-read 32 at))
             (ea (ls-read 32 (+ at 4)))
             (esize (bit-field w0 0 15))
             (elsa (logior base (logand ea 15))))
        (unless (mfc-size-ok elsa ea esize)
          (mfc-fail cpu (if get +mfc-getl+ +mfc-putl+))
          (return-from mfc-list nil))
        (mfc-transfer cpu get elsa ea esize)
        (setq base (logand (+ base (logand (+ esize 15) (lognot 15))) +spu-lslr+))
        (when (and (logbitp 31 w0) (< (+ n 1) count))
          ;; the event is of a status that had no bit yet
          (when (= (spu-mfc-stall-stat cpu) 0)
            (setf (spu-event-stat cpu) (logior (spu-event-stat cpu) +spu-event-sn+)))
          (setf (spu-mfc-stall-stat cpu) (logior (spu-mfc-stall-stat cpu) (ash 1 tag))
                (aref (spu-mfc-qtag cpu) q) (logior tag +mfc-stalled+)
                (aref (spu-mfc-qlsa cpu) q) base
                (aref (spu-mfc-qea cpu) q) (logand (+ at 8) +spu-lslr+)
                (aref (spu-mfc-qsize cpu) q) (- size (* 8 (+ n 1))))
          (return-from mfc-list nil))))
    nil))

(defun mfc-line-same (cpu ea)
  "the 128-byte line at EA still holds the reservation snapshot"
  (dotimes (i 128 t)
    (unless (= (aref (spu-llr-data cpu) i) (mem-read 8 (+ ea i)))
      (return nil))))

;; (in-line-lock line body...): BODY, in the build with the spu-cas switch
;; (XSPE_THREADS_HOST: guest threads on host threads, src/sched) with the
;; stripe of the 128-byte LINE taken (core's line-locked). The PPU's and the
;; A64's store-exclusives take the same stripe, so a getllar reads, and a
;; putllc compares and copies, with no other reservation store of the line
;; between. The limit: a plain store of another thread takes no stripe, and
;; can still fall between a putllc's compare and its copy (then it is lost).
(defmacro in-line-lock (line &body body)
  (if (build-has :spu-cas) `(line-locked ,line ,@body) `(progn ,@body)))

;; a putllc that succeeded, or a putlluc, has changed LINE: told to whoever
;; sleeps until the line changes (core's line-stored), the stripe let go
(defmacro line-put (line)
  (if (build-has :spu-cas) `(line-stored ,line) nil))

(defun mfc-execute (cpu cmd tag size lsa ea q)
  "perform one MFC command, queue entry Q"
  (declare (type spu cpu) (type (unsigned-byte 8) cmd) (type (unsigned-byte 5) tag q)
           (type (unsigned-byte 32) size lsa ea))
  (let ((base (logand cmd #xF4)))       ; without the b, f and s bits
    (cond
      ((or (= cmd +mfc-barrier+) (= cmd +mfc-eieio+) (= cmd +mfc-sync+)) nil)
      ((= cmd +mfc-getllar+)
       (let ((line (logand ea (lognot 127))) (to (logand lsa #x3FF80)))
         (in-line-lock line
           (dotimes (i 128)
             (let ((b (mem-read 8 (+ line i))))
               (setf (aref (spu-llr-data cpu) i) b
                     (ls-byte (+ to i)) b))))
         (spu-mem-wrote cpu to 128)
         (setf (spu-llr-ea cpu) line (spu-llr-valid cpu) 1
               (spu-mfc-atomic-stat cpu) +mfc-getllar-success+ (spu-mfc-atomic-count cpu) 1)))
      ((= cmd +mfc-putllc+)
       (let ((line (logand ea (lognot 127))))
         (in-line-lock line
           (if (and (= (spu-llr-valid cpu) 1) (= (spu-llr-ea cpu) line) (mfc-line-same cpu line))
               (progn (mfc-transfer cpu nil (logand lsa #x3FF80) line 128)
                      (setf (spu-mfc-atomic-stat cpu) +mfc-putllc-success+))
               (setf (spu-mfc-atomic-stat cpu) +mfc-putllc-failure+)))
         (when (= (spu-mfc-atomic-stat cpu) +mfc-putllc-success+) (line-put line))
         (setf (spu-llr-valid cpu) 0 (spu-mfc-atomic-count cpu) 1)))
      ((or (= cmd +mfc-putlluc+) (= cmd +mfc-putqlluc+))
       (let ((line (logand ea (lognot 127))))
         (in-line-lock line (mfc-transfer cpu nil (logand lsa #x3FF80) line 128))
         (line-put line)
         (when (= (spu-llr-ea cpu) line) (setf (spu-llr-valid cpu) 0))
         (when (= cmd +mfc-putlluc+)
           (setf (spu-mfc-atomic-stat cpu) +mfc-putlluc-success+ (spu-mfc-atomic-count cpu) 1))))
      ((or (= base +mfc-get+) (= base +mfc-put+) (= base +mfc-putr+))
       (if (mfc-size-ok lsa ea size)
           (mfc-transfer cpu (= base +mfc-get+) (logand lsa +spu-lslr+) ea size)
           (mfc-fail cpu cmd)))
      ((or (= base +mfc-getl+) (= base +mfc-putl+) (= base +mfc-putrl+))
       (if (and (= (logand size 7) 0) (<= size 16384))
           (mfc-list cpu (= base +mfc-getl+) tag lsa (logand ea #x3FFF8) size q)
           (mfc-fail cpu cmd)))
      ((= base +mfc-sndsig+)
       ;; TODO: target another SPU's signal register; for now a 4-byte put
       (mfc-transfer cpu nil (logand lsa +spu-lslr+) ea 4))
      (t (mfc-fail cpu cmd)))
    nil))

(defun mfc-enqueue (cpu cmd)
  "queue CMD with the current parameters and mark its tag group busy"
  (declare (type spu cpu) (type (unsigned-byte 32) cmd))
  (let ((n (spu-mfc-qcount cpu)) (tag (bit-field (spu-mfc-tag cpu) 0 5)))
    (setf (aref (spu-mfc-qcmd cpu) n) (bit-field cmd 0 8)
          (aref (spu-mfc-qtag cpu) n) tag
          (aref (spu-mfc-qsize cpu) n) (spu-mfc-size cpu)
          (aref (spu-mfc-qlsa cpu) n) (spu-mfc-lsa cpu)
          (aref (spu-mfc-qea cpu) n) (logior (ash (spu-mfc-eah cpu) 32) (spu-mfc-eal cpu))
          (spu-mfc-qcount cpu) (1+ n)
          (spu-mfc-tag-busy cpu) (logior (spu-mfc-tag-busy cpu) (ash 1 tag))))
  nil)

(defun mfc-drain (cpu)
  "perform the queued commands in order; their tag groups complete. What
   stays queued, its tag group busy: a list that stalled, the later commands
   of its tag group, and an MFC barrier command behind a stalled list with
   all that follows it"
  (declare (type spu cpu))
  (let ((kept 0) (held 0) (all 0))
    (declare (type (unsigned-byte 5) kept) (type (unsigned-byte 32) held) (type (unsigned-byte 1) all))
    (dotimes (n (spu-mfc-qcount cpu))
      (let* ((cmd (aref (spu-mfc-qcmd cpu) n)) (tag (logand (aref (spu-mfc-qtag cpu) n) 31))
             (bit (ash 1 tag)))
        (cond ((or (= all 1) (logtest held bit) (logtest (aref (spu-mfc-qtag cpu) n) +mfc-stalled+)) nil)
              ((and (= cmd +mfc-barrier+) (/= held 0)) (setq all 1))
              (t (mfc-execute cpu cmd tag (aref (spu-mfc-qsize cpu) n) (aref (spu-mfc-qlsa cpu) n)
                              (wrap 32 (aref (spu-mfc-qea cpu) n)) n)))
        (when (or (= all 1) (logtest held bit) (logtest (aref (spu-mfc-qtag cpu) n) +mfc-stalled+))
          (setf (aref (spu-mfc-qcmd cpu) kept) (aref (spu-mfc-qcmd cpu) n)
                (aref (spu-mfc-qtag cpu) kept) (aref (spu-mfc-qtag cpu) n)
                (aref (spu-mfc-qsize cpu) kept) (aref (spu-mfc-qsize cpu) n)
                (aref (spu-mfc-qlsa cpu) kept) (aref (spu-mfc-qlsa cpu) n)
                (aref (spu-mfc-qea cpu) kept) (aref (spu-mfc-qea cpu) n))
          (setq kept (+ kept 1) held (logior held bit)))))
    (setf (spu-mfc-qcount cpu) kept
          (spu-mfc-tag-busy cpu) held)
    (when (/= (logand (spu-mfc-tag-mask cpu) (lognot held)) 0)
      (setf (spu-event-stat cpu) (logior (spu-event-stat cpu) +spu-event-tg+))))
  nil)

(defun mfc-stall-ack (cpu tag)
  "MFC_WrListStallAck: the stalled lists of tag group TAG go on from their
   next element, and what waited behind them follows"
  (declare (type spu cpu) (type (unsigned-byte 5) tag))
  (dotimes (n (spu-mfc-qcount cpu))
    (when (= (aref (spu-mfc-qtag cpu) n) (logior tag +mfc-stalled+))
      (setf (aref (spu-mfc-qtag cpu) n) tag)))
  (mfc-drain cpu)
  nil)
