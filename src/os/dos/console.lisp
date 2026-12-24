;;;; console.lisp - the console's calls, the line editor, Ctrl-C [MSDOS] v4.0/src/DOS/CPMIO.ASM, CPMIO2.ASM, STRIN.ASM,
;;;; CTRLC.ASM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Output is the bytes as given. Input that is not there answers +DOS-WAIT+: the board makes the same call later.
;;;; Ctrl-C at a call that waits for input calls INT 23h, whose return makes the call again.

(in-package :os.dos)

(declaim (type (simple-array u8 (128)) *line*))
(defparameter *line* (make-array 128 :element-type 'u8 :initial-element 0))
(defparameter *line-len* 0)
(defparameter *line-pos* 0)             ; the bytes of an ended line that handle reads have taken
(defparameter *line-end* 0)             ; a handle read's line with its CR LF, 0 when none
(defparameter *key-ahead* -1)           ; a byte that AH=0Bh took from the keyboard
(declaim (type u32 *line-len* *line-pos* *line-end*) (type s32 *key-ahead*))

(defun con-reset ()
  (setq *line-len* 0 *line-pos* 0 *line-end* 0 *key-ahead* -1)
  nil)

(defun con-peek ()
  (when (< *key-ahead* 0) (setq *key-ahead* (dos-hw-getc)))
  *key-ahead*)

(defun con-take ()
  (let ((c (con-peek)))
    (setq *key-ahead* -1)
    c))

;; call the handler of vector 23h as the interrupt does, to return to this call's trap
(defun con-break ()
  (dos-hw-putc #x5E)
  (dos-hw-putc #x43)
  (dos-hw-putc 13)
  (dos-hw-putc 10)
  (let ((sp (logand (- (dos-reg +sp+) 6) #xFFFF))
        (ss (dos-reg +ss+)))
    (declare (type u16 sp ss))
    (dos-poke16 (dos-lin ss sp) (dos-reg +ip+))
    (dos-poke16 (dos-lin ss (+ sp 2)) (dos-reg +cs+))
    (dos-poke16 (dos-lin ss (+ sp 4)) (dos-reg +flags+))
    (dos-set-reg +sp+ sp))
  (dos-set-reg +ip+ (dos-peek16 (* #x23 4)))
  (dos-set-reg +cs+ (dos-peek16 (+ (* #x23 4) 2)))
  (setq *line-len* 0)
  +dos-go+)

;; a byte into AL, echoed when ECHO is 1
(defun con-input (echo break)
  (declare (type u8 echo break))
  (let ((c (con-take)))
    (declare (type s32 c))
    (cond ((< c 0) +dos-wait+)
          ((and (= c 3) (= break 1)) (con-break))
          (t (when (= echo 1) (dos-hw-putc c))
             (dos-set-al c)
             +dos-iret+))))

(defun dos-char-in () (con-input 1 1))
(defun dos-raw-in () (con-input 0 0))
(defun dos-char-in-noecho () (con-input 0 1))

(defun dos-char-out ()
  (dos-hw-putc (dos-dl))
  (dos-set-al (dos-dl))
  +dos-iret+)

;; DL=FFh: a byte if one waits, ZF set when none; else DL is written
(defun dos-raw-io ()
  (cond ((/= (dos-dl) #xFF)
         (dos-hw-putc (dos-dl))
         (dos-set-al (dos-dl)))
        (t (let ((c (con-take)))
             (declare (type s32 c))
             (dos-flag +zf+ (if (< c 0) 1 0))
             (dos-set-al (if (< c 0) 0 c)))))
  +dos-iret+)

(defun dos-puts ()
  (let ((ds (dos-reg +ds+))
        (off (dos-reg +dx+)))
    (declare (type u16 ds) (type u32 off))
    (dotimes (i #x10000)
      (let ((c (dos-peek8 (dos-lin ds (+ off i)))))
        (when (= c +string-end+) (return))
        (dos-hw-putc c))))
  (dos-set-al +string-end+)
  +dos-iret+)

(defun dos-in-status ()
  (dos-set-al (if (< (con-peek) 0) 0 #xFF))
  +dos-iret+)

;; one byte of an edited line of at most MAX characters -> 1 when CR ends it, 0 for more, 3 for Ctrl-C
(defun line-key (c max)
  (declare (type s32 c) (type u32 max))
  (cond ((= c 13) 1)
        ((= c 3) 3)
        ((or (= c 8) (= c #x7F))
         (when (> *line-len* 0)
           (setq *line-len* (- *line-len* 1))
           (dos-hw-putc 8) (dos-hw-putc 32) (dos-hw-putc 8))
         0)
        ((= c 10) 0)
        ((>= *line-len* max) (dos-hw-putc 7) 0)
        (t (setf (aref *line* *line-len*) c
                 *line-len* (+ *line-len* 1))
           (dos-hw-putc c)
           0)))

(defun line-edit (max)
  (declare (type u32 max))
  (loop
    (let ((c (con-take)))
      (declare (type s32 c))
      (when (< c 0) (return 0))
      (let ((r (line-key c max)))
        (declare (type u8 r))
        (when (/= r 0) (return r))))))

;; DS:DX: the buffer's size with the CR, the count read without it, the characters, CR
(defun dos-gets ()
  (let* ((ds (dos-reg +ds+))
         (dx (dos-reg +dx+))
         (size (dos-peek8 (dos-lin ds dx))))
    (declare (type u16 ds dx) (type u8 size))
    (when (= size 0) (return-from dos-gets +dos-iret+))
    (case (line-edit (min (- size 1) 126))
      (0 +dos-wait+)
      (3 (con-break))
      (t (dotimes (i *line-len*)
           (dos-poke8 (dos-lin ds (+ dx 2 i)) (aref *line* i)))
         (dos-poke8 (dos-lin ds (+ dx 2 *line-len*)) 13)
         (dos-poke8 (dos-lin ds (+ dx 1)) *line-len*)
         (dos-hw-putc 13)
         (setq *line-len* 0)
         +dos-iret+))))

;; a read of the console's handle: an edited line, its CR and LF, over as many reads as it takes
(defun con-read (ea n)
  (declare (type u32 ea n))
  (when (= *line-end* 0)
    (let ((r (line-edit 125)))
      (declare (type u8 r))
      (when (= r 0) (return-from con-read +dos-wait+))
      (when (= r 3) (return-from con-read (con-break)))
      (dos-hw-putc 13) (dos-hw-putc 10)
      (setf (aref *line* *line-len*) 13
            (aref *line* (+ *line-len* 1)) 10)
      (setq *line-end* (+ *line-len* 2) *line-pos* 0 *line-len* 0)))
  (let ((got (min n (- *line-end* *line-pos*))))
    (declare (type u32 got))
    (dotimes (i got)
      (dos-poke8 (+ ea i) (aref *line* (+ *line-pos* i))))
    (setq *line-pos* (+ *line-pos* got))
    (when (>= *line-pos* *line-end*) (setq *line-end* 0))
    (dos-ok got)))
