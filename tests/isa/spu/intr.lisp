;; SPU interrupts (the D and E bits of the indirect branches, the entry at LS
;; 0 with SRR0, iret, SPU_RdMachStat), the MFC's list stall-and-notify with
;; MFC_RdListStallStat and MFC_WrListStallAck, what waits behind a stalled
;; list, and the decrementer with its event

(in-package :isa.spu)

(defun run-on (cpu limit)
  (let ((n (spu-run cpu limit)))
    (format t "ran ~D status ~X stop ~X pc ~5,'0X ie ~D srr0 ~5,'0X~%" n (spu-status cpu) (spu-stop-code cpu)
            (spu-pc cpu) (spu-ie cpu) (spu-srr0 cpu))))

(defun start-at (program entry)
  "PROGRAM loaded at 0 in a new SPU, started at the address of the label ENTRY"
  (let ((cpu (make-spu)) (at 0) (pc 0))
    (dolist (item program)
      (cond ((eq item entry) (setq pc at))
            ((symbolp item) nil)
            ((eq (car item) :align) (setq at (* (second item) (ceiling at (second item)))))
            ((eq (car item) :word) (incf at (* 4 (length (cdr item)))))
            ((eq (car item) :quad) (incf at 16))
            (t (incf at 4))))
    (spu-load-program cpu program 0)
    (spu-start cpu pc)
    cpu))

;;; ---- an interrupt on the inbound mailbox ---------------------------------------------------------

;; the vector at 0; main enables the mailbox's event, then the interrupts
;; with bie; the handler reads the event, the mailbox, the machine status and
;; SRR0, acknowledges, and returns with irete; r3 counts the handler's runs
(defparameter *mbox-program*
  '((br handler)
    main (il 1 #x10) (wrch 1 1)
    (rdch 20 13)                          ; machine status: 0
    (ila 2 on) (bi 2 :rb 16)              ; bie
    on (rdch 21 13)                       ; machine status: 1
    spin (brz 3 spin)
    (ila 2 off) (bi 2 :rb 32)             ; bid
    off (rdch 22 13)                      ; machine status: 0
    (rdch 9 3)                            ; blocks on the signal register
    (stop #x11)
    handler (rdch 11 0) (rdch 12 29) (wrch 2 11)
    (rdch 13 13)                          ; machine status in the handler: 0
    (rdch 14 15)                          ; SRR0
    (ai 3 3 1)
    (iret :rb 16)))                       ; irete

(format t "an event before the interrupts are enabled: taken as bie's target is reached~%")
(let ((cpu (start-at *mbox-program* 'main)))
  (spu-write-in-mbox cpu #xBEEF)
  (run-on cpu 1000)
  (show-regs cpu 3 11 12 13 14 20 21 22)
  (format t "blocked on channel ~D; a mailbox word with the interrupts disabled:~%" (spu-wait-ch cpu))
  (spu-write-in-mbox cpu 1)
  (run-on cpu 1000))

(format t "an event while the program spins:~%")
(let ((cpu (start-at *mbox-program* 'main)))
  (run-on cpu 50)
  (spu-write-in-mbox cpu #xF00D)
  (run-on cpu 1000)
  (show-regs cpu 3 12 14))

;; an SPU blocked on a channel takes the interrupt: SRR0 is the blocked
;; instruction, which irete runs again
(format t "an event while the program is blocked on a channel:~%")
(let ((cpu (start-at '((br handler)
                       main (il 1 #x10) (wrch 1 1) (ila 2 on) (bi 2 :rb 16)
                       on (rdch 9 3)       ; the signal register
                       (stop #x12)
                       handler (rdch 12 29) (wrch 2 1) (rdch 14 15) (ai 3 3 1) (iret :rb 16))
                     'main)))
  (run-on cpu 1000)
  (format t "pending ~A~%" (spu-interrupt-pending cpu))
  (spu-write-in-mbox cpu #xCAFE)
  (format t "pending ~A~%" (spu-interrupt-pending cpu))
  (run-on cpu 1000)
  (show-regs cpu 3 12 14)
  (spu-write-signal cpu 1 #x51)
  (run-on cpu 1000)
  (show-regs cpu 9))

;; D and E on a branch not taken change nothing; both set: D wins; a plain
;; iret leaves the interrupts as the entry left them (disabled)
(format t "the bits of branches not taken, of both bits, of a plain iret:~%")
(let ((cpu (start-at '((br handler)
                       main (il 1 #x10) (wrch 1 1) (il 4 1) (ila 2 a)
                       (biz 4 2 :rb 16) (rdch 20 13)        ; not taken: 0
                       (binz 4 2 :rb 16)
                       a (rdch 21 13)                       ; taken, E: 1
                       (ila 2 b) (bihnz 4 2 :rb 48)
                       b (rdch 22 13)                       ; D and E: 0
                       (ila 2 c) (bisl 5 2 :rb 16)
                       c (rdch 23 13)                       ; bisle: 1
                       (ila 2 d) (bihz 4 2 :rb 32) (rdch 24 13) ; not taken: 1
                       spin (brz 3 spin)
                       (rdch 25 13)                         ; after a plain iret: 0
                       (stop #x13)
                       d (stop 1)
                       handler (rdch 12 29) (wrch 2 1) (ai 3 3 1) (iret))
                     'main)))
  (run-on cpu 40)
  (spu-write-in-mbox cpu 7)
  (run-on cpu 1000)
  (show-regs cpu 3 20 21 22 23 24 25))

;; bisled: the branch and the link when an event is pending, its E bit then
(format t "bisled:~%")
(let ((cpu (start-at '((br handler)
                       main (il 1 #x10) (wrch 1 1) (ila 2 seen)
                       (bisled 5 2) (il 20 1)               ; no event: falls through
                       (rdch 21 13)
                       (stop #x14)
                       seen (rdch 12 29) (wrch 2 1) (stop #x15)
                       handler (stop 2))
                     'main)))
  (run-on cpu 100)
  (show-regs cpu 5 20 21)
  (spu-write-in-mbox cpu 9)
  (spu-start cpu 4)
  (run-on cpu 100)
  (show-regs cpu 5 12))

;;; ---- list stall-and-notify -----------------------------------------------------------------------

(defun stall-memory ()
  (dotimes (i 3) (mem-write 128 (+ #x50000 (* 16 i)) (* (+ i 1) #x11111111111111111111111111111111)))
  (mem-write 128 #x60000 #xAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA)
  (mem-write 128 #x60010 #xBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB)
  (mem-write 128 #x60020 #xCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC))

(defun stall-list (cpu flags)
  "three elements of 16 bytes at LS 0x2000, element i with the stall-and-notify flag when bit i of FLAGS"
  (dotimes (i 3)
    (ls-write 32 (+ #x2000 (* 8 i)) (logior 16 (if (logbitp i flags) #x80000000 0)))
    (ls-write 32 (+ #x2004 (* 8 i)) (+ #x50000 (* 16 i)))))

;; polled, interrupts disabled: a getl of tag 5 whose first two elements
;; have the flag. While it is stalled: a get of tag 6 is done, a get of tag 5
;; waits, a barrier and a get of tag 6 behind it wait
(defparameter *stall-program*
  '((stop 3)
    main (il 1 2) (wrch 1 1)                               ; event mask: stall-and-notify
    (ila 1 #x3000) (wrch 16 1) (ila 3 #x2000) (wrch 18 3) (il 4 24) (wrch 19 4)
    (il 5 5) (wrch 20 5) (il 6 #x44) (wrch 21 6)           ; getl, tag 5
    (rdch 20 0)                                            ; events: 2
    (rdch 21 25)                                           ; stall status: tag 5
    (rchcnt 22 25)                                         ; its count after the read: 0
    (lqa 40 #x3000) (lqa 41 #x3010)                        ; element 0 there, element 1 not
    ;; a get of tag 6
    (ila 1 #x3100) (wrch 16 1) (ilhu 3 6) (wrch 18 3) (il 4 16) (wrch 19 4)
    (il 5 6) (wrch 20 5) (il 6 #x40) (wrch 21 6)
    (lqa 42 #x3100)                                        ; done
    ;; a get of tag 5: waits behind the list
    (ila 1 #x3110) (wrch 16 1) (ilhu 3 6) (iohl 3 #x10) (wrch 18 3)
    (il 5 5) (wrch 20 5) (wrch 21 6)
    (lqa 43 #x3110)                                        ; not done
    (rchcnt 23 21)                                         ; room in the queue: 14
    (il 7 #x60) (wrch 22 7) (il 8 0) (wrch 23 8) (rdch 24 24) ; tag status of 5 and 6, now: 6
    ;; a barrier (tag 7), then a get of tag 6: both wait
    (il 5 7) (wrch 20 5) (il 9 #xC0) (wrch 21 9)
    (ila 1 #x3120) (wrch 16 1) (ilhu 3 6) (iohl 3 #x20) (wrch 18 3)
    (il 5 6) (wrch 20 5) (wrch 21 6)
    (lqa 44 #x3120)                                        ; not done
    (rchcnt 25 21)                                         ; room: 12
    (wrch 23 8) (rdch 26 24)                               ; tag status now: none of 5 and 6
    (wrch 2 20)                                            ; acknowledge the event
    (il 5 5) (wrch 26 5)                                   ; acknowledge the stall: on to element 1
    (rdch 27 0) (rdch 28 25)                               ; it stalled again: 2, tag 5
    (lqa 45 #x3010) (lqa 46 #x3020) (lqa 47 #x3110)        ; element 1 there, 2 not, the get of tag 5 not
    (wrch 2 27) (wrch 26 5)                                ; the rest
    (rchcnt 29 25) (rchcnt 30 21)                          ; no stall, the queue empty: 0, 16
    (il 8 2) (wrch 23 8) (rdch 31 24)                      ; tag status, all: 5 and 6
    (lqa 48 #x3020) (lqa 49 #x3110) (lqa 50 #x3120)
    (stop #x21)))

(format t "a stalled list, polled:~%")
(stall-memory)
(let ((cpu (start-at *stall-program* 'main)))
  (stall-list cpu 3)
  (run-on cpu 1000)
  (show-regs cpu 20 21 22 23 24 25 26 27 28 29 30 31)
  (show-regs cpu 40 41 42 43 44 45 46 47 48 49 50))

;; the flag on the last element alone: no stall
(format t "the flag on the last element:~%")
(let ((cpu (start-at '((stop 3)
                       main (ila 1 #x3000) (wrch 16 1) (ila 3 #x2000) (wrch 18 3) (il 4 24) (wrch 19 4)
                       (il 5 5) (wrch 20 5) (il 6 #x44) (wrch 21 6)
                       (rchcnt 20 25) (rchcnt 21 21) (lqa 40 #x3020) (stop #x22))
                     'main)))
  (stall-list cpu 4)
  (run-on cpu 1000)
  (format t "events ~X~%" (spu-event-stat cpu))
  (show-regs cpu 20 21 40))

;; by interrupt: the handler acknowledges each stall; r10 counts its runs
(format t "a stalled list, by interrupt:~%")
(let ((cpu (start-at '((br handler)
                       main (il 1 2) (wrch 1 1) (ila 2 on) (bi 2 :rb 16)
                       on (ila 1 #x3000) (wrch 16 1) (ila 3 #x2000) (wrch 18 3) (il 4 24) (wrch 19 4)
                       (il 5 5) (wrch 20 5) (il 6 #x44) (wrch 21 6)
                       (il 7 #x20) (wrch 22 7) (il 8 2) (wrch 23 8) (rdch 24 24)
                       (lqa 40 #x3000) (lqa 41 #x3010) (lqa 42 #x3020)
                       (stop #x23)
                       handler (rdch 11 0) (rdch 12 25) (wrch 2 11) (ai 10 10 1)
                       (rdch 14 15) (il 15 5) (wrch 26 15) (iret :rb 16))
                     'main)))
  (stall-list cpu 3)
  (run-on cpu 1000)
  (show-regs cpu 10 11 12 14 24 40 41 42))

;;; ---- the decrementer ------------------------------------------------------------------------------

;; alone, an SPU's time base is the count of the instructions it ran
(format t "the decrementer counts down:~%")
(let ((cpu (start-at '((stop 3)
                       main (il 1 100) (wrch 7 1) (rdch 20 8) (nop) (nop) (rdch 21 8)
                       (il 1 2) (wrch 7 1) (nop) (nop) (nop) (rdch 22 8)      ; below 0
                       (rchcnt 23 0)                                         ; TM not in the mask: 0
                       (il 2 #x20) (wrch 1 2) (rchcnt 24 0) (rdch 25 0)      ; in the mask: 1, 0x20
                       (wrch 2 25) (rchcnt 26 0)                             ; acknowledged: 0
                       (il 1 3) (wrch 7 1) (nop) (nop) (nop) (nop)
                       (il 1 50) (wrch 7 1)                                  ; written again after an underflow:
                       (rdch 27 0)                                           ; the event is not lost: 0x20
                       (il 1 0) (wrch 1 1) (wrch 2 27)                       ; acknowledged out of the mask: it stops
                       (rdch 28 8) (nop) (nop) (rdch 29 8)                   ; the same value twice
                       (il 1 9) (wrch 7 1) (rdch 30 8) (rdch 31 8)           ; written: it counts again
                       (stop #x31))
                     'main)))
  (run-on cpu 1000)
  (show-regs cpu 20 21 22 23 24 25 26 27 28 29 30 31))

;; its interrupt: the handler sends the program on through SRR0. The
;; count that a new SPU starts with is 0 and has passed 0 by the first
;; write, which keeps that event: the program acknowledges it
(format t "the decrementer's interrupt:~%")
(let ((cpu (start-at '((br handler)
                       main (il 2 #x20) (wrch 1 2) (il 1 20) (wrch 7 1) (wrch 2 2) (ila 2 spin) (bi 2 :rb 16)
                       spin (br spin)
                       out (rdch 21 8) (stop #x32)
                       handler (rdch 11 0) (wrch 2 11) (rdch 14 15) (ila 15 out) (wrch 14 15) (ai 3 3 1) (iret))
                     'main)))
  (run-on cpu 1000)
  (show-regs cpu 3 11 14))
