;;;; savefile.lisp - a save file written whole or not at all: beside it, its bytes counted, then renamed over it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine that keeps a game's save in the guest's file system (--saves)
;;;; must not open the file itself to write it: a kit stopped in between, or
;;;; a full disk, leaves it empty or short. FILE-WRITE-WHOLE writes PATH.new
;;;; and gives it the name when every byte is there; until then PATH holds
;;;; what it held. PATH.new lies in PATH's folder, as a rename needs it; one
;;;; that a stop left is written over by the next save and never read as the
;;;; save (but on the PS3, whose files are only given the name .new when they
;;;; are whole: tools/ctil/resolute/lv2/lv2.c, fs_recover). The bytes are not
;;;; forced to the disk before the rename: a power cut can still cost them.
;;;;
;;;; A save that is a symbolic link stays one: the file it names is the one
;;;; replaced (host_fs_replace). Two kits with one save share its PATH.new,
;;;; and the last to write wins, as before.
;;;;
;;;; Loaded after XSPE_LIB by the machines that use it (their files.cmake).

(in-package :lib)

(defhost host-fs-open ((path u32) (len u32) (flags u32)) s32 -1)
(defhost host-fs-close ((h u32)) s32 0)
(defhost host-fs-write ((h u32) (ea u32) (n u64)) s64 n)
(defhost host-fs-unlink ((path u32) (len u32)) s32 0)
(defhost host-fs-replace ((from u32) (flen u32) (to u32) (tlen u32)) s32 -1)

;; each of a machine's save files by its number, 0 to 3
(declaim (type (simple-array u8 (4)) *save-file-wait* *save-file-failed*) (type u8 *save-file-last*))
;; the calls left out after a failure; 1: the last write failed, and that was said
(defparameter *save-file-wait* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *save-file-failed* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *save-file-last* 0)        ; 1: the run ends, no later try comes (SAVE-FILES-LAST)

(defun file-write-whole (path len ea n)
  "the N guest bytes at EA as the guest file named by the LEN bytes at PATH -> 1; 0 when not every byte could be
   written, and the file is what it was"
  (declare (type u32 path len ea) (type u64 n))
  (let* ((top *stage-top*) (new (stage-alloc (+ len 4))) (nlen (+ len 4)) (r 0))
    (declare (type u32 new nlen) (type u8 r))
    (unless (= new 0)
      (guest-move new path len)
      (put-literal (+ new len) ".new")
      (let ((h (host-fs-open new nlen #o1101)))   ; write, create, truncate
        (when (>= h 0)
          (let ((done (host-fs-write h ea n)))
            (when (and (= (host-fs-close h) 0) (= done n) (= (host-fs-replace new nlen path len) 0)) (setq r 1)))
          (when (= r 0) (host-fs-unlink new nlen)))))
    (setq *stage-top* top)
    r))

(defun save-file-flush (k path len ea n)
  "the machine's save file K changed, at a vertical blank -> its new dirty flag: 0 written; 1 not, said the first time
   and tried again 60 calls later"
  (declare (type u8 k) (type u32 path len ea) (type u64 n))
  (cond ((and (> (aref *save-file-wait* k) 0) (= *save-file-last* 0))
         (setf (aref *save-file-wait* k) (- (aref *save-file-wait* k) 1))
         1)
        ((= (file-write-whole path len ea n) 1)
         (when (= (aref *save-file-failed* k) 1) (say 0 "save: " (text path len) " is written again"))
         (setf (aref *save-file-failed* k) 0 (aref *save-file-wait* k) 0)
         0)
        (t (cond ((= *save-file-last* 1)
                  (say 0 "save: cannot write " (text path len)
                       " at the end of the run: what changed since it was last written is lost"))
                 ((= (aref *save-file-failed* k) 0)
                  (say 0 "save: cannot write " (text path len) ": the file stays as it was; tried again later")))
           (setf (aref *save-file-failed* k) 1 (aref *save-file-wait* k) 60)
           1)))

(defmacro save-files-last (&body flush)
  "FLUSH, a machine's own, as the run ends: a save not yet written is tried once more, and its loss said"
  `(progn (setq *save-file-last* 1) ,@flush (setq *save-file-last* 0)))
