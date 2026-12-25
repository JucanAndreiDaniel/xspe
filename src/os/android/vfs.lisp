;;;; vfs.lisp - Android guest VFS over the host file resolute (src/lib/hosts.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Maps guest Linux paths into a configured host VFS root (*vfs-root*, set via --vfs-root
;;;; or tests) with path-traversal rejection ("..") and tracks up to +vfs-max-fds+ open guest
;;;; file descriptors (fds 3..66; 0=stdin, 1=stdout, 2=stderr) in flat u32/u64 tables.
;;;; Also resolves DT_NEEDED shared libraries across the main ELF's directory and VFS lib64 paths.

(in-package :os.android)

(defconstant +vfs-max-fds+    64)
(defconstant +vfs-fd-base+    3)
(defconstant +vfs-path-cap+   512)
(defconstant +vfs-io-chunk+   65536)
(defconstant +vfs-io-cap+     #x01000000) ; 16 MiB cap per single read/write call

;; Linux AArch64 openat/lseek/stat flags and negative errnos
(defconstant +at-fdcwd+       #xFFFFFFFFFFFFFF9C) ; -100 (64-bit)
(defconstant +at-fdcwd32+     #xFFFFFF9C)         ; -100 (zero-extended 32-bit)
(defconstant +o-rdonly+       0)
(defconstant +o-wronly+       1)
(defconstant +o-rdwr+         2)
(defconstant +o-accmode+      3)
(defconstant +o-creat+        #o100)
(defconstant +o-trunc+        #o1000)
(defconstant +o-append+       #o2000)
(defconstant +seek-set+       0)
(defconstant +seek-cur+       1)
(defconstant +seek-end+       2)

(defconstant +neg-enoent+     #xFFFFFFFFFFFFFFFE) ; -2
(defconstant +neg-eio+        #xFFFFFFFFFFFFFFFB) ; -5
(defconstant +neg-ebadf+      #xFFFFFFFFFFFFFFF7) ; -9
(defconstant +neg-eagain+     #xFFFFFFFFFFFFFFF5) ; -11
(defconstant +neg-enomem+     #xFFFFFFFFFFFFFFF4) ; -12
(defconstant +neg-eacces+     #xFFFFFFFFFFFFFFF3) ; -13
(defconstant +neg-einval+     #xFFFFFFFFFFFFFFEA) ; -22
(defconstant +neg-emfile+     #xFFFFFFFFFFFFFFE8) ; -24
(defconstant +neg-enosys+     #xFFFFFFFFFFFFFFDA) ; -38

(declaim (type u32 *vfs-root-len* *elf-dir-len*)
         (type (simple-array (unsigned-byte 8) (512)) *vfs-root* *elf-dir*)
         (type (simple-array (unsigned-byte 8) (64)) *fd-used* *fd-kind*))

(defparameter *vfs-root* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *vfs-root-len* 0)
(defparameter *elf-dir* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *elf-dir-len* 0)

(defparameter *fd-used* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *fd-kind* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)) ; 0=host file, 1=APK entry
(define-tables (64 32) *fd-host* *fd-flags*)
(define-tables (64 64) *fd-pos* *fd-size*)

(defun vfs-reset ()
  "Close any open guest VFS file descriptors and clear the fd table (preserves *vfs-root*)."
  (dotimes (i +vfs-max-fds+)
    (when (and (/= (aref *fd-used* i) 0) (= (aref *fd-kind* i) 0))
      (host-file-close (aref *fd-host* i)))
    (setf (aref *fd-used* i) 0
          (aref *fd-kind* i) 0
          (aref *fd-host* i) 0
          (aref *fd-flags* i) 0
          (aref *fd-pos* i) 0
          (aref *fd-size* i) 0))
  nil)

(defun vfs-clear-root ()
  "Clear the configured host VFS root directory and main ELF directory."
  (setq *vfs-root-len* 0 *elf-dir-len* 0)
  (dotimes (i +vfs-path-cap+)
    (setf (aref *vfs-root* i) 0 (aref *elf-dir* i) 0))
  nil)

(defun vfs-set-root-stage (ea len)
  "Configure *vfs-root* from LEN bytes in 32-bit staging memory at EA (stripping trailing '/')."
  (declare (type u32 ea len))
  (let ((n (min len (- +vfs-path-cap+ 1))))
    (declare (type u32 n))
    (loop while (and (> n 0) (= (mem-read 8 (wrap 32 (+ ea (- n 1)))) 47))
          do (setq n (- n 1)))
    (dotimes (i n)
      (setf (aref *vfs-root* i) (mem-read 8 (wrap 32 (+ ea i)))))
    (setq *vfs-root-len* n))
  *vfs-root-len*)

(defun vfs-set-root-wmem (va)
  "Configure *vfs-root* from a NUL-terminated path in 64-bit wide guest memory at VA."
  (declare (type u64 va))
  (let ((n 0))
    (declare (type u32 n))
    (when (/= va 0)
      (loop
        (when (>= n (- +vfs-path-cap+ 1)) (return))
        (let ((b (wmem-read 8 (+ va n))))
          (declare (type u8 b))
          (when (= b 0) (return))
          (setf (aref *vfs-root* n) b)
          (setq n (+ n 1)))))
    (loop while (and (> n 0) (= (aref *vfs-root* (- n 1)) 47))
          do (setq n (- n 1)))
    (setq *vfs-root-len* n))
  *vfs-root-len*)

(defun vfs-set-root-arg (arg-idx)
  "Configure *vfs-root* from CLI option argument index ARG-IDX (#xFFFFFFFF = unset)."
  (declare (type u32 arg-idx))
  (if (= arg-idx #xFFFFFFFF)
      0
      (let ((n (host-arg arg-idx +vfs-path-stage+ (- +vfs-path-cap+ 1))))
        (declare (type s32 n))
        (if (> n 0) (vfs-set-root-stage +vfs-path-stage+ (wrap 32 n)) 0))))

(defun vfs-set-elf-dir-from-stage (ea len)
  "Record the parent directory of a host path at staging EA..EA+LEN in *elf-dir*."
  (declare (type u32 ea len))
  (let ((slash 0) (found 0) (n (min len (- +vfs-path-cap+ 1))))
    (declare (type u32 slash n) (type u8 found))
    (dotimes (i n)
      (when (= (mem-read 8 (wrap 32 (+ ea i))) 47) ; '/'
        (setq slash i found 1)))
    (if (= found 1)
        (progn
          (dotimes (i slash)
            (setf (aref *elf-dir* i) (mem-read 8 (wrap 32 (+ ea i)))))
          (setq *elf-dir-len* slash))
        (setq *elf-dir-len* 0)))
  *elf-dir-len*)

(defun vfs-path-has-dotdot-p (va max-len)
  "Return 1 if the NUL-terminated guest path at VA contains a '..' path component."
  (declare (type u64 va) (type u32 max-len))
  (let ((i 0) (comp-start 0))
    (declare (type u32 i comp-start))
    (loop
      (let ((b (if (< i max-len) (wmem-read 8 (+ va i)) 0)))
        (declare (type u8 b))
        (when (or (= b 0) (= b 47) (= b 92)) ; NUL, '/' or '\'
          (when (and (= (- i comp-start) 2)
                     (= (wmem-read 8 (+ va comp-start)) 46)
                     (= (wmem-read 8 (+ va comp-start 1)) 46))
            (return-from vfs-path-has-dotdot-p 1))
          (when (= b 0) (return-from vfs-path-has-dotdot-p 0))
          (setq comp-start (+ i 1)))
        (setq i (+ i 1))))))

(defun vfs-stage-guest-path (va)
  "Validate guest path at VA and stage the resolved host path at +vfs-path-stage+.
   Returns staged length (> 0), -1 for empty/invalid, or -2 for '..' traversal."
  (declare (type u64 va))
  (when (= va 0) (return-from vfs-stage-guest-path -1))
  (when (/= (vfs-path-has-dotdot-p va (- +vfs-path-cap+ 1)) 0)
    (return-from vfs-stage-guest-path -2))
  (let ((glen 0))
    (declare (type u32 glen))
    (loop
      (when (>= glen (- +vfs-path-cap+ 1)) (return))
      (let ((b (wmem-read 8 (+ va glen))))
        (declare (type u8 b))
        (when (= b 0) (return))
        (setq glen (+ glen 1))))
    (when (= glen 0) (return-from vfs-stage-guest-path -1))
    (when (= *vfs-root-len* 0) (return-from vfs-stage-guest-path -1))
    ;; Skip leading '/' characters when joining with the configured VFS root
    (let ((off 0))
      (declare (type u32 off))
      (loop while (and (< off glen) (= (wmem-read 8 (+ va off)) 47))
            do (setq off (+ off 1)))
      (let ((rem (- glen off))
            (pos 0))
        (declare (type u32 rem pos))
        (when (= rem 0) (return-from vfs-stage-guest-path -1))
        (when (>= (+ *vfs-root-len* 1 rem) +vfs-path-cap+)
          (return-from vfs-stage-guest-path -1))
        (dotimes (i *vfs-root-len*)
          (mem-write 8 (wrap 32 (+ +vfs-path-stage+ pos)) (aref *vfs-root* i))
          (setq pos (+ pos 1)))
        (mem-write 8 (wrap 32 (+ +vfs-path-stage+ pos)) 47) ; '/'
        (setq pos (+ pos 1))
        (dotimes (i rem)
          (mem-write 8 (wrap 32 (+ +vfs-path-stage+ pos)) (wmem-read 8 (+ va off i)))
          (setq pos (+ pos 1)))
        (mem-write 8 (wrap 32 (+ +vfs-path-stage+ pos)) 0)
        (if (= (host-file-confined-p +vfs-path-stage+ *vfs-root-len* +vfs-path-stage+ (wrap 32 pos)) 0)
            -2
            (wrap 32 pos))))))

(defun vfs-fd-slot (fd)
  "Return fd table index 0..63 for an open guest fd >= 3, or -1 if invalid/closed."
  (declare (type u64 fd))
  (if (and (>= fd +vfs-fd-base+) (< fd (+ +vfs-fd-base+ +vfs-max-fds+)))
      (let ((s (wrap 32 (- fd +vfs-fd-base+))))
        (declare (type u32 s))
        (if (/= (aref *fd-used* s) 0) s -1))
      -1))

(defun vfs-openat (dirfd path-va flags mode)
  "Linux openat(dirfd, pathname, flags, mode) -> guest fd (>= 3) or negative errno."
  (declare (type u64 dirfd path-va flags mode) (ignore mode))
  (when (= path-va 0) (return-from vfs-openat +neg-einval+))
  ;; Require AT_FDCWD or an absolute path starting with '/'
  (let ((first-ch (wmem-read 8 path-va)))
    (declare (type u8 first-ch))
    (unless (or (= dirfd +at-fdcwd+) (= dirfd +at-fdcwd32+) (= first-ch 47))
      (return-from vfs-openat +neg-ebadf+)))
  (let ((slen (vfs-stage-guest-path path-va)))
    (declare (type s32 slen))
    (when (= slen -2) (return-from vfs-openat +neg-eacces+))
    (when (and (<= slen 0) (= *apk-mounted* 0)) (return-from vfs-openat +neg-enoent+))
    ;; Find free guest fd slot first so we do not leak a host handle on EMFILE
    (let ((slot -1))
      (declare (type s32 slot))
      (dotimes (i +vfs-max-fds+)
        (when (= (aref *fd-used* i) 0)
          (setq slot i)
          (return)))
      (when (< slot 0) (return-from vfs-openat +neg-emfile+))
      (let* ((acc (logand (wrap 32 flags) +o-accmode+))
             (creat (/= (logand (wrap 32 flags) +o-creat+) 0))
             (trunc (/= (logand (wrap 32 flags) +o-trunc+) 0))
             (h (cond
                  ((<= slen 0) -1)
                  ((= acc +o-rdonly+)
                   (let ((r (host-file-open +vfs-path-stage+ (wrap 32 slen))))
                     (declare (type s32 r))
                     (if (and (< r 0) creat)
                         (let ((c (host-file-create +vfs-path-stage+ (wrap 32 slen))))
                           (declare (type s32 c))
                           (if (>= c 0)
                               (progn (host-file-close (wrap 32 c))
                                      (host-file-open +vfs-path-stage+ (wrap 32 slen)))
                               c))
                         r)))
                  (trunc
                   (host-file-create +vfs-path-stage+ (wrap 32 slen)))
                  (t
                   (let ((r (host-file-open-rw +vfs-path-stage+ (wrap 32 slen))))
                     (declare (type s32 r))
                     (if (and (< r 0) creat)
                         (host-file-create +vfs-path-stage+ (wrap 32 slen))
                         r))))))
        (declare (type u32 acc) (type s32 h))
        (cond
          ((= h host-file-emfile) +neg-emfile+)
          ((< h 0)
           ;; Read-only fallback to mounted APK/ZIP member pool
           (if (and (= acc +o-rdonly+) (= *apk-mounted* 1))
               (let ((aidx (apk-find-entry-wmem path-va)))
                 (declare (type s32 aidx))
                 (if (< aidx 0)
                     +neg-enoent+
                     (progn
                       (setf (aref *fd-used* slot) 1
                             (aref *fd-kind* slot) 1
                             (aref *fd-host* slot) (wrap 32 aidx)
                             (aref *fd-flags* slot) (wrap 32 flags)
                             (aref *fd-pos* slot) 0
                             (aref *fd-size* slot) (aref *apk-data-size* (wrap 32 aidx)))
                       (wrap 64 (+ slot +vfs-fd-base+)))))
               +neg-enoent+))
          (t
           (let ((sz (host-file-size (wrap 32 h))))
             (declare (type s64 sz))
             (setf (aref *fd-used* slot) 1
                   (aref *fd-kind* slot) 0
                   (aref *fd-host* slot) (wrap 32 h)
                   (aref *fd-flags* slot) (wrap 32 flags)
                   (aref *fd-pos* slot) 0
                   (aref *fd-size* slot) (if (> sz 0) (wrap 64 sz) 0))
             (wrap 64 (+ slot +vfs-fd-base+)))))))))

(defun vfs-close (fd)
  "Linux close(fd) -> 0 or -EBADF."
  (declare (type u64 fd))
  (when (< fd +vfs-fd-base+) (return-from vfs-close 0))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-close +neg-ebadf+))
    (when (= (aref *fd-kind* slot) 0)
      (host-file-close (aref *fd-host* slot)))
    (setf (aref *fd-used* slot) 0
          (aref *fd-kind* slot) 0
          (aref *fd-host* slot) 0
          (aref *fd-flags* slot) 0
          (aref *fd-pos* slot) 0
          (aref *fd-size* slot) 0)
    0))

(defun vfs-lseek (fd offset whence)
  "Linux lseek(fd, offset, whence) -> new offset or negative errno."
  (declare (type u64 fd offset whence))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-lseek +neg-ebadf+))
    (when (= (aref *fd-kind* slot) 0)
      (let* ((h (aref *fd-host* slot))
             (sz (host-file-size h)))
        (declare (type u32 h) (type s64 sz))
        (when (>= sz 0) (setf (aref *fd-size* slot) (wrap 64 sz)))))
    (let* ((base (cond ((= whence +seek-set+) 0)
                       ((= whence +seek-cur+) (aref *fd-pos* slot))
                       ((= whence +seek-end+) (aref *fd-size* slot))
                       (t (return-from vfs-lseek +neg-einval+))))
           (target (wrap 64 (+ base offset))))
      (declare (type u64 base target))
      ;; Negative 64-bit signed result is -EINVAL
      (when (>= target #x8000000000000000)
        (return-from vfs-lseek +neg-einval+))
      (setf (aref *fd-pos* slot) target)
      target)))

(defun vfs-pread (fd buf count offset)
  "Read up to COUNT bytes from guest FD at OFFSET into guest wide memory BUF."
  (declare (type u64 fd buf count offset))
  (when (< fd +vfs-fd-base+) (return-from vfs-pread 0))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-pread +neg-ebadf+))
    (when (= (logand (aref *fd-flags* slot) +o-accmode+) +o-wronly+)
      (return-from vfs-pread +neg-ebadf+))
    (when (= count 0) (return-from vfs-pread 0))
    ;; APK-backed read-only entry in +apk-pool-base+
    (when (= (aref *fd-kind* slot) 1)
      (let* ((aidx (aref *fd-host* slot))
             (ea (aref *apk-data-ea* aidx))
             (sz (aref *apk-data-size* aidx)))
        (declare (type u32 aidx ea sz))
        (when (>= offset sz) (return-from vfs-pread 0))
        (let ((n (wrap 32 (min (min count +vfs-io-cap+) (- sz offset)))))
          (declare (type u32 n))
          (dotimes (i n)
            (wmem-write 8 (+ buf i) (mem-read 8 (wrap 32 (+ ea (wrap 32 offset) i)))))
          (return-from vfs-pread n))))
    (let ((h (aref *fd-host* slot))
          (want (min count +vfs-io-cap+))
          (done 0))
      (declare (type u32 h) (type u64 want done))
      (loop
        (when (>= done want) (return done))
        (let* ((chunk (wrap 32 (min (- want done) +vfs-io-chunk+)))
               (got (host-file-read h (+ offset done) +vfs-io-stage+ chunk)))
          (declare (type u32 chunk) (type s64 got))
          (when (< got 0)
            (return (if (> done 0) done +neg-eio+)))
          (when (= got 0) (return done))
          (let ((n (wrap 32 got)))
            (declare (type u32 n))
            (dotimes (i n)
              (wmem-write 8 (+ buf done i) (mem-read 8 (wrap 32 (+ +vfs-io-stage+ i)))))
            (setq done (+ done n))
            (when (< n chunk) (return done))))))))

(defun vfs-read (fd buf count)
  "Linux read(fd, buf, count) -> bytes read or negative errno."
  (declare (type u64 fd buf count))
  (when (< fd +vfs-fd-base+) (return-from vfs-read 0))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-read +neg-ebadf+))
    (let ((n (vfs-pread fd buf count (aref *fd-pos* slot))))
      (declare (type u64 n))
      (when (< n #x8000000000000000)
        (setf (aref *fd-pos* slot) (+ (aref *fd-pos* slot) n)))
      n)))

(defun vfs-pwrite (fd buf count offset)
  "Write up to COUNT bytes from guest wide memory BUF to guest FD at OFFSET."
  (declare (type u64 fd buf count offset))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-pwrite +neg-ebadf+))
    (when (or (= (aref *fd-kind* slot) 1)
              (= (logand (aref *fd-flags* slot) +o-accmode+) +o-rdonly+))
      (return-from vfs-pwrite +neg-ebadf+))
    (when (= count 0) (return-from vfs-pwrite 0))
    (let ((h (aref *fd-host* slot))
          (want (min count +vfs-io-cap+))
          (done 0))
      (declare (type u32 h) (type u64 want done))
      (loop
        (when (>= done want) (return done))
        (let ((chunk (wrap 32 (min (- want done) +vfs-io-chunk+))))
          (declare (type u32 chunk))
          (dotimes (i chunk)
            (mem-write 8 (wrap 32 (+ +vfs-io-stage+ i)) (wmem-read 8 (+ buf done i))))
          (let ((put (host-file-write h (+ offset done) +vfs-io-stage+ chunk)))
            (declare (type s64 put))
            (when (< put 0)
              (return (if (> done 0) done +neg-eio+)))
            (let ((n (wrap 32 put)))
              (declare (type u32 n))
              (setq done (+ done n))
              (let ((end (+ offset done)))
                (declare (type u64 end))
                (when (> end (aref *fd-size* slot))
                  (setf (aref *fd-size* slot) end)))
              (when (< n chunk) (return done)))))))))

(defun vfs-write (fd buf count)
  "Write COUNT bytes from guest BUF to an open guest VFS fd >= 3."
  (declare (type u64 fd buf count))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-write +neg-ebadf+))
    (when (/= (logand (aref *fd-flags* slot) +o-append+) 0)
      (let ((sz (host-file-size (aref *fd-host* slot))))
        (declare (type s64 sz))
        (when (>= sz 0)
          (setf (aref *fd-size* slot) (wrap 64 sz)
                (aref *fd-pos* slot) (wrap 64 sz)))))
    (let ((n (vfs-pwrite fd buf count (aref *fd-pos* slot))))
      (declare (type u64 n))
      (when (< n #x8000000000000000)
        (setf (aref *fd-pos* slot) (+ (aref *fd-pos* slot) n)))
      n)))

(defun vfs-write-stat (statbuf size is-char ino)
  "Write a Linux asm-generic 128-byte struct stat into guest wide memory at STATBUF."
  (declare (type u64 statbuf size ino) (type u8 is-char))
  (when (= statbuf 0) (return-from vfs-write-stat +neg-einval+))
  (dotimes (i 16)
    (wmem-write 64 (+ statbuf (* i 8)) 0))
  (wmem-write 64 (+ statbuf 0) 1)                                     ; st_dev
  (wmem-write 64 (+ statbuf 8) ino)                                   ; st_ino
  (wmem-write 32 (+ statbuf 16) (if (= is-char 1) #o020666 #o100644)) ; st_mode
  (wmem-write 32 (+ statbuf 20) 1)                                    ; st_nlink
  (wmem-write 32 (+ statbuf 24) 10000)                                ; st_uid
  (wmem-write 32 (+ statbuf 28) 10000)                                ; st_gid
  (wmem-write 64 (+ statbuf 48) size)                                 ; st_size
  (wmem-write 32 (+ statbuf 56) 4096)                                 ; st_blksize
  (wmem-write 64 (+ statbuf 64) (floor (+ size 511) 512))             ; st_blocks
  0)

(defun vfs-fstat (fd statbuf)
  "Linux fstat(fd, statbuf) -> 0 or negative errno."
  (declare (type u64 fd statbuf))
  (when (= statbuf 0) (return-from vfs-fstat +neg-einval+))
  (when (< fd +vfs-fd-base+)
    (return-from vfs-fstat (vfs-write-stat statbuf 0 1 (+ fd 1))))
  (let ((slot (vfs-fd-slot fd)))
    (declare (type s32 slot))
    (when (< slot 0) (return-from vfs-fstat +neg-ebadf+))
    (when (= (aref *fd-kind* slot) 0)
      (let ((sz (host-file-size (aref *fd-host* slot))))
        (declare (type s64 sz))
        (when (>= sz 0) (setf (aref *fd-size* slot) (wrap 64 sz)))))
    (vfs-write-stat statbuf (aref *fd-size* slot) 0 (+ slot 100))))

(defun vfs-newfstatat (dirfd path-va statbuf flags)
  "Linux newfstatat(dirfd, pathname, statbuf, flags) -> 0 or negative errno."
  (declare (type u64 dirfd path-va statbuf flags) (ignore flags))
  (when (or (= path-va 0) (= statbuf 0)) (return-from vfs-newfstatat +neg-einval+))
  (let ((first-ch (wmem-read 8 path-va)))
    (declare (type u8 first-ch))
    (unless (or (= dirfd +at-fdcwd+) (= dirfd +at-fdcwd32+) (= first-ch 47))
      (return-from vfs-newfstatat +neg-ebadf+)))
  (let ((slen (vfs-stage-guest-path path-va)))
    (declare (type s32 slen))
    (when (= slen -2) (return-from vfs-newfstatat +neg-eacces+))
    (when (and (<= slen 0) (= *apk-mounted* 0)) (return-from vfs-newfstatat +neg-enoent+))
    (let ((h (if (> slen 0) (host-file-open +vfs-path-stage+ (wrap 32 slen)) -1)))
      (declare (type s32 h))
      (if (< h 0)
          (if (= *apk-mounted* 1)
              (let ((aidx (apk-find-entry-wmem path-va)))
                (declare (type s32 aidx))
                (if (< aidx 0)
                    +neg-enoent+
                    (vfs-write-stat statbuf (aref *apk-data-size* (wrap 32 aidx)) 0 (+ 300 (wrap 32 aidx)))))
              +neg-enoent+)
          (let ((sz (host-file-size (wrap 32 h))))
            (declare (type s64 sz))
            (host-file-close (wrap 32 h))
            (vfs-write-stat statbuf (if (> sz 0) (wrap 64 sz) 0) 0 200))))))

(defmacro vfs-try-open-prefixed (prefix-arr prefix-len sub-str soname-va soname-len)
  "Stage <prefix>[/<sub-str>]/<soname> and try HOST-FILE-OPEN -> handle or < 0."
  (let ((plen (gensym "PLEN")) (slen (gensym "SLEN")) (sva (gensym "SVA"))
        (pos (gensym "POS")) (i (gensym "I")) (sub-len (length sub-str)))
    `(let ((,plen ,prefix-len) (,slen ,soname-len) (,sva ,soname-va) (,pos 0))
       (declare (type u32 ,plen ,slen ,pos) (type u64 ,sva))
       (if (>= (+ ,plen ,sub-len ,slen 3) +vfs-path-cap+)
           -1
           (progn
             (dotimes (,i ,plen)
               (mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) (aref ,prefix-arr ,i))
               (setq ,pos (+ ,pos 1)))
             (when (> ,plen 0)
               (mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) 47) ; '/'
               (setq ,pos (+ ,pos 1)))
             ,@(loop for k from 0 below sub-len
                     collect `(progn
                                (mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) ,(char-code (char sub-str k)))
                                (setq ,pos (+ ,pos 1))))
             ,@(when (> sub-len 0)
                 `((mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) 47) ; '/'
                   (setq ,pos (+ ,pos 1))))
             (dotimes (,i ,slen)
               (mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) (wmem-read 8 (+ ,sva ,i)))
               (setq ,pos (+ ,pos 1)))
             (mem-write 8 (wrap 32 (+ +vfs-path-stage+ ,pos)) 0)
             (if (or (= ,plen 0)
                     (= (host-file-confined-p +vfs-path-stage+ ,plen +vfs-path-stage+ ,pos) 0))
                 -1
                 (host-file-open +vfs-path-stage+ ,pos)))))))

(defun vfs-open-lib (soname-va)
  "Search for a DT_NEEDED shared library named by NUL-terminated SONAME-VA in guest memory.
   Search order: <elf-dir>/<soname>, <vfs-root>/system/lib64/<soname>,
   <vfs-root>/vendor/lib64/<soname>, <vfs-root>/<soname>.
   Returns host-file handle >= 0 or -1 if not found."
  (declare (type u64 soname-va))
  (when (= soname-va 0) (return-from vfs-open-lib -1))
  (when (/= (vfs-path-has-dotdot-p soname-va 255) 0)
    (return-from vfs-open-lib -1))
  (let ((slen 0))
    (declare (type u32 slen))
    (loop
      (when (>= slen 255) (return))
      (let ((b (wmem-read 8 (+ soname-va slen))))
        (declare (type u8 b))
        (when (= b 0) (return))
        (setq slen (+ slen 1))))
    (when (= slen 0) (return-from vfs-open-lib -1))
    ;; 1. Same directory as main ELF
    (when (> *elf-dir-len* 0)
      (let ((h (vfs-try-open-prefixed *elf-dir* *elf-dir-len* "" soname-va slen)))
        (declare (type s32 h))
        (when (>= h 0) (return-from vfs-open-lib h))))
    ;; 2-4. VFS root standard Android lib64 paths and VFS root
    (when (> *vfs-root-len* 0)
      (let ((h (vfs-try-open-prefixed *vfs-root* *vfs-root-len* "system/lib64" soname-va slen)))
        (declare (type s32 h))
        (when (>= h 0) (return-from vfs-open-lib h)))
      (let ((h (vfs-try-open-prefixed *vfs-root* *vfs-root-len* "vendor/lib64" soname-va slen)))
        (declare (type s32 h))
        (when (>= h 0) (return-from vfs-open-lib h)))
      (let ((h (vfs-try-open-prefixed *vfs-root* *vfs-root-len* "" soname-va slen)))
        (declare (type s32 h))
        (when (>= h 0) (return-from vfs-open-lib h))))
    ;; Never fall back to opening an unprefixed raw host path from guest DT_NEEDED
    -1))
