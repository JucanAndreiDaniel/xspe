;;;; struct.lisp - the layouts of Linux's structures, per ABI, for the little-endian 64-bit ones.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Facts of the binary interface [OSGEN-LINUX]: x86-64's struct stat (arch/x86 uapi asm/stat.h), the generic one
;;;; (asm-generic/stat.h: a64, rv64), and the 64-bit timespec. A 32-bit or big-endian ABI's layout is not declared:
;;;; a call that writes one refuses there.

(in-package :os.linux)

(define-guest-struct linux-x86-64-stat (:order :le)
  (st-dev u64) (st-ino u64) (st-nlink u64) (st-mode u32) (st-uid u32) (st-gid u32) (pad0 u32) (st-rdev u64)
  (st-size s64) (st-blksize s64) (st-blocks s64) (st-atime s64) (st-atime-nsec u64) (st-mtime s64)
  (st-mtime-nsec u64) (st-ctime s64) (st-ctime-nsec u64) (unused s64 3))

(define-guest-struct linux-generic-stat (:order :le)
  (st-dev u64) (st-ino u64) (st-mode u32) (st-nlink u32) (st-uid u32) (st-gid u32) (st-rdev u64) (pad1 u64)
  (st-size s64) (st-blksize s32) (pad2 s32) (st-blocks s64) (st-atime s64) (st-atime-nsec u64) (st-mtime s64)
  (st-mtime-nsec u64) (st-ctime s64) (st-ctime-nsec u64) (unused u32 2))

(define-guest-struct linux-timespec64 (:order :le) (tv-sec s64) (tv-nsec s64))
