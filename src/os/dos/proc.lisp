;;;; proc.lisp - programs: the PSP, the environment, COM and MZ EXE loading, EXEC and termination
;;;; [MSDOS] v4.0/src/DOS/EXEC.ASM, PROC.ASM, ABORT.ASM, INC/PDB.INC, INC/EXE.INC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A child's parent waits in a frame: its registers at its EXEC call, its PSP and its DTA. A program ends at the
;;;; address its PSP's 0Ah gives (its parent's return from EXEC), on its parent's stack.

(in-package :os.dos)

(defconstant +frames+ 8)
(defconstant +head-scratch+ #x700)      ; an EXE's header, below every program
(defconstant +reloc-scratch+ #x720)
(defconstant +block-scratch+ #x740)     ; the first program's EXEC block

(declaim (type (simple-array u16 (112)) *frame-regs*) (type (simple-array u16 (8)) *frame-psp* *frame-dta-seg*
                                                             *frame-dta-off*))
(defparameter *frame-regs* (make-array 112 :element-type 'u16 :initial-element 0))
(defparameter *frame-psp* (make-array 8 :element-type 'u16 :initial-element 0))
(defparameter *frame-dta-seg* (make-array 8 :element-type 'u16 :initial-element 0))
(defparameter *frame-dta-off* (make-array 8 :element-type 'u16 :initial-element 0))
(defparameter *depth* 0)                ; the parents that wait
(defparameter *dta-seg* 0)
(defparameter *dta-off* 0)
(defparameter *last-return* 0)          ; AH=4Dh: how the last child ended, and its code
(declaim (type u32 *depth*) (type u16 *dta-seg* *dta-off* *last-return*))

(defun vector-get (n)
  (declare (type u8 n))
  (mem-read 32 (* n 4) :le))
(defun vector-put (n v)
  (declare (type u8 n) (type u32 v))
  (dos-poke32 (* n 4) v))

;;; ---- the environment ------------------------------------------------------------------------

;; the bytes of the environment at segment SEG with its last 0, or -1 when none ends within 32 KiB
(defun env-length (seg)
  (declare (type u16 seg))
  (let ((i 0))
    (declare (type u32 i))
    (loop
      (when (>= i #x7FFF) (return -1))
      (when (= (dos-peek8 (dos-lin seg i)) 0)
        (if (= (dos-peek8 (dos-lin seg (+ i 1))) 0)
            (return (+ i 2))
            (when (= i 0) (return 1))))
      (setq i (+ i 1)))))

;; a copy of the environment FROM (0: an empty one) with the program's name after it -> its segment, or minus error
(defun env-copy (from path n)
  (declare (type u16 from) (type u32 path n))
  (let ((len (if (= from 0) 1 (env-length from))))
    (declare (type s32 len))
    (when (< len 0) (return-from env-copy (- +err-bad-environment+)))
    ;; an empty environment is two 0 bytes, then the word 1 and the name
    (let* ((used (max len 2))
           (seg (mcb-alloc (ash (+ used 2 n 1 15) -4) (if (= *dos-psp* 0) 8 *dos-psp*))))
      (declare (type s32 used seg))
      (when (< seg 0) (return-from env-copy seg))
      (let ((to (dos-lin seg 0)))
        (declare (type u32 to))
        (dos-fill to used 0)
        (when (> len 1) (dos-copy to (dos-lin from 0) len))
        (dos-poke16 (+ to used) 1)
        (dos-copy (+ to used 2) path n)
        (dos-poke8 (+ to used 2 n) 0))
      seg)))

;;; ---- the PSP --------------------------------------------------------------------------------

;; FROM the far pointer of an FCB or 0 (none): 12 bytes of it, the rest 0
(defun psp-fcb (to from)
  (declare (type u32 to from))
  (if (= from 0)
      (progn (dos-poke8 to 0) (dos-fill (+ to 1) 11 32) (dos-fill (+ to 12) 4 0))
      (progn (dos-copy to (dos-lin (ash from -16) (logand from #xFFFF)) 12)
             (dos-fill (+ to 12) 4 0))))

;; the PSP at segment PSP of a program whose memory ends at segment TOP
(defun psp-build (psp top env parent)
  (declare (type u16 psp top env parent))
  (let ((p (dos-lin psp 0)))
    (declare (type u32 p))
    (dos-fill p 256 0)
    (dos-poke16 p #x20CD)                       ; INT 20h
    (dos-poke16 (+ p 2) top)
    ;; 05h: CALL FAR to the trap's CP/M slot, whose offset is also the bytes of the segment (FEF0h at most)
    (let* ((avail (ash (min (- top psp) #x1000) 4))
           (off (if (< avail #x200) 0 (min (logand (- avail #x100) #xFFF0) #xFEF0))))
      (declare (type u32 avail off))
      (dos-poke8 (+ p 5) #x9A)
      (dos-poke16 (+ p 6) off)
      (dos-poke16 (+ p 8) (logand (ash (- (+ (ash *dos-trap-seg* 4) +cpm-slot+) off) -4) #xFFFF)))
    (dos-poke32 (+ p #x0A) (vector-get #x22))
    (dos-poke32 (+ p #x0E) (vector-get #x23))
    (dos-poke32 (+ p #x12) (vector-get #x24))
    (dos-poke16 (+ p #x16) parent)
    (dos-fill (+ p #x18) 20 #xFF)
    (dos-poke16 (+ p #x2C) env)
    (dos-poke16 (+ p #x32) 20)
    (dos-poke16 (+ p #x34) #x18)
    (dos-poke16 (+ p #x36) psp)
    (dos-poke32 (+ p #x38) #xFFFFFFFF)
    (dos-poke16 (+ p #x50) #x21CD)              ; INT 21h, RETF
    (dos-poke8 (+ p #x52) #xCB))
  nil)

;; the child's handles: the parent's open ones, or the standard five for the first program
(defun psp-handles (psp parent)
  (declare (type u16 psp parent))
  (if (= parent 0)
      (progn (dotimes (i 3) (dos-poke8 (dos-lin psp (+ #x18 i)) 0))
             (dos-poke8 (dos-lin psp #x1B) 1)
             (dos-poke8 (dos-lin psp #x1C) 2)
             ;; CON three times, AUX and PRN once
             (setf (aref *sf-refs* 0) (+ (aref *sf-refs* 0) 3))
             (setf (aref *sf-refs* 1) (+ (aref *sf-refs* 1) 1))
             (setf (aref *sf-refs* 2) (+ (aref *sf-refs* 2) 1)))
      (dotimes (i 20)
        (let ((s (handle-sf i)))
          (when (>= s 0)
            (dos-poke8 (dos-lin psp (+ #x18 i)) s)
            (setf (aref *sf-refs* s) (+ (aref *sf-refs* s) 1))))))
  nil)

;; the block's owner name: the program's, without its path and extension
(defun mcb-name (block path n)
  (declare (type u16 block) (type u32 path n))
  (let ((start 0)
        (m (dos-lin (- block 1) 8))
        (i 0))
    (declare (type u32 start m i))
    (dotimes (k n)
      (let ((c (dos-peek8 (+ path k))))
        (when (or (= c #x5C) (= c #x2F) (= c #x3A)) (setq start (+ k 1)))))
    (dos-fill m 8 0)
    (loop
      (when (or (>= i 8) (>= (+ start i) n)) (return))
      (let ((c (dos-peek8 (+ path start i))))
        (when (= c #x2E) (return))
        (dos-poke8 (+ m i) (dos-upcase c))
        (setq i (+ i 1)))))
  nil)

;;; ---- loading --------------------------------------------------------------------------------

;; what a load found, for the start: the registers of the loaded program
(defparameter *load-cs* 0)
(defparameter *load-ip* 0)
(defparameter *load-ss* 0)
(defparameter *load-sp* 0)
(defparameter *load-block* 0)           ; the program's memory block (its PSP)
(defparameter *load-paras* 0)
(declaim (type u16 *load-cs* *load-ip* *load-ss* *load-sp* *load-block* *load-paras*))

(defun head-word (at)
  (declare (type u32 at))
  (dos-peek16 (+ +head-scratch+ at)))

;; the largest free block's paragraphs, taken whole -> 0 or the error
(defun load-take (want)
  (declare (type u16 want))
  (let ((b (mcb-alloc want (if (= *dos-psp* 0) 8 *dos-psp*))))
    (declare (type s32 b))
    (when (< b 0) (return-from load-take (- b)))
    (setq *load-block* b *load-paras* want)
    0))

(defun load-largest ()
  (let ((b (mcb-alloc #xFFFF 8)))
    (declare (type s32 b))
    (cond ((= b (- +err-not-enough-memory+)) *dos-largest*)
          (t (when (>= b 0) (mcb-free (logand b #xFFFF))) 0))))

;; a COM image: all of the largest block, loaded at PSP:100h, SP at the end of at most 64 KiB with a 0 word on it
(defun load-com (h)
  (declare (type u32 h))
  (let ((most (load-largest)))
    (declare (type u16 most))
    (when (< most #x11) (return-from load-com +err-not-enough-memory+))
    (let ((e (load-take most)))
      (declare (type u16 e))
      (when (/= e 0) (return-from load-com e)))
    (let ((room (- (ash (min most #x1000) 4) #x100))
          (got 0))
      (declare (type u32 room) (type s64 got))
      (dos-fs-seek h 0 0)
      (setq got (dos-fs-read h (dos-lin *load-block* #x100) room))
      ;; a file that fills what there is does not fit
      (when (or (< got 0) (>= got room))
        (mcb-free *load-block*)
        (return-from load-com (if (< got 0) +err-access-denied+ +err-not-enough-memory+)))
      (setq *load-cs* *load-block* *load-ss* *load-block* *load-ip* #x100 *load-sp* (+ room #xFE))
      (dos-poke16 (dos-lin *load-block* *load-sp*) 0)
      0)))

;; the image of N paragraphs at segment AT, and its relocations by FACTOR
(defun load-image (h at n factor)
  (declare (type u32 h n) (type u16 at factor))
  (let ((hdr (head-word 8))
        (got 0))
    (declare (type u32 hdr) (type s64 got))
    (dos-fs-seek h (* hdr 16) 0)
    (setq got (dos-fs-read h (dos-lin at 0) (ash n 4)))
    ;; the last page may be short by up to 511 bytes
    (when (or (< got 0) (>= (- (ash n 4) got) 512)) (return-from load-image +err-bad-format+))
    (dotimes (i (head-word 6))
      (dos-fs-seek h (+ (head-word 24) (* i 4)) 0)
      (when (/= (dos-fs-read h +reloc-scratch+ 4) 4) (return-from load-image +err-bad-format+))
      (let ((where (dos-lin (+ at (dos-peek16 (+ +reloc-scratch+ 2))) (dos-peek16 +reloc-scratch+))))
        (declare (type u32 where))
        (dos-poke16 where (logand (+ (dos-peek16 where) factor) #xFFFF))))
    0))

(defun load-exe (h)
  (declare (type u32 h))
  (let* ((image (- (ash (head-word 4) 5) (head-word 8)))       ; 512-byte pages, less the header's paragraphs
         (minimum (head-word 10))
         (maximum (head-word 12))
         (most (load-largest)))
    (declare (type s32 image) (type u32 minimum maximum) (type u16 most))
    (when (< image 0) (return-from load-exe +err-bad-format+))
    (when (< most (+ image #x10 minimum)) (return-from load-exe +err-not-enough-memory+))
    ;; a maximum of 0: the whole block, the image at its top
    (let ((e (load-take (if (= maximum 0) most (min most (+ image #x10 (max minimum maximum)))))))
      (declare (type u16 e))
      (when (/= e 0) (return-from load-exe e)))
    (let ((at (logand (if (= maximum 0) (- (+ *load-block* *load-paras*) image) (+ *load-block* #x10)) #xFFFF)))
      (declare (type u16 at))
      (let ((e (load-image h at image at)))
        (declare (type u16 e))
        (when (/= e 0)
          (mcb-free *load-block*)
          (return-from load-exe e)))
      (setq *load-ss* (logand (+ (head-word 14) at) #xFFFF)
            *load-sp* (head-word 16)
            *load-ip* (head-word 20)
            *load-cs* (logand (+ (head-word 22) at) #xFFFF))
      0)))

(defun exe-p (h)
  (declare (type u32 h))
  (dos-fill +head-scratch+ 28 0)
  (dos-fs-seek h 0 0)
  (and (= (dos-fs-read h +head-scratch+ 28) 28)
       (or (= (head-word 0) #x5A4D) (= (head-word 0) #x4D5A))))

;;; ---- EXEC -----------------------------------------------------------------------------------

(defun frame-save ()
  (dotimes (r +regs+) (setf (aref *frame-regs* (+ (* *depth* +regs+) r)) (dos-reg r)))
  (setf (aref *frame-psp* *depth*) *dos-psp*
        (aref *frame-dta-seg* *depth*) *dta-seg*
        (aref *frame-dta-off* *depth*) *dta-off*)
  nil)

(defun block-far (block at)
  (declare (type u32 block at))
  (mem-read 32 (+ block at) :le))

;; AL=03h: the image alone, at the block's segment, relocated by the block's factor
(defun exec-overlay (h block)
  (declare (type u32 h block))
  (let ((at (dos-peek16 block))
        (factor (dos-peek16 (+ block 2))))
    (declare (type u16 at factor))
    (if (exe-p h)
        (let ((image (- (ash (head-word 4) 5) (head-word 8))))
          (declare (type s32 image))
          (if (< image 0) +err-bad-format+ (load-image h at image factor)))
        (progn (dos-fs-seek h 0 0)
               (if (< (dos-fs-read h (dos-lin at 0) (min #x10000 (- #x100000 (ash at 4)))) 0)
                   +err-access-denied+
                   0)))))

;; the loaded program's memory and PSP made, and the program started
(defun exec-finish (block path n env)
  (declare (type u32 block path n) (type u16 env))
  (let ((psp *load-block*)
        (parent *dos-psp*)
        (tail (block-far block 2))
        (fcb1 (block-far block 6))
        (fcb2 (block-far block 10)))
    (declare (type u16 psp parent) (type u32 tail fcb1 fcb2))
    (dos-poke16 (dos-lin (- env 1) 1) psp)
    (dos-poke16 (dos-lin (- psp 1) 1) psp)
    (mcb-name psp path n)
    (when (> parent 0)
      ;; the child ends where its parent's EXEC returns
      (let ((sp (dos-lin (dos-reg +ss+) (dos-reg +sp+))))
        (declare (type u32 sp))
        (vector-put #x22 (mem-read 32 sp :le))))
    (psp-build psp (logand (+ psp *load-paras*) #xFFFF) env (if (= parent 0) psp parent))
    (psp-handles psp parent)
    (psp-fcb (dos-lin psp #x5C) fcb1)
    (psp-fcb (dos-lin psp #x6C) fcb2)
    (if (= tail 0)
        (dos-poke8 (dos-lin psp #x81) 13)
        (dos-copy (dos-lin psp #x80) (dos-lin (ash tail -16) (logand tail #xFFFF)) 128))
    ;; AL, AH: FFh where the first or second FCB's drive is not there
    (let* ((d1 (dos-peek8 (dos-lin psp #x5C)))
           (d2 (dos-peek8 (dos-lin psp #x6C)))
           (ax (logior (if (and (/= d1 0) (/= d1 3)) #xFF 0) (if (and (/= d2 0) (/= d2 3)) #xFF00 0))))
      (declare (type u8 d1 d2) (type u16 ax))
      (when (> parent 0)
        (frame-save)
        (setq *depth* (+ *depth* 1)))
      (setq *dos-psp* psp *dta-seg* psp *dta-off* #x80)
      (dotimes (r +regs+) (dos-set-reg r 0))
      (dos-set-reg +ax+ ax)
      (dos-set-reg +bx+ ax)
      (dos-set-reg +ds+ psp)
      (dos-set-reg +es+ psp)
      (dos-set-reg +cs+ *load-cs*)
      (dos-set-reg +ip+ *load-ip*)
      (dos-set-reg +ss+ *load-ss*)
      (dos-set-reg +sp+ *load-sp*)
      (dos-set-reg +flags+ #x0202)
      +dos-go+)))

;; FUNC 0 or 3, the name at PATH, the parameter block at BLOCK
(defun exec-program (func path block)
  (declare (type u8 func) (type u32 path block))
  (when (and (= func 0) (> *dos-psp* 0) (>= *depth* +frames+))
    (say 0 "dos: more than " (udec +frames+) " programs that wait for a child are not served")
    (return-from exec-program (dos-fail +err-not-enough-memory+)))
  (let ((full (dos-path path +path-scratch+ 0)))
    (declare (type s32 full))
    (when (< full 0) (return-from exec-program (dos-fail (- full))))
    (setq path +path-scratch+))
  (let* ((n (dos-asciz-length path))
         (h (dos-fs-open path n 0)))
    (declare (type u32 n) (type s32 h))
    (when (< h 0) (return-from exec-program (dos-fail (dos-host-error h))))
    (when (= func 3)
      (let ((e (exec-overlay (wrap 32 h) block)))
        (declare (type u16 e))
        (dos-fs-close (wrap 32 h))
        (return-from exec-program
          (if (= e 0) (progn (dos-flag +cf+ 0) +dos-iret+) (dos-fail e)))))
    (let* ((from (dos-peek16 block))
           (env (env-copy (cond ((> from 0) from)
                                ((> *dos-psp* 0) (dos-peek16 (dos-lin *dos-psp* #x2C)))
                                (t 0))
                          path n)))
      (declare (type u16 from) (type s32 env))
      (when (< env 0)
        (dos-fs-close (wrap 32 h))
        (return-from exec-program (dos-fail (- env))))
      (let ((e (if (exe-p (wrap 32 h)) (load-exe (wrap 32 h)) (load-com (wrap 32 h)))))
        (declare (type u16 e))
        (dos-fs-close (wrap 32 h))
        (when (/= e 0)
          (mcb-free (logand env #xFFFF))
          (return-from exec-program (dos-fail e)))
        (exec-finish block path n (logand env #xFFFF))))))

(defun dos-exec ()
  (let ((func (dos-al)))
    (declare (type u8 func))
    (if (and (/= func 0) (/= func 3))
        (progn (say 0 "dos: INT 21h AX=4B" (hex func 2) "h is not served: a program is run or an overlay loaded")
               (dos-fail +err-invalid-function+))
        (exec-program func (dos-lin (dos-reg +ds+) (dos-reg +dx+)) (dos-lin (dos-reg +es+) (dos-reg +bx+))))))

;;; ---- the end of a program -------------------------------------------------------------------

;; CODE, KIND 0 normal, 1 Ctrl-C, 3 stays resident with KEEP paragraphs
(defun terminate (code kind keep)
  (declare (type u8 code kind) (type u16 keep))
  (let ((p (dos-lin *dos-psp* 0)))
    (declare (type u32 p))
    (vector-put #x22 (mem-read 32 (+ p #x0A) :le))
    (vector-put #x23 (mem-read 32 (+ p #x0E) :le))
    (vector-put #x24 (mem-read 32 (+ p #x12) :le)))
  (if (= kind 3)
      (mcb-resize *dos-psp* (max keep 6))
      (progn (handles-close-all)
             (fcb-close-owned *dos-psp*)
             (mcb-free-owned *dos-psp*)))
  (setq *last-return* (logior (ash kind 8) code)
        *line-len* 0
        *line-end* 0)
  (when (= *depth* 0)
    (setq *dos-exit-code* code)
    (return-from terminate +dos-over+))
  (let ((back (vector-get #x22)))
    (declare (type u32 back))
    (setq *depth* (- *depth* 1))
    (dotimes (r +regs+) (dos-set-reg r (aref *frame-regs* (+ (* *depth* +regs+) r))))
    (setq *dos-psp* (aref *frame-psp* *depth*)
          *dta-seg* (aref *frame-dta-seg* *depth*)
          *dta-off* (aref *frame-dta-off* *depth*))
    ;; return from the parent's interrupt, to the terminate address
    (dos-set-reg +flags+ (dos-peek16 (dos-lin (dos-reg +ss+) (+ (dos-reg +sp+) 4))))
    (dos-flag +cf+ 0)
    (dos-set-reg +sp+ (+ (dos-reg +sp+) 6))
    (dos-set-reg +ip+ (logand back #xFFFF))
    (dos-set-reg +cs+ (ash back -16))
    +dos-go+))

(defun dos-terminate () (terminate 0 0 0))
(defun dos-exit () (terminate (dos-al) 0 0))
(defun dos-keep () (terminate (dos-al) 3 (dos-reg +dx+)))

(defun dos-wait ()
  (dos-set-reg +ax+ *last-return*)
  (setq *last-return* 0)
  (dos-flag +cf+ 0)
  +dos-iret+)

;;; ---- memory ---------------------------------------------------------------------------------

(defun dos-alloc ()
  (let ((r (mcb-alloc (dos-reg +bx+) *dos-psp*)))
    (declare (type s32 r))
    (cond ((>= r 0) (dos-flag +cf+ 0) (dos-ok r))
          (t (when (= r (- +err-not-enough-memory+)) (dos-set-reg +bx+ *dos-largest*))
             (dos-fail (- r))))))

(defun dos-free ()
  (let ((e (mcb-free (dos-reg +es+))))
    (declare (type u16 e))
    (if (= e 0) (progn (dos-flag +cf+ 0) +dos-iret+) (dos-fail e))))

(defun dos-resize ()
  (let ((e (mcb-resize (dos-reg +es+) (dos-reg +bx+))))
    (declare (type u16 e))
    (cond ((= e 0) (dos-flag +cf+ 0) +dos-iret+)
          (t (when (= e +err-not-enough-memory+) (dos-set-reg +bx+ *dos-largest*))
             (dos-fail e)))))

(defun dos-alloc-strategy ()
  (case (dos-al)
    (0 (dos-flag +cf+ 0) (dos-ok *dos-strategy*))
    (1 (if (> (dos-reg +bx+) 2)
           (dos-fail +err-invalid-function+)
           (progn (setq *dos-strategy* (dos-reg +bx+))
                  (dos-flag +cf+ 0)
                  +dos-iret+)))
    (t (dos-fail +err-invalid-function+))))

;;; ---- the PSP's and the DTA's calls ----------------------------------------------------------

(defun dos-set-psp () (setq *dos-psp* (dos-reg +bx+)) +dos-iret+)
(defun dos-get-psp () (dos-set-reg +bx+ *dos-psp*) +dos-iret+)
(defun dos-current-psp () (dos-get-psp))

(defun dos-set-dta ()
  (setq *dta-seg* (dos-reg +ds+) *dta-off* (dos-reg +dx+))
  +dos-iret+)

(defun dos-get-dta ()
  (dos-set-reg +es+ *dta-seg*)
  (dos-set-reg +bx+ *dta-off*)
  +dos-iret+)
