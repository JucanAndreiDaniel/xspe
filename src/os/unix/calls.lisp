;;;; calls.lisp - the calls the Unix systems share, each declared once by its POSIX meaning.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A name and its arguments are [POSIX]'s interface. No number: a system's table gives it (define-unix-system),
;;;; and says which of its names mean these, where they differ. A call that is not here is refused by its name.
;;;;
;;;; Types: :fd :int :uint (32 bits); :size :ssize :off :long, the ABI's long; :mode :pid :uid :gid; :addr a guest
;;;; address; :path one of a NUL-terminated name; :open-flags :prot :map-flags :signal, a system's own values;
;;;; :clock; :void a result.

(in-package :os.unix)

(defunix-call "_exit" :ret :void :args ((status :int)))
(defunix-call "fork" :ret :pid :args ())
(defunix-call "read" :ret :ssize :args ((fd :fd) (buf :addr) (count :size)))
(defunix-call "write" :ret :ssize :args ((fd :fd) (buf :addr) (count :size)))
(defunix-call "open" :ret :fd :args ((path :path) (flags :open-flags) (mode :mode)))
(defunix-call "openat" :ret :fd :args ((dirfd :fd) (path :path) (flags :open-flags) (mode :mode)))
(defunix-call "close" :ret :int :args ((fd :fd)))
(defunix-call "lseek" :ret :off :args ((fd :fd) (offset :off) (whence :int)))
(defunix-call "getpid" :ret :pid :args ())
(defunix-call "getppid" :ret :pid :args ())
(defunix-call "getuid" :ret :uid :args ())
(defunix-call "geteuid" :ret :uid :args ())
(defunix-call "getgid" :ret :gid :args ())
(defunix-call "getegid" :ret :gid :args ())
(defunix-call "dup" :ret :fd :args ((fd :fd)))
(defunix-call "dup2" :ret :fd :args ((from :fd) (to :fd)))
(defunix-call "pipe2" :ret :int :args ((fds :addr) (flags :open-flags)))
(defunix-call "fsync" :ret :int :args ((fd :fd)))
(defunix-call "ftruncate" :ret :int :args ((fd :fd) (length :off)))
(defunix-call "unlink" :ret :int :args ((path :path)))
(defunix-call "unlinkat" :ret :int :args ((dirfd :fd) (path :path) (flags :int)))
(defunix-call "mkdir" :ret :int :args ((path :path) (mode :mode)))
(defunix-call "mkdirat" :ret :int :args ((dirfd :fd) (path :path) (mode :mode)))
(defunix-call "rmdir" :ret :int :args ((path :path)))
(defunix-call "chdir" :ret :int :args ((path :path)))
(defunix-call "mmap" :ret :addr
  :args ((addr :addr) (length :size) (prot :prot) (flags :map-flags) (fd :fd) (offset :off)))
(defunix-call "munmap" :ret :int :args ((addr :addr) (length :size)))
(defunix-call "mprotect" :ret :int :args ((addr :addr) (length :size) (prot :prot)))
(defunix-call "fstat" :ret :int :args ((fd :fd) (buf :addr)))
(defunix-call "kill" :ret :int :args ((pid :pid) (signal :signal)))
(defunix-call "nanosleep" :ret :int :args ((request :addr) (remain :addr)))
(defunix-call "clock_gettime" :ret :int :args ((clock :clock) (time :addr)))
