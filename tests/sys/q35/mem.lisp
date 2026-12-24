;;;; mem.lisp - a test of the Q35 machine's memory map: accesses that cross A0000h and 100000h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An x86 access has no alignment, and one that begins in one region and ends in the next is each region's in part: a
;;;; word at 9FFFFh is a byte of RAM and a byte of the video window, a word at FFFFFh a byte of the segment F0000h (RAM or
;;;; ROM, by PAM) and a byte of RAM. Each size at each place that crosses, read and written, with SMRAM closed and open
;;;; and with PAM's segment as ROM and as RAM. It says what is wrong and ends with an error, or says PASS.

(in-package :sys.q35)

(declaim (type u32 *fails*))
(defparameter *fails* 0)

(defun chk (what a size got want)
  (declare (type u32 a size got want))
  (unless (= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A at ~X, ~D bytes: ~X, not ~X~%" what a size got want))
  nil)

(defun ram-byte (a) "what the test keeps in RAM at A" (declare (type u32 a)) (logand (+ (* 7 a) (ash a -16) #x11) #xFF))

(defun fill-ram ()
  (loop for a from #x9FFF0 below #xA0010 do (wmem-write 8 a (ram-byte a)))
  (loop for a from #xFFFF0 below #x100010 do (wmem-write 8 a (ram-byte a)))
  nil)

(defun want-byte (a smram pam)
  "the byte that a read at A gives: SMRAM 1 while it is open, PAM 1 while the segment F0000h reads RAM"
  (declare (type u32 a smram pam))
  (cond ((and (>= a #xA0000) (< a #xC0000) (= smram 0)) (+ #x50 (logand a 15)))
        ((and (>= a #xF0000) (< a #x100000) (= pam 0)) (logxor (logand a #xFF) #xC3))
        (t (ram-byte a))))

(defun want (a size smram pam)
  (declare (type u32 a size smram pam))
  (let ((v 0))
    (declare (type u32 v))
    (dotimes (k size) (setq v (logior v (ash (want-byte (+ a k) smram pam) (* 8 k)))))
    v))

(defun reads (a size smram pam)
  (declare (type u32 a size smram pam))
  (chk (if (= smram 1) "read, SMRAM open," (if (= pam 1) "read, PAM RAM," "read")) a size
       (logand (q35-phys-read a size) (if (= size 4) #xFFFFFFFF #xFFFF)) (want a size smram pam))
  nil)

(defun writes (a size smram pam)
  "a write of 81h, 82h ..: the RAM's bytes get theirs, the others stay, and the video window has the rest"
  (declare (type u32 a size smram pam))
  (fill-ram)
  (setq *vga-writes* 0 *mmio-writes* 0)
  (q35-phys-write a size (if (= size 4) #x84838281 #x8281))
  (let ((vga 0))
    (declare (type u32 vga))
    (dotimes (k size)
      (let* ((b (+ a k)) (screen (and (>= b #xA0000) (< b #xC0000) (= smram 0))) (rom (and (>= b #xF0000) (< b #x100000) (= pam 0))))
        (declare (type u32 b))
        (when screen (setq vga (+ vga 1)))
        (chk "RAM after a write" b size (wmem-read 8 b) (if (or screen rom) (ram-byte b) (+ #x81 k)))))
    (chk "bytes to the video window, a write" a size *vga-writes* vga))
  (chk "writes to MMIO, a write" a size *mmio-writes* 0)
  (chk "RAM before a write" a size (wmem-read 8 (- a 1)) (ram-byte (- a 1)))
  (chk "RAM behind a write" a size (wmem-read 8 (+ a size)) (ram-byte (+ a size)))
  nil)

(defun code-pages ()
  "a write across the edge tells the decode cache of each page of RAM that it wrote"
  (let ((low (code-version #x9F)) (high (code-version #x100)))
    (declare (type u32 low high))
    (q35-phys-write #x9FFFF 2 0)
    (q35-phys-write #xFFFFF 2 0)
    (chk "page 9Fh's version" #x9FFFF 2 (code-version #x9F) (+ low 1))
    (chk "page 100h's version" #xFFFFF 2 (code-version #x100) (+ high 1)))
  nil)

(defun edges ()
  (ram-split 16)
  (setq *bios-ea* #x100000 *bios-size* #x20000)
  (dotimes (k #x20000) (mem-write 8 (+ *bios-ea* k) (logxor (logand k #xFF) #xC3)))
  (dotimes (smram 2)
    (setq *smramc* (if (= smram 1) #x48 0))
    (dotimes (pam 2)
      (setf (aref *pam* 12) (* 3 pam))
      (fill-ram)
      (loop for size in '(2 4)
            do (loop for d from 1 below size
                     do (reads (- #xA0000 d) size smram pam) (reads (- #x100000 d) size smram pam)))
      (loop for size in '(2 4)
            do (loop for d from 1 below size
                     do (writes (- #xA0000 d) size smram pam) (writes (- #x100000 d) size smram pam)))))
  (code-pages)
  (unless (= *fails* 0) (error "q35_mem: ~D wrong" *fails*))
  (format t "PASS~%")
  nil)

(edges)
