;;;; sem.lisp - Intel MCS-48 (8048/8049/8035/8039) ISA, timer and interrupt unit tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.mcs48)

(defparameter *fails* 0)
(defvar *cpu* (make-mcs48))
(defparameter *port-out* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *port-in*  (make-array 8 :element-type 'u8 :initial-element #xFF))

(defun mcs48-io-read8 (port)
  (declare (type u8 port))
  (aref *port-in* (logand port 7)))

(defun mcs48-io-write8 (port v)
  (declare (type u8 port) (type u8 v))
  (setf (aref *port-out* (logand port 7)) v)
  nil)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~4,'0X want ~4,'0X~%" name got want)))

(defun load-rom (addr bytes)
  (let ((a addr))
    (dolist (b bytes)
      (mem-write 8 (logand a #xFFF) b)
      (setq a (+ a 1)))))

(defun clear-mem ()
  (dotimes (i #x1100) (mem-write 8 i 0))
  (dotimes (i 8)
    (setf (aref *port-out* i) 0
          (aref *port-in* i) #xFF)))

(defun run-tests ()
  (clear-mem)
  ;; 1. ALU, DA A, SWAP, XCH/XCHD, Register Bank 0/1, DJNZ, MOVP/MOVP3, MOVX, Ports
  (load-rom #x000
    (mcs48-assemble
      '((jmp main)
        (nop)
        ;; 003h: External /INT vector -> jump to handler
        (jmp ext_isr)
        (nop)
        (nop)
        ;; 007h: Timer overflow handler: increment RAM[21h], RETR
        (mov r1 #x21)
        (inc @r1)
        (retr)
        ext_isr
        (cpl f1)
        (mov r0 #x20)
        (inc @r0)
        (retr)
        main
        ;; BCD: 19h + 28h = 41h -> DA A -> 47h
        (mov a #x19)
        (add a #x28)
        (da a)
        (mov r2 a)             ; R2 = 47h
        ;; SWAP & XCHD via @R0
        (mov r0 #x22)
        (mov @r0 #xA5)
        (mov a #x3C)
        (xchd a @r0)           ; A=35h, RAM[22h]=ACh
        (swap a)               ; A=53h
        (mov r3 a)             ; R3 = 53h
        ;; Register bank switching (RB0 vs RB1)
        (sel rb1)
        (mov r2 #x99)
        (sel rb0)
        ;; DJNZ loop: sum 1+2+3+4+5 = 15 (0Fh) in A
        (clr a)
        (mov r4 5)
        loop1
        (add a r4)
        (djnz r4 loop1)
        (mov r5 a)             ; R5 = 0Fh
        ;; MOVX write & read
        (mov r0 #x10)
        (mov a #xBE)
        (movx @r0 a)
        (clr a)
        (movx a @r0)
        (mov r6 a)             ; R6 = BEh
        ;; Ports P1/P2/BUS & ANL/ORL P1
        (mov a #x5A)
        (outl p1 a)
        (anl p1 #x0F)          ; P1 = 0Ah
        (orl p1 #xC0)          ; P1 = CAh
        ;; MOVP3 lookup at 0305h
        (mov a #x05)
        (movp3 a @a)
        (mov r7 a)             ; R7 = ROM[0305h] = 77h
        ;; CALL subroutine in page 1 (0100h)
        (call #x100)
        ;; Enable timer + external IRQs, load T=FFh, start timer
        (mov a #xFF)
        (mov t a)
        (en tcnti)
        (en i)
        (strt t)
        idle
        (jmp idle))
      #x000))
  ;; Subroutine at 0100h: sets RAM[23h] = 55h, returns
  (load-rom #x100
    (mcs48-assemble '((mov r0 #x23) (mov @r0 #x55) (ret)) #x100))
  ;; Lookup byte at 0305h
  (mem-write 8 #x305 #x77)

  (mcs48-reset *cpu* #x7F)
  ;; Run enough instructions to finish setup, CALL/RET, and trigger Timer overflow (32 mcycles)
  (mcs48-run *cpu* 80)
  (chk "r2-daa"   (mcs48-reg-read *cpu* 2) #x47)
  (chk "r3-xchd"  (mcs48-reg-read *cpu* 3) #x53)
  (chk "ram22"    (mcs48-ram-read *cpu* #x22) #xAC)
  (chk "rb1-r2"   (mcs48-ram-read *cpu* #x1A) #x99)
  (chk "r5-djnz"  (mcs48-reg-read *cpu* 5) #x0F)
  (chk "r6-movx"  (mcs48-reg-read *cpu* 6) #xBE)
  (chk "xram10"   (mem-read 8 #x1010) #xBE)
  (chk "p1-out"   (aref *port-out* 1) #xCA)
  (chk "r7-movp3" (mcs48-reg-read *cpu* 7) #x77)
  (chk "call-sub" (mcs48-ram-read *cpu* #x23) #x55)
  (chk "tirq-cnt" (if (>= (mcs48-ram-read *cpu* #x21) 1) 1 0) 1)
  (chk "tf-flag"  (mcs48-tf *cpu*) 1)

  ;; Assert external /INT -> services 003h, toggles F1 and increments RAM[20h]
  (setf (mcs48-irq *cpu*) 1)
  (mcs48-step *cpu*)
  (setf (mcs48-irq *cpu*) 0)
  (mcs48-run *cpu* 8)
  (chk "ext-irq"  (mcs48-ram-read *cpu* #x20) 1)
  (chk "f1-set"   (mcs48-f1 *cpu*) 1)
  (chk "in-irq0"  (mcs48-in-irq *cpu*) 0)

  ;; 2. Counter mode (STRT CNT + T1 falling edges) & JB / JTF / SEL MB1
  (clear-mem)
  (load-rom #x000
    (mcs48-assemble
      '((mov a #xFE)
        (mov t a)
        (strt cnt)
        wait_tf
        (jtf got_tf)
        (jmp wait_tf)
        got_tf
        (mov a #x08)
        (jb 3 got_jb3)
        (mov r1 #xFF)
        got_jb3
        (mov r1 #x42)
        (sel mb1)
        (jmp #x010))
      #x000))
  ;; Bank 1 target at 0810h: sets R2 = 88h
  (load-rom #x810
    (mcs48-assemble '((mov r2 #x88) (jmp #x010)) #x810))

  (mcs48-reset *cpu* #x3F) ; 64B 8048 mode
  (mcs48-run *cpu* 5)
  (mcs48-set-t1 *cpu* 1)
  (mcs48-set-t1 *cpu* 0) ; T: FE -> FF
  (chk "cnt-ff" (mcs48-timer *cpu*) #xFF)
  (mcs48-set-t1 *cpu* 1)
  (mcs48-set-t1 *cpu* 0) ; T: FF -> 00, TF=1
  (chk "cnt-00" (mcs48-timer *cpu*) #x00)
  (mcs48-run *cpu* 12)
  (chk "jtf-clr" (mcs48-tf *cpu*) 0)
  (chk "jb3-ok"  (mcs48-reg-read *cpu* 1) #x42)
  (chk "mb1-ok"  (mcs48-reg-read *cpu* 2) #x88)
  (chk "exc-0"   (mcs48-exc *cpu*) 0)

  ;; 3. jcc page boundary (operand at 0FFh stays in page 0) & STRT T clears prescaler
  (clear-mem)
  (load-rom #x0FC (list #x23 #x01 #x96 #x20)) ; 0FC: MOV A,#1; 0FE: JNZ 20h (operand at 0FFh)
  (load-rom #x020 (list #xB8 #x55))           ; page 0 target: MOV R0,#55h
  (load-rom #x120 (list #xB8 #xEE))           ; wrong page 1 target: MOV R0,#EEh
  (mcs48-reset *cpu* #x7F)
  (setf (mcs48-pc *cpu*) #x0FC)
  (mcs48-run *cpu* 3)
  (chk "jcc-page0" (mcs48-reg-read *cpu* 0) #x55)

  (clear-mem)
  (load-rom #x000 (list #x55))                ; STRT T (1 cycle)
  (mcs48-reset *cpu* #x7F)
  (setf (mcs48-tprescale *cpu*) 17)
  (mcs48-step *cpu*)
  (chk "strt-t-pre" (mcs48-tprescale *cpu*) 1)

  (format t "mcs48_sem: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "mcs48_sem failed")))

(run-tests)
