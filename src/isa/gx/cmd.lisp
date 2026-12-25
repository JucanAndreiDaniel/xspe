;;;; cmd.lisp - GX's command stream: the opcodes as an ISA, display lists, draws and their primitives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The stream is bytes, big-endian, an opcode then what it takes ([LIBOGC]
;;;; gx.h's GX_LOAD_*_REG macros and GX_Begin; [YAGCD] chapter 5; [DOLPHIN]
;;;; VideoCommon/OpcodeDecoding.h). A command is an instruction of the ISA GX
;;;; whose word is the opcode above the operands, the last byte lowest: its
;;;; operands' bytes, and so where the next command starts, are what its fields
;;;; take (GX-OPERAND-BYTES). LOAD_XF_REG's words and a draw's vertices follow
;;;; the command as data: its body sets what the stream then expects (STATE).
;;;;
;;;; What a command sets off is a call by name: GX-BP-WRITE, GX-CP-WRITE and
;;;; GX-XF-WRITE (a register written, regs.lisp), GX-XF-WRITE-INDEXED,
;;;; GX-CALL (a display list), DRAW-VERTEX (a vertex of no bytes).
;;;;
;;;; No instruction: 44h, which asks for performance counters none here keeps
;;;; ([DOLPHIN]: a game sends it and reads the counters; skipped), and every
;;;; byte no source names (skipped and counted, +GAP-OPCODE+).

(in-package :isa.gx)

;;; ---- a register written: what a host holds is drawn first, with the state it was given in --------------

(defun gx-bp-write (g w)
  "LOAD_BP_REG's word W"
  (declare (type flipper g) (type u32 w))
  (gx-host-flush g)
  (gx-bp-put g w)
  nil)

(defun gx-cp-write (g addr v)
  (declare (type flipper g) (type u8 addr) (type u32 v))
  (gx-host-flush g)
  (gx-cp-put g addr v)
  nil)

(defun gx-xf-write (g addr v)
  (declare (type flipper g) (type (unsigned-byte 16) addr) (type u32 v))
  (gx-host-flush g)
  (gx-xf-put g addr v)
  nil)

(defun gx-xf-write-indexed (g addr from count list-idx)
  "COUNT words of memory at FROM to the XF from ADDR (CP array 12 + LIST-IDX)"
  (declare (type flipper g) (type (unsigned-byte 12) addr) (type u32 from)
           (type (unsigned-byte 5) count) (type (unsigned-byte 2) list-idx))
  (let ((attr (+ 12 list-idx)) (bytes (* 4 count)))
    (declare (type u8 attr) (type u32 bytes))
    (when (and (> bytes 0) (not (gx-mem-valid-p g from bytes)))
      (gx-mem-bad g from bytes +gx-who-xf-array+ attr 0))
    (dotimes (i count)
      (gx-xf-write g (+ addr i) (gx-mem-read32 g (wrap 32 (+ from (* 4 i))) +gx-who-xf-array+ attr))))
  nil)

(defun gx-tlut-load (g at lines)
  "LINES of 32 bytes from memory at BP 64h's address to the texture memory's upper half, AT in 512-byte units"
  (declare (type flipper g) (type (unsigned-byte 10) at) (type (unsigned-byte 11) lines))
  (let ((src (logand (ash (gx-get g TLUT_FROM address) 5) (gx-addr-mask g)))
        (bytes (* 32 lines)))
    (declare (type u32 src bytes))
    (when (and (> bytes 0) (not (gx-mem-valid-p g src bytes)))
      (gx-mem-bad g src bytes +gx-who-tlut+ 0 0))
    (dotimes (i bytes)
      (setf (aref (fl-tmem g) (logand (+ (* 512 at) i) (- +tmem-size+ 1)))
            (gx-mem-read8 g (wrap 32 (+ src i)) +gx-who-tlut+ 0))))
  nil)

(defun gx-count-prim (g p)
  "count a draw of primitive kind P (0..7)"
  (declare (type flipper g) (type (unsigned-byte 3) p))
  (setf (aref (fl-prim-draws g) p) (wrap 64 (+ (aref (fl-prim-draws g) p) 1)))
  nil)

;;; ---- a draw's vertices ----------------------------------------------------------------------------------

(defun prim-slot (prim n)
  "the slot vertex N of a primitive PRIM (DRAW's field) takes"
  (declare (type (unsigned-byte 3) prim) (type u32 n))
  (case prim
    ((0 1) (logand n 3))
    ((2 3) (mod n 3))
    (4 (if (= n 0) 0 (+ 1 (logand (- n 1) 1))))
    ((5 6) (logand n 1))
    (t 0)))                            ; a point

(defun assemble (g prim n)
  "the primitives vertex N (just transformed) completes"
  (declare (type flipper g) (type (unsigned-byte 3) prim) (type u32 n))
  (case prim
    ((0 1) (when (= (logand n 3) 3) (gx-host-triangle g 0 1 2) (gx-host-triangle g 0 2 3)))
    (2 (when (= (mod n 3) 2) (gx-host-triangle g 0 1 2)))
    (3 (when (>= n 2)
            (let ((a (mod (- n 2) 3)) (b (mod (- n 1) 3)) (c (mod n 3)))
              (declare (type (unsigned-byte 2) a b c))
              (if (= (logand n 1) 1) (gx-host-triangle g b a c) (gx-host-triangle g a b c)))))
    (4 (when (>= n 2) (gx-host-triangle g 0 (+ 1 (logand (- n 2) 1)) (+ 1 (logand (- n 1) 1)))))
    (5 (when (= (logand n 1) 1) (gx-line g 0 1)))
    (6 (when (>= n 1) (gx-line g (logand (- n 1) 1) (logand n 1))))
    (7 (gx-point g 0))
    (t nil))
  nil)

(defun draw-vertex (g)
  "the vertex in BUF, the draw's next"
  (declare (type flipper g))
  (let ((prim (logand (fl-prim g) 7)) (n (fl-vtx-n g)))
    (declare (type (unsigned-byte 3) prim) (type u32 n))
    (let ((t0 (gx-host-clock)))
      (declare (type u64 t0))
      (gx-vertex g (logand (fl-vat g) 7) (prim-slot prim n))
      (setf (fl-vertices g) (wrap 64 (+ (fl-vertices g) 1))
            (fl-xform-usec g) (wrap 64 (+ (fl-xform-usec g) (- (max (gx-host-clock) t0) t0)))))
    (assemble g prim n)
    (setf (fl-vtx-n g) (+ n 1) (fl-vtx-left g) (- (fl-vtx-left g) 1))
    (if (= (fl-vtx-left g) 0)
        (setf (fl-state g) 0)
        (setf (fl-have g) 0 (fl-need g) (fl-vtx-size g))))
  nil)

;;; ---- the commands -----------------------------------------------------------------------------------------

;; (defgxcmd name opcode operands doc body...): the command whose OPCODE byte takes OPERANDS, both encodings
(defmacro defgxcmd (name opcode operands doc &body body)
  (let ((taken (loop for at = 0 then (1+ colon) for colon = (position #\: operands :start at)
                     while colon sum (parse-integer operands :start (1+ colon) :junk-allowed t))))
    `(definsn gx ,name ,(format nil "~A ~A ~A" opcode (make-string (- 64 taken) :initial-element #\-) operands)
       (:doc ,doc)
       ,@body)))

(defgxcmd NOP "00000000" ""
  "Nothing")

(defgxcmd LOAD_CP_REG "00001000" "r:8 v:32"
  "CP register R = V"
  (gx-cp-write cpu r v))

(defgxcmd LOAD_XF_REG "00010000" "n:16 a:16"
  "The N + 1 words that follow go to the XF from address A"
  (set-reg xf-left (+ n 1))
  (set-reg xf-addr a)
  (set-reg state 2)
  (set-reg need 4)
  (set-reg have 0))

(defgxcmd LOAD_INDX "001 list:2 000" "i:16 n:4 a:12"
  "N + 1 words to the XF from address A: element I of array 12 + LIST"
  (gx-xf-write-indexed cpu a
                       (wrap 32 (+ (logand (reg cp (+ #xAC list)) (gx-addr-mask cpu))
                                   (* i (gx-field ARRAY_STRIDE stride (reg cp (+ #xBC list))))))
                       (+ n 1) list))

(defgxcmd CALL_DL "01000000" "a:32 size:32"
  "The SIZE bytes of commands at A"
  (gx-call cpu a size))

(defgxcmd INVL_VC "01001000" ""
  "The vertex cache dropped: it is no state here, arrays are read from memory")

(defgxcmd LOAD_BP_REG "01100001" "w:32"
  "BP register W >> 24 = W's low 24 bits, through BP FEh's mask"
  (gx-bp-write cpu w))

(defgxcmd DRAW "10 p:3 f:3" "n:16"
  "N vertices of vertex format F. P: 0 1 quads, 2 triangles, 3 a strip, 4 a fan, 5 lines, 6 a line strip, 7 points"
  (set-reg draws (wrap 64 (+ (reg draws) 1)))
  (gx-count-prim cpu p)
  (set-reg prim p)
  (set-reg vat f)
  (set-reg vtx-n 0)
  (let ((size (vertex-bytes cpu f)))
    (declare (type (unsigned-byte 32) size))
    (cond ((= n 0) nil)
          ((> size +vertex-bytes+) (gx-gap cpu +gap-format+))
          (t (set-reg vtx-left n)
             (cond ((= size 0) (dotimes (k n) (draw-vertex cpu)))
                   (t (set-reg vtx-size size)
                      (set-reg state 3)
                      (set-reg need size)
                      (set-reg have 0)))))))

(defun gx-no-command (g op operands)
  "a byte that is no command: skipped, and counted but for the performance counters' 44h"
  (declare (type flipper g) (type u8 op) (type u64 operands) (ignore operands))
  (unless (= op #x44) (gx-gap g +gap-opcode+))
  nil)

(define-executor gx-command gx :illegal gx-no-command :parts ((op 8) (operands 64)))

;; (gx-operand-bytes op): the bytes that follow opcode OP, those its instruction's fields below the opcode take
(defmacro gx-operand-bytes (op)
  (flet ((bytes (b)
           (let ((i (find-if (lambda (i) (= (logand b (ash (insn-mask i) -64)) (ash (insn-match i) -64)))
                             (isa-insn-list 'gx))))
             (ceiling (loop for (nil lsb width) in (and i (insn-fields i))
                            maximize (if (< lsb 64) (+ lsb width) 0) into bits finally (return (or bits 0)))
                      8))))
    `(case ,op
       ,@(loop for n from 1 to 8 for ops = (loop for b below 256 when (= (bytes b) n) collect b)
               when ops collect `(,ops ,n))
       (t 0))))

;;; ---- the stream ---------------------------------------------------------------------------------------------

(defun gx-fifo-byte (g b)
  "one byte of the command stream"
  (declare (type flipper g) (type u8 b))
  (case (fl-state g)
    (0 (setf (fl-op g) b (fl-commands g) (wrap 64 (+ (fl-commands g) 1)))
       (let ((need (gx-operand-bytes b)))
         (declare (type u8 need))
         (if (= need 0)
             (gx-command g b 0)
             (setf (fl-state g) 1 (fl-need g) need (fl-have g) 0 (fl-args g) 0))))
    (3 (setf (aref (fl-buf g) (fl-have g)) b (fl-have g) (+ (fl-have g) 1))
       (when (= (fl-have g) (fl-need g)) (draw-vertex g)))
    (t (setf (fl-args g) (logior (wrap 64 (ash (fl-args g) 8)) b) (fl-have g) (+ (fl-have g) 1))
       (when (= (fl-have g) (fl-need g))
         (let ((args (fl-args g)))
           (declare (type u64 args))
           (cond ((= (fl-state g) 1) (setf (fl-state g) 0) (gx-command g (logand (fl-op g) 255) args))
                 (t ;; a word of LOAD_XF_REG's
                  (gx-xf-write g (logand (fl-xf-addr g) #xFFFF) (ldb (byte 32 0) args))
                  (setf (fl-xf-addr g) (logand (+ (fl-xf-addr g) 1) #xFFFF) (fl-xf-left g) (- (fl-xf-left g) 1)
                        (fl-have g) 0 (fl-args g) 0)
                  (when (= (fl-xf-left g) 0) (setf (fl-state g) 0))))))))
  nil)

(defun gx-fifo-reset (g)
  "discard any partial command in the FIFO stream"
  (declare (type flipper g))
  (setf (fl-state g) 0 (fl-op g) 0 (fl-need g) 0 (fl-have g) 0
        (fl-args g) 0 (fl-xf-addr g) 0 (fl-xf-left g) 0 (fl-vtx-left g) 0 (fl-vtx-size g) 0 (fl-vtx-n g) 0)
  nil)

(defun gx-fifo-push (g bytes v)
  "a write of BYTES (1, 2, 4 or 8) bytes V to the write-gather pipe, its high byte first"
  (declare (type flipper g) (type (unsigned-byte 4) bytes) (type u64 v))
  (dotimes (i bytes)
    (gx-fifo-byte g (ldb (byte 8 (* 8 (- bytes 1 i))) v)))
  nil)

(defun gx-call (g addr size)
  "the display list of SIZE bytes at ADDR"
  (declare (type flipper g) (type u32 addr size))
  (if (= (fl-in-call g) 1)
      (gx-gap g +gap-call+)
      (let ((pa (logand addr (gx-addr-mask g))))
        (declare (type u32 pa))
        (setf (fl-dl-calls g) (wrap 64 (+ (fl-dl-calls g) 1))
              (fl-in-call g) 1)
        (when (and (> size 0) (not (gx-mem-valid-p g pa size)))
          (gx-mem-bad g pa size +gx-who-dl+ 0 0))
        (dotimes (i size) (gx-fifo-byte g (gx-mem-read8 g (wrap 32 (+ pa i)) +gx-who-dl+ 0)))
        ;; a list that ends in the middle of a command leaves nothing behind
        (setf (fl-state g) 0 (fl-in-call g) 0)))
  nil)
