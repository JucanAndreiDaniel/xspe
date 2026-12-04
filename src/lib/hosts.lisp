;;;; hosts.lisp - the host interfaces of file loading: host files, arguments.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine's loader reads the user's disc images and executables, which
;;;; live on the host, not in the guest's file system: these are host paths,
;;;; given as LEN guest bytes at EA (a loader stages every string it handles
;;;; in guest memory). Files are read straight into guest memory. Handles are
;;;; host numbers >= 0; a negative result is one of the HOST-FILE- codes.
;;;;
;;;; The references below keep files in memory (tests register them with
;;;; REF-HOST-FILE-PUT); a resolute opens real files (unix: unix.c).

(in-package :lib)

(defconstant host-file-enoent -1)
(defconstant host-file-ebadf -4)
(defconstant host-file-eio -5)
(defconstant host-file-emfile -6)

;;; ---- the reference store -------------------------------------------------------

(defvar *ref-host-files* (make-hash-table :test 'equal)
  "Reference only: host path -> octet vector")
(defvar *ref-host-handles* (make-array 16 :initial-element nil))
(defvar *ref-host-args* nil "Reference only: the command line, a list of strings")

(defun ref-octets (seq)
  (let ((v (make-array (length seq) :element-type '(unsigned-byte 8))))
    (if (listp seq)
        (loop for b in seq for i from 0 do (setf (aref v i) b))
        (dotimes (i (length seq)) (setf (aref v i) (aref seq i))))
    v))

(defvar *ref-host-dir-cache* nil "Reference only: the last folder listed, (folder . entries)")

(defun ref-host-file-put (path octets)
  "Reference only (tests): the host file PATH holds OCTETS (a sequence)."
  (setq *ref-host-dir-cache* nil)
  (setf (gethash path *ref-host-files*) (ref-octets octets)))

(defun ref-host-file-slurp (path)
  "Reference only (tests): register the real host file PATH (a small one)."
  (with-open-file (s path :element-type '(unsigned-byte 8))
    (let ((bytes nil))
      (loop for b = (read-byte s nil nil) while b do (push b bytes))
      (ref-host-file-put path (nreverse bytes)))))

(defun ref-host-string (ea len)
  (let ((s (make-string len)))
    (dotimes (i len s) (setf (char s i) (code-char (mem-read 8 (+ ea i)))))))

(defun ref-host-file (h)
  (and (< h (length *ref-host-handles*)) (aref *ref-host-handles* h)))

;;; ---- files ---------------------------------------------------------------------

;; open the host file named by the LEN bytes at EA for reading -> a handle
(defhost host-file-open ((path u32) (len u32)) s32
  (let ((data (gethash (ref-host-string path len) *ref-host-files*))
        (h (position nil *ref-host-handles*)))
    (cond ((null data) host-file-enoent)
          ((null h) host-file-emfile)
          (t (setf (aref *ref-host-handles* h) data) h))))

;; -> the size of the open file H in bytes
(defhost host-file-size ((h u32)) s64
  (let ((data (ref-host-file h)))
    (if data (length data) host-file-ebadf)))

;; read N bytes at byte offset OFF of file H into guest memory at EA
;; -> the bytes read (fewer at the end of the file)
(defhost host-file-read ((h u32) (off u64) (ea u32) (n u32)) s64
  (let ((data (ref-host-file h)))
    (if (null data)
        host-file-ebadf
        (let ((k (max 0 (min n (- (length data) off)))))
          (dotimes (i k) (mem-write 8 (+ ea i) (aref data (+ off i))))
          k))))

(defhost host-file-close ((h u32)) s32
  (cond ((ref-host-file h) (setf (aref *ref-host-handles* h) nil) 0)
        (t host-file-ebadf)))

(defun ref-host-dir-entries (dir)
  "Reference only: the names directly in the host directory DIR that the
   registered files make, in byte order, each (name . directory-p); the
   last folder's list is kept, as a folder is listed entry by entry"
  (if (and *ref-host-dir-cache* (string= (car *ref-host-dir-cache*) dir))
      (cdr *ref-host-dir-cache*)
      (cdr (setq *ref-host-dir-cache* (cons dir (ref-host-dir-list dir))))))

(defun ref-host-dir-list (dir)
  (let ((pre (concatenate 'string dir "/")) (names nil))
    (maphash (lambda (k v)
               (declare (ignore v))
               (when (and (> (length k) (length pre)) (string= pre k :end2 (length pre)))
                 (let* ((rest (subseq k (length pre))) (slash (position #\/ rest))
                        (n (subseq rest 0 slash)) (old (assoc n names :test #'string=)))
                   (cond ((null old) (push (cons n (and slash t)) names))
                         (slash (setf (cdr old) t))))))
             *ref-host-files*)
    (sort names #'string< :key #'car)))

;; entry INDEX of the host directory named by the LEN bytes at PATH, by name
;; in byte order: its name (at most MAX bytes, no NUL) at guest NAME -> its
;; length, plus #x10000 for a directory; HOST-FILE-ENOENT past the last
;; (unix: as host-fs-dirent lists the platform's file system). Reference: the
;; directories that the registered files' paths make (REF-HOST-FILE-PUT); a
;; directory with no file in it is not there.
(defhost host-file-dirent ((path u32) (len u32) (index u32) (name u32) (max u32)) s32
  (let ((e (nth index (ref-host-dir-entries (ref-host-string path len)))))
    (if (null e)
        host-file-enoent
        (let ((k (min max (length (car e)))))
          (dotimes (i k) (mem-write 8 (+ name i) (char-code (char (car e) i))))
          (+ k (if (cdr e) #x10000 0))))))

;;; ---- console -----------------------------------------------------------------------

;; write the LEN guest bytes at EA to the console as text (a title, a path)
(defhost host-write-bytes ((ea u32) (len u32)) nil
  (dotimes (i len) (write-char (code-char (mem-read 8 (+ ea i)))))
  nil)

;;; ---- command line ------------------------------------------------------------------

;; copy command-line argument I (0 = the first after the program name) to
;; guest memory at EA, at most MAX bytes, no NUL -> its length, or -1
(defhost host-arg ((i u32) (ea u32) (max u32)) s32
  (let ((a (nth i *ref-host-args*)))
    (if (null a)
        -1
        (let ((n (min max (length a))))
          (dotimes (k n) (mem-write 8 (+ ea k) (char-code (char a k))))
          n))))

;;; ---- pads and the audio sink: every machine's (declared here once) -------------------

;; pad PORT: bit 32 set when connected, bits 0..15 its digital buttons, active
;; high, in the DualShock's order (the PS3's CELL_PAD digital1 byte, then
;; digital2: the PS1 and PS2 pads' switch halfword is the same order:
;; [PSXSPX] "Controllers - Standard Digital/Analog Controllers"). The unix
;; resolute: a pad script, the control mode, else SDL 3. Reference: port 0
;; connected, nothing pressed.
(defhost host-pad-state ((port u32)) u64
  (if (= port 0) (ash 1 32) 0))

;; the sticks of pad PORT: right x, right y, left x, left y, a byte each
;; from the top, 0..255 centred at #x80. Reference: centred.
(defhost host-pad-axes ((port u32)) u32
  #x80808080)

;; touch PANEL (0 the front, 1 the rear): bit 32 set while it is touched,
;; then where, x in bits 16..31 and y in bits 0..15, each 0..65535 across
;; the window from its top left. The unix resolute: a pad script's touch
;; commands, else SDL 3 (the mouse's left button touches the front, its
;; right button the rear). Reference: not touched.
(defhost host-pointer ((panel u32)) u64
  0)

(defvar *ref-audio-blocks* 0 "Reference only: port blocks the host received")
(defvar *ref-audio-periods* 0 "Reference only: periods the host played")
(defvar *ref-audio-sum* 0 "Reference only: the sum of the received samples' bit patterns, mod 2^32")

;; one port's share of the current period: 256 frames of CHANNELS
;; interleaved big-endian f32 samples at guest EA, to be scaled by LEVEL
;; (the bits of an f32) and mixed into the period's output (unix:
;; KIT_AUDIO_OUT, raw 48 kHz stereo s16le, else SDL 3)
(defhost host-audio-block ((port u32) (ea u32) (channels u32) (level u32)) nil
  (setq *ref-audio-blocks* (+ *ref-audio-blocks* 1))
  (dotimes (i (* 256 channels))
    (setq *ref-audio-sum* (ldb (byte 32 0) (+ *ref-audio-sum* (mem-read 32 (+ ea (* 4 i)))))))
  nil)

;; the period COUNTER ends: its mix is played (or dropped)
(defhost host-audio-period ((counter u64)) nil
  (setq *ref-audio-periods* (+ *ref-audio-periods* 1))
  nil)
