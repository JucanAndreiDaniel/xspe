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

;;; ---- files in memory: 16 of up to 4096 bytes and directories, a name the upper-case path below "C:\" -----

(defconstant +disk-names+ #x210000)     ; 32 bytes each, its 0 among them
(defconstant +disk-data+ #x220000)      ; 4096 bytes each
(defconstant +file+ 1)
(defconstant +directory+ 2)
(declaim (type (simple-array u32 (16)) *size* *pos* *used*))    ; *USED*: 0, +FILE+ or +DIRECTORY+
(defparameter *size* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *pos* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *used* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *closes* 0)
(declaim (type u32 *closes*))

(defun name-byte (f i)
  (declare (type u32 f i))
  (mem-read 8 (+ +disk-names+ (* f 32) i) :le))

(defun name-length (f)
  (declare (type u32 f))
  (dotimes (i 32 32)
    (when (= (name-byte f i) 0) (return-from name-length i))))

;; whether file F's name is the N bytes at PATH
(defun name-is (f path n)
  (declare (type u32 f path n))
  (when (/= n (name-length f)) (return-from name-is nil))
  (dotimes (i n t)
    (unless (= (mem-read 8 (+ path i) :le) (name-byte f i))
      (return-from name-is nil))))

;; the file or directory of the full path at PATH, or -1
(defun find-file (path n)
  (declare (type u32 path n))
  (when (<= n 3) (return-from find-file -1))
  (dotimes (f 16 -1)
    (when (and (/= (aref *used* f) 0) (name-is f (+ path 3) (- n 3))) (return-from find-file f))))

;; the length of the directory part of the full path at PATH: 3, the root
(defun parent-length (path n)
  (declare (type u32 path n))
  (let ((k 3))
    (declare (type u32 k))
    (dotimes (i n k)
      (when (and (> i 2) (= (mem-read 8 (+ path i) :le) #x5C)) (setq k i)))))

(defun directory-there (path n)
  (declare (type u32 path n))
  (or (= n 3)
      (let ((f (find-file path n)))
        (declare (type s32 f))
        (and (>= f 0) (= (aref *used* f) +directory+)))))

;; a new entry of KIND named by PATH -> it, or minus the host's error
(defun make-entry (path n kind)
  (declare (type u32 path n kind))
  (unless (directory-there path (parent-length path n)) (return-from make-entry -8))
  (dotimes (f 16 -6)
    (when (= (aref *used* f) 0)
      (setf (aref *used* f) kind (aref *size* f) 0)
      (dotimes (i 32)
        (mem-write 8 (+ +disk-names+ (* f 32) i) (if (< (+ i 3) n) (mem-read 8 (+ path 3 i) :le) 0) :le))
      (return-from make-entry f))))

(defun dos-fs-open (path n flags)
  (declare (type u32 path n flags))
  (let ((f (find-file path n)))
    (declare (type s32 f))
    (cond ((>= f 0)
           (when (= (aref *used* f) +directory+) (return-from dos-fs-open -3))
           (when (/= (logand flags #o200) 0) (return-from dos-fs-open -2))
           (when (/= (logand flags #o1000) 0) (setf (aref *size* f) 0)))
          ((= (logand flags #o100) 0)
           (return-from dos-fs-open (if (directory-there path (parent-length path n)) -1 -8)))
          (t (setq f (make-entry path n +file+))
             (when (< f 0) (return-from dos-fs-open f))))
    (setf (aref *pos* f) 0)
    f))

(defun dos-fs-mkdir (path n)
  (declare (type u32 path n))
  (if (>= (find-file path n) 0)
      -2
      (let ((f (make-entry path n +directory+)))
        (declare (type s32 f))
        (if (< f 0) f 0))))

;; whether file F is directly in the directory of the full path at PATH
(defun entry-of (f path n)
  (declare (type u32 f path n))
  (when (= (aref *used* f) 0) (return-from entry-of nil))
  (let ((len (name-length f))
        (pre (if (= n 3) 0 (- n 2))))           ; "DIR\" of "C:\DIR"
    (declare (type u32 len pre))
    (when (<= len pre) (return-from entry-of nil))
    (dotimes (i pre)
      (unless (= (name-byte f i) (if (= i (- pre 1)) #x5C (mem-read 8 (+ path 3 i) :le)))
        (return-from entry-of nil)))
    (dotimes (i (- len pre) t)
      (when (= (name-byte f (+ pre i)) #x5C) (return-from entry-of nil)))))

;; slot order: not the names', which DOS's layer sorts
(defun dos-fs-entry (path n index out max)
  (declare (type u32 path n index out max))
  (unless (directory-there path n) (return-from dos-fs-entry -8))
  (let ((seen 0))
    (declare (type u32 seen))
    (dotimes (f 16 -1)
      (when (entry-of f path n)
        (when (= seen index)
          (let* ((pre (if (= n 3) 0 (- n 2)))
                 (len (- (name-length f) pre)))
            (declare (type u32 pre len))
            (mem-write 8 out (if (= (aref *used* f) +directory+) #x10 #x20) :le)
            (mem-write 16 (+ out 2) #x6DA6 :le)         ; 13:45:12
            (mem-write 16 (+ out 4) #x030C :le)         ; 1981-08-12
            (mem-write 32 (+ out 6) (aref *size* f) :le)
            (dotimes (i (min len max))
              (mem-write 8 (+ out 10 i) (name-byte f (+ pre i)) :le))
            (return-from dos-fs-entry len)))
        (setq seen (+ seen 1))))))

(defun dos-fs-unlink (path n)
  (declare (type u32 path n))
  (let ((f (find-file path n)))
    (declare (type s32 f))
    (cond ((< f 0) -1)
          ((= (aref *used* f) +directory+) -3)
          (t (setf (aref *used* f) 0) 0))))

(defun dos-fs-rmdir (path n)
  (declare (type u32 path n))
  (let ((f (find-file path n)))
    (declare (type s32 f))
    (when (or (< f 0) (/= (aref *used* f) +directory+)) (return-from dos-fs-rmdir -8))
    (dotimes (i 16)
      (when (entry-of i path n) (return-from dos-fs-rmdir -9)))
    (setf (aref *used* f) 0)
    0))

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
     (poke-string +stage+ ,(concatenate 'string "C:\\" name))
     (let ((f (dos-fs-open +stage+ ,(+ 3 (length name)) #o100)))
       (declare (type s32 f))
       (dotimes (i (length ,array))
         (mem-write 8 (+ +disk-data+ (* f 4096) i) (aref ,array i) :le))
       (setf (aref *size* f) (length ,array)))))

(defun used-files ()
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (i 16 n) (when (/= (aref *used* i) 0) (setq n (+ n 1))))))

;; a call of DOS with no CPU: AH=48h for one paragraph over a broken arena
(defun broken-arena ()
  (mem-write 8 (* #x200 16) 0 :le)      ; the first block's signature
  (dos-set-reg +ax+ #x4800)
  (dos-set-reg +bx+ 1)
  (dos-set-reg +flags+ 0)
  (dos-int #x21)
  (say 0 "broken arena: " (udec (dos-reg +ax+)) " CF " (udec (logand (dos-reg +flags+) 1))))

(defparameter *cpu* (make-i386))

(defun run-program (cpu)
  (declare (type i386 cpu))
  (let ((state 0)
        (waits 0)
        (n 0))
    (declare (type u8 state) (type u32 waits n))
    (loop
      (setq state (dos-i386-step cpu))
      (when (= state 2) (setq waits (+ waits 1)))
      (setq n (+ n 1))
      (when (or (= state 1) (= state 3) (>= waits 100) (>= n 100000)) (return)))
    (say 0 (text +console+ *console-len*))
    (setq *console-len* 0)
    (say 0 "state " (udec state) " exit " (udec *dos-exit-code*) " waits " (udec waits))))

;; the program named NAME (in C:\) as the first one, with PATH=C:\ and an empty command tail
(defmacro start (cpu name)
  `(progn
     (poke-string +stage+ "PATH=C:\\")   ; and the second 0 that ends it
     (mem-write 8 (+ +stage+ 9) 0 :le)
     (poke-string (+ +stage+ #x20) ,(concatenate 'string "C:\\" name))
     (mem-write 8 (+ +stage+ #x40) 0 :le)
     (mem-write 8 (+ +stage+ #x41) 13 :le)
     (say 0 "load " (udec (dos-i386-load ,cpu (+ +stage+ #x20) (ash +stage+ -4) 0 (+ +stage+ #x40))))))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (dos-i386-boot cpu #x200 #xA000)
    (add-file "MAIN.COM" *main*)
    (add-file "CHILD.EXE" *child*)
    (add-file "TSR.COM" *tsr*)
    (add-file "CPM.COM" *cpm*)
    (start cpu "MAIN.COM")
    (run-program cpu)
    ;; LEFT.OPN and B.DAT were made; every open was closed, at the programs' ends if not before
    (say 0 "files " (udec (used-files)) " closes " (udec *closes*))
    ;; directories and searches, over the same files
    (dos-i386-boot cpu #x200 #xA000)
    (add-file "DIR.COM" *dir*)
    (add-file "LONGNAMED.TXT" *tsr*)    ; not 8+3: a search of the root leaves it out, and says so
    (start cpu "DIR.COM")
    (run-program cpu)
    (say 0 "files " (udec (used-files)) " closes " (udec *closes*))
    (broken-arena)))
