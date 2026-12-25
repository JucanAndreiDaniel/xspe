;;;; kernel.lisp - libkernel's HLE: memory, time, files under /app0, modules.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What the kernel hands out lies in +kmem-base+..+kmem-end+ and
;;;; +kmem2-base+..+kmem2-end+ (params.lisp): one allocator serves direct
;;;; memory (when it is mapped: DIRECT-MAP), flexible memory and the
;;;; C library's heap (libc.lisp). Time is the guest's own: instructions run
;;;; at 1.6 GHz (the Jaguar's clock), so a run is the same each time.
;;;; Files: "/app0/..." is the game's directory, read-only, by the host's
;;;; file interface (lib/hosts.lisp); the save data mounts ("/savedataN")
;;;; and "/data", the user's folder a homebrew program writes, are host
;;;; directories, written in place ("files" below). Threads and their sleeps are
;;;; thread.lisp's. Names and NIDs as shadPS4's
;;;; src/core/libraries/kernel declares them [SHADPS4]; the errno values are
;;;; FreeBSD's (sys/errno.h), the clocks POSIX's.

(in-package :os.orbis)

(defconstant +hle-data+ (+ +kdata-base+ #x30000))   ; the threads' blocks (thread.lisp)
(defconstant +fd-paths+ (+ +kdata-base+ #x20000))   ; a directory descriptor's host path, +fd-path-max+ bytes each
(defconstant +fd-path-max+ 512)
(defconstant +max-fds+ 64)
(defconstant +fd-first+ 3)

;;; The kernel's range: two bump cursors, and what the program gave back. Each allocation is kept (its
;;; start, size and kind: 0 mapped, given back by munmap; 1 direct memory, by sceKernelReleaseDirectMemory);
;;; a give-back of exactly one frees it, into a list of free blocks (adjacent ones merged; at a cursor's
;;; end it lowers the cursor), which allocations take first (first fit), zeroed as fresh pages are. A
;;; part of one, or an address none started at, frees nothing.
(defconstant +kallocs+ 4096)
(defconstant +kfrees+ 1024)
(declaim (type u64 *kmem-next* *kmem2-next*) (type u32 *ka-count* *kf-count*)
         (type (simple-array u64 (4096)) *ka-start* *ka-len*) (type (simple-array u8 (4096)) *ka-kind*)
         (type (simple-array u64 (1024)) *kf-start* *kf-len*))
(defparameter *kmem-next* +kmem-base+)
(defparameter *kmem2-next* +kmem2-base+)
(defparameter *ka-start* (make-array 4096 :element-type 'u64 :initial-element 0))
(defparameter *ka-len* (make-array 4096 :element-type 'u64 :initial-element 0))
(defparameter *ka-kind* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *ka-count* 0)
(defparameter *kf-start* (make-array 1024 :element-type 'u64 :initial-element 0))
(defparameter *kf-len* (make-array 1024 :element-type 'u64 :initial-element 0))
(defparameter *kf-count* 0)

(defun kmem-zero (p n)
  "N bytes at P zeroed, 8 at a time"
  (declare (type u64 p n))
  (let ((i 0))
    (declare (type u64 i))
    (loop while (<= (+ i 8) n) do (mem-write 64 (+ p i) 0 :le) (setq i (+ i 8)))
    (loop while (< i n) do (mem-write 8 (+ p i) 0) (setq i (+ i 1)))))

(defun kfree-add (p n)
  "the block of N bytes at P free: merged with a free block it touches, or a cursor lowered"
  (declare (type u64 p n))
  (let ((merged 1))
    (declare (type u32 merged))
    ;; merge with the blocks it touches, as long as one does
    (loop while (= merged 1) do
      (setq merged 0)
      (dotimes (i *kf-count*)
        (when (= merged 0)
          (let ((s (aref *kf-start* i)) (l (aref *kf-len* i)))
            (when (or (= (+ s l) p) (= (+ p n) s))
              (setq n (+ n l) p (min p s) merged 1 *kf-count* (- *kf-count* 1))
              (setf (aref *kf-start* i) (aref *kf-start* *kf-count*) (aref *kf-len* i) (aref *kf-len* *kf-count*)))))))
    (cond ((= (+ p n) *kmem-next*) (setq *kmem-next* p))
          ((= (+ p n) *kmem2-next*) (setq *kmem2-next* p))
          ((< *kf-count* +kfrees+)
           (setf (aref *kf-start* *kf-count*) p (aref *kf-len* *kf-count*) n)
           (setq *kf-count* (+ *kf-count* 1))))
    nil))

(defun kmem-free (p n kind)
  "give back the allocation of N bytes at P of KIND -> 1, 0 when none is that"
  (declare (type u64 p n kind))
  (dotimes (i *ka-count* 0)
    (when (and (= (aref *ka-start* i) p) (= (aref *ka-len* i) n) (= (aref *ka-kind* i) kind))
      (setq *ka-count* (- *ka-count* 1))
      (setf (aref *ka-start* i) (aref *ka-start* *ka-count*) (aref *ka-len* i) (aref *ka-len* *ka-count*)
            (aref *ka-kind* i) (aref *ka-kind* *ka-count*))
      (kfree-add p n)
      (return-from kmem-free 1))))

(defun kmem-forget (p n)
  "the allocation at P of N bytes is no longer the program's to give back (it went elsewhere)"
  (declare (type u64 p n))
  (dotimes (i *ka-count*)
    (when (and (= (aref *ka-start* i) p) (= (aref *ka-len* i) n))
      (setq *ka-count* (- *ka-count* 1))
      (setf (aref *ka-start* i) (aref *ka-start* *ka-count*) (aref *ka-len* i) (aref *ka-len* *ka-count*)
            (aref *ka-kind* i) (aref *ka-kind* *ka-count*))
      (return-from kmem-forget nil)))
  nil)

(defun kmem-from-free (size a)
  "SIZE bytes, A-aligned, from the first free block they fit -> the address, zeroed; 0 when none"
  (declare (type u64 size a))
  (dotimes (i *kf-count* 0)
    (let* ((s (aref *kf-start* i)) (l (aref *kf-len* i)) (p (logand (+ s (- a 1)) (lognot (- a 1)))))
      (declare (type u64 s l p))
      (when (<= (+ p size) (+ s l))
        ;; the block less what is taken: its part before P, its part after
        (setq *kf-count* (- *kf-count* 1))
        (setf (aref *kf-start* i) (aref *kf-start* *kf-count*) (aref *kf-len* i) (aref *kf-len* *kf-count*))
        (when (> p s) (kfree-add s (- p s)))
        (when (< (+ p size) (+ s l)) (kfree-add (+ p size) (- (+ s l) (+ p size))))
        (kmem-zero p size)
        (return-from kmem-from-free p)))))

(defun kmem-claim (p n)
  "the N bytes at P taken by a fixed mapping: out of the free blocks"
  (declare (type u64 p n))
  (let ((i 0))
    (declare (type u32 i))
    (loop while (< i *kf-count*) do
      (let ((s (aref *kf-start* i)) (l (aref *kf-len* i)))
        (if (and (< s (+ p n)) (> (+ s l) p))
            (progn
              (setq *kf-count* (- *kf-count* 1))
              (setf (aref *kf-start* i) (aref *kf-start* *kf-count*) (aref *kf-len* i) (aref *kf-len* *kf-count*))
              (when (< s p) (kfree-add s (- p s)))
              (when (> (+ s l) (+ p n)) (kfree-add (+ p n) (- (+ s l) (+ p n)))))
            (setq i (+ i 1))))))
  nil)

(defun kmem-alloc (size align)
  "SIZE bytes of the kernel's range, ALIGN-aligned (a power of two) -> the address, 0 when full: a free
   block first, else more than 256 MiB from its second part, the rest from its first (each the other when
   it is full); kept, kind 0 (mapped)"
  (declare (type u64 size align))
  (let* ((a (max align 16))
         (p0 (kmem-from-free size a))
         (p1 (logand (+ *kmem-next* (- a 1)) (lognot (- a 1))))
         (p2 (logand (+ *kmem2-next* (- a 1)) (lognot (- a 1))))
         (fit1 (<= (+ p1 size) +kmem-end+)) (fit2 (<= (+ p2 size) +kmem2-end+))
         (p (cond ((/= p0 0) p0)
                  ((and fit1 (or (<= size #x10000000) (not fit2))) (setq *kmem-next* (+ p1 size)) p1)
                  (fit2 (setq *kmem2-next* (+ p2 size)) p2)
                  (t 0))))
    (declare (type u64 a p0 p1 p2 p))
    (if (= p 0)
        (let ((free 0))
          (declare (type u64 free))
          (dotimes (i *kf-count*) (setq free (+ free (aref *kf-len* i))))
          (say 1 "kernel: no memory for " (hex size 8) " bytes: cursors " (hex *kmem-next* 8) " " (hex *kmem2-next* 8)
               ", " (udec *kf-count*) " free blocks of " (hex free 8) " bytes, " (udec *ka-count*) " allocations")
          ;; the allocations of 16 MiB or more: what holds the range
          (dotimes (i *ka-count*)
            (when (>= (aref *ka-len* i) #x1000000)
              (say 1 "kernel:   " (hex (aref *ka-start* i) 8) " " (hex (aref *ka-len* i) 8)
                   " kind " (udec (aref *ka-kind* i)) " (0 mapped, 1 direct)"))))
        (when (< *ka-count* +kallocs+)
          (setf (aref *ka-start* *ka-count*) p (aref *ka-len* *ka-count*) size (aref *ka-kind* *ka-count*) 0)
          (setq *ka-count* (+ *ka-count* 1))))
    p))

(defun set-errno (e)
  (declare (type u64 e))
  (mem-write 32 (errno-ea) e :le)
  e)

;; the guest's clock: *cpu-insns* at 1.6 GHz
(defun guest-usec () (floor *cpu-insns* 1600))
(defun guest-nsec () (floor (* *cpu-insns* 5) 8))

(defhle "libkernel" "__error" :ret :addr :args () (errno-ea))
(defhle "libkernel" "sceKernelIsNeoMode" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelGetCpumode" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelGetProcessTime" :ret :u64 :args () (guest-usec))
(defhle "libkernel" "sceKernelReadTsc" :ret :u64 :args () *cpu-insns*)
(defhle "libkernel" "sceKernelGetTscFrequency" :ret :u64 :args () 1600000000)
;; the process time counter: the guest's clock, the instructions since the process began, at the rate it
;; reports, as the time-stamp counter is
(defhle "libkernel" "sceKernelGetProcessTimeCounter" :ret :u64 :args () *cpu-insns*)
(defhle "libkernel" "sceKernelGetProcessTimeCounterFrequency" :ret :u64 :args () 1600000000)

;; struct timespec {tv_sec, tv_nsec}, struct timeval {tv_sec, tv_usec}
(defun put-timespec (ea)
  (declare (type u64 ea))
  (let ((ns (guest-nsec)))
    (mem-write 64 ea (floor ns 1000000000) :le)
    (mem-write 64 (+ ea 8) (mod ns 1000000000) :le))
  0)
(defun put-timeval (ea)
  (declare (type u64 ea))
  (let ((us (guest-usec)))
    (mem-write 64 ea (floor us 1000000) :le)
    (mem-write 64 (+ ea 8) (mod us 1000000) :le))
  0)
(defhle "libkernel" "sceKernelClockGettime" :ret :i32 :args ((clock :i32) (tp :addr)) (put-timespec tp))
(defhle "libkernel" "clock_gettime" :ret :i32 :args ((clock :i32) (tp :addr)) (put-timespec tp))
(defhle "libkernel" "sceKernelGettimeofday" :ret :i32 :args ((tv :addr)) (put-timeval tv))
(defhle "libkernel" "gettimeofday" :ret :i32 :args ((tv :addr) (tz :addr)) (if (= tv 0) 0 (put-timeval tv)))
;; The console has no time zone here: the local time is UTC, no daylight saving. struct timezone
;; {minuteswest s32, dsttime s32}; SceKernelTimesec {t s64, westsec u32, dstsec u32}.
;; (local reserved *utc *tz *dstsec): TZ NULL is EINVAL; (utc *local *timesec *dstsec): any output may be
;; NULL. [KYTYPS5] src/kernel/pthread.cpp (the arguments, the EINVAL)
(defhle "libkernel" "sceKernelConvertLocaltimeToUtc" :ret :i32 :args ((local :i64) (reserved :i64) (utc :addr) (tz :addr) (dst :addr))
  (if (= tz 0)
      (kerr -22)
      (progn (mem-write 64 tz 0 :le)
             (unless (= utc 0) (mem-write 64 utc local :le))
             (unless (= dst 0) (mem-write 32 dst 0 :le))
             0)))
(defhle "libkernel" "sceKernelConvertUtcToLocaltime" :ret :i32 :args ((utc :i64) (local :addr) (ts :addr) (dst :addr))
  (unless (= local 0) (mem-write 64 local utc :le))
  (unless (= ts 0) (mem-write 64 ts utc :le) (mem-write 64 (+ ts 8) 0 :le))
  (unless (= dst 0) (mem-write 64 dst 0 :le))
  0)
;; libSceRtc's tick: microseconds since 0001-01-01, the realtime clock's (here the guest's) plus
;; #xDCBFFEFF2BC000, the Unix epoch's; no tick, #x7FFEF9FE (shadPS4's rtc.cpp, rtc.h, rtc_error.h [SHADPS4])
(defhle "libSceRtc" "sceRtcGetCurrentTick" :ret :i32 :args ((tick :addr))
  (if (= tick 0)
      #x7FFEF9FE
      (progn (mem-write 64 tick (+ (guest-usec) #xDCBFFEFF2BC000) :le) 0)))
;;; ---- memory ---------------------------------------------------------------------------------

(defhle "libkernel" "sceKernelGetDirectMemorySize" :ret :usize :args () +direct-memory-size+)

;;; The direct memory allocated, as sceKernelDirectMemoryQuery reports it: each block's offset,
;;; length and memory type. The query (offset flags *info size): the block holding the offset (flags
;;; 0) or that or the next one (1); info {start, end: offsets; memory type, s32} of 24 bytes; no
;;; block, EACCES ([KYTYPS5] src/kernel/memory.cpp). Releasing removes one.
;;; An allocation takes offsets only (a bump of its own, lowered when the last is released); a block
;;; takes memory when it is first mapped: at the address MAP_FIXED (#x10) names (a range the program
;;; reserved, as Unity does for each block), else of the kernel's range (its own, given back on
;;; release). A block mapped at a second address (MAP_FIXED at another address, or a second non-fixed
;;; map of an already-mapped part) aliases the primary backing pages with HOST-FMEM-ALIAS, and
;;; munmap/release unaliases the extra view with HOST-FMEM-UNALIAS.
(defconstant +dblocks+ 512)
(declaim (type (simple-array u64 (512)) *db-start* *db-len* *db-addr*) (type (simple-array u32 (512)) *db-type*)
         (type (simple-array u8 (512)) *db-own* *db-shared*) (type u32 *db-count*) (type u64 *dm-next*))
(defparameter *db-start* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *db-len* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *db-type* (make-array 512 :element-type 'u32 :initial-element 0))
(defparameter *db-addr* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *db-own* (make-array 512 :element-type 'u8 :initial-element 0))
(defparameter *db-shared* (make-array 512 :element-type 'u8 :initial-element 0))
(defparameter *db-count* 0)
(defparameter *dm-next* 0)

(defun direct-alloc (len align type out)
  "LEN bytes of direct memory, ALIGN-aligned, of memory TYPE; their offset to *OUT -> 0 or EAGAIN"
  (declare (type u64 len align type out))
  (let* ((a (max #x4000 align)) (off (logand (+ *dm-next* (- a 1)) (lognot (- a 1)))))
    (declare (type u64 a off))
    (if (>= *db-count* +dblocks+)
        #x80020009                       ; SCE_KERNEL_ERROR_EAGAIN
        (let ((i *db-count*))
          (setf (aref *db-start* i) off (aref *db-len* i) len (aref *db-type* i) (wrap 32 type)
                (aref *db-addr* i) 0 (aref *db-own* i) 0 (aref *db-shared* i) 0)
          (setq *db-count* (+ i 1) *dm-next* (+ off len))
          (mem-write 64 out off :le)
          0))))

(defun direct-block (offset)
  "the block holding OFFSET -> its index, or -1"
  (declare (type u64 offset))
  (dotimes (i *db-count* -1)
    (when (and (<= (aref *db-start* i) offset) (< offset (+ (aref *db-start* i) (aref *db-len* i))))
      (return-from direct-block i))))

(defun direct-query (offset flags info size)
  "query direct memory block holding OFFSET (FLAGS 0) or at/after it (FLAGS 1) into 24-byte INFO"
  (declare (type u64 offset flags info size))
  (let ((r -1))
    (declare (type (signed-byte 32) r))
    (dotimes (i *db-count*)
      (when (and (> (+ (aref *db-start* i) (aref *db-len* i)) offset)
                 (or (= flags 1) (<= (aref *db-start* i) offset))
                 (or (< r 0) (< (aref *db-start* i) (aref *db-start* r))))
        (setq r i)))
    (cond ((or (= info 0) (/= size 24) (> flags 1) (logbitp 63 offset)) #x80020016)   ; EINVAL
          ((< r 0) #x8002000D)                                                        ; EACCES
          (t (mem-write 64 info (aref *db-start* r) :le)
             (mem-write 64 (+ info 8) (+ (aref *db-start* r) (aref *db-len* r)) :le)
             (mem-write 32 (+ info 16) (aref *db-type* r) :le)
             (mem-write 32 (+ info 20) 0 :le)
             0))))

;; (start end len align type *out): the range's offset (its address less +kmem-base+)
(defhle "libkernel" "sceKernelAllocateDirectMemory" :ret :i32 :args ((start :i64) (end :i64) (len :usize) (align :usize) (type :i32) (out :addr))
  (direct-alloc len align type out))
(defhle "libkernel" "sceKernelAllocateDirectMemory2" :ret :i32 :args ((start :i64) (end :i64) (len :usize) (align :usize) (type :i32) (out :addr))
  (direct-alloc len align type out))
;; (len align type *out): the same, anywhere in the direct memory
(defhle "libkernel" "sceKernelAllocateMainDirectMemory" :ret :i32 :args ((len :usize) (align :usize) (type :i32) (out :addr))
  (direct-alloc len align type out))

(defhle "libkernel" "sceKernelDirectMemoryQuery" :ret :i32 :args ((offset :i64) (flags :i32) (info :addr) (size :usize))
  (direct-query offset flags info size))
(defhle "libkernel" "sceKernelDirectMemoryQueryForId" :ret :i32 :args ((id :i32) (offset :i64) (flags :i32) (info :addr) (size :usize))
  (direct-query offset flags info size))
;; (*size): the flexible memory the process is given, the first part of the kernel's range
(defhle "libkernel" "sceKernelConfiguredFlexibleMemorySize" :ret :i32 :args ((out :addr))
  (mem-write 64 out (- +kmem-end+ +kmem-base+) :le)
  0)
;; (addr *start *end): the thread stacks' range when ADDR lies in it, else 0 and 0
(defhle "libkernel" "sceKernelIsStack" :ret :i32 :args ((addr :addr) (start :addr) (end :addr))
  (let ((in (and (>= addr +stack-base+) (< addr +stack-end+))))
    (when (/= start 0) (mem-write 64 start (if in +stack-base+ 0) :le))
    (when (/= end 0) (mem-write 64 end (if in +stack-end+ 0) :le))
    0))
;; no sanitizer: none enabled, no replacement functions
(defhle "libkernel" "sceKernelIsAddressSanitizerEnabled" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelGetSanitizerMallocReplace" :ret :addr :args () 0)
(defhle "libkernel" "sceKernelGetSanitizerNewReplace" :ret :addr :args () 0)
(defhle "libkernel" "sceKernelGetSanitizerMallocReplaceExternal" :ret :addr :args () 0)
(defhle "libkernel" "sceKernelGetSanitizerNewReplaceExternal" :ret :addr :args () 0)
;; console model and sandbox predicates: CEX retail unit inside sandbox, no Neo/Trinity/DevKit/debugger
(defhle "libkernel" "sceKernelHasNeoMode" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsAuthenticNeo" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsAuthenticTrinity" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsCEX" :ret :i32 :args () 1)
(defhle "libkernel" "sceKernelIsGenuineCEX" :ret :i32 :args () 1)
(defhle "libkernel" "sceKernelIsDevKit" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsGenuineDevKit" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsTestKit" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsGenuineTestKit" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsDebuggerAttached" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelIsInSandbox" :ret :i32 :args () 1)
(defhle "libkernel" "sceKernelGetPhysPageSize" :ret :i32 :args ((addr :addr) (out :addr))
  (if (= out 0) #x80020016 (progn (mem-write 64 out #x4000 :le) 0)))

;;; The ranges a program mapped or reserved, as sceKernelVirtualQuery reports them (a program walks
;;; them, asking each time for the range at or after an address). A range is its start and end, its
;;; direct memory offset, protection and kind; its name is the guest's string the call named (32
;;; bytes at most), 0 when none. Unmapping one at its start removes it (and gives its memory back when it
;;; is one allocation: KMEM-FREE).
;;; struct SceKernelVirtualQueryInfo (72 bytes): start 0, end 8, offset 16, protection 24 (s32),
;;; memory type 28, the bits flexible 0, direct 1, stack 2, pooled 3, committed 4 at 32, the name at
;;; 36 (32 bytes); the flags 0 (the range holding the address) and 1 (that, or the next one); no
;;; range, EACCES ([KYTYPS5] src/kernel/memory.h, memory.cpp).
(defconstant +vranges+ 512)
(defconstant +vr-flexible+ 0)
(defconstant +vr-direct+ 1)
(defconstant +vr-reserved+ 2)
(declaim (type (simple-array u64 (512)) *vr-start* *vr-end* *vr-offset* *vr-name*)
         (type (simple-array u32 (512)) *vr-prot* *vr-kind*)
         (type (simple-array u8 (512)) *vr-alias*) (type u32 *vr-count*))
(defparameter *vr-start* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *vr-end* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *vr-offset* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *vr-name* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *vr-prot* (make-array 512 :element-type 'u32 :initial-element 0))
(defparameter *vr-kind* (make-array 512 :element-type 'u32 :initial-element 0))
(defparameter *vr-alias* (make-array 512 :element-type 'u8 :initial-element 0))
(defparameter *vr-count* 0)

(defun vrange-add-ex (start len offset prot kind name aliased)
  "record the range of LEN bytes at START (the last one dropped when the table is full)"
  (declare (type u64 start len offset prot kind name aliased))
  (when (and (/= start 0) (/= len 0))
    (let ((i (min *vr-count* (- +vranges+ 1))))
      (setf (aref *vr-start* i) start (aref *vr-end* i) (+ start len) (aref *vr-offset* i) offset
            (aref *vr-prot* i) (wrap 32 prot) (aref *vr-kind* i) (wrap 32 kind) (aref *vr-name* i) name
            (aref *vr-alias* i) (wrap 8 aliased))
      (setq *vr-count* (min +vranges+ (+ i 1)))))
  nil)

(defun vrange-add (start len offset prot kind name)
  (declare (type u64 start len offset prot kind name))
  (vrange-add-ex start len offset prot kind name 0))

(defun vrange-overlaps-p (start len)
  "1 when any mapped (non-reserved) virtual range overlaps [START, START + LEN), 0 otherwise"
  (declare (type u64 start len))
  (let ((end (+ start len)))
    (declare (type u64 end))
    (dotimes (i *vr-count* 0)
      (when (and (/= (aref *vr-kind* i) +vr-reserved+) (< (aref *vr-start* i) end) (> (aref *vr-end* i) start))
        (return-from vrange-overlaps-p 1)))))

(defun vrange-find (addr next)
  "the range holding ADDR, or (NEXT 1) the first that ends after it -> its index, or -1"
  (declare (type u64 addr next))
  (let ((r -1))
    (declare (type (signed-byte 32) r))
    (dotimes (i *vr-count*)
      (when (and (> (aref *vr-end* i) addr) (or (= next 1) (<= (aref *vr-start* i) addr))
                 (or (< r 0) (< (aref *vr-start* i) (aref *vr-start* r))))
        (setq r i)))
    r))

(defun vrange-set-prot (addr len prot)
  "update protection on virtual ranges overlapping [ADDR, ADDR + LEN)"
  (declare (type u64 addr len prot))
  (let ((end (+ addr len)))
    (declare (type u64 end))
    (dotimes (i *vr-count*)
      (when (and (< (aref *vr-start* i) end) (> (aref *vr-end* i) addr))
        (setf (aref *vr-prot* i) (wrap 32 prot)))))
  0)

(defun kmem-unmap (addr len)
  "munmap: the range at ADDR forgotten (unaliased when it is a second view of direct memory); the
   allocation of LEN bytes (or LEN to whole pages) there, mapped memory, given back -> 0"
  (declare (type u64 addr len))
  ;; prefer a mapped (non-reserved) entry at ADDR over a reserved placeholder at the same start
  (let ((hit -1))
    (declare (type (signed-byte 32) hit))
    (dotimes (i *vr-count*)
      (when (= (aref *vr-start* i) addr)
        (when (or (< hit 0) (/= (aref *vr-kind* i) +vr-reserved+))
          (setq hit i))
        (when (/= (aref *vr-kind* i) +vr-reserved+) (return))))
    (when (>= hit 0)
      (let ((aliased (aref *vr-alias* hit)) (vlen (- (aref *vr-end* hit) (aref *vr-start* hit))))
        (declare (type u64 vlen))
        (setq *vr-count* (- *vr-count* 1))
        (setf (aref *vr-start* hit) (aref *vr-start* *vr-count*) (aref *vr-end* hit) (aref *vr-end* *vr-count*)
              (aref *vr-offset* hit) (aref *vr-offset* *vr-count*) (aref *vr-name* hit) (aref *vr-name* *vr-count*)
              (aref *vr-prot* hit) (aref *vr-prot* *vr-count*) (aref *vr-kind* hit) (aref *vr-kind* *vr-count*)
              (aref *vr-alias* hit) (aref *vr-alias* *vr-count*))
        (when (= aliased 1)
          (let ((ulen (if (= len 0) vlen len)))
            (declare (type u64 ulen))
            (when (= (logand (logior addr ulen) #xFFF) 0)
              (host-fmem-unalias (wrap 32 addr) (wrap 32 ulen))))))))
  (when (= (kmem-free addr len 0) 0)
    (kmem-free addr (logand (+ len #x3FFF) (lognot #x3FFF)) 0))
  0)

(defhle "libkernel" "sceKernelVirtualQuery" :ret :i32 :args ((addr :addr) (flags :i32) (info :addr) (size :u64))
  (let ((i (if (or (= info 0) (/= size 72) (> flags 1)) -2 (vrange-find addr flags))))
    (cond ((= i -2) #x80020016)                                  ; EINVAL
          ((< i 0) #x8002000D)                                   ; EACCES
          (t (let ((k (aref *vr-kind* i)) (name (aref *vr-name* i)))
               (guest-zero (wrap 32 info) 72)
               (mem-write 64 info (aref *vr-start* i) :le)
               (mem-write 64 (+ info 8) (aref *vr-end* i) :le)
               (mem-write 64 (+ info 16) (aref *vr-offset* i) :le)
               (mem-write 32 (+ info 24) (aref *vr-prot* i) :le)
               (mem-write 32 (+ info 32) (case k (0 #b10001) (1 #b10010) (t 0)) :le)
               (when (/= name 0)
                 (guest-move (wrap 32 (+ info 36)) (wrap 32 name) (cstr-len (wrap 32 name) 31)))
               0)))))

;; (addr flags *info size): queries virtual ranges and loaded module images alike ([SHADPS4] memory.cpp)
(defhle "libkernel" "sceKernelVirtualQueryAll" :ret :i32 :args ((addr :addr) (flags :i32) (info :addr) (size :usize))
  (if (or (= info 0) (/= size 72) (> flags 1))
      #x80020016
      (let ((vi (vrange-find addr flags)) (mi -1) (mstart #xFFFFFFFFFFFFFFFF) (mend 0) (mprot 5) (mname 0) (mnlen 0))
        (declare (type (signed-byte 32) vi mi) (type u64 mstart mend mprot mname) (type u32 mnlen))
        (dotimes (m *mod-count*)
          (let ((b (aref *mod-base* m)) (e (aref *mod-end* m)))
            (declare (type u64 b e))
            (when (and (> e addr) (or (= flags 1) (<= b addr)) (< b mstart))
              (setq mi m mstart b mend e mprot 5 mname (aref *mod-name* m) mnlen (aref *mod-namelen* m)))))
        (let ((use-vr (and (>= vi 0) (or (< mi 0) (<= (aref *vr-start* vi) mstart)))))
          (cond (use-vr
                 (let ((k (aref *vr-kind* vi)) (name (aref *vr-name* vi)))
                   (guest-zero (wrap 32 info) 72)
                   (mem-write 64 info (aref *vr-start* vi) :le)
                   (mem-write 64 (+ info 8) (aref *vr-end* vi) :le)
                   (mem-write 64 (+ info 16) (aref *vr-offset* vi) :le)
                   (mem-write 32 (+ info 24) (aref *vr-prot* vi) :le)
                   (mem-write 32 (+ info 32) (case k (0 #b10001) (1 #b10010) (t 0)) :le)
                   (when (/= name 0)
                     (guest-move (wrap 32 (+ info 36)) (wrap 32 name) (cstr-len (wrap 32 name) 31)))
                   0))
                ((>= mi 0)
                 (guest-zero (wrap 32 info) 72)
                 (mem-write 64 info mstart :le)
                 (mem-write 64 (+ info 8) mend :le)
                 (mem-write 32 (+ info 24) mprot :le)
                 (mem-write 32 (+ info 32) #b10000 :le)
                 (when (and (/= mname 0) (> mnlen 0))
                   (guest-move (wrap 32 (+ info 36)) (wrap 32 mname) (min 31 mnlen)))
                 0)
                (t #x8002000D))))))

;; (addr): 1 when ADDR lies in a mapped/reserved range, loaded module, stack, or kernel data area, else 0
(defhle "libkernel" "sceKernelIsAddressSpace" :ret :i32 :args ((addr :addr))
  (let ((in (if (or (>= (vrange-find addr 0) 0)
                    (and (>= addr +stack-base+) (< addr +stack-end+))
                    (and (>= addr +kdata-base+) (< addr (+ +kdata-base+ #x100000))))
                1 0)))
    (declare (type u32 in))
    (when (= in 0)
      (dotimes (m *mod-count*)
        (when (and (>= addr (aref *mod-base* m)) (< addr (aref *mod-end* m))) (setq in 1))))
    in))

;; (*addr len flags align): a range of addresses kept for later fixed mappings; MAP_FIXED (#x10)
;; takes *addr as it is
(defhle "libkernel" "sceKernelReserveVirtualRange" :ret :i32 :args ((addr :addr) (len :usize) (flags :i32) (align :usize))
  (let ((p (if (and (logbitp 4 flags) (/= (mem-read 64 addr :le) 0))
               (progn (kmem-claim (mem-read 64 addr :le) len) (mem-read 64 addr :le))
               (kmem-alloc len (if (= align 0) #x4000 align)))))
    (if (= p 0)
        #x8002000C
        (progn (mem-write 64 addr p :le) (vrange-add p len 0 0 +vr-reserved+ 0) 0))))
;; (addr len name): the name of a range
(defhle "libkernel" "sceKernelSetVirtualRangeName" :ret :i32 :args ((addr :addr) (len :u64) (name :addr))
  (let ((i (vrange-find addr 0)))
    (when (>= i 0) (setf (aref *vr-name* i) name))
    0))

(defun direct-share-block (i)
  "share block I's kernel-owned backing range once so sub-range aliases reuse one host shared range"
  (declare (type (signed-byte 32) i))
  (when (and (>= i 0) (= (aref *db-own* i) 1) (= (aref *db-shared* i) 0)
             (= (logand (logior (aref *db-addr* i) (aref *db-len* i)) #xFFF) 0))
    (host-fmem-share (wrap 32 (aref *db-addr* i)) (wrap 32 (aref *db-len* i)))
    (setf (aref *db-shared* i) 1))
  nil)

(defun direct-map (addr len prot flags offset align name)
  "map LEN bytes of direct memory from OFFSET (MAP_FIXED: at *ADDR); the address to *ADDR -> 0, or
   ENOMEM"
  (declare (type u64 addr len prot flags offset align name))
  (let* ((i (direct-block offset)) (want (mem-read 64 addr :le)) (fixed (and (logbitp 4 flags) (/= want 0)))
         (p 0) (aliased 0))
    (declare (type (signed-byte 32) i) (type u64 want p aliased))
    (cond ((< i 0)
           ;; no block of ours: memory of its own
           (setq p (if fixed (progn (kmem-claim want len) want) (kmem-alloc len (max #x4000 align)))))
          ((/= (aref *db-addr* i) 0)
           (let ((orig (+ (aref *db-addr* i) (- offset (aref *db-start* i)))))
             (declare (type u64 orig))
             (cond ((and fixed (/= orig want))
                    (kmem-claim want len)
                    (direct-share-block i)
                    (when (= (logand (logior want orig len) #xFFF) 0)
                      (host-fmem-alias (wrap 32 want) (wrap 32 orig) (wrap 32 len)))
                    (setq p want aliased 1))
                   ((and (not fixed) (= (vrange-overlaps-p orig len) 1))
                    (setq p (kmem-alloc len (max #x4000 align)))
                    (when (/= p 0)
                      (direct-share-block i)
                      (when (= (logand (logior p orig len) #xFFF) 0)
                        (host-fmem-alias (wrap 32 p) (wrap 32 orig) (wrap 32 len)))
                      (setq aliased 1)))
                   (t (setq p orig)))))
          (fixed
           (kmem-claim want len)
           (setq p want)
           (setf (aref *db-addr* i) (- want (- offset (aref *db-start* i)))))
          (t
           (let ((base (kmem-alloc (aref *db-len* i) (max #x4000 align))))
             (when (/= base 0)
               (when (> *ka-count* 0) (setf (aref *ka-kind* (- *ka-count* 1)) 1))   ; given back by its release
               (setf (aref *db-addr* i) base (aref *db-own* i) 1)
               (setq p (+ base (- offset (aref *db-start* i))))))))
    (say 2 "kernel: direct map offset " (hex offset 8) " len " (hex len 8) " flags " (hex flags 1)
         " want " (hex want 8) " -> " (hex p 8) " alias " (udec aliased))
    (if (= p 0)
        #x8002000C                                               ; ENOMEM
        (progn (mem-write 64 addr p :le) (vrange-add-ex p len offset prot +vr-direct+ name aliased) 0))))

;; (*addr len prot flags offset align): DIRECT-MAP
(defhle "libkernel" "sceKernelMapDirectMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (offset :i64) (align :usize))
  (direct-map addr len prot flags offset align 0))
(defhle "libkernel" "sceKernelInternalMapDirectMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (offset :i64) (align :usize))
  (direct-map addr len prot flags offset align 0))
(defhle "libkernel" "sceKernelMapNamedDirectMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (offset :i64) (align :usize) (name-arg :addr))
  (direct-map addr len prot flags offset align (stack-arg 0)))
(defhle "libkernel" "sceKernelInternalMapNamedDirectMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (offset :i64) (align :usize) (name-arg :addr))
  (direct-map addr len prot flags offset align name-arg))
(defhle "libkernel" "sceKernelProtectDirectMemory" :ret :i32 :args ((start :i64) (len :usize) (prot :i32))
  (let ((end (+ start len)))
    (declare (type u64 end))
    (dotimes (i *vr-count*)
      (when (and (= (aref *vr-kind* i) +vr-direct+)
                 (< (aref *vr-offset* i) end)
                 (> (+ (aref *vr-offset* i) (- (aref *vr-end* i) (aref *vr-start* i))) start))
        (setf (aref *vr-prot* i) (wrap 32 prot)))))
  0)
(defun direct-release (start len)
  "the direct memory block at offset START given back (its memory, when it is the kernel range's own);
   out of the query's blocks"
  (declare (type u64 start len) (ignorable len))
  (dotimes (i *db-count*)
    (when (= (aref *db-start* i) start)
      (let ((bend (+ start (aref *db-len* i))))
        (declare (type u64 bend))
        (dotimes (j *vr-count*)
          (when (and (= (aref *vr-kind* j) +vr-direct+) (= (aref *vr-alias* j) 1)
                     (>= (aref *vr-offset* j) start) (< (aref *vr-offset* j) bend))
            (let ((vs (aref *vr-start* j)) (vl (- (aref *vr-end* j) (aref *vr-start* j))))
              (declare (type u64 vs vl))
              (when (= (logand (logior vs vl) #xFFF) 0)
                (host-fmem-unalias (wrap 32 vs) (wrap 32 vl))))
            (setf (aref *vr-alias* j) 0)))
        (when (= (aref *db-own* i) 1) (kmem-free (aref *db-addr* i) (aref *db-len* i) 1))
        (when (= bend *dm-next*) (setq *dm-next* start))
        (setq *db-count* (- *db-count* 1))
        (setf (aref *db-start* i) (aref *db-start* *db-count*) (aref *db-len* i) (aref *db-len* *db-count*)
              (aref *db-type* i) (aref *db-type* *db-count*) (aref *db-addr* i) (aref *db-addr* *db-count*)
              (aref *db-own* i) (aref *db-own* *db-count*) (aref *db-shared* i) (aref *db-shared* *db-count*))
        (return-from direct-release 0))))
  0)
(defhle "libkernel" "sceKernelCheckedReleaseDirectMemory" :ret :i32 :args ((start :i64) (len :usize)) (direct-release start len))
(defhle "libkernel" "sceKernelReleaseDirectMemory" :ret :i32 :args ((start :i64) (len :usize)) (direct-release start len))
(defhle "libkernel" "sceKernelMunmap" :ret :i32 :args ((addr :u64) (len :usize)) (kmem-unmap addr len))

;; (*addr len prot flags): fresh pages
(defhle "libkernel" "sceKernelMapFlexibleMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ 0)
    (if (= p 0) #x8002000C 0)))      ; SCE_KERNEL_ERROR_ENOMEM
;; (*addr len prot flags name): the same, named
(defhle "libkernel" "sceKernelMapNamedFlexibleMemory" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (name :addr))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ name)
    (if (= p 0) #x8002000C 0)))

;; (*addr len prot flags name): the system's own call under MapNamedFlexibleMemory; its flag #x8000 (a
;; system mapping) changes nothing here
(defhle "libkernel" "sceKernelMapNamedFlexibleMemoryInternal" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (name :addr))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ name)
    (if (= p 0) #x8002000C 0)))
(defhle "libkernel" "sceKernelMapFlexibleMemoryInternal" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ 0)
    (if (= p 0) #x8002000C 0)))
(defhle "libkernel" "sceKernelMapFlexibleMemoryInternal2" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ 0)
    (if (= p 0) #x8002000C 0)))
(defhle "libkernel" "sceKernelMapNamedFlexibleMemoryInternal2" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (name :addr))
  (let ((p (kmem-alloc len #x4000)))
    (mem-write 64 addr p :le)
    (vrange-add p len 0 prot +vr-flexible+ name)
    (if (= p 0) #x8002000C 0)))
(defhle "libkernel" "sceKernelMlockall" :ret :i32 :args ((how :i32))
  (if (or (= how 0) (/= (logand how (lognot 3)) 0)) #x80020016 0))
(defhle "libkernel" "sceKernelMsync" :ret :i32 :args ((addr :addr) (len :usize) (flags :i32)) 0)

;;; ---- files ----------------------------------------------------------------------------------
;;; Two kinds of descriptor. The game's directory ("/app0/...") is read-only, through the host's
;;; file interface (lib/hosts.lisp: each file read whole into the host's memory). A writable mount
;;; ("/savedata0" .. "/savedata15": savedata.lisp mounts them; "/data", always there) is a directory
;;; of the platform's file system on the host (the host-fs functions, below --fs-root, as the PS3's
;;; lv2 uses them), read and written in place. A descriptor keeps its kind, its host handle (+1, 0 when free), its
;;; position and (an /app0 file's) size. A directory of a writable mount opened with no write flag is
;;; a descriptor of its own (+fd-dirent+), its host path kept at +fd-paths+ for getdents, its position
;;; the next entry. Flags and errno values FreeBSD's (sys/fcntl.h, sys/errno.h).

;; the platform's guest file system (unix: below --fs-root; the PS3's src/sys/ps3/lv2/hosts.lisp
;; and fsdir.lisp declare them with their reference implementations, declared again here)
(defhost host-fs-open ((path u32) (len u32) (flags u32)) s32 -1)
(defhost host-fs-close ((h u32)) s32 0)
(defhost host-fs-read ((h u32) (ea u32) (n u64)) s64 0)
(defhost host-fs-write ((h u32) (ea u32) (n u64)) s64 n)
(defhost host-fs-seek ((h u32) (off s64) (whence u32)) s64 off)
(defhost host-fs-size ((h u32)) s64 0)
(defhost host-fs-stat ((path u32) (len u32)) s64 -1)
(defhost host-fs-mkdir ((path u32) (len u32)) s32 0)
(defhost host-fs-unlink ((path u32) (len u32)) s32 -1)
(defhost host-fs-dirent ((path u32) (len u32) (index u32) (name u32) (max u32)) s32 -1)
(defconstant +host-fs-isdir+ -3)        ; host-fs-stat, -open: a directory
(defconstant +host-fs-dirent-dir+ #x10000)

(declaim (type (simple-array u64 (64)) *fd-host* *fd-pos* *fd-size* *fd-kind*))
(defparameter *fd-host* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *fd-pos* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *fd-size* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *fd-kind* (make-array 64 :element-type 'u64 :initial-element 0))
(defconstant +fd-app+ 0)
(defconstant +fd-fs+ 1)
(defconstant +fd-dirent+ 3)              ; a directory of a writable mount (getdents)
(defconstant +fd-sock+ 2)                ; a socket (net.lisp): the network state's id + 1

;; the writable mounts: "/savedataN" is the host-fs directory kept at *mount-path* + 256 N (its
;; length in *mount-len*, 0 when not mounted); "/data" is mount +data-mount+, past them, the host-fs
;; directory "/ps4/data", made the first time a path names it; "/temp0" (libSceAppContent's temporary
;; data) is mount +temp-mount+, the host-fs directory "/ps5/temp0", made the same way and kept from run
;; to run as "/data" is. *MOUNT-LEN* has a row for each fixed mount too (always 0), so that a caller that
;; unmounts what MOUNT-OF names cannot reach past it.
(defconstant +max-mounts+ 16)
(defconstant +data-mount+ 16)
(defconstant +temp-mount+ 17)
(declaim (type u32 *data-made* *temp-made*))
(defparameter *data-made* 0)
(defparameter *temp-made* 0)
(declaim (type (simple-array u32 (18)) *mount-len*) (type (simple-array u8 (4096)) *mount-path*)
         (type u32 *app-path-len*))
(defparameter *mount-len* (make-array 18 :element-type 'u32 :initial-element 0))
(defparameter *mount-path* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *app-path-len* 0)

(defun mount-set (n ea len)
  "mount N is the host-fs directory named by the LEN bytes at guest EA (LEN 0: unmounted)"
  (declare (type u32 n len) (type u64 ea))
  (dotimes (i (min len 255)) (setf (aref *mount-path* (+ (* 256 n) i)) (mem-read 8 (+ ea i))))
  (setf (aref *mount-len* n) (min len 255))
  nil)

(defun data-make ()
  "the host-fs directory of \"/data\", made once"
  (when (= *data-made* 0)
    (let* ((top *stage-top*) (buf (stage-alloc 16)) (n (put-literal buf "/ps4")))
      (host-fs-mkdir (wrap 32 buf) n)
      (host-fs-mkdir (wrap 32 buf) (+ n (put-literal (+ buf n) "/data")))
      (setq *stage-top* top *data-made* 1)))
  nil)

(defun temp-make ()
  "the host-fs directory of \"/temp0\", made once"
  (when (= *temp-made* 0)
    (let* ((top *stage-top*) (buf (stage-alloc 16)) (n (put-literal buf "/ps5")))
      (host-fs-mkdir (wrap 32 buf) n)
      (host-fs-mkdir (wrap 32 buf) (+ n (put-literal (+ buf n) "/temp0")))
      (setq *stage-top* top *temp-made* 1)))
  nil)

(defun mount-of (path)
  "the mount guest path PATH names (\"/savedataN\", \"/data\" or \"/temp0\", then the end or a slash)
   -> its number, or -1"
  (declare (type u64 path))
  (let ((r -1))
    (declare (type (signed-byte 32) r))
    (when (and (bytes= path "/data") (or (= (mem-read 8 (+ path 5)) 0) (= (mem-read 8 (+ path 5)) 47)))
      (data-make)
      (setq r +data-mount+))
    (when (and (bytes= path "/temp0") (or (= (mem-read 8 (+ path 6)) 0) (= (mem-read 8 (+ path 6)) 47)))
      (temp-make)
      (setq r +temp-mount+))
    (when (bytes= path "/savedata")
      (let* ((d0 (mem-read 8 (+ path 9))) (d1 (mem-read 8 (+ path 10)))
             (two (and (>= d1 48) (<= d1 57))) (n (if two (+ (* 10 (- d0 48)) (- d1 48)) (- d0 48)))
             (after (mem-read 8 (+ path (if two 11 10)))))
        (when (and (>= d0 48) (<= d0 57) (or (= after 0) (= after 47)) (< n +max-mounts+)
                   (/= (aref *mount-len* n) 0))
          (setq r n))))
    r))

(defun app-path (path)
  "the host path of guest path PATH ('/app0/x' is the game directory's x) in the staging area -> its
   address; *APP-PATH-LEN* its length"
  (declare (type u64 path))
  (let* ((n (cstr-len (wrap 32 path) 1024)) (buf (stage-alloc 2048)) (skip 0))
    (declare (type u32 n skip))
    (when (and (>= n 5) (bytes= path "/app0")) (setq skip 5))
    (guest-move buf (wrap 32 *game-dir*) *game-dir-len*)
    (guest-move (+ buf *game-dir-len*) (wrap 32 (+ path skip)) (- n skip))
    (setq *app-path-len* (+ *game-dir-len* (- n skip)))
    (app-path-fold buf *app-path-len*)
    buf))

(defun host-exists (buf len)
  "1 when the host has a file or directory named by the LEN bytes at BUF"
  (declare (type u32 buf len))
  (let ((h (host-file-open buf len)))
    (if (< h 0) 0 (progn (host-file-close h) 1))))

(defun byte-fold (b) (declare (type u32 b)) (if (and (>= b 65) (<= b 90)) (+ b 32) b))

;;; The game's files are found whatever the case of the name a game asks for: a PS5 game's
;;; Il2CppUserAssemblies.prx is Il2cppUserAssemblies.prx in its folder. The host path's
;;; components past the game's directory that are not there as given are matched to their
;;; directory's entries with ASCII case folded, and rewritten in place (their lengths are the same).
;;; [KYTYPS5] src/kernel/fileSystem.cpp resolves guest paths so (ResolvePathIgnoringCase).
(defun app-path-fold (buf len)
  (declare (type u32 buf len))
  (when (= (host-exists buf len) 0)
    (let ((start (+ *game-dir-len* 1)) (name (stage-alloc 256)) (more 1))
      (declare (type u32 start more))
      (loop while (and (= more 1) (< start len))
            do (let ((end start))
                 (declare (type u32 end))
                 (loop while (and (< end len) (/= (mem-read 8 (+ buf end)) 47)) do (setq end (+ end 1)))
                 (when (= (host-exists buf end) 0)
                   (let ((k 0) (found 0) (cl (- end start)))
                     (declare (type u32 k found cl))
                     (loop while (and (= found 0) (< k 65536))
                           do (let ((r (host-file-dirent buf (- start 1) k name 255)))
                                (if (<= r 0)
                                    (setq k 65536)
                                    (progn
                                      (when (= (logand r #xFFFF) cl)
                                        (let ((same 1))
                                          (declare (type u32 same))
                                          (dotimes (i cl)
                                            (when (/= (byte-fold (mem-read 8 (+ name i)))
                                                      (byte-fold (mem-read 8 (+ buf start i))))
                                              (setq same 0)))
                                          (when (= same 1)
                                            (guest-move (+ buf start) name cl)
                                            (setq found 1))))
                                      (setq k (+ k 1))))))
                     (when (= found 0) (setq more 0))))
                 (setq start (+ end 1)))))))

(defun fs-path (path m)
  "the host-fs path of guest path PATH under mount M in the staging area -> its address;
   *APP-PATH-LEN* its length"
  (declare (type u64 path) (type u32 m))
  (let* ((n (cstr-len (wrap 32 path) 1024)) (buf (stage-alloc 2048)) (data (= m +data-mount+))
         (temp (= m +temp-mount+))
         (len (cond (data 9) (temp 10) (t (aref *mount-len* m))))
         (skip (cond (data 5) (temp 6) ((>= m 10) 11) (t 10))))
    (declare (type u32 n len skip))
    (cond (data (put-literal buf "/ps4/data"))
          (temp (put-literal buf "/ps5/temp0"))
          (t (dotimes (i len) (mem-write 8 (+ buf i) (aref *mount-path* (+ (* 256 m) i))))))
    (guest-move (+ buf len) (wrap 32 (+ path skip)) (- n skip))
    (setq *app-path-len* (+ len (- n skip)))
    buf))

(defun fs-errno (e)
  "a host-fs error -> the kernel's (kerr) errno, negative"
  (declare (type (signed-byte 64) e))
  (case e (-1 -2) (-2 -17) (-3 -21) (-4 -9) (-6 -24) (-7 -22) (-8 -20) (-9 -66) (t -5)))

(defun fd-free ()
  "a free descriptor, or -1"
  (let ((fd -1))
    (declare (type (signed-byte 32) fd))
    (loop for i from +fd-first+ below +max-fds+
          do (when (and (< fd 0) (= (aref *fd-host* i) 0)) (setq fd i)))
    fd))

(defun file-open (path flags)
  "open guest path PATH (FreeBSD's open flags: O_WRONLY 1, O_RDWR 2, O_APPEND 8, O_CREAT #x200,
   O_TRUNC #x400, O_EXCL #x800) -> a descriptor, or a negative errno"
  (declare (type u64 path flags))
  (let* ((top *stage-top*) (m (mount-of path)) (fd (fd-free)) (r -2))
    (declare (type (signed-byte 32) fd) (type (signed-byte 64) r))
    (cond
      ((< fd 0) (setq r -24))                                     ; EMFILE
      ((>= m 0)
       (let* ((p (fs-path path (wrap 32 m)))
              (hf (logior (logand flags 3) (if (logbitp 9 flags) #o100 0) (if (logbitp 11 flags) #o200 0)
                          (if (logbitp 10 flags) #o1000 0) (if (logbitp 3 flags) #o2000 0)))
              (h (host-fs-open p *app-path-len* (wrap 32 hf))))
         (say 2 "kernel: open " (text (wrap 32 path) (cstr-len (wrap 32 path) 1024)) " flags " (hex flags 1)
              " -> " (dec h))
         (cond ((and (= h +host-fs-isdir+) (= (logand flags 3) 0))
                ;; a directory, to list: its host path kept, its position the next entry
                (if (> *app-path-len* +fd-path-max+)
                    (setq r -63)                                    ; ENAMETOOLONG
                    (let ((at (+ +fd-paths+ (* fd +fd-path-max+))))
                      (dotimes (i *app-path-len*) (mem-write 8 (+ at i) (mem-read 8 (+ p i))))
                      (setf (aref *fd-host* fd) 1 (aref *fd-pos* fd) 0 (aref *fd-size* fd) *app-path-len*
                            (aref *fd-kind* fd) +fd-dirent+)
                      (setq r fd))))
               ((< h 0) (setq r (fs-errno h)))
               (t (setf (aref *fd-host* fd) (+ h 1) (aref *fd-pos* fd) 0 (aref *fd-size* fd) 0
                        (aref *fd-kind* fd) +fd-fs+)
                  (setq r fd)))))
      (t
       (let* ((p (app-path path)) (h (host-file-open p *app-path-len*)))
         (say 2 "kernel: open " (text (wrap 32 path) (cstr-len (wrap 32 path) 1024)) " -> " (dec h))
         (when (= h -6) (setq r -24))                                ; the host's handles all taken: EMFILE
         (when (>= h 0)
           (setf (aref *fd-host* fd) (+ h 1) (aref *fd-pos* fd) 0
                 (aref *fd-size* fd) (max 0 (host-file-size h)) (aref *fd-kind* fd) +fd-app+)
           (setq r fd)))))
    (setq *stage-top* top)
    r))

(defun fd-ok (fd) (declare (type u64 fd)) (and (< fd +max-fds+) (/= (aref *fd-host* fd) 0)))
(defun fd-h (fd) (declare (type u64 fd)) (wrap 32 (- (aref *fd-host* fd) 1)))

(defun fd-size (fd)
  (declare (type u64 fd))
  (cond ((= (aref *fd-kind* fd) +fd-fs+) (max 0 (host-fs-size (fd-h fd))))
        ((= (aref *fd-kind* fd) +fd-dirent+) 512)  ; a directory's size as UFS gives its first block
        (t (aref *fd-size* fd))))

(defun fd-dir (fd)
  "1 when FD is a directory (an /app0 one, whose reading fails, or a mount's), 2 when it is a socket, else 0"
  (declare (type u64 fd))
  (let* ((top *stage-top*) (b (stage-alloc 16))
         (r (cond ((= (aref *fd-kind* fd) +fd-sock+) 2)
                  ((= (aref *fd-kind* fd) +fd-dirent+) 1)
                  ((and (= (aref *fd-kind* fd) +fd-app+) (< (host-file-read (fd-h fd) 0 (wrap 32 b) 1) 0)) 1)
                  (t 0))))
    (setq *stage-top* top)
    r))

(defun file-read (fd buf n off)
  "N bytes of FD at OFF into BUF -> the bytes read"
  (declare (type u64 fd buf n off))
  (let ((r (if (= (aref *fd-kind* fd) +fd-fs+)
               (if (< (host-fs-seek (fd-h fd) off 0) 0) -1 (host-fs-read (fd-h fd) (wrap 32 buf) n))
               (host-file-read (fd-h fd) off (wrap 32 buf) (wrap 32 (min n #xFFFFFFFF))))))
    (if (< r 0) 0 r)))

(defun file-write (fd buf n off)
  "N bytes of BUF to FD at OFF -> the bytes written, or a kernel error (EBADF for an /app0 file)"
  (declare (type u64 fd buf n off))
  (cond ((or (= fd 1) (= fd 2)) (host-write-bytes (wrap 32 buf) (wrap 32 n)) n)
        ((not (and (fd-ok fd) (= (aref *fd-kind* fd) +fd-fs+))) (kerr -9))
        (t (let ((r (if (< (host-fs-seek (fd-h fd) off 0) 0) -5 (host-fs-write (fd-h fd) (wrap 32 buf) n))))
             (if (< r 0) (kerr (fs-errno r)) r)))))

(defun fd-shared-p (fd)
  "T when another descriptor (dup, dup2: kmisc.lisp) has FD's host handle"
  (declare (type u64 fd))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (i +max-fds+)
      (when (and (/= i fd) (= (aref *fd-host* i) (aref *fd-host* fd)) (= (aref *fd-kind* i) (aref *fd-kind* fd)))
        (setq n 1)))
    (= n 1)))

(defun fd-close (fd)
  (declare (type u64 fd))
  (if (fd-ok fd)
      (progn (cond ((fd-shared-p fd))                        ; a dup's: the other keeps the host's
                   ((= (aref *fd-kind* fd) +fd-fs+) (host-fs-close (fd-h fd)))
                   ((= (aref *fd-kind* fd) +fd-dirent+))
                   ((= (aref *fd-kind* fd) +fd-sock+) (net-close (fd-h fd)) (onet-woken))
                   (t (host-file-close (fd-h fd))))
             (setf (aref *fd-host* fd) 0)
             0)
      (kerr -9)))

(defun fd-read-at (fd buf n)
  "read N bytes into BUF at FD's position, which moves -> the bytes read, or a kernel error"
  (declare (type u64 fd buf n))
  (cond ((not (fd-ok fd)) (kerr -9))
        ((= (aref *fd-kind* fd) +fd-dirent+) (kerr -21))           ; EISDIR: getdents lists it
        (t (let ((r (if (= (aref *fd-kind* fd) +fd-sock+) (sock-read fd buf n) (file-read fd buf n (aref *fd-pos* fd)))))
             (setf (aref *fd-pos* fd) (+ (aref *fd-pos* fd) r))
             r))))

(defun fd-getdents (fd buf n)
  "getdents(2): FD's next entries, from its position, as FreeBSD 9's records (d_fileno u32, d_reclen u16,
   d_type u8: 4 a directory, 8 a file; d_namlen u8; the name, a NUL, zeros to a multiple of 4) in the N
   bytes at BUF, \".\" and \"..\" first, then the host directory's entries by name -> the bytes written, 0
   past the last, or a kernel error: EBADF for no descriptor, EINVAL for one that is no directory or a
   buffer too small for the next record"
  (declare (type u64 fd buf n))
  (if (not (fd-ok fd))
      (kerr -9)
      (if (/= (aref *fd-kind* fd) +fd-dirent+)
          (kerr -22)
          (let* ((top *stage-top*) (name (stage-alloc 256)) (path (+ +fd-paths+ (* fd +fd-path-max+)))
                 (used 0) (more 1) (full 0))
            (declare (type u64 used more full))
            (loop while (and (= more 1) (= full 0))
                  do (let* ((i (aref *fd-pos* fd))
                            (e (cond ((< i 2)
                                      (mem-write 8 name 46) (mem-write 8 (+ name 1) 46)
                                      (+ i 1 +host-fs-dirent-dir+))
                                     (t (host-fs-dirent (wrap 32 path) (wrap 32 (aref *fd-size* fd)) (wrap 32 (- i 2))
                                                        (wrap 32 name) 255)))))
                       (declare (type (signed-byte 64) e))
                       (if (< e 0)
                           (setq more 0)
                           (let* ((k (logand e #xFFFF)) (rec (logand (+ 8 k 1 3) (lognot 3))) (at (+ buf used)))
                             (if (> (+ used rec) n)
                                 (setq full 1)
                                 (progn
                                   (guest-zero (wrap 32 at) (wrap 32 rec))
                                   (mem-write 32 at (+ i 1) :le)
                                   (mem-write 16 (+ at 4) rec :le)
                                   (mem-write 8 (+ at 6) (if (/= (logand e +host-fs-dirent-dir+) 0) 4 8))
                                   (mem-write 8 (+ at 7) k)
                                   (dotimes (j k) (mem-write 8 (+ at 8 j) (mem-read 8 (+ name j))))
                                   (setq used (+ used rec))
                                   (setf (aref *fd-pos* fd) (+ i 1))))))))
            (setq *stage-top* top)
            (if (and (= used 0) (= full 1)) (kerr -22) used)))))

(defun fd-write (fd buf n)
  "write N bytes of BUF at FD's position (the console on 1 and 2) -> the bytes written, or an error"
  (declare (type u64 fd buf n))
  (let ((r (if (and (fd-ok fd) (= (aref *fd-kind* fd) +fd-sock+))
               (sock-write fd buf n)
               (file-write fd buf n (if (fd-ok fd) (aref *fd-pos* fd) 0)))))
    (when (and (fd-ok fd) (< r #x80000000)) (setf (aref *fd-pos* fd) (+ (aref *fd-pos* fd) r)))
    r))

(defun fd-seek (fd off whence)
  (declare (type u64 fd off whence))
  (if (fd-ok fd)
      (let ((p (case whence (0 off) (1 (+ (aref *fd-pos* fd) off)) (t (+ (fd-size fd) off)))))
        (setf (aref *fd-pos* fd) (wrap 64 p))
        (wrap 64 p))
      (kerr -9)))

;; the kernel's errors: SCE_KERNEL_ERROR_ base 0x80020000 + errno
(defun kerr (e) (declare (type (signed-byte 64) e)) (+ #x80020000 (- e)))

;; struct stat (FreeBSD's, the PS4's): st_mode at 8 (u16), st_size at 72 (s64), st_blksize at 88
(defun put-stat (st size dir)
  (declare (type u64 st size dir))
  (guest-zero (wrap 32 st) 120)
  (mem-write 16 (+ st 8) (case dir (1 #o040777) (2 #o140777) (t #o100666)) :le)
  (mem-write 64 (+ st 72) size :le)
  (mem-write 32 (+ st 88) #x4000 :le)
  0)

(defun path-stat (path st)
  "stat guest path PATH into ST -> 0 or a kernel error"
  (declare (type u64 path st))
  (let* ((top *stage-top*) (m (mount-of path)) (r 0))
    (declare (type u64 r))
    (if (>= m 0)
        (let* ((p (fs-path path (wrap 32 m))) (s (host-fs-stat p *app-path-len*)))
          (setq r (cond ((= s +host-fs-isdir+) (put-stat st 0 1))
                        ((< s 0) (kerr (fs-errno s)))
                        (t (put-stat st s 0)))))
        ;; an /app0 directory opens too: reading it fails (EISDIR)
        (let ((fd (file-open path 0)))
          (if (< fd 0)
              (setq r (kerr fd))
              (let* ((size (aref *fd-size* fd)) (dir (fd-dir fd)))
                (fd-close fd)
                (setq r (put-stat st (if (= dir 1) 0 size) dir))))))
    (setq *stage-top* top)
    r))

(defun path-mkdir (path)
  (declare (type u64 path))
  (let* ((top *stage-top*) (m (mount-of path)) (r (kerr -30)))   ; EROFS
    (declare (type u64 r))
    (when (>= m 0)
      (let* ((p (fs-path path (wrap 32 m))) (e (host-fs-mkdir p *app-path-len*)))
        (setq r (if (< e 0) (kerr (fs-errno e)) 0))))
    (setq *stage-top* top)
    r))

(defun path-unlink (path)
  (declare (type u64 path))
  (let* ((top *stage-top*) (m (mount-of path)) (r (kerr -30)))
    (declare (type u64 r))
    (when (>= m 0)
      (let* ((p (fs-path path (wrap 32 m))) (e (host-fs-unlink p *app-path-len*)))
        (setq r (if (< e 0) (kerr (fs-errno e)) 0))))
    (setq *stage-top* top)
    r))

(defhle "libkernel" "sceKernelOpen" :ret :i32 :args ((path :addr) (flags :i32) (mode :u16))
  (let ((fd (file-open path flags))) (if (< fd 0) (kerr fd) fd)))
(defhle "libkernel" "sceKernelClose" :ret :i32 :args ((fd :i32)) (fd-close fd))
(defhle "libkernel" "sceKernelRead" :ret :i64 :args ((fd :i32) (buf :addr) (n :usize)) (fd-read-at fd buf n))
(defhle "libkernel" "sceKernelPread" :ret :i64 :args ((fd :i32) (buf :addr) (n :usize) (off :i64))
  (if (fd-ok fd) (file-read fd buf n off) (kerr -9)))
(defhle "libkernel" "sceKernelWrite" :ret :i64 :args ((fd :i32) (buf :addr) (n :usize)) (fd-write fd buf n))
(defhle "libkernel" "sceKernelPwrite" :ret :i64 :args ((fd :i32) (buf :addr) (n :usize) (off :i64)) (file-write fd buf n off))
(defhle "libkernel" "sceKernelLseek" :ret :i64 :args ((fd :i32) (off :i64) (whence :i32)) (fd-seek fd off whence))
(defhle "libkernel" "sceKernelFstat" :ret :i32 :args ((fd :i32) (st :addr))
  (if (fd-ok fd) (put-stat st (fd-size fd) (fd-dir fd)) (kerr -9)))
(defhle "libkernel" "sceKernelStat" :ret :i32 :args ((path :addr) (st :addr)) (path-stat path st))
(defhle "libkernel" "sceKernelMkdir" :ret :i32 :args ((path :addr) (mode :u16)) (path-mkdir path))
(defhle "libkernel" "sceKernelUnlink" :ret :i32 :args ((path :addr)) (path-unlink path))
(defhle "libkernel" "sceKernelFsync" :ret :i32 :args ((fd :i32)) (if (fd-ok fd) 0 (kerr -9)))

;;; ---- modules ----------------------------------------------------------------------------------

;; (tls_index*): module id (link.lisp's: index + 1) and offset -> the variable's address in the
;; static TLS block below the thread pointer (variant II, [DREPPER-TLS])
(defhle "libkernel" "__tls_get_addr" :ret :addr :args ((ti :addr))
  (let ((m (mem-read 64 ti :le)) (off (mem-read 64 (+ ti 8) :le)))
    (if (or (= m 0) (> m *mod-count*))
        0
        (wrap 64 (+ (- (isa.x86:x86-fsbase cpu) (aref *mod-tls-offset* (- m 1))) off)))))

;; (path argc argv flags opt *result): load the module (a game's: /app0/...), link it, start it ->
;; its id (the module's index + 1). The start runs as guest code after this call: the HLE returns
;; into it, with _kit_start_done as its return address, which then returns the id to the caller
;; (the stack: the start's address, the done thunk, a pad keeping the start's entry aligned).
(declaim (type u64 *start-id*))
(defparameter *start-id* 0)

(defhle "kit" "_kit_start_done" :ret :u64 :args ()
  (cpu-pop)                              ; the pad
  *start-id*)

(defun module-find (path)
  "the loaded module whose file name is guest path PATH's (after its last slash) -> its index, or -1"
  (declare (type u64 path))
  (let* ((len (cstr-len (wrap 32 path) 1024)) (s 0) (r -1))
    (declare (type u32 len s) (type (signed-byte 32) r))
    (dotimes (i len) (when (= (mem-read 8 (+ path i)) 47) (setq s (+ i 1))))
    (dotimes (m *mod-count*)
      (when (and (< r 0) (= (aref *mod-namelen* m) (- len s)))
        (let ((same 1))
          (declare (type u32 same))
          (dotimes (i (- len s))
            (when (/= (mem-read 8 (+ (aref *mod-name* m) i)) (mem-read 8 (+ path s i))) (setq same 0)))
          (when (= same 1) (setq r m)))))
    r))

;; A module already loaded is not loaded again: its id comes back and nothing starts (FreeBSD's
;; dlopen(3) of a loaded object; shadPS4's Linker::LoadAndStartModule, FindByName). Unity asks again
;; for each plugin it looks up; copies would each keep their own state.
(defhle "libkernel" "sceKernelLoadStartModule" :ret :i32 :args ((path :addr) (argc :usize) (argv :addr) (flags :u32) (opt :addr) (res :addr))
  (load-start-module path argc argv 1))

(defun load-start-module (path argc argv id)
  "load and start guest path PATH (argc, argv) -> what the caller gets: when ID is 1 the module's id,
   else 0; an error when there is no such module. The start runs as guest code after the HLE call
   returns into it (above)"
  (declare (type u64 path argc argv) (type u32 id))
  (let* ((old (module-find path)) (top *stage-top*)
         (p (if (>= old 0) 0 (app-path path))) (m (if (>= old 0) -1 (module-load p *app-path-len*))))
    (setq *stage-top* top)
    (cond
      ((>= old 0) (if (= id 1) (+ old 1) 0))
      ((< m 0)
       (say 1 "kernel: no module " (text (wrap 32 path) (cstr-len (wrap 32 path) 256)))
       #x80020002)
      (t
       (let* ((mm (wrap 32 m)) (a (module-start-addr mm)))
         (module-say mm)
         (link-module mm)
         (say 1 "orbis: start " (text (wrap 32 (aref *mod-name* mm)) (aref *mod-namelen* mm)) " at " (hex a 8))
         (setq *start-id* (if (= id 1) (+ mm 1) 0))
         (cpu-push 0)
         (cpu-push (+ +thunk-base+ (* 16 (hle-resolve 0 (orbis-nid "_kit_start_done")))))
         (cpu-push a)
         (setf (gpr 7) argc (gpr 6) argv (gpr 2) 0)
         0)))))

;; (handles* n *count): the loaded modules' ids
(defhle "libkernel" "sceKernelGetModuleList" :ret :i32 :args ((out :addr) (n :usize) (count :addr))
  (let ((k (min n *mod-count*)))
    (dotimes (i k) (mem-write 32 (+ out (* 4 i)) (+ i 1) :le))
    (mem-write 64 count k :le)
    0))
(defhle "libkernel" "sceKernelIsModuleLoaded" :ret :i32 :args ((name :addr))
  (if (and (/= name 0) (>= (module-find name) 0)) 1 0))

;; (handle symbol *addr): the address module HANDLE - 1 exports for SYMBOL's NID; handle 0 is the
;; executable's, as module 1 (a Unity game asks the executable for its exports so: [KYTYPS5]
;; src/libs/libKernel.cpp, KernelDlsym, has handle 0 for the program). No such module: ESRCH
(defun dlsym-addr (handle sym)
  "the address module HANDLE - 1 (0 the executable) exports for SYMBOL's NID -> it, or 0"
  (declare (type u64 handle sym))
  (let ((m (if (= handle 0) 0 (- handle 1))) (nid (nid-of sym (cstr-len (wrap 32 sym) 240))) (r 0))
    (declare (type u64 m r))
    (when (< m *mod-count*)
      (let ((mm (wrap 32 m)))
        (dotimes (i (floor (aref *mod-symsz* mm) (guest-sizeof oelf-sym)))
          (let* ((s (module-sym mm i)) (name (+ (aref *mod-strtab* mm) (guest-ref oelf-sym name s))))
            (when (and (= r 0) (/= (guest-ref oelf-sym value s) 0) (/= (ash (guest-ref oelf-sym info s) -4) 0)
                       (= (cstr-len (wrap 32 name) 11) 11) (= (nid-decode name) nid))
              (setq r (+ (aref *mod-base* mm) (guest-ref oelf-sym value s))))))))
    r))
(defhle "libkernel" "sceKernelDlsym" :ret :i32 :args ((handle :i32) (sym :addr) (out :addr))
  (let ((r (dlsym-addr handle sym)))
    (if (= r 0)
        (progn (say 1 "kernel: dlsym found nothing for " (text (wrap 32 sym) (cstr-len (wrap 32 sym) 240)))
               #x80020002)
        (progn (mem-write 64 out r :le) 0))))

;;; ---- the kernel's variables (FreeBSD's libc names; shadPS4's src/core/libraries/kernel/kernel.cpp
;;; exports them as LIB_OBJ [SHADPS4]) -------------------------------------------------------------

;; the stack protector's canary, a constant (shadPS4 has 0xDEADBEEF54321ABC: any value the program
;; does not change works; a real one is random per process)
(defhle-object "libkernel" "__stack_chk_guard" 8 (a)
  (mem-write 64 a #xDEADBEEF54321ABC :le))

;; const char *__progname: a pointer to the program's name, "eboot.bin", which follows it
(defhle-object "libkernel" "__progname" 32 (a)
  (put-literal (+ a 8) "eboot.bin")
  (mem-write 64 a (+ a 8) :le))

;; the canary found changed: the program's stack is broken; stop it as the kernel does (abort)
(defhle "libkernel" "__stack_chk_fail" :ret :void :args ()
  (say 0 "kernel: __stack_chk_fail: stack smashing detected")
  (setq *cpu-stopped* 1 *exit-code* 134)
  0)
