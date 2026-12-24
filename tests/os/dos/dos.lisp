;;;; dos.lisp - os_dos: programs on IA-32 in real-address mode over src/os/dos, on a board that is this file: flat
;;;; memory, a console kept and printed at the end, a keyboard with a line typed, files in memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.dos.test)

;;; ---- the board's memory and CPU hooks (no paging in real-address mode) ----

(defun i386-bus-read8 (a) (declare (type u32 a)) (mem-read 8 a :le))
(defun i386-bus-read16 (a) (declare (type u32 a)) (mem-read 16 a :le))
(defun i386-bus-read32 (a) (declare (type u32 a)) (mem-read 32 a :le))
(defun i386-bus-read64 (a) (declare (type u32 a)) (mem-read 64 a :le))
(defun i386-bus-write8 (a v) (declare (type u32 a) (type u8 v)) (mem-write 8 a v :le) nil)
(defun i386-bus-write16 (a v) (declare (type u32 a) (type u16 v)) (mem-write 16 a v :le) nil)
(defun i386-bus-write32 (a v) (declare (type u32 a) (type u32 v)) (mem-write 32 a v :le) nil)
(defun i386-bus-write64 (a v) (declare (type u32 a) (type u64 v)) (mem-write 64 a v :le) nil)
(defun isa.i386::i386-lread (cpu w a)
  (declare (type i386 cpu) (type u8 w) (type u64 a) (ignorable cpu))
  (case w (8 (mem-read 8 (wrap 32 a) :le)) (16 (mem-read 16 (wrap 32 a) :le)) (t (mem-read 32 (wrap 32 a) :le))))
(defun isa.i386::i386-lwrite (cpu w a v)
  (declare (type i386 cpu) (type u8 w) (type u64 a) (type u32 v) (ignorable cpu))
  (case w
    (8 (mem-write 8 (wrap 32 a) v :le))
    (16 (mem-write 16 (wrap 32 a) v :le))
    (t (mem-write 32 (wrap 32 a) v :le)))
  nil)
(defun i386-phys-read32 (pa) (declare (type u64 pa)) (mem-read 32 (wrap 32 pa) :le))
(defun i386-phys-read64 (pa) (declare (type u64 pa)) (mem-read 64 (wrap 32 pa) :le))
(defun i386-phys-write32 (pa v) (declare (type u64 pa) (type u32 v)) (mem-write 32 (wrap 32 pa) v :le) nil)
(defun x86-tsc (cpu) (declare (type i386 cpu) (ignorable cpu)) 0)
(defun i386-code-version (cpu lin) (declare (type i386 cpu) (type u64 lin) (ignorable cpu lin)) 0)

;;; ---- DOS's hooks ----------------------------------------------------------------------------

(defconstant +console+ #x200000)        ; the console's bytes, past DOS's megabyte
(defparameter *console-len* 0)
(declaim (type u32 *console-len*))

(defun dos-hw-putc (ch)
  (declare (type u8 ch))
  (when (and (/= ch 13) (< *console-len* 4096))
    (mem-write 8 (+ +console+ *console-len*) (if (= ch 8) 60 ch) :le)   ; a backspace as "<"
    (setq *console-len* (+ *console-len* 1)))
  nil)

;; "s" waits to be flushed; nothing for one poll; "tyq", a backspace, "ped", CR; "ab", CR
(declaim (type (simple-array s32 (16)) *keys*))
(defparameter *keys*
  (make-array 16 :element-type 's32 :initial-contents '(115 -1 -1 116 121 113 8 112 101 100 13 97 98 13 -1 -1)))
(defparameter *key* 0)
(declaim (type u32 *key*))

(defun dos-hw-getc ()
  (if (>= *key* 16)
      -1
      (let ((c (aref *keys* *key*)))
        (setq *key* (+ *key* 1))
        c)))

(defun dos-hw-time () (+ (* 13 360000) (* 45 6000) 3000 7))   ; 13:45:30.07
(defun dos-hw-date () (+ (* 1981 65536) (* 8 256) 12))        ; a Wednesday

;;; ---- files in memory: 8 of up to 4096 bytes, a name's 12 upper-case bytes ----

(defconstant +disk-names+ #x210000)     ; 16 bytes each
(defconstant +disk-data+ #x220000)      ; 4096 bytes each
(declaim (type (simple-array u32 (8)) *size* *pos* *used*))
(defparameter *size* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *pos* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *used* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *closes* 0)
(declaim (type u32 *closes*))

;; the name at PATH, its "C:\" aside, against file F's
(defun name-is (f path n)
  (declare (type u32 f path n))
  (let ((skip (if (and (> n 3) (= (mem-read 8 (+ path 1) :le) 58)) 3 0)))
    (declare (type u32 skip))
    (dotimes (i 16 t)
      (let ((c (if (< (+ skip i) n) (mem-read 8 (+ path skip i) :le) 0)))
        (declare (type u8 c))
        (unless (= c (mem-read 8 (+ +disk-names+ (* f 16) i) :le))
          (return-from name-is nil))))))

(defun find-file (path n)
  (declare (type u32 path n))
  (dotimes (f 8 -1)
    (when (and (= (aref *used* f) 1) (name-is f path n)) (return-from find-file f))))

(defun dos-fs-open (path n flags)
  (declare (type u32 path n flags))
  (let ((f (find-file path n)))
    (declare (type s32 f))
    (cond ((>= f 0)
           (when (/= (logand flags #o200) 0) (return-from dos-fs-open -2))
           (when (/= (logand flags #o1000) 0) (setf (aref *size* f) 0)))
          ((= (logand flags #o100) 0) (return-from dos-fs-open -1))
          (t (dotimes (i 8)
               (when (and (< f 0) (= (aref *used* i) 0)) (setq f i)))
             (when (< f 0) (return-from dos-fs-open -6))
             (setf (aref *used* f) 1 (aref *size* f) 0)
             (dotimes (i 16)
               (mem-write 8 (+ +disk-names+ (* f 16) i) (if (< i n) (mem-read 8 (+ path i) :le) 0) :le))))
    (setf (aref *pos* f) 0)
    f))

(defun dos-fs-close (h)
  (declare (type u32 h))
  (setq *closes* (+ *closes* 1))
  0)

(defun dos-fs-read (h ea n)
  (declare (type u32 h ea n))
  (let ((left (- (aref *size* h) (min (aref *pos* h) (aref *size* h)))))
    (declare (type u32 left))
    (let ((got (min n left)))
      (declare (type u32 got))
      (dotimes (i got)
        (mem-write 8 (+ ea i) (mem-read 8 (+ +disk-data+ (* h 4096) (aref *pos* h) i) :le) :le))
      (setf (aref *pos* h) (+ (aref *pos* h) got))
      got)))

(defun dos-fs-write (h ea n)
  (declare (type u32 h ea n))
  (dotimes (i n)
    (mem-write 8 (+ +disk-data+ (* h 4096) (aref *pos* h) i) (mem-read 8 (+ ea i) :le) :le))
  (setf (aref *pos* h) (+ (aref *pos* h) n)
        (aref *size* h) (max (aref *size* h) (aref *pos* h)))
  n)

(defun dos-fs-seek (h off whence)
  (declare (type u32 h whence) (type s64 off))
  (let ((base (case whence (0 0) (1 (aref *pos* h)) (t (aref *size* h)))))
    (declare (type u32 base))
    (when (< (+ base off) 0) (return-from dos-fs-seek -7))
    (setf (aref *pos* h) (wrap 32 (+ base off)))
    (aref *pos* h)))

(defun dos-fs-size (h)
  (declare (type u32 h))
  (aref *size* h))

;;; ---- the run --------------------------------------------------------------------------------

(defconstant +stage+ #x800)             ; below the arena: the root's environment, name and command tail

(defmacro poke-string (at string)
  `(progn ,@(loop for c across string
                  for i from 0
                  collect `(mem-write 8 (+ ,at ,i) ,(char-code c) :le))
          (mem-write 8 (+ ,at ,(length string)) 0 :le)))

(defmacro add-file (name array)
  `(progn
     (poke-string +stage+ ,name)
     (let ((f (dos-fs-open +stage+ ,(length name) #o100)))
       (declare (type s32 f))
       (dotimes (i (length ,array))
         (mem-write 8 (+ +disk-data+ (* f 4096) i) (aref ,array i) :le))
       (setf (aref *size* f) (length ,array)))))

(defun used-files ()
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (i 8 n) (setq n (+ n (aref *used* i))))))

;; a call of DOS with no CPU: AH=48h for one paragraph over a broken arena
(defun broken-arena ()
  (mem-write 8 (* #x200 16) 0 :le)      ; the first block's signature
  (dos-set-reg +ax+ #x4800)
  (dos-set-reg +bx+ 1)
  (dos-set-reg +flags+ 0)
  (dos-int #x21)
  (say 0 "broken arena: " (udec (dos-reg +ax+)) " CF " (udec (logand (dos-reg +flags+) 1))))

(defparameter *cpu* (make-i386))

(define-entry main "main" ()
  (let ((cpu *cpu*)
        (state 0)
        (waits 0)
        (n 0))
    (declare (type u8 state) (type u32 waits n))
    (dos-i386-boot cpu #x200 #xA000)
    (add-file "MAIN.COM" *main*)
    (add-file "CHILD.EXE" *child*)
    (add-file "TSR.COM" *tsr*)
    (add-file "CPM.COM" *cpm*)
    (poke-string +stage+ "PATH=C:\\")   ; and the second 0 that ends it
    (mem-write 8 (+ +stage+ 9) 0 :le)
    (poke-string (+ +stage+ #x20) "C:\\MAIN.COM")
    (mem-write 8 (+ +stage+ #x40) 0 :le)
    (mem-write 8 (+ +stage+ #x41) 13 :le)
    (say 0 "load " (udec (dos-i386-load cpu (+ +stage+ #x20) (ash +stage+ -4) 0 (+ +stage+ #x40))))
    (loop
      (setq state (dos-i386-step cpu))
      (when (= state 2) (setq waits (+ waits 1)))
      (setq n (+ n 1))
      (when (or (= state 1) (= state 3) (>= waits 100) (>= n 100000)) (return)))
    (say 0 (text +console+ *console-len*))
    (say 0 "state " (udec state) " exit " (udec *dos-exit-code*) " waits " (udec waits))
    ;; LEFT.OPN and B.DAT were made; every open was closed, at the programs' ends if not before
    (say 0 "files " (udec (used-files)) " closes " (udec *closes*))
    (broken-arena)))
