;;;; vfs.lisp - unit tests for Android guest VFS syscalls (openat, read, pread64, lseek,
;;;; fstat, newfstatat, write, pwrite64, writev, close, traversal rejection, errnos).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.android)

(defparameter *vfs-fail* 0)
(defun vchk (name got want)
  (when (/= got want)
    (setq *vfs-fail* (+ *vfs-fail* 1))
    (format t "FAIL ~A: got ~16,'0X want ~16,'0X~%" name got want)))

(defun write-guest-str (va s)
  (dotimes (i (length s))
    (android-write8 (+ va i) (char-code (char s i))))
  (android-write8 (+ va (length s)) 0)
  va)

(defun run-vfs-tests ()
  (mem-reset)
  (display-reset)
  (svc-reset)
  (vfs-clear-root)

  ;; Seed synthetic files under virtual host root "/vfsroot"
  (ref-host-file-put "/vfsroot/data/hello.txt"
                     (map 'vector #'char-code "Hello World"))
  (write-guest-str #x00100000 "/vfsroot/")
  (vchk "set-root-len" (vfs-set-root-wmem #x00100000) 8)

  ;; 1. openat + fstat + newfstatat + read + pread64 + lseek + EOF + close
  (let* ((p-hello (write-guest-str #x00100100 "/data/hello.txt"))
         (stat-a #x00100200)
         (stat-b #x00100300)
         (buf-a #x00100400)
         (buf-b #x00100440)
         (buf-c #x00100480)
         (fd (android-linux-syscall 56 +at-fdcwd+ p-hello +o-rdonly+ 0)))
    (vchk "open-hello-fd" fd 3)
    (vchk "fstat-ret" (android-linux-syscall 80 fd stat-a 0 0) 0)
    (vchk "fstat-mode" (android-read32 (+ stat-a 16)) #o100644)
    (vchk "fstat-size" (android-read64 (+ stat-a 48)) 11)
    (vchk "newfstatat-ret" (android-linux-syscall 79 +at-fdcwd+ p-hello stat-b 0) 0)
    (vchk "newfstatat-size" (android-read64 (+ stat-b 48)) 11)
    ;; read 5 bytes -> "Hello"
    (vchk "read-5" (android-linux-syscall 63 fd buf-a 5 0) 5)
    (vchk "read-ch0" (android-read8 buf-a) (char-code #\H))
    (vchk "read-ch4" (android-read8 (+ buf-a 4)) (char-code #\o))
    ;; pread64 at offset 6 -> "World" without moving fd position
    (vchk "pread-5" (android-linux-syscall 67 fd buf-b 5 6) 5)
    (vchk "pread-ch0" (android-read8 buf-b) (char-code #\W))
    (vchk "lseek-cur" (android-linux-syscall 62 fd 0 +seek-cur+ 0) 5)
    ;; lseek relative to SEEK_END (-5 -> 6) and negative SEEK_SET -> -EINVAL
    (vchk "lseek-end" (android-linux-syscall 62 fd (wrap 64 -5) +seek-end+ 0) 6)
    (vchk "lseek-einval" (android-linux-syscall 62 fd (wrap 64 -10) +seek-set+ 0) +neg-einval+)
    ;; read remaining 5 bytes + EOF
    (vchk "read-tail" (android-linux-syscall 63 fd buf-c 16 0) 5)
    (vchk "read-tail-ch0" (android-read8 buf-c) (char-code #\W))
    (vchk "read-eof" (android-linux-syscall 63 fd buf-c 16 0) 0)
    ;; write on O_RDONLY -> -EBADF
    (vchk "write-ro-ebadf" (android-linux-syscall 64 fd buf-a 1 0) +neg-ebadf+)
    ;; close + double-close -EBADF + read-after-close -EBADF
    (vchk "close-ok" (android-linux-syscall 57 fd 0 0 0) 0)
    (vchk "close-twice" (android-linux-syscall 57 fd 0 0 0) +neg-ebadf+)
    (vchk "read-closed" (android-linux-syscall 63 fd buf-a 4 0) +neg-ebadf+))

  ;; 2. O_CREAT|O_TRUNC + write + pwrite64 + writev + O_APPEND roundtrip
  (let* ((p-out (write-guest-str #x00100500 "/data/out.bin"))
         (w-abcd (write-guest-str #x00100540 "ABCD"))
         (w-z (write-guest-str #x00100550 "Z"))
         (w-ef (write-guest-str #x00100560 "EF"))
         (w-gh (write-guest-str #x00100570 "GH"))
         (w-bang (write-guest-str #x00100580 "!"))
         (iov #x001005A0)
         (rbuf #x00100600)
         (stat-c #x00100640)
         (fd (android-linux-syscall 56 +at-fdcwd+ p-out (logior +o-wronly+ +o-creat+ +o-trunc+) #o644)))
    (vchk "open-out-fd" fd 3)
    (vchk "write-4" (android-linux-syscall 64 fd w-abcd 4 0) 4)
    (vchk "pwrite-1" (android-linux-syscall 68 fd w-z 1 1) 1)
    (android-write64 iov w-ef)
    (android-write64 (+ iov 8) 2)
    (android-write64 (+ iov 16) w-gh)
    (android-write64 (+ iov 24) 2)
    (vchk "writev-4" (android-linux-syscall 66 fd iov 2 0) 4)
    (vchk "close-out" (android-linux-syscall 57 fd 0 0 0) 0)
    ;; Append "!"
    (let ((fda (android-linux-syscall 56 +at-fdcwd+ p-out (logior +o-wronly+ +o-append+) 0)))
      (vchk "open-append" fda 3)
      (vchk "write-append" (android-linux-syscall 64 fda w-bang 1 0) 1)
      (vchk "close-append" (android-linux-syscall 57 fda 0 0 0) 0))
    ;; Re-open read-only and verify "AZCDEFGH!"
    (let ((fdr (android-linux-syscall 56 +at-fdcwd+ p-out +o-rdonly+ 0)))
      (vchk "reopen-rd" fdr 3)
      (vchk "reopen-fstat" (android-linux-syscall 80 fdr stat-c 0 0) 0)
      (vchk "reopen-size" (android-read64 (+ stat-c 48)) 9)
      (vchk "reopen-read" (android-linux-syscall 63 fdr rbuf 16 0) 9)
      (vchk "byte-0" (android-read8 (+ rbuf 0)) (char-code #\A))
      (vchk "byte-1" (android-read8 (+ rbuf 1)) (char-code #\Z))
      (vchk "byte-4" (android-read8 (+ rbuf 4)) (char-code #\E))
      (vchk "byte-7" (android-read8 (+ rbuf 7)) (char-code #\H))
      (vchk "byte-8" (android-read8 (+ rbuf 8)) (char-code #\!))
      (vchk "close-rd" (android-linux-syscall 57 fdr 0 0 0) 0)))

  ;; 3. Missing files and path-traversal guards (both '/' and '\' separators)
  (let ((p-miss (write-guest-str #x00100700 "/data/missing.txt"))
        (p-esc1 (write-guest-str #x00100740 "/../etc/passwd"))
        (p-esc2 (write-guest-str #x00100780 "/data/../../secret"))
        (p-esc3 (write-guest-str #x00100800 "/..\\etc\\passwd"))
        (p-esc4 (write-guest-str #x00100840 "/data\\..\\..\\secret")))
    (vchk "open-enoent" (android-linux-syscall 56 +at-fdcwd+ p-miss +o-rdonly+ 0) +neg-enoent+)
    (vchk "stat-enoent" (android-linux-syscall 79 +at-fdcwd+ p-miss #x001007C0 0) +neg-enoent+)
    (vchk "open-esc1" (android-linux-syscall 56 +at-fdcwd+ p-esc1 +o-rdonly+ 0) +neg-eacces+)
    (vchk "open-esc2" (android-linux-syscall 56 +at-fdcwd+ p-esc2 +o-rdonly+ 0) +neg-eacces+)
    (vchk "stat-esc1" (android-linux-syscall 79 +at-fdcwd+ p-esc1 #x001007C0 0) +neg-eacces+)
    (vchk "open-esc3-bs" (android-linux-syscall 56 +at-fdcwd+ p-esc3 +o-rdonly+ 0) +neg-eacces+)
    (vchk "open-esc4-bs" (android-linux-syscall 56 +at-fdcwd+ p-esc4 +o-rdonly+ 0) +neg-eacces+)
    (vchk "stat-esc3-bs" (android-linux-syscall 79 +at-fdcwd+ p-esc3 #x001007C0 0) +neg-eacces+))

  ;; 4. vfs-open-lib confinement: in-root succeeds; traversal ('/' or '\'), raw path, unrooted refused
  (ref-host-file-put "/vfsroot/system/lib64/libok.so" (map 'vector #'char-code "ELF"))
  (ref-host-file-put "/outside/libbad.so" (map 'vector #'char-code "BAD"))
  (let* ((s-ok (write-guest-str #x00100900 "libok.so"))
         (s-up-fwd (write-guest-str #x00100940 "../../../outside/libbad.so"))
         (s-up-bs (write-guest-str #x00100980 "..\\..\\..\\outside\\libbad.so"))
         (s-raw (write-guest-str #x001009C0 "/outside/libbad.so"))
         (h-ok (vfs-open-lib s-ok)))
    (vchk "open-lib-ok" (if (>= h-ok 0) 1 0) 1)
    (when (>= h-ok 0) (host-file-close (wrap 32 h-ok)))
    (vchk "open-lib-up-fwd" (if (< (vfs-open-lib s-up-fwd) 0) 1 0) 1)
    (vchk "open-lib-up-bs" (if (< (vfs-open-lib s-up-bs) 0) 1 0) 1)
    (vchk "open-lib-raw" (if (< (vfs-open-lib s-raw) 0) 1 0) 1)
    ;; Clearing VFS root must also refuse raw host paths in openat and vfs-open-lib
    (vfs-clear-root)
    (vchk "openat-unrooted" (android-linux-syscall 56 +at-fdcwd+ s-raw +o-rdonly+ 0) +neg-enoent+)
    (vchk "open-lib-unrooted" (if (< (vfs-open-lib s-raw) 0) 1 0) 1))

  (vfs-clear-root)
  (format t "android_vfs: ~D failures~%" *vfs-fail*))

(run-vfs-tests)
