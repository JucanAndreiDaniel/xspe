;;;; fs.lisp - cellFs (the sys_fs library): files through the host, sandboxed.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The guest sees the PS3's mount points. A path's "." and ".." components
;;;; are resolved first, as LV2 does (FS-WITH-PATH: a ".." above the root is
;;;; refused), into a scratch copy that the checks and the host then see. It
;;;; is accepted only when it is absolute, at most 1023 bytes and under one
;;;; of the mounts below; one on no mount is refused and said (FS-REFUSAL).
;;;; The host (hosts.lisp host-fs-*) maps it below its sandbox root.
;;;; Descriptors are 3.. (as LV2 numbers them), each standing for a host
;;;; handle.

(in-package :sys.ps3.lv2)

(defconstant cell_fs_o_rdonly 0)
(defconstant cell_fs_o_wronly 1)
(defconstant cell_fs_o_rdwr 2)
(defconstant cell_fs_o_accmode 3)
(defconstant cell_fs_o_creat #o100)
(defconstant cell_fs_o_excl #o200)
(defconstant cell_fs_o_trunc #o1000)
(defconstant cell_fs_o_append #o2000)
(defconstant cell_fs_o_mself #o10000)

(defconstant cell_fs_seek_set 0)
(defconstant cell_fs_seek_cur 1)
(defconstant cell_fs_seek_end 2)

(defconstant cell_fs_s_ifdir #o040000)
(defconstant cell_fs_s_ifreg #o100000)

(defconstant cell_fs_max_fs_path_length 1024)
(defconstant ascii-slash 47)
(defconstant ascii-dot 46)

(define-guest-struct cell-fs-stat (:pack 4)
  (mode s32) (uid s32) (gid s32) (atime s64) (mtime s64) (ctime s64) (size u64) (blksize u64))

;;; ---- descriptors -----------------------------------------------------------------

(defconstant fs-fd-base 3)
(defconstant fs-fd-max 64)

(declaim (type (simple-array (signed-byte 32) (64)) *fs-fd-host*)
         (type (simple-array (unsigned-byte 8) (64)) *fs-fd-disc*)
         (type (simple-array (unsigned-byte 32) (64)) *fs-fd-lba* *fs-fd-flags*)
         (type (simple-array (unsigned-byte 64) (64)) *fs-fd-size* *fs-fd-pos*))
(defparameter *fs-fd-host* (make-array 64 :element-type '(signed-byte 32) :initial-element -1))
;; the flags a descriptor was opened with (CELL_FS_O_...)
(defparameter *fs-fd-flags* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
;; a descriptor of a file on the disc (*FS-FD-DISC* 1): its first sector,
;; size and position; *FS-FD-HOST* then holds FS-DISC-HANDLE
(defparameter *fs-fd-disc* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *fs-fd-lba* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *fs-fd-size* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *fs-fd-pos* (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0))
(defconstant fs-disc-handle #x7FFFFFFF)

(defun fs-reset ()
  (setq *fs-path-norm* 0)
  (dotimes (i fs-fd-max)
    (setf (aref *fs-fd-host* i) -1 (aref *fs-fd-disc* i) 0)))

;;; ---- paths -----------------------------------------------------------------------

;; T when the LEN-byte path at EA is the mount M or lies below it
(defmacro fs-under-mount (ea len m)
  (let ((n (length m)))
    `(and (>= ,len ,n) (guest-bytes= ,ea ,m)
          (or (= ,len ,n) (= (mem-read 8 (+ ,ea ,n)) ascii-slash)))))

;; the mounts, in the order a refusal names them
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *fs-mounts* '("/dev_hdd0" "/dev_hdd1" "/dev_bdvd" "/app_home" "/dev_usb000")))

;; T when the LEN-byte path at EA is a mount or lies below one
(defmacro fs-under-a-mount (ea len)
  `(or ,@(mapcar (lambda (m) `(fs-under-mount ,ea ,len ,m)) *fs-mounts*)))

;; two scratch paths in the HLE's memory, for a call's one or two paths (rename)
(declaim (type (unsigned-byte 32) *fs-path-norm*))
(defparameter *fs-path-norm* 0)

(defun fs-path-scratch (slot)
  (declare (type (unsigned-byte 1) slot))
  (when (= *fs-path-norm* 0)
    (setq *fs-path-norm* (hle-alloc (* 2 cell_fs_max_fs_path_length) 16)))
  (+ *fs-path-norm* (* slot cell_fs_max_fs_path_length)))

(defun fs-normal-path (ea len slot)
  "the LEN-byte guest path at EA with its \".\" and \"..\" components resolved (an empty one
   dropped too), written to scratch path SLOT -> its length; #xFFFFFFFF when a \"..\" would
   climb above the root. A relative path is copied as it is (FS-PATH-ERROR refuses it)"
  (declare (type (unsigned-byte 32) ea len) (type (unsigned-byte 1) slot))
  (let ((out (fs-path-scratch slot)) (n 0) (i 0))
    (declare (type (unsigned-byte 32) out n i))
    (when (or (= len 0) (/= (mem-read 8 ea) ascii-slash))
      (lib:guest-move out ea len)
      (mem-write 8 (+ out len) 0)
      (return-from fs-normal-path len))
    (loop while (< i len) do
      (if (= (mem-read 8 (+ ea i)) ascii-slash)
          (setq i (+ i 1))
          (let ((j i))
            (declare (type (unsigned-byte 32) j))
            (loop while (and (< j len) (/= (mem-read 8 (+ ea j)) ascii-slash)) do (setq j (+ j 1)))
            (cond ((and (= (- j i) 1) (= (mem-read 8 (+ ea i)) ascii-dot)) nil)
                  ((and (= (- j i) 2) (= (mem-read 8 (+ ea i)) ascii-dot) (= (mem-read 8 (+ ea i 1)) ascii-dot))
                   (when (= n 0) (return-from fs-normal-path #xFFFFFFFF))
                   ;; back to the last component's slash
                   (setq n (- n 1))
                   (loop while (/= (mem-read 8 (+ out n)) ascii-slash) do (setq n (- n 1))))
                  (t (mem-write 8 (+ out n) ascii-slash)
                     (lib:guest-move (+ out n 1) (+ ea i) (- j i))
                     (setq n (+ n 1 (- j i)))))
            (setq i j))))
    (when (= n 0)                       ; the root itself
      (mem-write 8 out ascii-slash)
      (setq n 1))
    (mem-write 8 (+ out n) 0)
    n))

;; BODY with P the guest path PATH resolved (FS-NORMAL-PATH) into scratch SLOT, LEN its length
;; and ERR what FS-PATH-ERROR says of it: CELL_ENOENT for a ".." above the root, and a path of
;; the limit's length checked as it is
(defmacro fs-with-path ((p len err) path slot &body body)
  (let ((n0 (gensym "N0")) (n1 (gensym "N1")))
    `(let* ((,n0 (guest-strnlen ,path cell_fs_max_fs_path_length))
            (,n1 (if (>= ,n0 cell_fs_max_fs_path_length) ,n0 (fs-normal-path ,path ,n0 ,slot)))
            (,p (if (>= ,n0 cell_fs_max_fs_path_length) ,path (fs-path-scratch ,slot)))
            (,len (if (= ,n1 #xFFFFFFFF) 0 ,n1))
            (,err (if (= ,n1 #xFFFFFFFF) cell_enoent (fs-path-error ,p ,len))))
       (declare (ignorable ,len))
       ,@body)))

(defun fs-path-error (ea len)
  "CELL_OK when the LEN-byte guest path at EA may be passed to the host"
  (declare (type (unsigned-byte 32) ea len))
  (cond ((= len 0) cell_enoent)
        ((>= len cell_fs_max_fs_path_length) cell_enametoolong)
        ((/= (mem-read 8 ea) ascii-slash) cell_enoent)
        ((not (fs-under-a-mount ea len)) cell_enotmounted)
        (t
         ;; no ".." component: the sandbox must not be left
         (let ((bad 0))
           (declare (type (unsigned-byte 1) bad))
           (dotimes (i len)
             (when (and (= (mem-read 8 (+ ea i)) ascii-slash)
                        (<= (+ i 3) len)
                        (= (mem-read 8 (+ ea i 1)) ascii-dot)
                        (= (mem-read 8 (+ ea i 2)) ascii-dot)
                        (or (= (+ i 3) len) (= (mem-read 8 (+ ea i 3)) ascii-slash)))
               (setq bad 1)))
           (if (= bad 1) cell_enoent cell_ok)))))

;; "fs: PATH is on no mount (the mounts: /dev_hdd0, ...): CELL_ENOTMOUNTED"
(defmacro fs-say-not-mounted (ea len)
  (let ((mounts (first *fs-mounts*)))
    (dolist (m (rest *fs-mounts*)) (setq mounts (concatenate 'string mounts ", " m)))
    `(lib:say 0 "fs: " (text ,ea ,len)
              ,(concatenate 'string " is on no mount (the mounts: " mounts "): CELL_ENOTMOUNTED"))))

(defun fs-refusal (err ea len)
  "ERR, what FS-WITH-PATH said of the LEN-byte path at EA, for the call to answer. A path on
   no mount is said with the mounts there are: a device this file system lacks (the
   firmware's flash, a second USB disk) shows in the log, where the guest only sees a file
   that is not there"
  (declare (type (unsigned-byte 32) err ea len))
  (when (= err cell_enotmounted) (fs-say-not-mounted ea len))
  err)

;;; ---- the disc ---------------------------------------------------------------------
;;; /dev_bdvd is the disc image the game booted from. The loader, which reads
;;; the image (src/sys/ps3/loader/disc.lisp), redefines these three; without a disc
;;; image (an ELF or SELF booted from a host directory) they answer
;;; DISC-NONE and /dev_bdvd goes to the host like the other mounts.

;; redefined in another file: calls from this one must go through the
;; symbol (a compiler may call a function of the same file directly)
(declaim (notinline disc-lookup disc-read))

(defconstant disc-none -2)            ; no disc image: use the host
(defconstant disc-not-found -1)

(declaim (type (unsigned-byte 32) *disc-lba*) (type (unsigned-byte 64) *disc-size*)
         (type (unsigned-byte 1) *disc-dir*))
(defparameter *disc-lba* 0)           ; what DISC-LOOKUP found
(defparameter *disc-size* 0)
(defparameter *disc-dir* 0)

(defun disc-lookup (path len)
  "find the LEN-byte PATH (relative to the disc's root, '/'-separated) ->
   0 with *DISC-LBA*, *DISC-SIZE*, *DISC-DIR*; DISC-NOT-FOUND; DISC-NONE"
  (declare (type (unsigned-byte 32) path len) (ignore path len))
  disc-none)

(defun disc-read (lba off n ea)
  "read N bytes at byte OFF of the file starting at sector LBA to EA -> the
   bytes read, or negative"
  (declare (type (unsigned-byte 32) lba ea) (type (unsigned-byte 64) off n) (ignore lba off n ea))
  -1)

(defconstant fs-bdvd-len 9)           ; "/dev_bdvd"

(defun fs-disc-path (ea len)
  "for a path below /dev_bdvd while a disc image is mounted: 0 with the
   file in *DISC-...*, or DISC-NOT-FOUND; DISC-NONE otherwise"
  (declare (type (unsigned-byte 32) ea len))
  (if (fs-under-mount ea len "/dev_bdvd")
      (if (<= len (+ fs-bdvd-len 1))
          (disc-lookup ea 0)                                  ; the root
          (disc-lookup (+ ea fs-bdvd-len 1) (- len fs-bdvd-len 1)))
      disc-none))

;; the descriptors of the HLE's own files: the disc's (1), the flash codecs of codec.lisp, whose
;; *FS-FD-LBA* is the codec, and the font stand-ins of flash.lisp, whose *FS-FD-LBA* is the stand-in
(defconstant fs-fd-flash 2)
(defconstant fs-fd-font 3)

(defun fs-disc-fd-p (fd)
  "T for a descriptor of the disc, of a flash codec or of a font stand-in: read-only, its
   position and size kept here"
  (declare (type (unsigned-byte 32) fd))
  (and (>= (fs-host fd) 0) (/= (aref *fs-fd-disc* (- fd fs-fd-base)) 0)))

(defun fs-host (fd)
  "the host handle of descriptor FD, or -1"
  (declare (type (unsigned-byte 32) fd))
  (if (and (>= fd fs-fd-base) (< (- fd fs-fd-base) fs-fd-max))
      (aref *fs-fd-host* (- fd fs-fd-base))
      -1))

(defun fs-host-error (e)
  "the CELL error for a negative host result"
  (declare (type (signed-byte 64) e))
  (case e
    (-1 cell_enoent)
    (-2 cell_eexist)
    (-3 cell_eisdir)
    (-4 cell_ebadf)
    (-6 cell_emfile)
    (-7 cell_einval)
    (-8 cell_enotdir)
    (t cell_eio)))

(defun fs-open-own (kind which size flags fd)
  "open one of the HLE's own files, read-only: a descriptor of KIND (FS-FD-FLASH, FS-FD-FONT)
   for file WHICH of SIZE bytes, stored at FD -> the call's answer"
  (declare (type (unsigned-byte 8) kind) (type (unsigned-byte 32) which flags fd) (type (unsigned-byte 64) size))
  (let ((slot fs-fd-max))
    (dotimes (i fs-fd-max)
      (when (and (= slot fs-fd-max) (< (aref *fs-fd-host* i) 0)) (setq slot i)))
    (cond ((= slot fs-fd-max) cell_emfile)
          ((/= (logand flags cell_fs_o_accmode) cell_fs_o_rdonly) cell_erofs)
          (t (setf (aref *fs-fd-host* slot) fs-disc-handle (aref *fs-fd-disc* slot) kind
                   (aref *fs-fd-flags* slot) flags
                   (aref *fs-fd-lba* slot) which (aref *fs-fd-size* slot) size (aref *fs-fd-pos* slot) 0)
             (mem-write 32 fd (+ fs-fd-base slot))
             cell_ok))))

;;; ---- the LV2 syscalls -------------------------------------------------------------
;;;; libfs's cellFs functions are thin wrappers around them (below), and the
;;;; SDK's libc (fopen, fwrite, ...) calls them directly.

(deflv2 801 "sys_fs_open" ((path u32) (flags s32) (fd u32) (mode s32) (arg u32) (size u64))
  ;; TODO: MODE (permissions of a new file), ARG/SIZE (SDATA and MSELF options)
  (when (or (= fd 0) (= path 0)) (return-from hle cell_efault))
  (fs-with-path (path len err) path 0
    ;; a file of the firmware's flash that is ours, read-only: a codec's image (codec.lisp), a
    ;; font's open stand-in (flash.lisp)
    (let ((codec (codec-flash-path path len)) (font (flash-font path len)))
      (cond ((/= codec 0)
             (return-from hle (fs-open-own fs-fd-flash codec codec-image-size (wrap 32 flags) fd)))
            ((/= font 0)
             (let ((size (flash-font-size (- font 1))))
               (return-from hle (if (< size 0)
                                    (flash-font-missing path len)
                                    (fs-open-own fs-fd-font (- font 1) size (wrap 32 flags) fd)))))))
    (when (/= err cell_ok) (return-from hle (fs-refusal err path len)))
    (let ((slot fs-fd-max))
      (dotimes (i fs-fd-max)
        (when (and (= slot fs-fd-max) (< (aref *fs-fd-host* i) 0)) (setq slot i)))
      (when (= slot fs-fd-max) (return-from hle cell_emfile))
      (let ((d (fs-disc-path path len)))
        (cond ((= d disc-not-found) (return-from hle cell_enoent))
              ((= d 0)
               (cond ((/= (logand flags cell_fs_o_accmode) cell_fs_o_rdonly) (return-from hle cell_erofs))
                     ((= *disc-dir* 1) (return-from hle cell_eisdir)))
               (setf (aref *fs-fd-host* slot) fs-disc-handle (aref *fs-fd-disc* slot) 1
                     (aref *fs-fd-flags* slot) (wrap 32 flags)
                     (aref *fs-fd-lba* slot) *disc-lba* (aref *fs-fd-size* slot) *disc-size*
                     (aref *fs-fd-pos* slot) 0)
               (mem-write 32 fd (+ fs-fd-base slot))
               (return-from hle cell_ok))))
      (let ((h (host-fs-open path len (wrap 32 flags))))
        (when (< h 0) (return-from hle (fs-host-error h)))
        (setf (aref *fs-fd-host* slot) h (aref *fs-fd-flags* slot) (wrap 32 flags))
        (mem-write 32 fd (+ fs-fd-base slot))
        cell_ok))))

(deflv2 804 "sys_fs_close" ((fd u32))
  (let ((h (fs-host fd)))
    (if (< h 0)
        cell_ebadf
        (progn (unless (fs-disc-fd-p fd) (host-fs-close h))
               (setf (aref *fs-fd-host* (- fd fs-fd-base)) -1 (aref *fs-fd-disc* (- fd fs-fd-base)) 0)
               cell_ok))))

(deflv2 802 "sys_fs_read" ((fd u32) (buf u32) (nbytes u64) (nread u32))
  (let ((h (fs-host fd)))
    (cond ((< h 0) cell_ebadf)
          ((and (= buf 0) (/= nbytes 0)) cell_efault)
          ((fs-disc-fd-p fd)
           (let* ((i (- fd fs-fd-base)) (pos (aref *fs-fd-pos* i))
                  (n (cond ((>= pos (aref *fs-fd-size* i)) 0)
                           ((= (aref *fs-fd-disc* i) fs-fd-flash)
                            (let ((k (min nbytes (- (aref *fs-fd-size* i) pos))))
                              (dotimes (j k) (mem-write 8 (+ buf j) (codec-image-byte (aref *fs-fd-lba* i) (+ pos j))))
                              k))
                           ((= (aref *fs-fd-disc* i) fs-fd-font)
                            (flash-font-read (aref *fs-fd-lba* i) pos (min nbytes (- (aref *fs-fd-size* i) pos)) buf))
                           (t (disc-read (aref *fs-fd-lba* i) pos
                                         (min nbytes (- (aref *fs-fd-size* i) pos)) buf)))))
             (cond ((< n 0) cell_eio)
                   (t (setf (aref *fs-fd-pos* i) (+ pos n))
                      (when (/= nread 0) (mem-write 64 nread n))
                      cell_ok))))
          (t (let ((n (host-fs-read h buf (min nbytes #xFFFFFFFF))))
               (cond ((< n 0) (fs-host-error n))
                     (t (when (/= nread 0) (mem-write 64 nread n)) cell_ok)))))))

(deflv2 803 "sys_fs_write" ((fd u32) (buf u32) (nbytes u64) (nwrite u32))
  (let ((h (fs-host fd)))
    (cond ((< h 0) cell_ebadf)
          ((fs-disc-fd-p fd) cell_ebadf)              ; opened read-only
          ((and (= buf 0) (/= nbytes 0)) cell_efault)
          (t (let ((n (host-fs-write h buf (min nbytes #xFFFFFFFF))))
               (cond ((< n 0) (fs-host-error n))
                     (t (when (/= nwrite 0) (mem-write 64 nwrite n)) cell_ok)))))))

(deflv2 818 "sys_fs_lseek" ((fd u32) (offset s64) (whence u32) (pos u32))
  (let ((h (fs-host fd)))
    (cond ((< h 0) cell_ebadf)
          ((> whence cell_fs_seek_end) cell_einval)
          ((= pos 0) cell_efault)
          ((fs-disc-fd-p fd)
           (let* ((i (- fd fs-fd-base))
                  (p (+ offset (case whence
                                 (0 0)
                                 (1 (aref *fs-fd-pos* i))
                                 (t (aref *fs-fd-size* i))))))
             (cond ((< p 0) cell_einval)
                   (t (setf (aref *fs-fd-pos* i) p) (mem-write 64 pos p) cell_ok))))
          (t (let ((p (host-fs-seek h offset whence)))
               (cond ((< p 0) (fs-host-error p))
                     (t (mem-write 64 pos p) cell_ok)))))))

(defun fs-write-stat (sb mode size)
  (declare (type (unsigned-byte 32) sb mode) (type (unsigned-byte 64) size))
  (guest-fill sb (guest-sizeof cell-fs-stat) 0)
  ;; TODO: owner and times from the host
  (guest-set cell-fs-stat mode sb mode)
  (guest-set cell-fs-stat size sb size)
  (guest-set cell-fs-stat blksize sb 4096))

(deflv2 808 "sys_fs_stat" ((path u32) (sb u32))
  (when (or (= path 0) (= sb 0)) (return-from hle cell_efault))
  (fs-with-path (path len err) path 0
    (unless (= (codec-flash-path path len) 0)
      (fs-write-stat sb (logior cell_fs_s_ifreg #o444) codec-image-size)
      (return-from hle cell_ok))
    (let ((font (flash-font path len)))
      (unless (= font 0)
        (let ((size (flash-font-size (- font 1))))
          (when (< size 0) (return-from hle (flash-font-missing path len)))
          (fs-write-stat sb (logior cell_fs_s_ifreg #o444) size)
          (return-from hle cell_ok))))
    (when (/= err cell_ok) (return-from hle (fs-refusal err path len)))
    (let ((d (fs-disc-path path len)))
      (cond ((= d disc-not-found) (return-from hle cell_enoent))
            ((= d 0)
             (if (= *disc-dir* 1)
                 (fs-write-stat sb (logior cell_fs_s_ifdir #o555) 0)
                 (fs-write-stat sb (logior cell_fs_s_ifreg #o444) *disc-size*))
             (return-from hle cell_ok))))
    (let ((r (host-fs-stat path len)))
      (cond ((= r host-fs-eisdir) (fs-write-stat sb (logior cell_fs_s_ifdir #o777) 0) cell_ok)
            ((< r 0) (fs-host-error r))
            (t (fs-write-stat sb (logior cell_fs_s_ifreg #o666) r) cell_ok)))))

(deflv2 809 "sys_fs_fstat" ((fd u32) (sb u32))
  (let ((h (fs-host fd)))
    (cond ((< h 0) cell_ebadf)
          ((= sb 0) cell_efault)
          ((fs-disc-fd-p fd)
           (fs-write-stat sb (logior cell_fs_s_ifreg #o444) (aref *fs-fd-size* (- fd fs-fd-base)))
           cell_ok)
          (t (let ((r (host-fs-size h)))
               (cond ((< r 0) (fs-host-error r))
                     (t (fs-write-stat sb (logior cell_fs_s_ifreg #o666) r) cell_ok)))))))

(deflv2 811 "sys_fs_mkdir" ((path u32) (mode s32))
  (when (= path 0) (return-from hle cell_efault))
  (fs-with-path (path len err) path 0
    (when (/= err cell_ok) (return-from hle (fs-refusal err path len)))
    (let ((r (host-fs-mkdir path len)))
      (if (< r 0) (fs-host-error r) cell_ok))))

;;; ---- cellFs (sys_fs) -------------------------------------------------------------

(defhle "sys_fs" "cellFsOpen" ((path u32) (flags s32) (fd u32) (arg u32) (size u64))
  (call-lv2 "sys_fs_open" cpu path flags fd #o666 arg size))
(defhle "sys_fs" "cellFsClose" ((fd u32)) (call-lv2 "sys_fs_close" cpu fd))
(defhle "sys_fs" "cellFsRead" ((fd u32) (buf u32) (nbytes u64) (nread u32))
  (call-lv2 "sys_fs_read" cpu fd buf nbytes nread))
(defhle "sys_fs" "cellFsWrite" ((fd u32) (buf u32) (nbytes u64) (nwrite u32))
  (call-lv2 "sys_fs_write" cpu fd buf nbytes nwrite))
(defhle "sys_fs" "cellFsLseek" ((fd u32) (offset s64) (whence u32) (pos u32))
  (call-lv2 "sys_fs_lseek" cpu fd offset whence pos))
(defhle "sys_fs" "cellFsStat" ((path u32) (sb u32)) (call-lv2 "sys_fs_stat" cpu path sb))
(defhle "sys_fs" "cellFsFstat" ((fd u32) (sb u32)) (call-lv2 "sys_fs_fstat" cpu fd sb))
(defhle "sys_fs" "cellFsMkdir" ((path u32) (mode s32)) (call-lv2 "sys_fs_mkdir" cpu path mode))

(defhle-todo "sys_fs"
  "cellFsOpendir" "cellFsReaddir" "cellFsClosedir" "cellFsRename" "cellFsRmdir" "cellFsUnlink"
  "cellFsTruncate" "cellFsFtruncate" "cellFsUtime" "cellFsChmod"
  "cellFsGetBlockSize" "cellFsFGetBlockSize" "cellFsSdataOpen"
  "cellFsReadWithOffset" "cellFsWriteWithOffset" "cellFsGetDirectoryEntries"
  "cellFsAioInit" "cellFsAioFinish" "cellFsAioRead" "cellFsAioWrite" "cellFsAioCancel")

;;; ---- fsync and free space ----------------------------------------------------------
;;;; As RPCS3's sys_fs.cpp and cellFs.cpp read them [RPCS3] (facts only):
;;;; fsync wants a descriptor open for writing; cellFsGetFreeSize asks
;;;; LV2 (fcntl 0xC0000002) for /dev_hdd0, 40 GiB less a byte in 4 KiB
;;;; blocks, and sys_fs_disk_free for the other devices: /dev_hdd1 2 GiB
;;;; less a sector in its 32 KiB blocks, a USB device 40 GiB less a
;;;; sector in 4 KiB blocks, the disc none (CELL_ENOTDIR), /app_home no
;;;; answer (CELL_ENOTSUP). Writes reach the host at once (write(2)), so
;;;; there is nothing to sync.

(deflv2 820 "sys_fs_fsync" ((fd u32))
  (if (or (< (fs-host fd) 0)
          (= (logand (aref *fs-fd-flags* (- fd fs-fd-base)) cell_fs_o_accmode) cell_fs_o_rdonly))
      cell_ebadf
      cell_ok))

(defhle "sys_fs" "cellFsFsync" ((fd u32)) (call-lv2 "sys_fs_fsync" cpu fd))

(defconstant cell_fs_max_mp_length 31)

(defun fs-device-len (path len)
  "the length of PATH's first component with its leading slash: 9 for /dev_hdd1/a"
  (declare (type (unsigned-byte 32) path len))
  (let ((n 1))
    (declare (type (unsigned-byte 32) n))
    (loop while (and (< n len) (/= (mem-read 8 (+ path n)) ascii-slash)) do (setq n (+ n 1)))
    n))

;; T when the LEN-byte device name at EA is exactly the string literal S
(defmacro fs-device= (ea len s)
  `(and (= ,len ,(length s)) (guest-bytes= ,ea ,s)))

(defhle "sys_fs" "cellFsGetFreeSize" ((path u32) (block-size u32) (block-count u32))
  (when (or (= path 0) (= block-size 0) (= block-count 0)) (return-from hle cell_efault))
  (mem-write 32 block-size 0)
  (mem-write 64 block-count 0)
  (let ((len (guest-strnlen path cell_fs_max_fs_path_length)))
    (when (fs-under-mount path len "/dev_hdd0")
      (mem-write 32 block-size 4096)
      (mem-write 64 block-count (floor (- (* 40 1024 1024 1024) 1) 4096))
      (return-from hle cell_ok))
    (cond ((= len 0) cell_einval)
          ((and (= len 1) (= (mem-read 8 path) ascii-slash)) cell_enotsup)
          ((> len cell_fs_max_mp_length) cell_enametoolong)
          ((or (/= (mem-read 8 path) ascii-slash) (= (mem-read 8 (+ path 1)) ascii-slash)) cell_einval)
          (t
           (let ((n (fs-device-len path len)))
             (cond ((fs-device= path n "/dev_hdd1")
                    (mem-write 32 block-size 32768)
                    (mem-write 64 block-count (floor (- #x80000000 512) 32768))
                    cell_ok)
                   ((fs-device= path n "/dev_usb000")
                    (mem-write 32 block-size 4096)
                    (mem-write 64 block-count (floor (- (* 40 1024 1024 1024) 512) 4096))
                    cell_ok)
                   ((fs-device= path n "/dev_bdvd") cell_enotdir)
                   ((fs-device= path n "/app_home") cell_enotsup)
                   (t cell_einval)))))))
