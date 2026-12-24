;;;; bios.lisp - the HLE BIOS's functions on hand-made calls: memory cards, boot_cnf, the control blocks, the timers,
;;;; the cards' files.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each case sets the argument registers, calls the function of the B
;;;; table as the trap does (CALL-B), and prints the result in v0, the
;;;; events the call raised (delivered at the next interrupt) and what
;;;; B(5Ch) _card_status answers next. The values are those of [PSXSPX]
;;;; "BIOS Memory Card Functions": B(4Eh) _card_write and B(4Fh) _card_read
;;;; return 1 when the transfer starts and 0 only for an invalid sector (400h
;;;; is taken); without a card the transfer ends in a timeout, EvSpTIMOUT
;;;; (100h) of the classes F4000001h (SwCARD) and F0000011h (HwCARD), status
;;;; 11h; a card answers sector 400h with its end byte FFh=BadSector ("Memory
;;;; Card Read/Write Commands"), EvSpERROR (8000h), status 21h.
;;;;
;;;; boot_cnf_values: the code [PSXSPX] lists as "set_conf_without_realloc"
;;;; (its words as the document prints them) reads the A(9Dh) GetConf entry
;;;; of the A table, takes the address from GetConf's first two opcodes (lui
;;;; msw; lw lsw+8) and writes num_TCB, num_EvCB and stacktop there; GetConf
;;;; then returns them, and the code raised no exception.
;;;;
;;;; The control blocks where the table of tables says ("BIOS Memory Map",
;;;; "Table of Tables"), as a game that makes them itself leaves them (as
;;;; SetConf does): C(08h) SysInitMemory moves kernel memory, B(00h) takes
;;;; from it, and the table's TCB and EvCB entries moved there are where
;;;; OpenThread, ChangeThread and OpenEvent work.
;;;;
;;;; B(02h) init_timer (SetRCnt) writes the MODE [PSXSPX] gives it, 48h with
;;;; the flags' bits: bit 0 clear the counter's own clock, which for timer 1
;;;; is the hblank ("Timers"), so a target of 15 with the IRQ raises IRQ5 at
;;;; the 15th hblank and restarts the count.
;;;;
;;;; The cards' files ([PSXSPX] "BIOS Memory Card Functions", "Memory Card
;;;; Data Format"): a fresh card lists nothing; a file made with 2 blocks
;;;; takes blocks 1 and 2 (states 51h and 53h, the size and name in the
;;;; first, the next block's index, the checksum), its sectors go to frames
;;;; 64 on, a write past 1F80h goes on in the second block; firstfile2 finds
;;;; it by "*"; a second file of the name, or one larger than the free
;;;; blocks, is refused with errors 11h and 1Ch; "?" matches in open; an
;;;; asynchronous read raises F4000001h and the descriptor's class, spec 4;
;;;; the file opened again takes a second save in place; erase leaves the
;;;; blocks deleted (A1h, A3h); a slot with no card, 10h.
;;;;
;;;; The CD-ROM's IRQ handler the BIOS puts in the priority 0 chain before the
;;;; boot program ([PSXSPX] "BIOS CDROM Functions"; _96_remove takes it out only
;;;; as the chain's first element, the SysDeqIntRP bug): an interrupt of a
;;;; command the program sent itself is acknowledged in HINTSTS and I_STAT and
;;;; delivered as F0000003h, spec 200h; with the handler removed, a program's
;;;; HookEntryInt hook gets it.
;;;;
;;;; A pointer into the scratchpad (1F800000h, or 9F800000h through KSEG0) that a function is handed reaches
;;;; the scratchpad, as the CPU's stores do: A(27h) bcopy there leaves RAM's first KiB, the exception
;;;; vector and the kernel's table of tables, as it was.
;;;;
;;;; An exception with no handler at each of 1000 instructions: the first 16
;;;; said in full, one line that the rest are counted, and at the end the
;;;; count by code with the last one.

(in-package :sys.ps1.bios)

(defvar *fails* 0)

(defun want (what got expected)
  (format t "~60A ~8,'0X~:[  WRONG, want ~8,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun bios-call (table n a0 a1 a2)
  "A(N) or B(N) (TABLE #xA or #xB) with A0..A2, the events raised before it dropped -> v0"
  (setq *async-n* 0)
  (set-reg r-a0 a0) (set-reg r-a1 a1) (set-reg r-a2 a2) (set-reg r-ra #x80001234)
  (case table (#xA (call-a n)) (#xB (call-b n)) (t (call-c n)))
  (reg r-v0))

(defun b-call (n a0 a1 a2) (bios-call #xB n a0 a1 a2))

(defun want-events (what pairs)
  "the events the last call raised, as PAIRS of class and spec"
  (want (format nil "~A: events raised" what) *async-n* (length pairs))
  (loop for p in pairs for i from 0
        do (want (format nil "~A: event ~D class" what i) (aref *async* (* 2 i)) (first p))
           (want (format nil "~A: event ~D spec" what i) (aref *async* (+ 1 (* 2 i))) (second p))))

(defun put-str (addr text)
  "TEXT and a 00h byte in guest memory at ADDR"
  (dotimes (i (length text)) (wr8 (+ addr i) (char-code (char text i))))
  (wr8 (+ addr (length text)) 0))

(defun dir-u32 (i o)
  "the little-endian word at O of slot 1's directory frame for block I+1"
  (let ((b (* (+ i 1) 128)))
    (logior (aref *card-data* (+ b o)) (ash (aref *card-data* (+ b o 1)) 8)
            (ash (aref *card-data* (+ b o 2)) 16) (ash (aref *card-data* (+ b o 3)) 24))))

(defun dir-sum-ok (i)
  "1 when slot 1's directory frame for block I+1 holds its checksum"
  (let ((b (* (+ i 1) 128)) (x 0))
    (dotimes (k 127) (setq x (logxor x (aref *card-data* (+ b k)))))
    (if (= x (aref *card-data* (+ b 127))) 1 0)))

(defun bios-main ()
  (ps1-reset)
  (setf (aref *card-on* 0) 0 (aref *card-on* 1) 0)
  ;; no card in slot 1: the write starts, and ends in a timeout
  (want "no card: B(4Eh)(00h, 3Fh, buf) returns" (b-call #x4E 0 #x3F #x80010000) 1)
  (want "no card: back at ra" (mips-pc *cpu*) #x80001234)
  (want-events "no card" '((#xF4000001 #x100) (#xF0000011 #x100)))
  (want "no card: B(5Ch)(0) _card_status" (b-call #x5C 0 0 0) #x11)
  (want "no card: B(5Dh)(0) _card_wait" (b-call #x5D 0 0 0) #x11)
  (want "no card: B(4Fh)(00h, 0, buf) returns" (b-call #x4F 0 0 #x80010000) 1)
  ;; an invalid sector: refused, nothing raised
  (want "sector 401h: B(4Eh) returns" (b-call #x4E 0 #x401 #x80010000) 0)
  (want-events "sector 401h" nil)
  (want "sector FFFFFFFFh: B(4Fh) returns" (b-call #x4F 0 #xFFFFFFFF #x80010000) 0)
  ;; a card in slot 2: a frame read, status ready; sector 400h, taken, ends in an error
  (setf (aref *card-on* 1) 1)
  (dotimes (i 128) (setf (aref *card-data* (+ card-bytes (* 3 128) i)) (logand (+ i #x40) #xFF)))
  (want "card: B(4Fh)(10h, 3, buf) returns" (b-call #x4F #x10 3 #x80010000) 1)
  (want "card: the frame's byte 5 in buf" (rd8 #x80010005) #x45)
  (want-events "card" '((#xF4000001 #x4) (#xF0000011 #x4)))
  (want "card: B(5Ch)(1) _card_status" (b-call #x5C 1 0 0) 1)
  (want "card, sector 400h: B(4Eh)(10h, 400h, buf) returns" (b-call #x4E #x10 #x400 #x80010000) 1)
  (want-events "card, sector 400h" '((#xF4000001 #x8000) (#xF0000011 #x8000)))
  (want "card, sector 400h: B(5Ch)(1) _card_status" (b-call #x5C 1 0 0) #x21)
  (want "slot 1 still: B(5Ch)(0) _card_status" (b-call #x5C 0 0 0) #x11)
  ;; ---- boot_cnf_values through GetConf's opcodes
  (kernel-setup 4 16)
  (want "GetConf's lui in the A(9Dh) entry's word" (ram-read32 #x1FC12274) #x3C088000)
  (want "GetConf's lw lsw+8 in the next word" (ram-read32 #x1FC12278) #x8D080A08)
  (loop for w in '(#x8C030474 #x00000000 #x94620000 #x84630004 #x00021400 #x2442FFF8 #x00431021
                   #xAC450000 #xAC440004 #x03E00008 #xAC460008)
        for i from 0 do (ram-write32 (+ #x10000 (* 4 i)) w))
  (mips-reset *cpu* #x80010000)
  (setf (cop0r 12) 0 (cop0r 13) 0)
  (set-reg r-a0 9) (set-reg r-a1 3) (set-reg r-a2 #x801FF000) (set-reg r-ra #x80020000)
  (r3000a-sys-run *cpu* #x80020000 100)
  (want "set_conf_without_realloc: back at ra" (mips-pc *cpu*) #x80020000)
  (want "set_conf_without_realloc: Cause's ExcCode" (logand (ash (cop0r 13) -2) 31) 0)
  (bios-call #xA #x9D #x80030000 #x80030004 #x80030008)
  (want "then GetConf: num_EvCB" (rd32 #x80030000) 9)
  (want "then GetConf: num_TCB" (rd32 #x80030004) 3)
  (want "then GetConf: stacktop" (rd32 #x80030008) #x801FF000)
  (bios-call #xA #x9C 12 2 #x801FFF00)
  (want "SetConf(12, 2, 801FFF00h): num_TCB in boot_cnf_values" (rd32 #x80000A00) 2)
  (want "SetConf: num_EvCB" (rd32 #x80000A04) 12)
  (want "SetConf: stacktop" (rd32 #x80000A08) #x801FFF00)
  ;; ---- the control blocks through the table of tables
  (kernel-setup 4 16)
  (bios-call #xC #x08 #xA000E800 #x1000 0)
  (let ((tcbs (bios-call #xB #x00 (* 2 #xC0) 0 0)) (evcbs (bios-call #xB #x00 (* 4 #x1C) 0 0)))
    (want "after SysInitMemory(A000E800h, 1000h): B(00h)'s first block" tcbs #xA000E800)
    (want "and the next, after the 180h of the first" evcbs #xA000E980)
    (wr32 #x110 tcbs) (wr32 #x114 (* 2 #xC0)) (wr32 #x120 evcbs) (wr32 #x124 (* 4 #x1C))
    (wr32 tcbs #x4000) (wr32 (+ tcbs #xC0) #x1000) (wr32 (rd32 #x108) (logior (logand tcbs #x1FFFFF) #x80000000))
    (want "OpenThread takes the table's second TCB" (bios-call #xB #x0E #x80012340 #x801F0000 0) #xFF000001)
    (want "its pc in that TCB's EPC" (rd32 (+ tcbs #xC0 #x88)) #x80012340)
    (want "a third: none (the table holds two)" (bios-call #xB #x0E #x80012340 #x801F0000 0) #xFFFFFFFF)
    (bios-call #xB #x10 #xFF000001 0 0)
    (want "ChangeThread(FF000001h): the PCB at the table's second TCB" (rd32 (rd32 #x108)) (logior (+ (logand tcbs #x1FFFFF) #xC0) #x80000000))
    (want "and the thread runs at its pc" (mips-pc *cpu*) #x80012340)
    (want "OpenEvent: the table's first EvCB" (bios-call #xB #x08 #xF4000001 4 #x2000) #xF1000000)
    (want "its class in it" (rd32 evcbs) #xF4000001))
  ;; ---- B(02h) SetRCnt: the MODE it writes (INTF, bit 10, reads 1 after a write), then timer 1 in that mode
  (ps1-reset)
  (want "SetRCnt(F2000001h, 15, 1000h) returns" (b-call #x02 #xF2000001 15 #x1000) 1)
  (want "timer 1's MODE: 48h, hblanks 100h, IRQ at the target 10h" (io-read16 #x1F801114) #x558)
  (want "timer 1's target" (io-read16 #x1F801118) 15)
  (b-call #x02 #xF2000000 #x100 #x1001)
  (want "SetRCnt(F2000000h, 100h, 1001h): MODE, the system clock" (io-read16 #x1F801104) #x458)
  (b-call #x02 #xF2000002 0 #x10)
  (want "SetRCnt(F2000002h, 0, 10h): MODE, the gate and bit 8" (io-read16 #x1F801124) #x549)
  (want "SetRCnt(F2000003h, 0, 0) returns" (b-call #x02 #xF2000003 0 0) 0)
  ;; hblanks start at cycle 1615 and every 2152.9 cycles (a line, 3413 GPU clocks)
  (setq *now* 30500) (sys.ps1::run-events)
  (want "timer 1 after 14 hblanks" (io-read16 #x1F801110) 14)
  (want "and no IRQ5 yet" (logand (io-read32 #x1F801070) #x20) 0)
  (setq *now* 32500) (sys.ps1::run-events)
  (want "after 15: at the target" (io-read16 #x1F801110) 15)
  (want "IRQ5" (logand (io-read32 #x1F801070) #x20) #x20)
  (setq *now* 34500) (sys.ps1::run-events)
  (want "after 16: back at 0" (io-read16 #x1F801110) 0)
  ;; ---- the memory card's files: a fresh card reads empty and takes a save
  (ps1-reset)
  (sys.ps1::card-format 0)
  (setf (aref *card-on* 0) 1 (aref *card-on* 1) 0)
  (put-str #x80040000 "bu00:*")
  (want "fresh card: firstfile2(\"bu00:*\")" (b-call #x42 #x80040000 #x80041000 0) 0)
  (put-str #x80040000 "bu00:BASCUS-00000TEST")
  (let ((fd (b-call #x32 #x80040000 (logior #x202 (ash 2 16)) 0)))
    (want "open(\"bu00:BASCUS-00000TEST\", 20202h): made, 2 blocks" fd 2)
    (want "block 1: first of a file" (dir-u32 0 0) #x51)
    (want "its size" (dir-u32 0 4) #x4000)
    (want "its next block (index)" (logand (dir-u32 0 8) #xFFFF) 1)
    (want "its name's bytes 0-3 (\"BASC\")" (dir-u32 0 10) #x43534142)
    (want "its checksum" (dir-sum-ok 0) 1)
    (want "block 2: the last" (dir-u32 1 0) #x53)
    (want "block 2's next: none" (logand (dir-u32 1 8) #xFFFF) #xFFFF)
    (want "block 3: free" (dir-u32 2 0) #xA0)
    (dotimes (i #x180) (wr8 (+ #x80030000 i) (logand (+ i 7) #xFF)))
    (want "write(fd, buf, 180h)" (b-call #x35 fd #x80030000 #x180) #x180)
    (want "card frame 64 (the file's sector 0), byte 5" (aref *card-data* (+ (* 64 128) 5)) 12)
    (want "card frame 66 (sector 2), byte 0" (aref *card-data* (* 66 128)) (logand (+ #x100 7) #xFF))
    (want "lseek(fd, 1F80h, 0)" (b-call #x33 fd #x1F80 0) #x1F80)
    (want "write(fd, buf, 100h) across the blocks" (b-call #x35 fd #x80030000 #x100) #x100)
    (want "card frame 127, byte 0" (aref *card-data* (* 127 128)) 7)
    (want "card frame 128 (block 2's sector 0), byte 0" (aref *card-data* (* 128 128)) (logand (+ #x80 7) #xFF))
    (b-call #x33 fd #x4000 0)
    (want "write at 4000h, the file's end" (b-call #x35 fd #x80030000 #x80) #xFFFFFFFF)
    (want "_get_errno: 16h" (b-call #x54 0 0 0) #x16)
    (want "close(fd)" (b-call #x36 fd 0 0) fd))
  (put-str #x80040000 "bu00:BASCUS*")
  (want "firstfile2(\"bu00:BASCUS*\")" (b-call #x42 #x80040000 #x80041000 0) #x80041000)
  (want-events "firstfile2 reads the card" '((#xF4000001 4) (#xF0000011 4)))
  (want "the direntry's name bytes 0-3" (rd32 #x80041000) #x43534142)
  (want "its attribute" (rd32 #x80041014) #x50)
  (want "its size" (rd32 #x80041018) #x4000)
  (want "its first sector" (rd32 #x80041020) #x40)
  (want "nextfile: no other" (b-call #x43 #x80041000 0 0) 0)
  (put-str #x80040000 "bu00:BASCUS-00000TEST")
  (want "the same name made again" (b-call #x32 #x80040000 (logior #x202 (ash 1 16)) 0) #xFFFFFFFF)
  (want "_get_errno: 11h, it exists" (b-call #x54 0 0 0) #x11)
  (put-str #x80040100 "bu00:BASCUS-00000BIG")
  (want "14 blocks with 13 free" (b-call #x32 #x80040100 (logior #x202 (ash 14 16)) 0) #xFFFFFFFF)
  (want "_get_errno: 1Ch, no space" (b-call #x54 0 0 0) #x1C)
  (put-str #x80040000 "bu00:BASCUS-00000T??T")
  (let ((fd (b-call #x32 #x80040000 #x8001 0)))
    (want "open(\"bu00:BASCUS-00000T??T\", 8001h): asynchronous" fd 2)
    (dotimes (i #x80) (wr8 (+ #x80032000 i) 0))
    (want "read(fd, buf, 80h) returns at once" (b-call #x34 fd #x80032000 #x80) 0)
    (want "the sector in buf, byte 5" (rd8 #x80032005) 12)
    (want-events "asynchronous read" (list (list #xF4000001 4) (list fd 4)))
    (b-call #x36 fd 0 0))
  ;; a second save: the file opened again for writing takes new data, the directory as it was
  (let ((fd (b-call #x32 #x80040000 2 0)))
    (want "a second save: open(\"bu00:BASCUS-00000T??T\", 2)" fd 2)
    (dotimes (i #x80) (wr8 (+ #x80033000 i) #x5A))
    (want "write(fd, buf, 80h) over the first sector" (b-call #x35 fd #x80033000 #x80) #x80)
    (want "card frame 64, byte 5, now" (aref *card-data* (+ (* 64 128) 5)) #x5A)
    (want "block 1 still the file's first" (dir-u32 0 0) #x51)
    (want "its size still" (dir-u32 0 4) #x4000)
    (want "its checksum still right" (dir-sum-ok 0) 1)
    (b-call #x36 fd 0 0))
  (want "erase(\"bu00:BASCUS-00000TEST\")" (b-call #x45 #x80040000 0 0) 1)
  (want "block 1: deleted first" (dir-u32 0 0) #xA1)
  (want "block 2: deleted last" (dir-u32 1 0) #xA3)
  (put-str #x80040000 "bu00:*")
  (want "then firstfile2(\"bu00:*\")" (b-call #x42 #x80040000 #x80041000 0) 0)
  (put-str #x80040000 "bu10:BASCUS-00000TEST")
  (want "slot 2 without a card: open" (b-call #x32 #x80040000 1 0) #xFFFFFFFF)
  (want "_get_errno: 10h" (b-call #x54 0 0 0) #x10)
  ;; a name of 20 characters, the most a directory frame holds, made on a fresh card and found again: the
  ;; direntry's name ends with its 00h at 14h, so a program's strcmp of it with the name it made matches
  (sys.ps1::card-format 0)
  (put-str #x80040000 "bu00:BASCUS-00000TWENTYCH")
  (let ((fd (b-call #x32 #x80040000 (logior #x202 (ash 1 16)) 0)))
    (want "fresh card: open(\"bu00:BASCUS-00000TWENTYCH\", 10202h): made" fd 2)
    (want "close(fd)" (b-call #x36 fd 0 0) fd))
  (dotimes (i #x28) (wr8 (+ #x80041000 i) #xEE))
  (want "firstfile2(\"bu00:BASCUS-00000TWENTYCH\")" (b-call #x42 #x80040000 #x80041000 0) #x80041000)
  (want-events "firstfile2 reads the card" '((#xF4000001 4) (#xF0000011 4)))
  (want "the direntry's name bytes 10h-13h (\"TYCH\")" (rd32 #x80041010) #x48435954)
  (want "its byte 14h, the name's end" (rd8 #x80041014) 0)
  (want "its size" (rd32 #x80041018) #x2000)
  (want "its first sector" (rd32 #x80041020) #x40)
  (want "nextfile: no other" (b-call #x43 #x80041000 0 0) 0)
  ;; ---- a program run into data: an exception with no handler at every instruction, 16 said, then counted
  (kernel-setup 4 16)
  (dotimes (i 1000)
    (setf (cop0r 13) (ash (if (< i 990) 10 4) 2) (cop0r 14) (+ #x80100000 (* 4 i)) (cop0r 8) (* 4 i))
    (hle-exception))
  (exception-summary)
  (want "unhandled exceptions counted" *exc-count* 1000)
  (want "of them code 10 (RI)" (aref *exc-by-code* 10) 990)
  (want "and code 4 (AdEL)" (aref *exc-by-code* 4) 10)
  ;; ---- the CD-ROM's IRQ handler, in the priority 0 chain from the boot: the program's own GetStat raises IRQ2;
  ;; the handler acknowledges HINTSTS and I_STAT and delivers F0000003h spec 200h, so the interrupt is taken once
  ;; (without it IRQ2 stays set and comes back after every instruction)
  (kernel-setup 4 16)
  (want "the priority 0 chain's head: the handler's element" (rd32 (excb-head 0)) #x80006050)
  (want "its first function" (rd32 #x80006058) #xBFC10108)
  (want "_96_remove: out, the chain's first" (progn (bios-call #xA #x56 0 0 0) (rd32 (excb-head 0))) 0)
  (want "_96_init: back" (progn (bios-call #xA #x54 0 0 0) (rd32 (excb-head 0))) #x80006050)
  (bios-call #xC #x02 0 #x80013000 0)                                 ; SysEnqIntRP(0, an element of the program's)
  (want "_96_remove after the program's element: the chain's head" (progn (bios-call #xA #x56 0 0 0) (rd32 (excb-head 0)))
        #x80013000)
  (want "and the handler still after it" (rd32 #x80013000) #x80006050)
  (bios-call #xC #x03 0 #x80013000 0)                                 ; SysDeqIntRP: the program's out again
  (ram-write32 #x10000 #x08004000) (ram-write32 #x10004 0)          ; j 80010000; nop
  (io-write32 #x1F801074 4) (io-write32 #x1F801070 0)
  (io-write8 #x1F801800 1) (io-write8 #x1F801802 #x1F)              ; HINTMSK: every INT
  (set-reg r-a3 0)
  (let ((ev (b-call #x08 #xF0000003 #x200 #x2000)) (calls 0))
    (b-call #x0C ev 0 0)
    (mips-reset *cpu* #x80010000)
    (setf (cop0r 12) #x401 (cop0r 13) 0)
    (io-write8 #x1F801800 0) (io-write8 #x1F801801 1)               ; GetStat
    (setq *frame-limit* (+ *frames* 2) *ps1-stop* 0 calls *bios-calls*)
    (ps1-run)
    (setq *frame-limit* 0 *ps1-stop* 0)
    (want "2 frames on: I_STAT bit 2" (logand (io-read32 #x1F801070) 4) 0)
    (want "HINTSTS's INT" (progn (io-write8 #x1F801800 1) (logand (io-read8 #x1F801803) 7)) 0)
    (want "the event F0000003h/200h: ready (TestEvent)" (b-call #x0B ev 0 0) 1)
    (want "BIOS calls in those 2 frames, under 100" (if (< (- *bios-calls* calls) 100) 1 0) 1))
  ;; ---- a program that removes the handler first and takes IRQ2 in its own HookEntryInt hook, as libetc does:
  ;; the hook gets the INT3 of its GetStat (the handler, left in, ended the exception before the hook)
  (kernel-setup 4 16)
  (bios-call #xA #x72 0 0 0)                                          ; _96_remove
  ;; at 11000h: HINTSTS to [80030000h], acknowledged, IRQ2 acknowledged, then B(17h) ReturnFromException
  (loop for w in '(#x3C081F80 #x34090001 #xA1091800 #x910A1803 #x3C0B8003 #xAD6A0000 #x34090007 #xA1091803
                   #x2409FFFB #xAD091070 #x240A00B0 #x01400008 #x24090017)
        for i from 0 do (ram-write32 (+ #x11000 (* 4 i)) w))
  (dotimes (i 12) (wr32 (+ #x80012000 (* 4 i)) 0))
  (wr32 #x80012000 #x80011000) (wr32 #x80012004 #x801FF000)       ; the hook's jmp_buf: pc, sp
  (wr32 #x80030000 0)
  (b-call #x19 #x80012000 0 0)                                        ; HookEntryInt
  (ram-write32 #x10000 #x08004000) (ram-write32 #x10004 0)
  (io-write32 #x1F801074 4) (io-write32 #x1F801070 0)
  (io-write8 #x1F801800 1) (io-write8 #x1F801802 #x1F)
  (mips-reset *cpu* #x80010000)
  (setf (cop0r 12) #x401 (cop0r 13) 0)
  (io-write8 #x1F801800 0) (io-write8 #x1F801801 1)                   ; GetStat
  (setq *frame-limit* (+ *frames* 2) *ps1-stop* 0)
  (ps1-run)
  (setq *frame-limit* 0 *ps1-stop* 0)
  (want "the program's hook: HINTSTS's INT it read" (logand (rd32 #x80030000) 7) 3)
  (want "I_STAT bit 2" (logand (io-read32 #x1F801070) 4) 0)
  ;; ---- A(A5h) CdReadSector leaves the drive as its reads do: mode 80h, paused after the last sector, its Setloc
  ;; taken, so a program's own ReadN without a Setloc starts again at that last sector
  (setq sys.ps1::*cd-setloc-new* 1)
  (want "CdReadSector(1, 3B5h, buf) returns" (bios-call #xA #xA5 1 #x3B5 #x80030000) 1)
  (want "the drive's mode" sys.ps1::*cd-mode* #x80)
  (want "its head: past the sector read (absolute)" sys.ps1::*cd-lba* (+ #x3B5 1 150))
  (want "its Setloc taken" sys.ps1::*cd-setloc-new* 0)
  ;; ---- the device control blocks ([PSXSPX] "Device Control Blocks"): 150h and 154h; a program that puts its own
  ;; firstfile2 in bu's, as libcard's _patch_card does, gets B(42h)'s call and gives its result
  (kernel-setup 4 16)
  (want "[150h]: the DCBs" (rd32 #x150) #x80000C00)
  (want "[154h]: 10 of 50h" (rd32 #x154) #x320)
  (let ((bu (loop for n below 10 for d = (+ #xC00 (* n #x50))
                  when (and (/= (rd32 d) 0) (= (rd8 (rd32 d)) 98) (= (rd8 (+ (rd32 d) 1)) 117) (= (rd8 (+ (rd32 d) 2)) 0))
                    return d)))
    (want "a DCB named bu" (if bu 1 0) 1)
    (when bu
      (want "its sector size" (rd32 (+ bu 8)) #x80)
      ;; at 11000h: a0 and a1 to [80030000h] and [80030004h], 7 returned; the caller at 1234h a loop
      (loop for w in '(#x3C088003 #xAD040000 #xAD050004 #x24020007 #x03E00008 #x00000000)
            for i from 0 do (ram-write32 (+ #x11000 (* 4 i)) w))
      (ram-write32 #x1234 #x0800048D) (ram-write32 #x1238 0)
      (wr32 (+ bu #x34) #x80011000)
      (ram-write32 #x12000 #x30307562) (ram-write32 #x12004 #x002A583A)          ; "bu00:X*"
      (set-reg r-sp #x801FF000)
      (setf (cop0r 12) 0)
      (b-call #x42 #x80012000 #x80013000 0)
      (setq *frame-limit* (+ *frames* 1) *ps1-stop* 0)
      (ps1-run)
      (setq *frame-limit* 0 *ps1-stop* 0)
      (want "B(42h) with bu's firstfile2 the program's: its result" (reg r-v0) 7)
      (want "its first argument, a file control block" (ram-read32 #x30000) #x80000FA0)
      (want "the FCB's DCB" (rd32 #x0FBC) (logior bu #x80000000))
      (want "its second, the name past \"bu00:\"" (ram-read32 #x30004) #x80012005)
      (want "then back at the caller" (if (<= #x80001234 (mips-pc *cpu*) #x80001238) 1 0) 1)
      ;; the HLE's own firstfile2, which the program's calls, makes the full name again from the FCB
      (set-reg r-a0 #x80000FA0) (set-reg r-a1 #x80012005) (set-reg r-a2 #x80013000) (set-reg r-ra #x80001234)
      (dev-firstfile2)
      (want "the HLE's firstfile2 from the FCB: the name's \"bu00\"" (rd32 #x0FD0) #x30307562)
      (want "and its \":X*\"" (rd32 #x0FD4) #x002A583A)))
  ;; ---- a pointer into the scratchpad reaches the scratchpad, not RAM's first KiB (the exception vector)
  (kernel-setup 4 16)
  (let ((vec (ram-read32 #x80)) (tot (ram-read32 #x100)))
    (dotimes (i 8) (wr8 (+ #x80010000 i) (+ #x11 (* #x11 i))))
    (bios-call #xA #x27 #x80010000 #x1F800080 8)                  ; bcopy(src, dst, len)
    (want "A(27h) bcopy to 1F800080h: the scratchpad's word" (ram-read32 #x1F800080) #x44332211)
    (want "and its second" (ram-read32 #x1F800084) #x88776655)
    (want "RAM at 80h, the exception vector, as it was" (ram-read32 #x80) vec)
    (bios-call #xA #x27 #x1F800080 #x9F800100 4)                  ; through KSEG0
    (want "bcopy from 1F800080h to 9F800100h: the scratchpad's word" (ram-read32 #x1F800100) #x44332211)
    (want "RAM at 100h, the table of tables' first entry, as it was" (ram-read32 #x100) tot)
    (want "A(1Bh) strlen of 1F800080h, 8 bytes and a 00h" (progn (wr8 #x1F800088 0) (bios-call #xA #x1B #x1F800080 0 0)) 8))
  ;; ---- past 16 events waiting for the next interrupt, the next is said as dropped
  (setq *async-n* 0)
  (dotimes (i 17) (post-event #xF4000001 (if (= i 16) #x2000 4)))
  (want "events waiting after 17 posted" *async-n* 16)
  (setq *async-n* 0)
  ;; ---- InitHeap writes nothing at the heap's start; the first malloc makes its block there
  (kernel-setup 4 16)
  (wr32 #x60000 #x8001260C) (wr32 #x60004 0)
  (bios-call #xA #x39 #x80060004 #x1000 0)                            ; InitHeap
  (want "after InitHeap: the words at its address as they were" (rd32 #x60004) 0)
  (want "malloc(10h): the block past its header" (bios-call #xA #x33 #x10 0 0) #x80060008)
  (want "its header: 14h, in use" (rd32 #x60004) #x15)
  ;; ---- a call that nothing answers: counted, 0, and at --log 2 said by its declared name (os/ps1/svc.lisp)
  (let ((unknown *bios-unknown*) (log *bios-log*))
    (setq *bios-log* 2)
    (want "A(07h) isatty, declared without a body" (bios-call #xA #x07 1 0 0) 0)
    (want "B(FFh), not declared" (bios-call #xB #xFF 0 0 0) 0)
    (setq *bios-log* 0)
    (want "A(07h) at --log 0: nothing said" (bios-call #xA #x07 1 0 0) 0)
    (want "the calls counted" (- *bios-unknown* unknown) 3)
    (setq *bios-log* log))
  (format t "~D wrong~%" *fails*)
  nil)

(bios-main)
