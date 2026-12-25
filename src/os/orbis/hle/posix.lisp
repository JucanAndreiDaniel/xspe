;;;; posix.lisp - libkernel's POSIX face: files by descriptor, mmap; the process's modules and parameters.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; libkernel exports the POSIX calls twice: under their names (open,
;;;; read, mmap, ...; libScePosix's too) and as the system call wrappers
;;;; (_open, _read, ...). Both return -1 and set errno on an error, where
;;;; the sce* calls (kernel.lisp) return SCE_KERNEL_ERROR_* (0x80020000 +
;;;; errno). They share kernel.lisp's descriptors: read-only files of the
;;;; game's directory (/app0), the save data mounts, the console on 1 and 2.
;;;; Memory mapped is the kernel range's (kmem-alloc); a file mapping is a
;;;; copy (nothing writes the game's files; a save data file mapped is not
;;;; written back). Names and NIDs as shadPS4's
;;;; src/core/libraries/kernel (file_system.cpp, memory.cpp, process.cpp)
;;;; declare them [SHADPS4]; flags and errno values FreeBSD's (sys/mman.h,
;;;; sys/errno.h).

(in-package :os.orbis)

(defun posix-ret (r)
  "a kernel call's result R as POSIX's: a SCE_KERNEL_ERROR_ sets errno and gives -1"
  (declare (type u64 r))
  (if (and (>= r #x80020000) (< r #x80030000))
      (progn (set-errno (- r #x80020000)) #xFFFFFFFFFFFFFFFF)
      r))

(defmacro defposix (names params &body body)
  "the POSIX call of each of NAMES (libkernel's), BODY's kernel result through posix-ret"
  `(progn ,@(mapcar (lambda (n) `(defhle "libkernel" ,n ,params (posix-ret (progn ,@body)))) names)))

(defposix ("open" "_open") (path flags mode) (let ((fd (file-open path flags))) (if (< fd 0) (kerr fd) fd)))
(defposix ("close" "_close") (fd) (fd-close fd))
(defposix ("read" "_read") (fd buf n) (fd-read-at fd buf n))
(defposix ("write" "_write") (fd buf n) (fd-write fd buf n))
(defposix ("pread" "_pread") (fd buf n off) (if (fd-ok fd) (file-read fd buf n off) (kerr -9)))
(defposix ("pwrite" "_pwrite") (fd buf n off) (file-write fd buf n off))
(defposix ("lseek" "_lseek") (fd off whence) (fd-seek fd off whence))
(defposix ("fstat" "_fstat") (fd st) (if (fd-ok fd) (put-stat st (fd-size fd) (fd-dir fd)) (kerr -9)))
(defposix ("stat" "_stat" "lstat") (path st) (path-stat path st))
(defposix ("mkdir" "_mkdir") (path mode) (path-mkdir path))
(defposix ("unlink" "_unlink") (path) (path-unlink path))
(defposix ("fsync" "_fsync") (fd) (if (fd-ok fd) 0 (kerr -9)))

;; the platform's file system's own (the unix resolute's, as the PS3's lv2 declares them with their
;; reference implementations), declared again here
(defhost host-fs-rmdir ((path u32) (len u32)) s32 -1)
(defhost host-fs-ftruncate ((h u32) (size u64)) s32 -4)

(defun path-rmdir (path)
  "remove the empty directory guest path PATH -> 0 or a kernel error (EROFS outside a writable mount)"
  (declare (type u64 path))
  (let* ((top *stage-top*) (m (mount-of path)) (r (kerr -30)))
    (declare (type u64 r))
    (when (>= m 0)
      (let* ((p (fs-path path (wrap 32 m))) (e (host-fs-rmdir p *app-path-len*)))
        (setq r (if (< e 0) (kerr (fs-errno e)) 0))))
    (setq *stage-top* top)
    r))
(defposix ("rmdir" "_rmdir") (path) (path-rmdir path))
;; getdents(fd, buf, nbytes): a directory's entries (kernel.lisp's FD-GETDENTS); musl's readdir
(defposix ("getdents" "_getdents") (fd buf n) (fd-getdents fd buf n))
(defhle "libkernel" "sceKernelGetdents" :ret :i32 :args ((fd :i32) (buf :addr) (n :i32)) (fd-getdents fd buf n))
(defhle "libkernel" "sceKernelRmdir" :ret :i32 :args ((path :addr)) (path-rmdir path))

(defun fd-truncate (fd len)
  "cut or extend FD's file to LEN bytes -> 0 or a kernel error: EBADF for no descriptor, EINVAL for one
   of the game's read-only files or the console, as FreeBSD's ftruncate answers a descriptor not open
   for writing"
  (declare (type u64 fd len))
  (cond ((not (fd-ok fd)) (if (< fd 3) (kerr -22) (kerr -9)))
        ((/= (aref *fd-kind* fd) +fd-fs+) (kerr -22))
        (t (let ((e (host-fs-ftruncate (fd-h fd) len)))
             (cond ((= e 0) 0) ((= e -4) (kerr -22)) (t (kerr (fs-errno e))))))))
(defposix ("ftruncate" "_ftruncate") (fd len) (fd-truncate fd len))
(defhle "libkernel" "sceKernelFtruncate" :ret :i32 :args ((fd :i32) (len :i64)) (fd-truncate fd len))

;; ioctl: no descriptor here is a terminal or a device a request reaches, so every request on one
;; is ENOTTY, as FreeBSD answers TIOCGWINSZ on a file or a pipe (the C library's stdio asks it of
;; standard output to choose its buffering); one on no descriptor is EBADF
(defposix ("ioctl" "_ioctl") (fd req arg)
  (if (or (< fd 3) (fd-ok fd))
      (progn (say 2 "kernel: ioctl " (udec fd) " request " (hex req 8) ": ENOTTY") (kerr -25))
      (kerr -9)))

;; fcntl: F_GETFD (1) and F_SETFD (2), the close-on-exec flag a program with no exec keeps nowhere;
;; F_GETFL (3), the access mode of the descriptor's kind (O_RDONLY 0 for standard input and the game's
;; files, O_WRONLY 1 for standard output and error, O_RDWR 2 for a writable mount's); F_SETFL (4),
;; taken with no flag kept; any other command is EINVAL, said with its number
(defposix ("fcntl" "_fcntl") (fd cmd arg)
  (cond ((not (or (< fd 3) (fd-ok fd))) (kerr -9))
        ((or (= cmd 1) (= cmd 2)) 0)
        ((= cmd 3) (cond ((= fd 0) 0) ((< fd 3) 1) ((= (aref *fd-kind* fd) +fd-fs+) 2) (t 0)))
        ((= cmd 4) (say 2 "kernel: fcntl " (udec fd) " F_SETFL " (hex arg 1) ": no flag kept") 0)
        (t (say 1 "kernel: fcntl " (udec fd) " command " (udec cmd) " has no HLE: EINVAL") (kerr -22))))

;; (fd *iov count): struct iovec {base, len}
(defun iov-each (fd iov count wr)
  (declare (type u64 fd iov count wr))
  (let ((total 0) (stop 0))
    (declare (type u64 total stop))
    (dotimes (i count)
      (when (= stop 0)
        (let* ((b (mem-read 64 (+ iov (* 16 i)) :le)) (n (mem-read 64 (+ iov (* 16 i) 8) :le))
               (r (if (= wr 1) (fd-write fd b n) (fd-read-at fd b n))))
          (cond ((>= r #x80000000) (setq stop 1) (when (= total 0) (setq total r)))
                (t (setq total (+ total r)) (when (< r n) (setq stop 1)))))))
    total))
(defposix ("readv" "_readv") (fd iov count) (iov-each fd iov count 0))
(defposix ("writev" "_writev") (fd iov count) (iov-each fd iov count 1))

(defhle "libkernel" "getpid" :ret :i32 :args () 1)
(defhle "libkernel" "_getpid" :ret :u64 :args () 1)

;; _exit: the process ends with STATUS, as the C library's exit leaves it after its atexit functions
(defhle "libkernel" "_exit" :ret :addr :args ((status :i32))
  (say 1 "kernel: _exit (" (udec (wrap 32 status)) ")")
  (setq *cpu-stopped* 1 *exit-code* (wrap 32 status))
  0)

;; cpuset_getaffinity (level, which, id, size, *mask): the CPUs a game's process runs on, the APU's
;; first six (the system keeps the other two; its seventh, which a game may ask for since 2015, as
;; sceKernelGetCpumode says, is not given here: it answers 0, six cores), in FreeBSD 9's cpuset_t of
;; 128 bits (CPU_LEVEL_WHICH 3, CPU_WHICH_PID 2 or CPU_WHICH_TID 1 of the current process or thread,
;; id -1); a size under 16 or over it is ERANGE, as FreeBSD 9 answers, another level or id EINVAL,
;; said with its values
(defposix ("cpuset_getaffinity") (level which id size mask)
  (cond ((/= size 16) (say 1 "kernel: cpuset_getaffinity of " (udec size) " bytes, not 16: ERANGE") (kerr -34))
        ((not (and (= level 3) (or (= which 1) (= which 2)) (= id #xFFFFFFFFFFFFFFFF)))
         (say 1 "kernel: cpuset_getaffinity level " (udec level) " which " (udec which) " id " (hex id 1)
              " has no HLE: EINVAL")
         (kerr -22))
        (t (mem-write 64 mask #x3F :le) (mem-write 64 (+ mask 8) 0 :le) 0)))

;;; ---- memory ---------------------------------------------------------------------------------
;;; MAP_FIXED #x10, MAP_ANON #x1000 (FreeBSD); a fixed address is taken as it is (the kernel's range
;;; is the guest's, nothing else maps there).

(defun do-mmap (addr len flags fd off)
  "the address mapped, or a kernel error"
  (declare (type u64 addr len flags fd off))
  (let ((p (if (and (/= addr 0) (logbitp 4 flags))
               (progn (kmem-claim addr len) addr)
               (kmem-alloc (page-up len #x4000) #x4000))))
    (cond ((= p 0) (kerr -12))                                ; ENOMEM
          ((logbitp 12 flags) p)
          ((fd-ok fd) (file-read fd p len off) p)
          (t (kerr -9)))))

(defposix ("mmap" "_mmap") (addr len prot flags fd off) (do-mmap addr len flags fd off))
(defposix ("munmap" "_munmap") (addr len) (kmem-unmap addr len))
(defposix ("msync" "_msync" "mprotect" "_mprotect" "madvise" "_madvise") (addr len) 0)

;; (addr len prot flags fd off *result)
(defhle "libkernel" "sceKernelMmap" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32) (flags :i32) (fd :i32) (off :i64) (res :addr))
  (let ((r (do-mmap addr len flags fd off)) (out (mem-read 64 (+ (gpr 4) 8) :le)))
    (if (and (>= r #x80020000) (< r #x80030000)) r (progn (mem-write 64 out r :le) 0))))
(defhle "libkernel" "sceKernelMprotect" :ret :i32 :args ((addr :addr) (len :usize) (prot :i32))
  (vrange-set-prot addr len prot))
(defhle "libkernel" "sceKernelMtypeprotect" :ret :i32 :args ((addr :addr) (len :usize) (type :i32) (prot :i32))
  (vrange-set-prot addr len prot))
(defhle "libkernel" "sceKernelAvailableFlexibleMemorySize" :ret :i32 :args ((out :addr))
  (mem-write 64 out (- +kmem-end+ *kmem-next*) :le)
  0)

;;; ---- the process ------------------------------------------------------------------------------

;; the executable's SCE_PROCPARAM (PT_SCE_PROCPARAM)
(defhle "libkernel" "sceKernelGetProcParam" :ret :addr :args () (aref *mod-procparam* 0))

;; struct SceKernelModuleInfo: st_size (u64, 352), name[256], 4 segments {address u64, size u32,
;; prot s32} at 264, their count (u32) at 328, a fingerprint[20]. Segment 0 the module's code, 1 the
;; rest of its image.
(defun put-module-info (m info)
  (declare (type u32 m) (type u64 info))
  (guest-zero (wrap 32 (+ info 8)) 344)
  (guest-move (wrap 32 (+ info 8)) (wrap 32 (aref *mod-name* m)) (min 255 (aref *mod-namelen* m)))
  (let ((text (if (= (aref *mod-textsz* m) 0) (aref *mod-base* m) (aref *mod-text* m))))
    (mem-write 64 (+ info 264) text :le)
    (mem-write 32 (+ info 272) (aref *mod-textsz* m) :le)
    (mem-write 32 (+ info 276) 5 :le)
    (mem-write 64 (+ info 280) (+ text (aref *mod-textsz* m)) :le)
    (mem-write 32 (+ info 288) (- (aref *mod-end* m) (+ text (aref *mod-textsz* m))) :le)
    (mem-write 32 (+ info 292) 3 :le))
  (mem-write 32 (+ info 328) 2 :le)
  0)

(defun module-of-addr (a)
  "the module whose image holds address A, or -1"
  (declare (type u64 a))
  (let ((r -1))
    (declare (type (signed-byte 32) r))
    (dotimes (m *mod-count*)
      (when (and (< r 0) (>= a (aref *mod-base* m)) (< a (aref *mod-end* m))) (setq r m)))
    r))

;; (handle *info): the module of id HANDLE (its index + 1)
(defhle "libkernel" "sceKernelGetModuleInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (if (or (= handle 0) (> handle *mod-count*)) #x80020003 (put-module-info (wrap 32 (- handle 1)) info)))
;; (name *info): look up loaded module by name ([SHADPS4] module.cpp)
(defhle "libkernel" "sceKernelGetModuleInfoByName" :ret :i32 :args ((name :addr) (info :addr))
  (cond ((or (= name 0) (= info 0)) (kerr -14))
        (t (let ((m (module-find name)))
             (if (< m 0) (kerr -2) (put-module-info (wrap 32 m) info))))))
;; (handle *info): internal module info query (accepts both SceKernelModuleInfo and SceKernelModuleInfoEx)
(defhle "libkernel" "sceKernelGetModuleInfoInternal" :ret :i32 :args ((handle :i32) (info :addr))
  (cond ((= info 0) (kerr -14))
        ((or (= handle 0) (> handle *mod-count*)) #x80020003)
        ((= (mem-read 64 info :le) #x1A8) (put-module-info-ex (wrap 32 (- handle 1)) info))
        (t (put-module-info (wrap 32 (- handle 1)) info))))
(defhle "libkernel" "sceKernelGetModuleListInternal" :ret :i32 :args ((out :addr) (n :usize) (count :addr))
  (if (or (= out 0) (= count 0))
      (kerr -14)
      (let ((k (min n *mod-count*)))
        (dotimes (i k) (mem-write 32 (+ out (* 4 i)) (+ i 1) :le))
        (mem-write 64 count k :le)
        0)))

;; struct SceKernelModuleInfoForUnwind: st_size, name[256], eh_frame_hdr_addr at 264, eh_frame_addr,
;; eh_frame_size, seg0_addr, seg0_size. The eh_frame's address from the header's eh_frame_ptr (its
;; encoding DW_EH_PE_pcrel|sdata4, #x1B, as compilers write it: LSB 3.0, 10.6.2 [LSB-EH]).
(defun module-info-for-unwind (addr info)
  (declare (type u64 addr info))
  (let ((m (module-of-addr addr)))
    (if (< m 0)
        #x80020003                                    ; ESRCH
        (let* ((mm (wrap 32 m)) (hdr (aref *mod-ehhdr* mm))
               (ehf (if (and (/= hdr 0) (= (mem-read 8 (+ hdr 1)) #x1B))
                        (wrap 64 (+ hdr 4 (sext 32 (mem-read 32 (+ hdr 4) :le))))
                        0)))
          (guest-zero (wrap 32 (+ info 8)) 296)
          (guest-move (wrap 32 (+ info 8)) (wrap 32 (aref *mod-name* mm)) (min 255 (aref *mod-namelen* mm)))
          (mem-write 64 (+ info 264) hdr :le)
          (mem-write 64 (+ info 272) ehf :le)
          (mem-write 64 (+ info 280) (if (= ehf 0) 0 (- (aref *mod-end* mm) ehf)) :le)
          (mem-write 64 (+ info 288) (aref *mod-text* mm) :le)
          (mem-write 64 (+ info 296) (aref *mod-textsz* mm) :le)
          0))))
;; libc's unwinder asks through libSceSysmodule too (KytyPS5's SysmoduleGetModuleInfoForUnwind passes it
;; on [KYTYPS5])
(defhle "libkernel" "sceKernelGetModuleInfoForUnwind" :ret :i32 :args ((addr :u64) (flags :i32) (info :addr)) (module-info-for-unwind addr info))
(defhle "libSceSysmodule" "sceSysmoduleGetModuleInfoForUnwind" :ret :i32 :args ((addr :u64) (flags :i32) (info :addr)) (module-info-for-unwind addr info))
;; (pc): whether PC is a signal handler's return trampoline, none here (KytyPS5's KernelIsSignalReturn)
(defhle "libkernel" "_is_signal_return" :ret :i32 :args ((pc :u64)) 0)

(defun debug-raise (code)
  (declare (type u64 code))
  (say 0 "kernel: the program raised a debug exception (" (hex code 8) ") from "
       (hex (mem-read 64 (gpr 4) :le) 8))
  (setq *cpu-stopped* 1 *exit-code* 134)
  0)
(defhle "libkernel" "sceKernelDebugRaiseException" :ret :void :args ((code :i32) (arg :i32)) (debug-raise code))
(defhle "libkernel" "sceKernelDebugRaiseExceptionOnReleaseMode" :ret :void :args ((code :i32) (arg :i32)) (debug-raise code))
(defhle "libkernel" "sceKernelDebugRaiseExceptionWithContext" :ret :void :args ((code :i32) (arg :i32) (ctx :addr)) (debug-raise code))
(defhle "libkernel" "sceKernelDebugRaiseExceptionWithInfo" :ret :void :args ((code :i32) (arg :i32) (info :addr)) (debug-raise code))

;; struct SceKernelModuleInfoEx (#x1A8 bytes) as [ANYPS5] core/libs/prx/libkernel/Module declares it:
;; st_size, name[256], id (s32) at #x108, tls_index, tls_init_addr at #x110, tls_init_size, tls_size,
;; tls_offset, tls_align (u32 each), init_proc at #x128, fini_proc, two reserved, eh_frame_hdr_addr at
;; #x148, eh_frame_addr, eh_frame_hdr_size and eh_frame_size (u32), 4 segments {address u64, size u32,
;; prot s32} at #x160, segment_count at #x1A0, ref_count. The segments put-module-info's: code, the rest.
(defun put-module-info-ex (m info)
  (declare (type u32 m) (type u64 info))
  (let* ((hdr (aref *mod-ehhdr* m))
         (ehf (if (and (/= hdr 0) (= (mem-read 8 (+ hdr 1)) #x1B))
                  (wrap 64 (+ hdr 4 (sext 32 (mem-read 32 (+ hdr 4) :le))))
                  0))
         (text (if (= (aref *mod-textsz* m) 0) (aref *mod-base* m) (aref *mod-text* m))))
    (guest-zero (wrap 32 info) #x1A8)
    (mem-write 64 info #x1A8 :le)
    (guest-move (wrap 32 (+ info 8)) (wrap 32 (aref *mod-name* m)) (min 255 (aref *mod-namelen* m)))
    (mem-write 32 (+ info #x108) (+ m 1) :le)
    (mem-write 32 (+ info #x10C) (aref *mod-tls-modid* m) :le)
    (mem-write 64 (+ info #x110) (aref *mod-tls-image* m) :le)
    (mem-write 32 (+ info #x118) (aref *mod-tls-filesz* m) :le)
    (mem-write 32 (+ info #x11C) (aref *mod-tls-memsz* m) :le)
    (mem-write 32 (+ info #x120) (aref *mod-tls-offset* m) :le)
    (mem-write 32 (+ info #x124) (aref *mod-tls-align* m) :le)
    (mem-write 64 (+ info #x128) (aref *mod-init* m) :le)
    (mem-write 64 (+ info #x130) (aref *mod-fini* m) :le)
    (mem-write 64 (+ info #x148) hdr :le)
    (mem-write 64 (+ info #x150) ehf :le)
    (mem-write 32 (+ info #x158) (aref *mod-ehhdrsz* m) :le)
    (mem-write 32 (+ info #x15C) (if (= ehf 0) 0 (- (aref *mod-end* m) ehf)) :le)
    (mem-write 64 (+ info #x160) text :le)
    (mem-write 32 (+ info #x168) (aref *mod-textsz* m) :le)
    (mem-write 32 (+ info #x16C) 5 :le)                                   ; read, execute
    (mem-write 64 (+ info #x170) (+ text (aref *mod-textsz* m)) :le)
    (mem-write 32 (+ info #x178) (- (aref *mod-end* m) (+ text (aref *mod-textsz* m))) :le)
    (mem-write 32 (+ info #x17C) 3 :le)                                   ; read, write
    (mem-write 32 (+ info #x1A0) 2 :le)
    (mem-write 32 (+ info #x1A4) 1 :le))
  0)

;; (addr flags *info): the module whose image holds ADDR; FLAGS 1 or 2 (both give the whole record), any
;; other EINVAL; no module there ESRCH. [ANYPS5] core/libs/prx/libkernel/Module/src/ModuleInfo.cpp
(defhle "libkernel" "sceKernelGetModuleInfoFromAddr" :ret :i32 :args ((addr :u64) (flags :i32) (info :addr))
  (let ((m (module-of-addr addr)))
    (cond ((or (= info 0) (and (/= flags 1) (/= flags 2))) (kerr -22))
          ((< m 0) (kerr -3))
          (t (put-module-info-ex (wrap 32 m) info)))))

;; (addr *start *end *prot): the range holding ADDR, its protection: a range the program mapped or
;; reserved (sceKernelVirtualQuery's), else a loaded module's segment; else EACCES ([KYTYPS5]
;; src/kernel/memory.cpp). Each output is written when it is given.
(defhle "libkernel" "sceKernelQueryMemoryProtection" :ret :i32 :args ((addr :addr) (start :addr) (end :addr) (prot :addr))
  (let ((i (vrange-find addr 0)) (m (module-of-addr addr)) (lo 0) (hi 0) (p 0))
    (declare (type u64 lo hi p))
    (cond ((>= i 0) (setq lo (aref *vr-start* i) hi (aref *vr-end* i) p (aref *vr-prot* i)))
          ((>= m 0)
           (let* ((top *stage-top*) (info (stage-alloc #x1A8)))
             (put-module-info-ex (wrap 32 m) info)
             (dotimes (k (min 4 (mem-read 32 (+ info #x1A0) :le)))
               (let ((a (mem-read 64 (+ info #x160 (* 16 k)) :le)) (n (mem-read 32 (+ info #x168 (* 16 k)) :le)))
                 (when (and (= hi 0) (>= addr a) (< addr (+ a n)))
                   (setq lo a hi (+ a n) p (mem-read 32 (+ info #x16C (* 16 k)) :le)))))
             (setq *stage-top* top))))
    (if (= hi 0)
        (kerr -13)
        (progn (when (/= start 0) (mem-write 64 start lo :le))
               (when (/= end 0) (mem-write 64 end hi :le))
               (when (/= prot 0) (mem-write 32 prot p :le))
               0))))

;; (path): 0 when PATH names a file or directory that is there; NULL EINVAL, longer than 255 bytes
;; ENAMETOOLONG, else ENOENT ([KYTYPS5] src/kernel/fileSystem.cpp)
(defhle "libkernel" "sceKernelCheckReachability" :ret :i32 :args ((path :addr))
  (cond ((= path 0) (kerr -22))
        ((> (cstr-len (wrap 32 path) 256) 255) (kerr -63))
        (t (let* ((top *stage-top*) (st (stage-alloc 120)) (r (path-stat path st)))
             (declare (type u64 r))
             (setq *stage-top* top)
             (if (= r 0) 0 (kerr -2))))))

;; (*info addr): 1 when ADDR and the 8 bytes from it lie in one of INFO's segments that can be
;; executed (prot bit 2), else 0: libc's atexit asks whether a destructor is the module's ([ANYPS5]
;; core/libs/prx/libkernel)
(defhle "libkernel" "__elf_phdr_match_addr" :ret :i32 :args ((info :addr) (addr :addr))
  (if (= info 0)
      0
      (let ((n (min 4 (mem-read 32 (+ info #x1A0) :le))) (r 0))
        (declare (type u64 n r))
        (dotimes (i n)
          (let* ((seg (+ info #x160 (* 16 i))) (base (mem-read 64 seg :le)) (size (mem-read 32 (+ seg 8) :le)))
            (when (and (logbitp 2 (mem-read 32 (+ seg 12) :le)) (>= addr base) (<= (+ addr 8) (+ base size)))
              (setq r 1))))
        r)))

;; (handle args argp flags *opt *result): FLAGS 0 and no options, else EINVAL; a module not loaded ESRCH.
;; A module stays in memory (others may hold its code): its stop function is not run, *RESULT 0.
;; [KYTYPS5] src/libs/libKernel.cpp KernelStopUnloadModule (the arguments, ESRCH)
(defhle "libkernel" "sceKernelStopUnloadModule" :ret :i32 :args ((handle :i32) (args :usize) (argp :addr) (flags :u32) (opt :addr) (res :addr))
  (cond ((or (/= flags 0) (/= opt 0) (= handle 0)) (kerr -22))
        ((> handle *mod-count*) (kerr -3))
        (t (say 1 "kernel: module " (udec handle) " stopped and unloaded: it stays in memory")
           (unless (= res 0) (mem-write 32 res 0 :le))
           0)))

;; (*{address u64, size u64}): libkernel's own code: here the HLE's thunks, +thunk-base+, +thunk-size+
;; bytes ([ANYPS5] core/libs/prx/libkernel's InternalSegmentInfo)
(defhle "libkernel" "sceKernelInternalMemoryGetModuleSegmentInfo" :ret :i32 :args ((out :addr))
  (if (= out 0)
      (kerr -14)
      (progn (mem-write 64 out +thunk-base+ :le) (mem-write 64 (+ out 8) +thunk-size+ :le) 0)))

;;; ---- the file system's other calls -----------------------------------------------------------------
;;; rename, truncate, chmod and utimes of a path, fchmod of a descriptor. A writable mount's file is the
;;; host's: rename and truncate change it; modes and times are not kept (the host's file has its own), so
;;; chmod and utimes of a file that is there succeed. The game's directory and the console's other paths
;;; are read-only: EROFS (FreeBSD's answer for a read-only file system), or ENOENT when nothing is there.
;;; A rename between two mounts is EXDEV. Errno values FreeBSD's (sys/errno.h).

(defhost host-fs-rename ((from u32) (flen u32) (to u32) (tlen u32)) s32 -1)

(defun path-rename (from to)
  "rename guest path FROM to TO -> 0 or a kernel error"
  (declare (type u64 from to))
  (let* ((top *stage-top*) (m (mount-of from)) (n (mount-of to)) (r (kerr -30)))
    (declare (type u64 r))
    (cond ((and (>= m 0) (= m n))
           (let* ((f (fs-path from (wrap 32 m))) (flen *app-path-len*) (d (fs-path to (wrap 32 n)))
                  (e (host-fs-rename f flen d *app-path-len*)))
             (setq r (if (< e 0) (kerr (fs-errno e)) 0))))
          ((and (>= m 0) (>= n 0)) (setq r (kerr -18))))                    ; EXDEV
    (setq *stage-top* top)
    r))

(defun path-there (path)
  "0 when guest path PATH names a file or directory of a writable mount, EROFS when it names one of the
   game's, else the kernel error stat gives"
  (declare (type u64 path))
  (let* ((top *stage-top*) (st (stage-alloc 120)) (r (path-stat path st)))
    (declare (type u64 r))
    (setq *stage-top* top)
    (cond ((/= r 0) r)
          ((>= (mount-of path) 0) 0)
          (t (kerr -30)))))

(defun path-truncate (path len)
  "cut or extend the file at guest path PATH to LEN bytes -> 0 or a kernel error"
  (declare (type u64 path len))
  (let ((r (path-there path)))
    (declare (type u64 r))
    (if (/= r 0)
        r
        (let ((fd (file-open path 1)))                                       ; O_WRONLY
          (if (< fd 0)
              (kerr fd)
              (let ((e (fd-truncate (wrap 32 fd) len))) (fd-close fd) e))))))

(defun fd-chmod (fd)
  "fchmod of descriptor FD -> 0 or a kernel error: EBADF, EINVAL for a socket, EROFS for the game's"
  (declare (type u64 fd))
  (cond ((< fd 3) 0)
        ((not (fd-ok fd)) (kerr -9))
        ((= (aref *fd-kind* fd) +fd-sock+) (kerr -22))
        ((= (aref *fd-kind* fd) +fd-app+) (kerr -30))
        (t 0)))

(defhle "libkernel" "sceKernelRename" :ret :i32 :args ((from :addr) (to :addr)) (path-rename from to))
(defposix ("rename" "_rename") (from to) (path-rename from to))
(defhle "libkernel" "sceKernelTruncate" :ret :i32 :args ((path :addr) (len :i64)) (path-truncate path len))
(defhle "libkernel" "sceKernelChmod" :ret :i32 :args ((path :addr) (mode :u16)) (path-there path))
(defhle "libkernel" "sceKernelFchmod" :ret :i32 :args ((fd :i32) (mode :u16)) (fd-chmod fd))
(defhle "libkernel" "sceKernelUtimes" :ret :i32 :args ((path :addr) (times :addr)) (path-there path))
;; The POSIX forms: the same checks (a file's mode and times are not kept), -1 and errno on a failure.
;; futimes needs a file: FreeBSD's getvnode gives EINVAL for a socket, as for fchmod.
(defposix ("chmod") (path mode) (path-there path))
(defposix ("fchmod") (fd mode) (fd-chmod fd))
(defposix ("utimes") (path times) (path-there path))
(defposix ("futimes") (fd times) (fd-chmod fd))

;; (addr len): memory is never paged out here, so every range is locked already
(defhle "libkernel" "sceKernelMlock" :ret :i32 :args ((addr :addr) (len :u64)) 0)

;;; ---- the process's use of the machine --------------------------------------------------------------
;;; getrusage(who, *rusage): FreeBSD's struct rusage (sys/resource.h, 144 bytes): ru_utime and ru_stime
;;; (struct timeval each), then 14 longs. who RUSAGE_SELF 0, RUSAGE_CHILDREN -1 (no children: all zero),
;;; RUSAGE_THREAD 1; another EINVAL, NULL EFAULT. The user time is the guest's clock, the system time 0.
(defposix ("getrusage" "_getrusage") (who out)
  (let ((w (sext 32 (wrap 32 who))))
    (declare (type (signed-byte 64) w))
    (cond ((or (< w -1) (> w 1)) (kerr -22))
          ((= out 0) (kerr -14))
          (t (guest-zero (wrap 32 out) 144)
             (unless (= w -1)
               (let ((us (guest-usec)))
                 (mem-write 64 out (floor us 1000000) :le)
                 (mem-write 64 (+ out 8) (mod us 1000000) :le)))
             0))))

;; (exception typeName what ...): the C++ exception the program is about to throw, for the debugger:
;; said, nothing else ([KYTYPS5] names the call; its arguments past the first are not documented)
(defhle "libkernel" "sceKernelDebugWriteCppExceptionInfo" :ret :i32 :args ((exc :addr) (unknown :u64) (name :addr) (what :addr))
  (say 1 "kernel: C++ exception at " (hex exc 8) " of type "
       (text (wrap 32 name) (if (= name 0) 0 (cstr-len (wrap 32 name) 256))))
  0)

;; signal(sig, handler) -> the old handler: SIG_DFL (0), as no action is kept (services.lisp's
;; sigaction); a signal out of 1..128, or SIGKILL (9) or SIGSTOP (17), which cannot be caught, gives
;; SIG_ERR (-1) and EINVAL (FreeBSD's signal(3))
(defhle "libkernel" "signal" :ret :addr :args ((sig :i32) (handler :addr))
  (if (or (< sig 1) (> sig 128) (= sig 9) (= sig 17))
      (progn (set-errno 22) #xFFFFFFFFFFFFFFFF)
      0))

;;; ---- additional POSIX / libkernel helpers ---------------------------------------------------------

(declaim (type u16 *proc-umask*))
(defparameter *proc-umask* #o022)

(defun put-statfs (st)
  "fill FreeBSD 9 struct statfs (version #x20030518, #x1D8 bytes) at ST -> 0 or EFAULT"
  (declare (type u64 st))
  (if (= st 0)
      (kerr -14)
      (progn (guest-zero (wrap 32 st) #x1D8)
             (mem-write 32 st #x20030518 :le)
             (mem-write 64 (+ st 16) #x4000 :le)
             (mem-write 64 (+ st 24) #x10000 :le)
             (mem-write 64 (+ st 32) #x100000 :le)
             (mem-write 64 (+ st 40) #x80000 :le)
             (mem-write 64 (+ st 48) #x80000 :le)
             0)))

(defhle "libkernel" "sceKernelLstat" :ret :i32 :args ((path :addr) (st :addr))
  (path-stat path st))
(defhle "libkernel" "sceKernelFlock" :ret :i32 :args ((fd :i32) (op :i32))
  (cond ((not (fd-ok fd)) (kerr -9))
        ((= (aref *fd-kind* fd) +fd-sock+) (kerr -45))
        ((= (logand op 11) 0) (kerr -22))
        (t 0)))
;; normalize a guest path: collapse repeated slashes and strip trailing slash (except "/")
(defhle "libkernel" "sceKernelNormalizePath" :ret :i32 :args ((path :addr) (out :addr) (size :usize))
  (cond ((or (= path 0) (= out 0) (= size 0)) (kerr -22))
        (t (let ((len (cstr-len (wrap 32 path) 1024)) (w 0) (prev-slash 0))
             (declare (type u32 len w prev-slash))
             (dotimes (i len)
               (let ((c (mem-read 8 (+ path i))))
                 (when (and (or (/= c 47) (= prev-slash 0)) (< (+ w 1) size))
                   (mem-write 8 (+ out w) c)
                   (setq w (+ w 1) prev-slash (if (= c 47) 1 0)))))
             (when (and (> w 1) (= (mem-read 8 (+ out (- w 1))) 47)) (setq w (- w 1)))
             (mem-write 8 (+ out w) 0)
             0))))
(defhle "libkernel" "is_in_sandbox" :ret :i32 :args () 1)
(defhle "libkernel" "statfs" :ret :i32 :args ((path :addr) (st :addr))
  (posix-ret (if (= path 0) (kerr -14) (put-statfs st))))
(defhle "libkernel" "fstatfs" :ret :i32 :args ((fd :i32) (st :addr))
  (posix-ret (cond ((not (fd-ok fd)) (kerr -9))
                   ((= (aref *fd-kind* fd) +fd-sock+) (kerr -45))
                   (t (put-statfs st)))))
(defhle "libkernel" "umask" :ret :u16 :args ((mask :u16))
  (let ((old *proc-umask*)) (setq *proc-umask* (wrap 16 (logand mask #o777))) old))
(defhle "libkernel" "settimeofday" :ret :i32 :args ((tv :addr) (tz :addr))
  (posix-ret (kerr -1)))                                       ; EPERM
(defhle "libkernel" "sceKernelSettimeofday" :ret :i32 :args ((tv :addr) (tz :addr))
  (kerr -1))                                                   ; EPERM
;; uuidgen(store, count): fill COUNT RFC 4122 v4 UUIDs at STORE (FreeBSD uuidgen(2))
(defhle "libkernel" "uuidgen" :ret :i32 :args ((store :addr) (count :i32))
  (let ((n (sext 32 (wrap 32 count))))
    (declare (type (signed-byte 64) n))
    (posix-ret (cond ((or (= store 0) (< n 1) (> n 2048)) (kerr -22))
                     (t (dotimes (i (wrap 32 n))
                          (let ((p (+ store (* 16 i))))
                            (mem-write 64 p (random-next) :le)
                            (mem-write 64 (+ p 8) (random-next) :le)
                            (mem-write 8 (+ p 6) (logior #x40 (logand (mem-read 8 (+ p 6)) 15)))
                            (mem-write 8 (+ p 8) (logior #x80 (logand (mem-read 8 (+ p 8)) #x3F)))))
                        0)))))
;; *at file calls: absolute paths work directly; relative paths accept AT_FDCWD (-100) and refuse non-AT_FDCWD dirfd with EBADF
(defun at-dirfd-ok (dirfd path)
  (declare (type u64 dirfd path))
  (or (= (wrap 32 dirfd) (wrap 32 -100))
      (and (/= path 0) (= (mem-read 8 path) 47))))
(defhle "libkernel" "openat" :ret :i32 :args ((dirfd :i32) (path :addr) (flags :i32) (mode :u16))
  (posix-ret (if (not (at-dirfd-ok dirfd path)) (kerr -9)
                 (let ((fd (file-open path flags))) (if (< fd 0) (kerr fd) fd)))))
(defhle "libkernel" "_openat" :ret :i32 :args ((dirfd :i32) (path :addr) (flags :i32) (mode :u16))
  (posix-ret (if (not (at-dirfd-ok dirfd path)) (kerr -9)
                 (let ((fd (file-open path flags))) (if (< fd 0) (kerr fd) fd)))))
(defhle "libkernel" "fstatat" :ret :i32 :args ((dirfd :i32) (path :addr) (st :addr) (flags :i32))
  (posix-ret (if (not (at-dirfd-ok dirfd path)) (kerr -9) (path-stat path st))))
(defhle "libkernel" "mkdirat" :ret :i32 :args ((dirfd :i32) (path :addr) (mode :u16))
  (posix-ret (if (not (at-dirfd-ok dirfd path)) (kerr -9) (path-mkdir path))))
(defhle "libkernel" "unlinkat" :ret :i32 :args ((dirfd :i32) (path :addr) (flags :i32))
  (posix-ret (if (not (at-dirfd-ok dirfd path)) (kerr -9)
                 (if (logbitp 9 flags) (path-rmdir path) (path-unlink path))))) ; AT_REMOVEDIR #x200
(defhle "libkernel" "renameat" :ret :i32 :args ((oldfd :i32) (from :addr) (newfd :i32) (to :addr))
  (posix-ret (if (or (not (at-dirfd-ok oldfd from)) (not (at-dirfd-ok newfd to)))
                 (kerr -9)
                 (path-rename from to))))
;; process/session/scheduling POSIX calls not in kproc/kmisc
(defhle "libkernel" "setsid" :ret :i32 :args () 1)
(defhle "libkernel" "wait3" :ret :i32 :args ((status :addr) (options :i32) (rusage :addr))
  (posix-ret (kerr -10)))                                      ; ECHILD
(defhle "libkernel" "wait4" :ret :i32 :args ((pid :i32) (status :addr) (options :i32) (rusage :addr))
  (posix-ret (kerr -10)))                                      ; ECHILD
(defhle "libkernel" "_wait4" :ret :i32 :args ((pid :i32) (status :addr) (options :i32) (rusage :addr))
  (posix-ret (kerr -10)))                                      ; ECHILD
(defhle "libkernel" "sched_rr_get_interval" :ret :i32 :args ((pid :i32) (tp :addr))
  (posix-ret (cond ((not (or (= (wrap 32 pid) 0) (= (wrap 32 pid) 1))) (kerr -3))
                   ((= tp 0) (kerr -14))
                   (t (mem-write 64 tp 0 :le) (mem-write 64 (+ tp 8) 10000000 :le) 0))))
(defhle "libkernel" "sched_setscheduler" :ret :i32 :args ((pid :i32) (policy :i32) (param :addr))
  (posix-ret (cond ((not (or (= (wrap 32 pid) 0) (= (wrap 32 pid) 1))) (kerr -3))
                   ((= param 0) (kerr -14))
                   (t 0))))
