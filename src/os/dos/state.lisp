;;;; state.lisp - the caller's registers, DOS's memory accesses and what a board gives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; DOS's megabyte is guest memory 0 to FFFFFh (core's MEM). A board binds a CPU to it (i386.lisp): it copies the
;;;; registers in (DOS-SET-REG), calls DOS-INT and copies them out. No register here is a CPU's.

(in-package :os.dos)

(defconstant +ax+ 0)
(defconstant +bx+ 1)
(defconstant +cx+ 2)
(defconstant +dx+ 3)
(defconstant +si+ 4)
(defconstant +di+ 5)
(defconstant +bp+ 6)
(defconstant +ds+ 7)
(defconstant +es+ 8)
(defconstant +ss+ 9)
(defconstant +sp+ 10)
(defconstant +cs+ 11)
(defconstant +ip+ 12)
(defconstant +flags+ 13)
(defconstant +regs+ 14)

(defconstant +cf+ #x0001)
(defconstant +zf+ #x0040)

;; what DOS-INT answers
(defconstant +dos-iret+ 0)              ; return from the interrupt, with the flags as they are now
(defconstant +dos-go+ 1)                ; go on at CS:IP with SS:SP and the flags: a program started or ended
(defconstant +dos-over+ 2)              ; the first program ended: *DOS-EXIT-CODE*
(defconstant +dos-wait+ 3)              ; no input yet: make the same call again, nothing changed

;; a trap segment's bytes: offset n is where vector n's handler points, and offset 100h is CALL 5's
(defconstant +dos-trap-bytes+ #x110)
(defconstant +cpm-slot+ #x100)

(declaim (type (simple-array u16 (14)) *dos-r*))
(defparameter *dos-r* (make-array 14 :element-type 'u16 :initial-element 0))
(defparameter *dos-psp* 0)
(defparameter *dos-exit-code* 0)
(defparameter *dos-trap-seg* 0)
(declaim (type u16 *dos-psp* *dos-trap-seg*) (type u8 *dos-exit-code*))

;;; ---- what a board gives ---------------------------------------------------------------------

(declaim (notinline dos-hw-putc dos-hw-getc dos-hw-time dos-hw-date))

(defun dos-hw-putc (ch)
  "write the byte CH to the console"
  (declare (ignorable ch))
  (error "DOS-HW-PUTC: the board defines none"))

(defun dos-hw-getc ()
  "the next byte of the keyboard, or -1 when none waits (the byte is taken)"
  (error "DOS-HW-GETC: the board defines none"))

(defun dos-hw-time ()
  "the hundredths of a second since midnight"
  (error "DOS-HW-TIME: the board defines none"))

(defun dos-hw-date ()
  "the date as year*65536 + month*256 + day"
  (error "DOS-HW-DATE: the board defines none"))

;; The files. A name is a full path (path.lisp), N bytes at PATH and a 0 after them: "C:\", the components apart by
;; "\", upper case. The board says which host folder C: is, and matches names without regard to case. Results are
;; src/lib/savefile.lisp's. A board that serves no files refuses them all.
(declaim (notinline dos-fs-open dos-fs-close dos-fs-read dos-fs-write dos-fs-seek dos-fs-size dos-fs-unlink
                    dos-fs-rename dos-fs-mkdir dos-fs-rmdir dos-fs-entry))

(defun dos-fs-open (path n flags)
  (declare (type u32 path n flags) (ignore path n flags))
  (say 0 "dos: no file system is given to the guest")
  -100)

(defun dos-fs-unlink (path n)
  (declare (type u32 path n) (ignore path n))
  -100)

(defun dos-fs-rename (from fn to tn)
  (declare (type u32 from fn to tn) (ignore from fn to tn))
  -100)

(defun dos-fs-mkdir (path n)
  (declare (type u32 path n) (ignore path n))
  -100)

(defun dos-fs-rmdir (path n)
  (declare (type u32 path n) (ignore path n))
  -100)

;; Entry INDEX of the directory PATH, in any order, "." and ".." left out: at OUT its attributes (+0, one byte), time
;; (+2) and date (+4) as DOS packs them, size (+6, 32 bits), and its name (+10, at most MAX bytes) -> the name's
;; whole length; -1 past the last entry; -8 when there is no directory PATH
(defun dos-fs-entry (path n index out max)
  (declare (type u32 path n index out max) (ignore path n index out max))
  -100)

(defun dos-fs-close (h)
  (declare (type u32 h))
  (lib::host-fs-close h))

(defun dos-fs-read (h ea n)
  (declare (type u32 h ea n))
  (lib::host-fs-read h ea n))

(defun dos-fs-write (h ea n)
  (declare (type u32 h ea n))
  (lib::host-fs-write h ea n))

(defun dos-fs-seek (h off whence)
  (declare (type u32 h whence) (type s64 off))
  (lib::host-fs-seek h off whence))

(defun dos-fs-size (h)
  (declare (type u32 h))
  (lib::host-fs-size h))

;;; ---- registers and memory -------------------------------------------------------------------

(defun dos-reg (r)
  (declare (type u8 r))
  (aref *dos-r* r))

(defun dos-set-reg (r v)
  (declare (type u8 r) (type u32 v))
  (setf (aref *dos-r* r) (logand v #xFFFF))
  nil)

(defun dos-al () (logand (aref *dos-r* +ax+) #xFF))
(defun dos-ah () (ash (aref *dos-r* +ax+) -8))
(defun dos-dl () (logand (aref *dos-r* +dx+) #xFF))
(defun dos-set-al (v)
  (declare (type u32 v))
  (dos-set-reg +ax+ (logior (logand (aref *dos-r* +ax+) #xFF00) (logand v #xFF))))

(defun dos-flag (bit on)
  (declare (type u16 bit) (type u8 on))
  (setf (aref *dos-r* +flags+)
        (if (= on 0)
            (logand (aref *dos-r* +flags+) (logxor bit #xFFFF))
            (logior (aref *dos-r* +flags+) bit)))
  nil)

(defun dos-fail (code)
  "CF set, AX the error CODE"
  (declare (type u16 code))
  (dos-flag +cf+ 1)
  (dos-set-reg +ax+ code)
  +dos-iret+)

(defun dos-ok (ax)
  "CF clear, AX the result"
  (declare (type u32 ax))
  (dos-flag +cf+ 0)
  (dos-set-reg +ax+ ax)
  +dos-iret+)

;; the linear address of SEG:OFF, wrapped at 1 MiB (the 8086's 20 address lines; no A20, so no HMA)
(defun dos-lin (seg off)
  (declare (type u32 seg off))
  (logand (+ (ash seg 4) (logand off #xFFFF)) #xFFFFF))

(defun dos-peek8 (a)
  (declare (type u32 a))
  (mem-read 8 a :le))
(defun dos-peek16 (a)
  (declare (type u32 a))
  (mem-read 16 a :le))
(defun dos-peek32 (a)
  (declare (type u32 a))
  (mem-read 32 a :le))
(defun dos-poke8 (a v)
  (declare (type u32 a v))
  (mem-write 8 a v :le)
  nil)
(defun dos-poke16 (a v)
  (declare (type u32 a v))
  (mem-write 16 a v :le)
  nil)
(defun dos-poke32 (a v)
  (declare (type u32 a v))
  (mem-write 32 a v :le)
  nil)

(defun dos-copy (to from n)
  (declare (type u32 to from n))
  (dotimes (i n)
    (dos-poke8 (+ to i) (dos-peek8 (+ from i))))
  nil)

(defun dos-fill (to n v)
  (declare (type u32 to n v))
  (dotimes (i n)
    (dos-poke8 (+ to i) v))
  nil)

(defun dos-upcase (c)
  (declare (type u8 c))
  (if (and (>= c #x61) (<= c #x7A)) (- c #x20) c))
