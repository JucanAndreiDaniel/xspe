;; An SPU thread group (sputhr.lisp) of two threads on the pool, after
;; spuhost.lisp:
;;   S  a PPU thread imports an SPU ELF (sys_spu_image_import, DIRECT: a
;;      COPY, a FILL and an INFO segment), makes a group of two threads of
;;      it with their own arguments, connects SPU port 1 of each and the
;;      group's RUN event to one event queue, starts the group and receives
;;      every event: the RUN, then 2K sent by the threads at once
;;      (sys_spu_thread_send_event; one that finds the queue full gets
;;      EBUSY and sends again). Each thread sends BASE + j for j below K,
;;      then exits with its own status. The PPU thread joins the group and
;;      reads both exit statuses. In the host mode both SPUs run on host
;;      threads of their own beside the PPU thread.
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; r3 K, r4 BASE, r5 the exit status (each the low word of an argument)
  (defparameter *spus-asm*
    '((rotqbyi 3 3 4) (rotqbyi 4 4 4) (rotqbyi 5 5 4)
      (il 10 0)
      s-loop
      (a 11 4 10)
      s-send
      (wrch 28 11)                                   ; SPU_WrOutMbox: BASE + j
      (ilhu 12 #x0100) (or 12 12 10) (wrch 30 12)    ; SPU_WrOutIntrMbox: port 1, j
      (rdch 13 29)                                   ; SPU_RdInMbox: the result
      (brnz 13 s-send)
      (ai 10 10 1) (ceq 14 10 3) (brz 14 s-loop)
      (wrch 28 5) (stop #x102)))                     ; sys_spu_thread_exit

  ;; r30 the data (prog-data + 0x800), r29 the events left, r27 the sum of the
  ;; threads' values, r26 the RUN events, r25 the thread events
  (defparameter *ppus-asm*
    `(main-s
      (lis 30 4) (addi 30 30 #x800)
      (addi 3 30 0) (addi 4 30 #x200) (li 5 1) ,@(hcall-in "sysPrxForUser" "sys_spu_image_import")
      (stw 3 #x1F0 30)
      (addi 3 30 #x10) (addi 4 30 #x18) (li 5 0) (li 6 64) ,@(syscall 128)
      (addi 3 30 #x30) (li 4 2) (li 5 100) (addi 6 30 #x38) ,@(syscall 170)
      (addi 3 30 #x50) (lwz 4 #x30 30) (li 5 0) (addi 6 30 0) (addi 7 30 #x60) (addi 8 30 #x80) ,@(syscall 172)
      (addi 3 30 #x54) (lwz 4 #x30 30) (li 5 1) (addi 6 30 0) (addi 7 30 #x60) (addi 8 30 #xA0) ,@(syscall 172)
      (lwz 3 #x50 30) (lwz 4 #x10 30) (li 5 1) (li 6 1) ,@(syscall 191)
      (lwz 3 #x54 30) (lwz 4 #x10 30) (li 5 1) (li 6 1) ,@(syscall 191)
      (lwz 3 #x30 30) (lwz 4 #x10 30) (li 5 1) ,@(syscall 185)
      (lwz 3 #x30 30) ,@(syscall 173)
      (stw 3 #x1F4 30)
      (lwz 29 #xC0 30) (li 27 0) (li 26 0) (li 25 0)
      (lis 24 #x5350) (ori 24 24 #x5501)              ; the low word of the USER key
      s-recv
      (lwz 3 #x10 30) (li 4 0) (li 5 0) ,@(syscall 130)
      (cmpwi 3 0) (bne s-fail)
      (cmpw 4 24) (beq s-user)
      (addi 26 26 1) (b s-next)
      s-user
      (add 27 27 7) (addi 25 25 1)
      s-next
      (addi 29 29 -1) (cmpwi 29 0) (bne s-recv)
      (lwz 3 #x30 30) (addi 4 30 #xD0) (addi 5 30 #xD4) ,@(syscall 178)
      (stw 3 #x1F8 30)
      (lwz 3 #x50 30) (addi 4 30 #xD8) ,@(syscall 165)
      (lwz 3 #x54 30) (addi 4 30 #xDC) ,@(syscall 165)
      (std 27 #xE0 30) (stw 26 #xE8 30) (stw 25 #xEC 30)
      (li 3 0) ,@(syscall 41)
      s-fail
      (stw 3 #x1FC 30) (li 3 0) ,@(syscall 41))))

(define-spu-words *spus-prog* *spus-asm*)

(defconstant ppus-org #x2A000)
(defmacro define-ppus-program (name)
  `(define-words ,name ,(ppu-assemble *ppus-asm* ppus-org)))
(define-ppus-program *ppus-prog*)
(defmacro ppus-label (label) (asm-label *ppus-asm* label ppus-org))

(defconstant spus-data (+ prog-data #x800))

(defun put-spus-elf (elf)
  "the SPU ELF of *SPUS-PROG* at ELF: one LOAD at LS 0 (the code, then 0x80 bytes of zeros) and a NOTE"
  (declare (type (unsigned-byte 32) elf))
  (let ((code (* 16 (ceiling (* 4 (length *spus-prog*)) 16))))
    (declare (type (unsigned-byte 32) code))
    (guest-fill elf (+ #x100 code) 0)
    (mem-write 32 elf #x7F454C46) (mem-write 8 (+ elf 4) 1) (mem-write 8 (+ elf 5) 2) (mem-write 8 (+ elf 6) 1)
    (mem-write 16 (+ elf 16) 2) (mem-write 16 (+ elf 18) #x17) (mem-write 32 (+ elf 20) 1)
    (mem-write 32 (+ elf 24) 0) (mem-write 32 (+ elf 28) 52) (mem-write 16 (+ elf 40) 52)
    (mem-write 16 (+ elf 42) 32) (mem-write 16 (+ elf 44) 2)
    ;; LOAD: file 0x100, LS 0, CODE bytes, CODE + 0x80 in memory
    (let ((ph (+ elf 52)))
      (mem-write 32 ph 1) (mem-write 32 (+ ph 4) #x100) (mem-write 32 (+ ph 8) 0) (mem-write 32 (+ ph 12) 0)
      (mem-write 32 (+ ph 16) code) (mem-write 32 (+ ph 20) (+ code #x80)) (mem-write 32 (+ ph 24) 7))
    ;; NOTE: file 0xC0, 0x20 bytes
    (let ((ph (+ elf 84)))
      (mem-write 32 ph 4) (mem-write 32 (+ ph 4) #xC0) (mem-write 32 (+ ph 16) #x20) (mem-write 32 (+ ph 20) #x20))
    (dotimes (i (length *spus-prog*))
      (mem-write 32 (+ elf #x100 (* 4 i)) (aref *spus-prog* i)))
    nil))

(defun run-program-s (cpu k max)
  "program S, each thread sending K events, run for at most MAX instructions -> the events received"
  (declare (type ppu cpu) (type (unsigned-byte 32) k) (type (unsigned-byte 64) max))
  (sched-program cpu (ppus-label main-s))
  (dotimes (i (length *ppus-prog*))
    (mem-write 32 (+ ppus-org (* 4 i)) (aref *ppus-prog* i)))
  (put-spus-elf (+ spus-data #x200))
  (mem-write 32 (+ spus-data #x18) sys_sync_fifo)
  (mem-write 32 (+ spus-data #x1C) sys_ppu_queue)
  ;; thread 0: K events from 1000, status 0x11; thread 1: K from 2000, 0x22
  (mem-write 64 (+ spus-data #x80) k) (mem-write 64 (+ spus-data #x88) 1000) (mem-write 64 (+ spus-data #x90) #x11)
  (mem-write 64 (+ spus-data #xA0) k) (mem-write 64 (+ spus-data #xA8) 2000) (mem-write 64 (+ spus-data #xB0) #x22)
  (mem-write 32 (+ spus-data #xC0) (+ (* 2 k) 1))
  (mem-write 32 (+ spus-data #x1FC) 0)
  (sched-run cpu max)
  (mem-read 32 (+ spus-data #xEC)))

(defun show-program-s ()
  (show-word "import" (mem-read 32 (+ spus-data #x1F0)))
  (show-word "start" (mem-read 32 (+ spus-data #x1F4)))
  (show-word "join" (mem-read 32 (+ spus-data #x1F8)))
  (show-word "a receive that failed" (mem-read 32 (+ spus-data #x1FC)))
  (show-word "RUN events" (mem-read 32 (+ spus-data #xE8)))
  (show-word "the threads' sum" (mem-read 64 (+ spus-data #xE0)))
  (show-word "join cause" (mem-read 32 (+ spus-data #xD0)))
  (show-word "join status" (mem-read 32 (+ spus-data #xD4)))
  (show-word "exit status of thread 0" (mem-read 32 (+ spus-data #xD8)))
  (show-word "exit status of thread 1" (mem-read 32 (+ spus-data #xDC))))
