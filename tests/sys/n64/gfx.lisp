;;;; gfx.lisp - the graphics microcode in HLE (src/sys/n64/gfx) on small hand-made display lists.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; No microcode is in git: each case writes in DMEM only the words of the
;;;; microcode's data that its commands read (the overlay table, the
;;;; G_MOVEWORD table's segment entry, the othermode words), at the
;;;; addresses of [F3DEX2] f3dex2.s. The RDP words expected are worked by
;;;; hand from f3dex2.s and gbi.h. Each line says "ok" or what it got and
;;;; expected: the golden file tests/golden/n64_gfx.out is every line "ok".

(in-package :sys.n64.gfx)

(defparameter *fails* 0)

(defun check (what got expected)
  (if (eql got expected)
      (format t "~A: ok~%" what)
      (progn (setq *fails* (+ *fails* 1))
             (format t "~A: BAD, got ~X expected ~X~%" what got expected))))

(defconstant t-ucode #x200000)      ; the microcode's text (the overlays read from it)
(defconstant t-dl #x100000)         ; the display list
(defconstant t-dl2 #x110000)        ; the display list G_DL calls, segment 1
(defconstant t-fifo #x300000)       ; output_buff: the RDP FIFO
(defconstant t-fifo-end #x310000)   ; output_buff_size: the FIFO's end
(defconstant t-yield #x320000)      ; yield_data_ptr

(defun wr (a hi lo)
  "a command, w0 HI and w1 LO, at RDRAM A"
  (mem-write 32 a hi)
  (mem-write 32 (+ a 4) lo))

(defun fresh-task ()
  "a machine at power on, a task in DMEM as rspboot leaves it: the task's
   words, the microcode's data words the cases read, the RSP halted"
  (setq *rdram-size* #x800000)
  (n64-power-on)
  (dotimes (i 512) (mem-write 64 (+ +dmem+ (* 8 i)) 0))
  ;; OSTask (DMEM 0xFC0): M_GFXTASK, flags 0, ucode, dram_stack, the FIFO, data_ptr, yield_data_ptr
  (set-dmem32 dm-ostask 1)
  (set-dmem32 (+ dm-ostask #x10) t-ucode)
  (set-dmem32 (+ dm-ostask #x20) #x330000)
  (set-dmem32 (+ dm-ostask #x28) t-fifo)
  (set-dmem32 (+ dm-ostask #x2C) t-fifo-end)
  (set-dmem32 (+ dm-ostask #x30) t-dl)
  (set-dmem32 (+ dm-ostask #x38) t-yield)
  ;; the overlay table: offsets into the text, 8 bytes each, to IMEM 0x1F00
  (dolist (e (list dm-overlayinfo0 dm-overlayinfo1 dm-overlayinfo2 dm-overlayinfo3))
    (set-dmem32 e 0)
    (set-dmem16 (+ e 4) 7)
    (set-dmem16 (+ e 6) #x1F00))
  ;; movewordTable: G_MW_SEGMENT (6) at segmentTable
  (set-dmem16 (+ dm-movewordtable 6) dm-segmenttable)
  ;; the othermode words: the G_SETOTHERMODE command byte, all modes 0
  (set-dmem32 dm-othermode0 #xEF000000)
  (set-dmem32 dm-othermode1 0)
  ;; the RSP halted at the microcode's start; a BREAK raises SP's interrupt
  (isa.mips::mips-bus-write32 #x04040010 #x2B06)          ; SET_HALT, CLR_BROKE, SET_INTR_BREAK, CLR_SIG0 SIG1 SIG2
  (dotimes (n 32) (setf (aref (mips-gpr *rsp*) n) 0)))

(defun test-passthrough ()
  ;; G_RDPPIPESYNC, G_SETPRIMCOLOR, a segment by G_MOVEWORD, G_DL to it
  ;; (G_SETTIMG, segmented, then G_ENDDL back), G_SETCYCLETYPE(G_CYC_COPY),
  ;; G_ENDDL: the end of the task
  (fresh-task)
  (wr (+ t-dl #x00) #xE7000000 0)
  (wr (+ t-dl #x08) #xFA000000 #xFF8000FF)
  (wr (+ t-dl #x10) #xDB060004 t-dl2)      ; gsSPSegment(1, t-dl2)
  (wr (+ t-dl #x18) #xDE000000 #x01000000) ; gsSPDisplayList(segment 1, offset 0)
  (wr (+ t-dl #x20) #xE3000A01 #x00200000) ; gsDPSetCycleType(G_CYC_COPY): shift 20, length 2
  (wr (+ t-dl #x28) #xDF000000 0)
  (wr (+ t-dl2 #x00) #xFD100000 #x01000040) ; gsDPSetTextureImage(RGBA 16b, width 1, segment 1 + 0x40)
  (wr (+ t-dl2 #x08) #xDF000000 0)
  (gfx-task 0)
  ;; the RDP words: w1 of a sync is DMEM's old word (0 here); G_SETTIMG's
  ;; address physical; G_SETOTHERMODE_H sends the othermode words, bits 20-21 set
  (check "pipe sync w0" (mem-read 32 (+ t-fifo #x00)) #xE7000000)
  (check "pipe sync w1" (mem-read 32 (+ t-fifo #x04)) 0)
  (check "prim color w0" (mem-read 32 (+ t-fifo #x08)) #xFA000000)
  (check "prim color w1" (mem-read 32 (+ t-fifo #x0C)) #xFF8000FF)
  (check "texture image w0" (mem-read 32 (+ t-fifo #x10)) #xFD100000)
  (check "texture image w1: segment 1 to physical" (mem-read 32 (+ t-fifo #x14)) (+ t-dl2 #x40))
  (check "othermode w0" (mem-read 32 (+ t-fifo #x18)) #xEF200000)
  (check "othermode w1" (mem-read 32 (+ t-fifo #x1C)) 0)
  (check "segment 1 in the segment table" (dmem32 (+ dm-segmenttable 4)) t-dl2)
  (check "othermode in DMEM" (dmem32 dm-othermode0) #xEF200000)
  (check "the display list stack empty" (dmem8 dm-dlstacklength) 0)
  ;; the FIFO: the first buffer does not fit before output_buff_size
  ;; (DPC_START was set there), so it starts again at output_buff
  (check "DPC_START at output_buff" *dpc-start* t-fifo)
  (check "DPC_END after 4 commands" *dpc-end* (+ t-fifo #x20))
  (check "rdpFifoPos" (dmem32 dm-rdpfifopos) (+ t-fifo #x20))
  ;; the end: SIG2 (task done), halted and broke, SP's interrupt
  (check "SP_STATUS: SIG2 halt broke intr-break" (logand *sp-status* #x3FF) #x243)
  (check "MI: SP's interrupt" (logand *mi-intr* 1) 1)
  (check "commands run" *gfx-cmds* 8))

(defun test-yield ()
  ;; the CPU asked for a yield (SIG0) before the first command: the
  ;; microcode saves DMEM to yield_data_ptr, its place in the display list
  ;; and the text's address at its end, and sets SIG1 and SIG2
  (fresh-task)
  (setq *gfx-cmds* 0)
  (wr t-dl #xFA000000 #x11223344)
  (wr (+ t-dl 8) #xDF000000 0)
  (dotimes (i #x180) (mem-write 64 (+ t-yield (* 8 i)) 0))
  (isa.mips::mips-bus-write32 #x04040010 #x400)           ; SET_SIG0
  (gfx-task 0)
  (check "yield: no command run" *gfx-cmds* 0)
  (check "yield: the display list's place saved (DMA to RDRAM)" (mem-read 32 (+ t-yield #xBF8)) t-dl)
  (check "yield: the text's address saved" (mem-read 32 (+ t-yield #xBFC)) t-ucode)
  (check "yield: DMEM saved (othermode)" (mem-read 32 (+ t-yield dm-othermode0)) #xEF000000)
  (check "yield: SP_STATUS SIG0 SIG1 SIG2 halt broke" (logand *sp-status* #x3FF) #x3C3)
  (check "yield: nothing to the RDP" *dpc-end* t-fifo-end))

(defun culldl-case (uc clip)
  "G_CULLDL of vertices 0 and 1, both with clip flags CLIP, in a called list:
   the first RDP word's w1, 1 when the list ran on, 2 when it was culled"
  (fresh-task)
  (set-dmem16 dm-vertextable #x600)
  (set-dmem16 (+ dm-vertextable 2) #x628)
  (set-dmem32 (+ #x600 vtx-clip) clip)
  (set-dmem32 (+ #x628 vtx-clip) clip)
  (wr t-dl #xDE000000 t-dl2)
  (wr (+ t-dl 8) #xFA000000 2)
  (wr (+ t-dl #x10) #xDF000000 0)
  (wr t-dl2 #x03000000 2)                  ; gsSPCullDisplayList(0, 1)
  (wr (+ t-dl2 8) #xFA000000 1)
  (wr (+ t-dl2 #x10) #xDF000000 0)
  (gfx-task uc)
  (mem-read 32 (+ t-fifo 4)))

(defun test-culldl ()
  ;; CLIP_ALL ([F3DEX2] gbi_internal.h): NEAR is -w (0x80) with CFG_NoN, -z (0x40) without
  (check "G_CULLDL, NoN: past -z is not culled" (culldl-case +uc-non+ #x40) 1)
  (check "G_CULLDL, NoN: past -w is culled" (culldl-case +uc-non+ #x80) 2)
  (check "G_CULLDL: past -w is not culled" (culldl-case 0 #x80) 1)
  (check "G_CULLDL: past -z is culled" (culldl-case 0 #x40) 2)
  (check "G_CULLDL: past +x is culled" (culldl-case 0 #x1000) 2)
  (check "G_CULLDL: on screen is not culled" (culldl-case +uc-non+ 0) 1))

(defun test-layout ()
  ;; f3dex2.s: lightBufferLookat at 0x1F0 (two lights of 0x18), lightBufferMain after it
  (check "ltBufOfs = lightBufferMain - spFxBase" ltbufofs (- (+ #x1F0 (* 2 #x18)) dm-spfxbase)))

(defun test-boot ()
  ;; rspboot watched (task.lisp RSP-HLE-BOOTED): its own code at 0x080
  ;; (from 0x07C) is not the microcode's start; a jump there is
  (fresh-task)
  (setq *rsp-hle* 2 *gfx-lle-tasks* 0)
  (rsp-set-pc *rsp* #x080)
  (isa.mips::mips-bus-write32 #x04040010 #x1)             ; CLR_HALT: running
  (setq *rsp-hle* 2)
  (check "boot: 0x07C to 0x080 goes on" (rsp-hle-booted #x07C) 0)
  (check "boot: still watched" *rsp-hle* 2)
  ;; IMEM 0x1080 zero: a text not known, the RSP goes on
  (dotimes (i #x1F8) (mem-write 64 (+ +imem+ #x80 (* 8 i)) 0))
  (check "boot: a jump to 0x080, an unknown text" (rsp-hle-booted #x3E0) 0)
  (check "boot: the RSP goes on" *rsp-hle* 0)
  (check "boot: counted on the RSP" *gfx-lle-tasks* 1))

(defun gfx-main ()
  (test-passthrough)
  (test-yield)
  (test-culldl)
  (test-layout)
  (test-boot)
  (format t "failures: ~D~%" *fails*))

(gfx-main)
