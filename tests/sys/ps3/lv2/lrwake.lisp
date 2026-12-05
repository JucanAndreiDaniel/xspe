;; an SPU that sleeps until its reservation is lost, after spucas.lisp, on
;; host threads: the SPU reserves a line (getllar), asks for the
;; lost-reservation event alone (SPU_WrEventMask 0x400) and reads
;; SPU_RdEventStat, which sleeps until another processor stores into the
;; line; it acknowledges the event and does it again, M times, then puts its
;; mark by DMA and stops. One PPU thread adds 1 to a word of the line with
;; lwarx and stwcx. until it sees the mark. Every sleep must end: at the
;; store that changed the line (spu.lisp, line-stored), not at a later look.
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; r3 the LS buffer (0x1000), r4 the line's EA, r5 M, r20 the mark, r21 its EA
  (defparameter *spulr-asm*
    '(r-loop
      (wrch 16 3) (il 10 0) (wrch 17 10) (wrch 18 4) (il 11 #xD0) (wrch 21 11) (rdch 12 27)   ; getllar
      (il 13 #x400) (wrch 1 13)                                                            ; the LR event alone
      (rdch 14 0)                                                                          ; sleep until it comes
      (wrch 2 14)                                                                          ; acknowledged
      (ai 5 5 -1) (brnz 5 r-loop)
      ;; the mark: 16 bytes from LS 0x2000 to r21, tag 0, waited for
      (ila 22 #x2000) (stqd 20 0 22) (wrch 16 22) (il 23 0) (wrch 17 23) (wrch 18 21)
      (il 23 16) (wrch 19 23) (il 23 0) (wrch 20 23) (il 23 #x20) (wrch 21 23)
      (il 23 1) (wrch 22 23) (il 23 2) (wrch 23 23) (rdch 24 24)
      (stop #x2003)))

  ;; r30 the data, r29 the word of the line; the mark's first word at 0x200
  (defparameter *ppulr-asm*
    `(main-r
      (lis 30 4) (addi 29 30 #x100)
      r-add
      (lwarx 5 0 29) (addi 5 5 1) (stwcx. 5 0 29) (bne r-add)
      (lwz 6 #x200 30) (cmpwi 6 0) (beq r-add)
      (li 3 0) ,@(syscall 41))))

(defconstant lr-org #x28000)

(defmacro define-lr-programs (spu ppu)
  `(progn
     (define-words ,spu ,(isa.spu:spu-assemble
                          (mapcar (lambda (x) (if (consp x) (mapcar #'spucas-sym x) (spucas-sym x))) *spulr-asm*)))
     (define-words ,ppu ,(ppu-assemble *ppulr-asm* lr-org))))

(define-lr-programs *spulr-prog* *ppulr-prog*)

(defmacro lr-label (label) (asm-label *ppulr-asm* label lr-org))

(defun run-program-r (cpu m max)
  "boot program R as the process and an SPU that sleeps M times for its lost
   reservation, run for at most MAX instructions -> the SPU's mark"
  (declare (type ppu cpu) (type (unsigned-byte 32) m) (type (unsigned-byte 64) max))
  (sched-program cpu (lr-label main-r))
  (dotimes (i (length *ppulr-prog*))
    (mem-write 32 (+ lr-org (* 4 i)) (aref *ppulr-prog* i)))
  (mem-write 32 (+ prog-data #x100) 0)
  (let ((slot (spu-alloc spu-owner-none 0)))
    (dotimes (i (length *spulr-prog*))
      (spu-ls-put32 slot (* 4 i) (aref *spulr-prog* i)))
    (spu-set-reg-word slot 3 #x1000)
    (spu-set-reg-word slot 4 (+ prog-data #x100))
    (spu-set-reg-word slot 5 m)
    (spu-set-reg-word slot 20 #x5C000000)
    (spu-set-reg-word slot 21 (+ prog-data #x200))
    (spu-go slot 0))
  (sched-run cpu max)
  (mem-read 32 (+ prog-data #x200)))
