;;;; struct.lisp - the layouts of FreeBSD's structures on the 64-bit little-endian ABIs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; struct stat from sys/sys/stat.h of release/15.0.0 [OSGEN-FREEBSD] (BSD-3-Clause,
;;;; Copyright (c) 1982, 1986, 1989, 1993 The Regents of the University of California).

(in-package :os.freebsd)

(define-guest-struct freebsd-stat (:order :le)
  (st-dev u64) (st-ino u64) (st-nlink u64) (st-mode u16) (st-bsdflags s16) (st-uid u32) (st-gid u32)
  (padding1 s32) (st-rdev u64) (st-atime s64) (st-atime-nsec s64) (st-mtime s64) (st-mtime-nsec s64)
  (st-ctime s64) (st-ctime-nsec s64) (st-birthtime s64) (st-birthtime-nsec s64) (st-size s64) (st-blocks s64)
  (st-blksize s32) (st-flags u32) (st-gen u64) (st-filerev u64) (spare u64 9))

(define-guest-struct freebsd-timespec (:order :le) (tv-sec s64) (tv-nsec s64))
