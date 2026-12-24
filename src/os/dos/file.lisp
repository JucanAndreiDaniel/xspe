;;;; file.lisp - file handles: the job file table in the PSP, the system file table and the calls on them
;;;; [MSDOS] v4.0/src/DOS/HANDLE.ASM, FILE.ASM, OPEN.ASM, IOCTL.ASM, INC/SF.INC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A handle is an index of the PSP's table (PSP:34h points to it, PSP:32h is its length), whose byte is a system
;;;; file or FFh. A system file is the console, NUL or a host file.

(in-package :os.dos)

(defconstant +files+ 32)
(defconstant +free+ 0)
(defconstant +con+ 1)
(defconstant +nul+ 2)
(defconstant +aux+ 3)
(defconstant +prn+ 4)
(defconstant +disk+ 5)

(declaim (type (simple-array u8 (32)) *sf-kind* *sf-mode* *sf-refs* *sf-written*)
         (type (simple-array u16 (32)) *sf-owner*)    ; the PSP whose FCB holds it, or 0
         (type (simple-array u32 (32)) *sf-host*))
(defparameter *sf-owner* (make-array 32 :element-type 'u16 :initial-element 0))
(defparameter *sf-kind* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *sf-mode* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *sf-refs* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *sf-written* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *sf-host* (make-array 32 :element-type 'u32 :initial-element 0))

(defun sf-reset ()
  (dotimes (i +files+) (setf (aref *sf-kind* i) +free+ (aref *sf-refs* i) 0 (aref *sf-owner* i) 0))
  ;; CON, AUX and PRN, held open: handles 0 to 2 are CON, 3 AUX, 4 PRN
  (setf (aref *sf-kind* 0) +con+ (aref *sf-mode* 0) 2 (aref *sf-refs* 0) 1
        (aref *sf-kind* 1) +aux+ (aref *sf-mode* 1) 2 (aref *sf-refs* 1) 1
        (aref *sf-kind* 2) +prn+ (aref *sf-mode* 2) 1 (aref *sf-refs* 2) 1)
  nil)

(defun dos-host-error (e)
  "a host-fs result below 0 (src/lib/savefile.lisp) as DOS's error"
  (declare (type s32 e))
  (case e
    (-1 +err-file-not-found+)
    (-2 +err-file-exists+)
    (-6 +err-too-many-open-files+)
    (-8 +err-path-not-found+)
    (t +err-access-denied+)))

(defun dos-asciz-length (a)
  "the bytes of the string at linear address A before its 0, at most 127"
  (declare (type u32 a))
  (dotimes (i 127 127)
    (when (= (dos-peek8 (+ a i)) 0) (return-from dos-asciz-length i))))

;; the device that the name at PATH is, its directory and extension aside, or +DISK+
(defun dos-device-of (path n)
  (declare (type u32 path n))
  (let ((start 0))
    (declare (type u32 start))
    (dotimes (i n)
      (let ((c (dos-peek8 (+ path i))))
        (when (or (= c #x5C) (= c #x2F) (= c #x3A)) (setq start (+ i 1)))))
    (let ((len 0) (key 0))
      (declare (type u32 len key))
      (loop
        (when (or (>= (+ start len) n) (= (dos-peek8 (+ path start len)) #x2E)) (return))
        (when (< len 3) (setq key (logior (ash key 8) (dos-upcase (dos-peek8 (+ path start len))))))
        (setq len (+ len 1)))
      (cond ((/= len 3) +disk+)
            ((= key #x434F4E) +con+)
            ((= key #x4E554C) +nul+)
            ((= key #x415558) +aux+)
            ((= key #x50524E) +prn+)
            (t +disk+)))))

(defun sf-free ()
  (dotimes (i +files+ -1)
    (when (= (aref *sf-kind* i) +free+) (return-from sf-free i))))

;; open the name at PATH -> a system file, or minus DOS's error
(defun sf-open (path mode flags)
  (declare (type u32 path flags) (type u8 mode))
  (let* ((n (dos-asciz-length path))
         (kind (dos-device-of path n))
         (s (sf-free))
         (h 0))
    (declare (type u32 n) (type u8 kind) (type s32 s h))
    (when (< s 0) (return-from sf-open (- +err-too-many-open-files+)))
    (when (= kind +disk+)
      (setq h (dos-fs-open path n flags))
      (when (< h 0) (return-from sf-open (- (dos-host-error h))))
      (setf (aref *sf-host* s) (wrap 32 h)))
    (setf (aref *sf-kind* s) kind (aref *sf-mode* s) mode (aref *sf-refs* s) 1 (aref *sf-written* s) 0 (aref *sf-owner* s) 0)
    s))

(defun sf-close (s)
  (declare (type u8 s))
  (when (> (aref *sf-refs* s) 0)
    (setf (aref *sf-refs* s) (- (aref *sf-refs* s) 1))
    (when (= (aref *sf-refs* s) 0)
      (when (= (aref *sf-kind* s) +disk+) (dos-fs-close (aref *sf-host* s)))
      (setf (aref *sf-kind* s) +free+)))
  nil)

;; the files that PSP's FCBs hold, closed as the program ends
(defun fcb-close-owned (psp)
  (declare (type u16 psp))
  (dotimes (s +files+)
    (when (and (/= (aref *sf-kind* s) +free+) (= (aref *sf-owner* s) psp))
      (sf-close s)))
  nil)

;;; ---- the job file table ---------------------------------------------------------------------

(defun jft-length () (dos-peek16 (dos-lin *dos-psp* #x32)))
(defun jft-at (h)
  (declare (type u16 h))
  (dos-lin (dos-peek16 (dos-lin *dos-psp* #x36)) (+ (dos-peek16 (dos-lin *dos-psp* #x34)) h)))

(defun handle-sf (h)
  "the system file of handle H, or -1"
  (declare (type u16 h))
  (if (>= h (jft-length))
      -1
      (let ((s (dos-peek8 (jft-at h))))
        (if (or (>= s +files+) (= (aref *sf-kind* s) +free+)) -1 s))))

(defun handle-free ()
  (dotimes (h (jft-length) -1)
    (when (= (dos-peek8 (jft-at h)) #xFF) (return-from handle-free h))))

(defun handles-close-all ()
  (dotimes (h (jft-length))
    (let ((s (handle-sf h)))
      (when (>= s 0)
        (sf-close s)
        (dos-poke8 (jft-at h) #xFF))))
  nil)

;;; ---- INT 21h --------------------------------------------------------------------------------

(defun open-handle (mode flags)
  (declare (type u8 mode) (type u32 flags))
  (let ((h (handle-free)))
    (declare (type s32 h))
    (when (< h 0) (return-from open-handle (dos-fail +err-too-many-open-files+)))
    (let ((s (sf-open (dos-lin (dos-reg +ds+) (dos-reg +dx+)) mode flags)))
      (declare (type s32 s))
      (when (< s 0) (return-from open-handle (dos-fail (- s))))
      (dos-poke8 (jft-at h) s)
      (dos-ok h))))

;; AL's low 3 bits: 0 read, 1 write, 2 both; the sharing bits mean nothing without SHARE
(defun dos-open ()
  (let ((mode (logand (dos-al) 7)))
    (if (> mode 2)
        (dos-fail +err-invalid-access+)
        (open-handle mode mode))))

;; CX's attributes: a volume label (08h) or a directory (10h) is not a file; the others are not recorded
(defun dos-create-as (flags)
  (declare (type u32 flags))
  (if (/= (logand (dos-reg +cx+) #x18) 0)
      (dos-fail +err-access-denied+)
      (open-handle 2 flags)))

(defun dos-create () (dos-create-as #o1102))     ; read and write, create, truncate
(defun dos-create-new () (dos-create-as #o302))  ; read and write, create, exclusive

(defun dos-close ()
  (let ((s (handle-sf (dos-reg +bx+))))
    (if (< s 0)
        (dos-fail +err-invalid-handle+)
        (progn (sf-close s)
               (dos-poke8 (jft-at (dos-reg +bx+)) #xFF)
               (dos-flag +cf+ 0)
               +dos-iret+))))

;; CX bytes at DS:DX, trimmed where they would leave the segment
(defun transfer-count ()
  (min (dos-reg +cx+) (- #x10000 (dos-reg +dx+))))

(defun dos-read ()
  (let ((s (handle-sf (dos-reg +bx+)))
        (n (transfer-count))
        (ea (dos-lin (dos-reg +ds+) (dos-reg +dx+))))
    (declare (type s32 s) (type u32 n ea))
    (when (< s 0) (return-from dos-read (dos-fail +err-invalid-handle+)))
    (when (= (aref *sf-mode* s) 1) (return-from dos-read (dos-fail +err-access-denied+)))
    (dos-flag +cf+ 0)
    (case (aref *sf-kind* s)
      (1 (con-read ea n))
      (2 (dos-ok 0))
      (5 (let ((r (dos-fs-read (aref *sf-host* s) ea n)))
           (declare (type s64 r))
           (if (< r 0) (dos-fail (dos-host-error r)) (dos-ok (wrap 32 r)))))
      (t (say 0 "dos: reading AUX or PRN is not served: no such device is described")
         (dos-fail +err-access-denied+)))))

(defun dos-write ()
  (let ((s (handle-sf (dos-reg +bx+)))
        (n (transfer-count))
        (ea (dos-lin (dos-reg +ds+) (dos-reg +dx+))))
    (declare (type s32 s) (type u32 n ea))
    (when (< s 0) (return-from dos-write (dos-fail +err-invalid-handle+)))
    (when (= (aref *sf-mode* s) 0) (return-from dos-write (dos-fail +err-access-denied+)))
    (dos-flag +cf+ 0)
    (case (aref *sf-kind* s)
      (1 (dotimes (i n) (dos-hw-putc (dos-peek8 (+ ea i))))
         (dos-ok n))
      (2 (dos-ok n))
      (5 (when (= n 0)
           (say 0 "dos: a write of 0 bytes, which sets the file's size, is not served: the hooks cut no file")
           (return-from dos-write (dos-fail +err-access-denied+)))
         (setf (aref *sf-written* s) 1)
         (let ((r (dos-fs-write (aref *sf-host* s) ea n)))
           (declare (type s64 r))
           (if (< r 0) (dos-fail (dos-host-error r)) (dos-ok (wrap 32 r)))))
      (t (say 0 "dos: writing AUX or PRN is not served: no such device is described")
         (dos-fail +err-access-denied+)))))

(defun dos-seek ()
  (let ((s (handle-sf (dos-reg +bx+)))
        (off (logior (ash (dos-reg +cx+) 16) (dos-reg +dx+))))
    (declare (type s32 s) (type u32 off))
    (when (< s 0) (return-from dos-seek (dos-fail +err-invalid-handle+)))
    (when (> (dos-al) 2) (return-from dos-seek (dos-fail +err-invalid-function+)))
    (let ((r 0))
      (declare (type s64 r))
      (when (= (aref *sf-kind* s) +disk+)
        (setq r (dos-fs-seek (aref *sf-host* s) (if (logbitp 31 off) (- off #x100000000) off) (dos-al)))
        (when (< r 0) (return-from dos-seek (dos-fail +err-invalid-function+))))
      (dos-flag +cf+ 0)
      (dos-set-reg +dx+ (ash (wrap 32 r) -16))
      (dos-ok (wrap 32 r)))))

(defun dos-commit ()
  (if (< (handle-sf (dos-reg +bx+)) 0)
      (dos-fail +err-invalid-handle+)
      (progn (dos-flag +cf+ 0) +dos-iret+)))

(defun dos-dup ()
  (let ((s (handle-sf (dos-reg +bx+)))
        (h (handle-free)))
    (declare (type s32 s h))
    (cond ((< s 0) (dos-fail +err-invalid-handle+))
          ((< h 0) (dos-fail +err-too-many-open-files+))
          (t (setf (aref *sf-refs* s) (+ (aref *sf-refs* s) 1))
             (dos-poke8 (jft-at h) s)
             (dos-flag +cf+ 0)
             (dos-ok h)))))

(defun dos-dup2 ()
  (let ((s (handle-sf (dos-reg +bx+)))
        (to (dos-reg +cx+)))
    (declare (type s32 s) (type u16 to))
    (when (or (< s 0) (>= to (jft-length))) (return-from dos-dup2 (dos-fail +err-invalid-handle+)))
    (unless (= to (dos-reg +bx+))
      (let ((old (handle-sf to)))
        (declare (type s32 old))
        (when (>= old 0) (sf-close old)))
      (setf (aref *sf-refs* s) (+ (aref *sf-refs* s) 1))
      (dos-poke8 (jft-at to) s))
    (dos-flag +cf+ 0)
    +dos-iret+))

;; AL=00h alone: a handle's device word. The high bytes of the devices' are (unverified).
(defun dos-ioctl ()
  (let ((s (handle-sf (dos-reg +bx+))))
    (declare (type s32 s))
    (cond ((/= (dos-al) 0)
           (say 0 "dos: INT 21h AX=44" (hex (dos-al) 2) "h (IOCtl) is not served")
           (dos-fail +err-invalid-function+))
          ((< s 0) (dos-fail +err-invalid-handle+))
          (t (let ((w (case (aref *sf-kind* s)
                        (1 #x80D3)
                        (2 #x8084)
                        (5 (logior 2 (if (= (aref *sf-written* s) 0) #x40 0))) ; drive C:, not written
                        (t #x80C0))))
               (declare (type u16 w))
               (dos-flag +cf+ 0)
               (dos-set-reg +dx+ w)
               (dos-ok w))))))

;;; ---- names ----------------------------------------------------------------------------------

(defun fs-result (r)
  (declare (type s32 r))
  (if (< r 0)
      (dos-fail (dos-host-error r))
      (progn (dos-flag +cf+ 0) +dos-iret+)))

(defun dos-unlink ()
  (let ((p (dos-lin (dos-reg +ds+) (dos-reg +dx+))))
    (fs-result (dos-fs-unlink p (dos-asciz-length p)))))

(defun dos-mkdir ()
  (let ((p (dos-lin (dos-reg +ds+) (dos-reg +dx+))))
    (fs-result (dos-fs-mkdir p (dos-asciz-length p)))))

(defun dos-rename ()
  (let ((p (dos-lin (dos-reg +ds+) (dos-reg +dx+)))
        (q (dos-lin (dos-reg +es+) (dos-reg +di+))))
    (fs-result (dos-fs-rename p (dos-asciz-length p) q (dos-asciz-length q)))))

;; one drive, C:, and its root: what every other call's names are under
(defun dos-get-drive () (dos-set-al 2) +dos-iret+)

;; AL: how many drives there are, A: to C:. A drive that is not there is not selected
(defun dos-set-drive () (dos-set-al 3) +dos-iret+)

(defun dos-get-dir ()
  (if (and (/= (dos-dl) 0) (/= (dos-dl) 3))
      (dos-fail 15)                     ; invalid drive
      (progn (dos-poke8 (dos-lin (dos-reg +ds+) (dos-reg +si+)) 0)
             (dos-flag +cf+ 0)
             (dos-ok #x0100))))

;; nothing is buffered
(defun dos-disk-reset () +dos-iret+)
