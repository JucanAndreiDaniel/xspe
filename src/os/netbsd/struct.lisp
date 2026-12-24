;;;; struct.lisp - the layouts of NetBSD's structures on the 64-bit little-endian ABIs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; struct stat from sys/sys/stat.h of NetBSD 10.2 [OSGEN-NETBSD] (BSD-3-Clause,
;;;; Copyright (c) 1982, 1986, 1989, 1993 The Regents of the University of California).

(in-package :os.netbsd)

(define-guest-struct netbsd-stat (:order :le)
  (st-dev u64) (st-mode u32) (st-ino u64) (st-nlink u32) (st-uid u32) (st-gid u32) (st-rdev u64) (st-atime s64)
  (st-atime-nsec s64) (st-mtime s64) (st-mtime-nsec s64) (st-ctime s64) (st-ctime-nsec s64) (st-birthtime s64)
  (st-birthtime-nsec s64) (st-size s64) (st-blocks s64) (st-blksize s32) (st-flags u32) (st-gen u32)
  (spare u32 2) (padding u32))

(define-guest-struct netbsd-timespec (:order :le) (tv-sec s64) (tv-nsec s64))
