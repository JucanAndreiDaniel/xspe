;; The GPU's engines (src/isa/maxwell: m3d.lisp, compute.lisp, upload.lisp, with the macro unit of
;; src/isa/mme) on hand-built pushbuffers. The cases are those of a program that runs ScarletNX's own puller, 3D
;; engine, macro interpreter and inline-to-memory engine on the same words, built from ScarletNX's tests/gpu_park.c ([SCARLETNX]); the lines up to "syncpoint 50" are that
;; program's output, line for line. Then the counts of what the kit does not describe yet.

(in-package :isa.maxwell)

(host-wmem-reserve 39)

;;; the system's part: syncpoints in an array
(defvar *syncpt* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defun maxwell-syncpt-read (id) (aref *syncpt* id))
(defun maxwell-syncpt-incr (id) (setf (aref *syncpt* id) (wrap 32 (+ (aref *syncpt* id) 1))) (maxwell-run 0))

;;; the GPU's pages 0x0000-0xFFFF show guest memory at 0x10_0000_0000; the pushbuffers packed from OPB, the release
;;; of each run's end at DONE, the macros' constant buffer at OUT
(defconstant +guest+ #x1000000000)
(defconstant +opb+ #x2000)
(defconstant +done+ #x8000)
(defconstant +out+ #x8800)
(maxwell-reset)
(gmmu-map 0 +guest+ #x10000 0)
(defun gput (gva v) (wmem-write 32 (gmmu-translate gva) v))
(defun gget (gva) (wmem-read 32 (gmmu-translate gva)))
(defvar *opb* +opb+)
(defvar *runs* 0)
(defvar *words* nil)
(defun w (&rest ws) (setq *words* (append *words* ws)))
(defun h (mode sub m n) (pb-header mode sub m n))
(defun run (ch)
  (setq *runs* (+ *runs* 1))
  (w (h 1 0 4 4) 0 +done+ *runs* (logior 2 (ash 1 24)))
  (let ((va *opb*) (n (length *words*)))
    (loop for x in *words* for i from 0 do (gput (+ va (* 4 i)) x))
    (setq *opb* (+ *opb* (* 4 n)) *words* nil)
    (maxwell-submit-begin ch 1 0 +no-syncpt+ 0)
    (maxwell-submit-entry (logior va (ash n 42)))
    (maxwell-run 0)))
(defun pr (what a n)
  (format t "~A:~{ ~X~}~%" what (loop for i below n collect (gget (+ a (* 4 i))))))

;;; the macro unit's words (src/isa/mme/insn.lisp's fields)
(defun f18 (imm) (logand imm #x3FFFF))
(defun alu (rop d a b op x) (logior (ash rop 4) (ash x 7) (ash d 8) (ash a 11) (ash b 14) (ash op 17)))
(defun addi (rop d a imm x) (logior 1 (ash rop 4) (ash x 7) (ash d 8) (ash a 11) (ash (f18 imm) 14)))
(defun bf (op rop d a b sb sz db) (logior op (ash rop 4) (ash d 8) (ash a 11) (ash b 14) (ash sb 17) (ash sz 22) (ash db 27)))
(defun rd (d a imm) (logior 5 (ash d 8) (ash a 11) (ash (f18 imm) 14)))
(defun br (a nz annul imm x) (logior 7 (ash nz 4) (ash annul 5) (ash x 7) (ash a 11) (ash (f18 imm) 14)))

(defconstant +ch+ 21)
;; the classes on subchannels 0-4, as NVN binds them; the macros' constant buffer: size, address, offset 0
(w (h 1 0 0 1) #xB197 (h 1 1 0 1) #xB1C0 (h 1 2 0 1) #xA140 (h 1 3 0 1) #x902D (h 1 4 0 1) #xB0B5)
(w (h 1 0 #x8E0 4) #x1000 0 +out+ 0)
(run +ch+)

(defvar *code* (make-array 128 :initial-element 0))
(defun code-at (at &rest ws) (loop for x in ws for i from at do (setf (aref *code* i) x)))
(defparameter *bad* (addi 4 0 0 #xBAD 0))
;; A, at 0: the ALU and the carry
(code-at 0 (addi 2 0 0 #x8E4 0) (alu 0 2 0 0 0 0)
         (alu 4 3 1 2 0 0) (alu 4 3 1 2 1 0) (alu 4 3 1 2 2 0) (alu 4 3 1 2 3 0)
         (alu 4 3 1 2 8 0) (alu 4 3 1 2 9 0) (alu 4 3 1 2 10 0) (alu 4 3 1 2 11 0) (alu 4 3 1 2 12 1)
         (addi 4 0 0 -1 0))
;; B, at 12: the result operations, the bitfields, a register read, parameters past the last
(code-at 12 (addi 2 0 0 #x8E4 0) (alu 0 2 0 0 0 0) (addi 1 3 1 5 0) (alu 4 0 3 0 0 0) (bf 2 4 4 1 2 4 8 12)
         (addi 1 5 0 8 0) (bf 3 4 4 5 2 0 12 4) (bf 4 4 4 5 2 16 8 0) (rd 6 0 #x8E2) (alu 4 0 6 0 0 0)
         (alu 3 7 1 0 0 0) (alu 4 0 7 0 0 0) (addi 5 7 0 #x8E4 0) (alu 4 0 7 0 0 0) (addi 6 0 0 #x8E4 0)
         (addi 7 0 0 #x58E4 0) (addi 4 0 0 -2 0) (alu 0 0 0 0 0 0) (alu 0 1 0 0 0 0) (alu 4 0 1 0 0 1)
         (addi 4 0 0 #x77 0))
;; C, at 40: a loop with delay slots, an annulled branch, an exit on a branch not taken
(code-at 40 (addi 2 0 0 #x8E4 0) (addi 1 2 0 0 0) (alu 1 2 2 1 0 0) (addi 1 1 1 -1 0) (br 1 1 0 -2 0)
         (addi 1 3 3 1 0) (alu 4 0 2 0 0 0) (alu 4 0 3 0 0 0) (br 0 0 1 3 0) *bad* *bad* (br 0 1 0 5 1)
         (addi 4 0 0 #x52 0) *bad*)
;; D, at 60: a taken branch in an exit's delay slot
(code-at 60 (addi 2 0 0 #x8E4 0) (addi 4 0 0 #x61 1) (br 0 0 0 4 0) (addi 4 0 0 #x63 0) *bad* *bad* *bad*)
;; E, at 70: a taken branch's exit bit does not count
(code-at 70 (addi 2 0 0 #x8E4 0) (br 0 0 0 3 1) (addi 4 0 0 #x72 0) *bad* (addi 4 0 0 #x74 1) (addi 4 0 0 #x75 0) *bad*)
;; F, at 80: an exit bit in a branch's delay slot does not count
(code-at 80 (addi 2 0 0 #x8E4 0) (br 0 0 0 3 0) (addi 4 0 0 #x82 1) *bad* (addi 4 0 0 #x84 1) (addi 4 0 0 #x85 0)
         *bad*)
;; G, at 90: a macro's send to a macro method sets its register only
(code-at 90 (addi 2 0 0 #xE10 0) (addi 4 0 1 0 0) (rd 2 0 #xE10) (addi 2 0 0 #x8E4 0) (alu 4 0 2 0 0 1)
         (addi 4 0 0 #x95 0))
;; H, at 100: an operation that is not one (6), then a send
(code-at 100 6 (addi 2 0 0 #x8E4 0) (addi 4 0 0 #x102 1) (addi 1 0 0 0 0))
;; I, at 110: registers 0xD01 and 0xD00, sent
(code-at 110 (addi 2 0 0 #x8E4 0) (rd 1 0 #xD01) (alu 4 0 1 0 0 0) (rd 2 0 #xD00) (alu 4 0 2 0 0 1) (addi 1 0 0 0 0))
;; the upload: the pointer, then the words as a non-increasing batch; the starts of slots 0 to 8
(w (h 1 0 #x45 1) 0 (h 3 0 #x46 120))
(dotimes (i 120) (w (aref *code* i)))
(w (h 1 0 #x47 1) 0 (h 3 0 #x48 9) 0 12 40 60 70 80 90 100 110)
(run +ch+)
;; the calls: increase once (the first word to the even method, the rest to the odd), increasing, inline
(defun flush () (w (h 1 0 #xD02 1) 0))
(w (h 5 0 #xE00 2) #xFFFFFFF0 #x20) (flush)
(w (h 5 0 #xE00 2) #x10 #x20) (flush)
(w (h 1 0 #xE02 6) #x12345678 #xABCDEF01 #x1111 #x2222 #x3333 #x4444) (flush)
(w (h 4 0 #xE04 4)) (flush)
(w (h 4 0 #xE06 0)) (flush)
(w (h 4 0 #xE08 0)) (flush)
(w (h 4 0 #xE0A 0)) (flush)
(w (h 4 0 #xE0C #x1234)) (flush)
(w (h 4 0 #xE0E 0)) (flush)
(run +ch+)
;; the shadow RAM: track, replay, passthrough, replay; firmware call 4; macro I after each
(w (h 1 0 #x49 1) 0 (h 1 0 #xD01 1) #x111 (h 4 0 #xE10 0) (h 1 0 #x8C4 1) 0)
(w (h 1 0 #x49 1) 3 (h 1 0 #xD01 1) #x222 (h 4 0 #xE10 0))
(w (h 1 0 #x49 1) 2 (h 1 0 #xD01 1) #x333 (h 4 0 #xE10 0))
(w (h 1 0 #x49 1) 3 (h 1 0 #xD01 1) #x444 (h 4 0 #xE10 0))
(w (h 1 0 #x49 1) 0) (flush)
(run +ch+)
(pr "macros" +out+ 64)

;; inline to memory through the 3D engine (7 bytes, one line), compute (3 lines of 6 bytes, 16 apart) and the
;; inline-to-memory class (8 bytes)
(w (h 1 0 #x60 6) 7 1 0 #x9000 0 0 (h 1 0 #x6C 1) 1 (h 3 0 #x6D 2) #x44332211 #x88776655)
(w (h 1 1 #x60 5) 6 3 0 #x9040 16 (h 1 1 #x6C 1) 1
   (h 3 1 #x6D 5) #xA3A2A1A0 #xB1B0A5A4 #xB5B4B3B2 #xC3C2C1C0 #xC7C6C5C4)
(w (h 1 2 #x60 5) 8 1 0 #x9080 8 (h 1 2 #x6C 1) 1 (h 3 2 #x6D 2) #xDDCCBBAA #x11FFEE00)
(run +ch+)
(pr "i2m 3d" #x9000 3)
(pr "i2m compute" #x9040 12)
(pr "i2m class" #x9080 3)

;; SYNC_INFO: syncpoint 50 with bit 20, and without
(w (h 1 0 #xB2 1) (logior 50 (ash 1 20)) (h 1 0 #xB2 1) 50)
(run +ch+)
(format t "syncpoint 50: ~D~%" (aref *syncpt* 50))

;;; past the program's lines: what is not described yet, each counted and named once: an inline-to-memory
;; launch to a block linear destination (its data words dropped), a 3D clear; a method past the 2D engine's
;; registers; a method to a subchannel with no class; a launch too large (refused)
(w (h 1 0 #x60 6) 8 1 0 #x9100 0 0 (h 1 0 #x6C 1) 0 (h 3 0 #x6D 2) #x11111111 #x22222222)
(w (h 1 0 #x674 1) 0 (h 1 3 #x500 1) 1 (h 1 5 #x100 1) 1)
(w (h 1 0 #x60 2) #x4000001 1 (h 1 0 #x6C 1) 1)
(run +ch+)
(pr "not written" #x9100 2)

;;; the kit's own counts: the runs ended, the calls, what it did not do
(format t "runs ~D, jobs ~D, macros ~D, illegal ~D, skipped ~D, unrun ~D, past ~D, no class ~D, refused ~D~%"
        (gget +done+) *mx-jobs* *mx-macros* isa.mme:*mme-illegal* *mx-skipped* *mx-unrun* *mx-past* *mx-noclass* *mx-refused*)
