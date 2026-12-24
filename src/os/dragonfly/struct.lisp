;;;; struct.lisp - the layouts of DragonFly BSD's structures on x86-64.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; struct stat from sys/sys/stat.h and struct timespec from sys/sys/_timespec.h of v6.4.2, their field types from
;;;; sys/sys/types.h [OSGEN-DRAGONFLY] (BSD-3-Clause,
;;;; Copyright (c) 1982, 1986, 1989, 1993 The Regents of the University of California).

(in-package :os.dragonfly)

(define-guest-struct dragonfly-stat (:order :le)
  (st-ino u64) (st-nlink u32) (st-dev u32) (st-mode u16) (padding1 u16) (st-uid u32) (st-gid u32) (st-rdev u32)
  (st-atime s64) (st-atime-nsec s64) (st-mtime s64) (st-mtime-nsec s64) (st-ctime s64) (st-ctime-nsec s64)
  (st-size s64) (st-blocks s64) (old-blksize u32) (st-flags u32) (st-gen u32) (lspare s32) (st-blksize s64)
  (qspare2 s64))

(define-guest-struct dragonfly-timespec (:order :le) (tv-sec s64) (tv-nsec s64))
