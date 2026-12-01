;;;; hosts.lisp - the host interfaces the HLE firmware needs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every resolute implements these. The bodies are the CL references (what
;;;; ECL and ctil --eval run in tests); they are deterministic on purpose:
;;;; a simulated clock and an in-memory file system. A parameter of type
;;;; STRING is only ever passed a string literal (a C string constant).
;;;;
;;;; Guest pointers are guest effective addresses; the host reads or writes
;;;; guest memory itself (a resolute maps it directly).

;;; ---- log ---------------------------------------------------------------------

(in-package :sys.ps3.lv2)

(defconstant hle-log-unknown-nid 0)     ; MODULE has no function with NID ID
(defconstant hle-log-todo 1)            ; MODULE::NAME (NID ID) has no body yet
(defconstant hle-log-unknown-syscall 2) ; no syscall number ID
(defconstant hle-log-todo-syscall 3)    ; syscall ID (NAME) has no body yet

(defhost host-hle-log ((what u32) (module string) (name string) (id u32)) nil
  (case what
    (0 (format t "hle: unknown NID ~A 0x~8,'0X~%" module id))
    (1 (format t "hle: TODO ~A::~A (0x~8,'0X)~%" module name id))
    (2 (format t "lv2: unknown syscall ~D~%" id))
    (t (format t "lv2: TODO syscall ~D ~A~%" id name)))
  nil)

;;; ---- console, time, process ----------------------------------------------------

;; write LEN bytes at guest EA to TTY channel CH (0..15); -> bytes written
(defhost host-tty-write ((ch u32) (ea u32) (len u32)) u32
  (dotimes (i len) (write-char (code-char (mem-read 8 (+ ea i)))))
  len)

;; clock 0: monotonic microseconds since start; 1: microseconds since the
;; Unix epoch. Reference: a simulated clock advancing 1 ms per query.
(defvar *ref-clock-usec* 0)
(defhost host-time-usec ((clock u32)) u64
  (setq *ref-clock-usec* (+ *ref-clock-usec* 1000))
  (if (= clock 0) *ref-clock-usec* (+ 1700000000000000 *ref-clock-usec*)))

;; the guest process ended with STATUS; the platform stops the emulator
(defhost host-process-exit ((status s32)) nil
  (format t "process exit ~D~%" status)
  nil)

;; pads: host-pad-state and host-pad-axes are the platform's, declared once
;; for every machine (src/lib/hosts.lisp)

;;; ---- files -------------------------------------------------------------------
;;;; The guest path passed to the host has been checked by sys_fs (fs.lisp):
;;;; absolute, below a known mount point (/dev_hdd0, /app_home, ...), no ".."
;;;; component. The host maps it below its sandbox root directory (the unix
;;;; resolute: <root>/dev_hdd0/...). Handles are host numbers >= 0; a
;;;; negative result is one of the HOST-FS- codes below.

(defconstant host-fs-enoent -1)
(defconstant host-fs-eexist -2)
(defconstant host-fs-eisdir -3)   ; also host-fs-stat's answer for a directory
(defconstant host-fs-ebadf -4)
(defconstant host-fs-eio -5)
(defconstant host-fs-emfile -6)
(defconstant host-fs-einval -7)
(defconstant host-fs-enotdir -8)

;; the reference file system: guest path -> octet vector; a set of dirs
(defvar *ref-fs-files* (make-hash-table :test 'equal))
(defvar *ref-fs-dirs* (make-hash-table :test 'equal))
(defvar *ref-fs-handles* (make-array 32 :initial-element nil)) ; #(path pos flags)

(defun ref-fs-reset ()
  (clrhash *ref-fs-files*)
  (clrhash *ref-fs-dirs*)
  (dolist (d '("/dev_hdd0" "/dev_hdd1" "/dev_bdvd" "/app_home" "/dev_usb000"))
    (setf (gethash d *ref-fs-dirs*) t))
  (dotimes (i 32) (setf (aref *ref-fs-handles* i) nil)))
(ref-fs-reset)

(defun ref-guest-string (ea len)
  (with-output-to-string (s)
    (dotimes (i len) (write-char (code-char (mem-read 8 (+ ea i))) s))))

(defun ref-fs-parent (path)
  (subseq path 0 (or (position #\/ path :from-end t) 0)))

(defun ref-fs-put (path string)
  "Reference only (tests): create the file PATH holding STRING's characters."
  (let ((v (make-array (length string) :element-type '(unsigned-byte 8))))
    (dotimes (i (length string)) (setf (aref v i) (char-code (char string i))))
    (setf (gethash path *ref-fs-files*) v)))

(defun ref-fs-get (path)
  "Reference only (tests): the contents of PATH as a string, or NIL."
  (let ((v (gethash path *ref-fs-files*)))
    (and v (map 'string #'code-char v))))

(defun ref-fs-handle (h)
  (and (< h 32) (aref *ref-fs-handles* h)))

(defhost host-fs-open ((path u32) (len u32) (flags u32)) s32
  (let* ((p (ref-guest-string path len))
         (data (gethash p *ref-fs-files*))
         (creat (logtest flags #o100)) (excl (logtest flags #o200))
         (trunc (logtest flags #o1000)))
    (cond
      ((gethash p *ref-fs-dirs*) host-fs-eisdir)
      ((and data creat excl) host-fs-eexist)
      ((and (null data) (not creat)) host-fs-enoent)
      ((and (null data) (not (gethash (ref-fs-parent p) *ref-fs-dirs*))) host-fs-enoent)
      (t
       (let ((h (position nil *ref-fs-handles*)))
         (cond
           ((null h) host-fs-emfile)
           (t
            (when (or (null data) trunc)
              (setf (gethash p *ref-fs-files*) (make-array 0 :element-type '(unsigned-byte 8))))
            (setf (aref *ref-fs-handles* h) (vector p 0 flags))
            h)))))))

(defhost host-fs-close ((h u32)) s32
  (cond ((ref-fs-handle h) (setf (aref *ref-fs-handles* h) nil) 0)
        (t host-fs-ebadf)))

(defhost host-fs-read ((h u32) (ea u32) (n u64)) s64
  (let ((e (ref-fs-handle h)))
    (if (null e)
        host-fs-ebadf
        (let* ((data (gethash (aref e 0) *ref-fs-files*))
               (pos (aref e 1))
               (k (max 0 (min n (- (length data) pos)))))
          (dotimes (i k) (mem-write 8 (+ ea i) (aref data (+ pos i))))
          (setf (aref e 1) (+ pos k))
          k))))

(defhost host-fs-write ((h u32) (ea u32) (n u64)) s64
  (let ((e (ref-fs-handle h)))
    (if (null e)
        host-fs-ebadf
        (let* ((data (gethash (aref e 0) *ref-fs-files*))
               (pos (if (logtest (aref e 2) #o2000) (length data) (aref e 1)))
               (end (+ pos n)))
          (when (> end (length data))
            (let ((v (make-array end :element-type '(unsigned-byte 8) :initial-element 0)))
              (replace v data)
              (setq data v)
              (setf (gethash (aref e 0) *ref-fs-files*) v)))
          (dotimes (i n) (setf (aref data (+ pos i)) (mem-read 8 (+ ea i))))
          (setf (aref e 1) end)
          n))))

;; WHENCE 0 set, 1 current, 2 end; -> the new position
(defhost host-fs-seek ((h u32) (off s64) (whence u32)) s64
  (let ((e (ref-fs-handle h)))
    (if (null e)
        host-fs-ebadf
        (let ((p (+ off (case whence
                          (0 0)
                          (1 (aref e 1))
                          (t (length (gethash (aref e 0) *ref-fs-files*)))))))
          (cond ((< p 0) host-fs-einval)
                (t (setf (aref e 1) p) p))))))

(defhost host-fs-size ((h u32)) s64
  (let ((e (ref-fs-handle h)))
    (if e (length (gethash (aref e 0) *ref-fs-files*)) host-fs-ebadf)))

;; -> the size of a regular file, HOST-FS-EISDIR for a directory, or an error
(defhost host-fs-stat ((path u32) (len u32)) s64
  (let* ((p (ref-guest-string path len))
         (data (gethash p *ref-fs-files*)))
    (cond (data (length data))
          ((gethash p *ref-fs-dirs*) host-fs-eisdir)
          (t host-fs-enoent))))

(defhost host-fs-mkdir ((path u32) (len u32)) s32
  (let ((p (ref-guest-string path len)))
    (cond ((or (gethash p *ref-fs-files*) (gethash p *ref-fs-dirs*)) host-fs-eexist)
          ((not (gethash (ref-fs-parent p) *ref-fs-dirs*)) host-fs-enoent)
          (t (setf (gethash p *ref-fs-dirs*) t) 0))))
