;;;; libc.lisp - the C library as HLE: essential libc.prx intercepts and fallback functions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game ships its C library (sce_module/libc.prx): the C standard's
;;;; functions and Dinkumware's C++ library (strings, streams, locales),
;;;; whose objects the game's own inline code lays out. The module loads in
;;;; both modes; in hle mode hle-patch-module (boot.lisp's hook) patches
;;;; only the exports HLE must intercept (the shared heap/mspace/new/delete
;;;; allocators, C++ guards/exit, console I/O/time, base inline memory/string
;;;; ops, and x87 math), leaving all other exports of libc.prx to run as
;;;; guest code; newer helpers defined here or in libcs.lisp serve only as
;;;; fallbacks when no loaded module exports the NID. The functions are the
;;;; C standard's [C11] and POSIX's, written on the guest's memory; their
;;;; NIDs are computed from their names (nid.lisp).

(in-package :os.orbis)

;; (guest-str= ea len "lit"): are the LEN bytes at EA the literal's
(defmacro guest-str= (ea len lit)
  (let ((e (gensym "E")))
    `(let ((,e ,ea))
       (and (= ,len ,(length lit))
            ,@(loop for c across lit for i from 0 collect `(= (mem-read 8 (+ ,e ,i)) ,(char-code c)))))))

;; NIDs that hle-patch-module must take over when libc.prx is loaded: shared heap/mspace/C++
;; allocators, process/C++ runtime guards, console I/O/time, base inline string/mem ops, base
;; x87 math, and base libcs. Every other libc HLE stays fallback-only (used only when no loaded
;; guest module exports the symbol).
(defmacro define-libc-patch-table ()
  (let* ((names
           '("atexit" "__cxa_atexit" "__cxa_guard_acquire" "__cxa_guard_release"
             "__cxa_guard_abort" "__cxa_finalize" "_Stoul" "abort" "exit"
             "malloc" "free" "calloc" "realloc" "memalign" "reallocalign"
             "posix_memalign" "aligned_alloc" "malloc_usable_size" "malloc_stats" "malloc_stats_fast"
             "sceLibcMspaceCreate" "sceLibcMspaceDestroy" "sceLibcMspaceMalloc" "sceLibcMspaceFree"
             "sceLibcMspaceCalloc" "sceLibcMspaceRealloc" "sceLibcMspaceMemalign"
             "sceLibcMspaceReallocalign" "sceLibcMspacePosixMemalign"
             "sceLibcMspaceMallocUsableSize" "sceLibcMspaceMallocStats" "sceLibcMspaceMallocStatsFast"
             "_Znwm" "_Znam" "_ZdlPv" "_ZdaPv" "_ZdlPvm" "_ZdaPvm"
             "_ZnwmRKSt9nothrow_t" "_ZnamRKSt9nothrow_t" "_ZdlPvRKSt9nothrow_t" "_ZdaPvRKSt9nothrow_t"
             "_ZnwmSt11align_val_t" "_ZnamSt11align_val_t"
             "_ZnwmSt11align_val_tRKSt9nothrow_t" "_ZnamSt11align_val_tRKSt9nothrow_t"
             "_ZdlPvSt11align_val_t" "_ZdaPvSt11align_val_t"
             "_ZdlPvmSt11align_val_t" "_ZdaPvmSt11align_val_t"
             "memcpy" "memmove" "memset" "memcmp" "memchr"
             "strlen" "strcmp" "strncmp" "strcasecmp" "strncasecmp"
             "strcpy" "strncpy" "strcat" "strncat" "strchr" "strrchr" "strstr" "strdup" "strndup"
             "time" "printf" "vprintf" "sprintf" "snprintf" "vsprintf" "vsnprintf" "puts" "putchar"
             "sqrt" "sqrtf" "sin" "sinf" "cos" "cosf" "fabs" "fabsf"
             "floor" "floorf" "ceil" "ceilf" "trunc" "truncf" "round" "roundf" "rint" "rintf"
             "fmod" "fmodf" "ldexp" "ldexpf" "frexp" "modf" "modff"
             "exp" "expf" "exp2f" "pow" "powf" "tan" "tanf" "atan" "atanf" "atan2" "atan2f"
             "asin" "asinf" "acos" "acosf" "__fpclassifyd" "significand" "significandf" "_Fltrounds"
             "set_constraint_handler_s" "ignore_handler_s" "strtok_s" "wcscpy_s" "wcstombs_s"
             "mbstowcs" "asctime_s" "ctime_s" "localeconv" "_Sinh" "__udivti3"))
         (nids (sort (remove-duplicates (mapcar #'compute-orbis-nid names)) #'<))
         (n (length nids)))
    `(progn
       (defconstant +libc-patch-count+ ,n)
       (declaim (type (simple-array u64 (,n)) *libc-patch-nids*))
       (defparameter *libc-patch-nids*
         (make-array ,n :element-type 'u64 :initial-contents ',nids)))))
(define-libc-patch-table)

(defun libc-patch-nid-p (nid)
  "T when NID is an essential libc.prx export that hle-patch-module must intercept"
  (declare (type u64 nid))
  (let ((lo 0) (hi +libc-patch-count+) (hit 0))
    (declare (type u32 lo hi) (type u8 hit))
    (loop while (and (= hit 0) (< lo hi)) do
      (let* ((mid (ash (+ lo hi) -1))
             (x (aref *libc-patch-nids* mid)))
        (declare (type u32 mid) (type u64 x))
        (cond ((= x nid) (setq hit 1))
              ((< x nid) (setq lo (+ mid 1)))
              (t (setq hi mid)))))
    (= hit 1)))

(defun export-conflict-p (m s h)
  "does another exported function of module M lie at symbol S's address that the HLE takes over with
   a function other than H (sym-parse's *SYM-...* are left as they were)"
  (declare (type u32 m) (type u64 s) (type (signed-byte 32) h))
  (let ((v (guest-ref oelf-sym value s)) (r 0) (nid *sym-nid*) (lib *sym-lib*))
    (declare (type u64 v nid) (type u8 r) (type (signed-byte 32) lib))
    (dotimes (j (floor (aref *mod-symsz* m) (guest-sizeof oelf-sym)))
      (let* ((o (module-sym m j)) (info (guest-ref oelf-sym info o)))
        (when (and (= r 0) (/= o s) (= (guest-ref oelf-sym value o) v) (= (logand info 15) 2)
                   (or (= (ash info -4) 1) (= (ash info -4) 2))
                   (sym-parse m (+ (aref *mod-strtab* m) (guest-ref oelf-sym name o)))
                   (libc-patch-nid-p *sym-nid*))
          (let ((g (hle-resolve (aref *lib-hash* *sym-lib*) *sym-nid*)))
            (when (and (>= g 0) (/= g h) (not (hle-todo-p (wrap 32 g))))
              (setq r 1))))))
    (setq *sym-nid* nid *sym-lib* lib)
    (= r 1)))

(defun hle-patch-module (m)
  "when module M is libc.prx: each essential exported function (STT_FUNC, at least 5 bytes long,
   listed in *LIBC-PATCH-NIDS*) the HLE defines (not a TODO) begins with JMP rel32 to its thunk.
   Non-essential libc helpers are left untouched in libc.prx and used only as fallbacks when no
   loaded guest module exports the NID. One whose address another intercepted export shares is left
   as it is (a PS5 game's libc.prx can be stubs that share one address)."
  (declare (type u32 m))
  (when (guest-str= (aref *mod-name* m) (aref *mod-namelen* m) "libc.prx")
    (let ((k 0) (shared 0))
      (declare (type u32 k shared))
      (dotimes (i (floor (aref *mod-symsz* m) (guest-sizeof oelf-sym)))
        (let* ((s (module-sym m i)) (info (guest-ref oelf-sym info s)) (bind (ash info -4)))
          (when (and (/= (guest-ref oelf-sym value s) 0) (or (= bind 1) (= bind 2)) (= (logand info 15) 2)
                     (>= (guest-ref oelf-sym size s) 5)
                     (sym-parse m (+ (aref *mod-strtab* m) (guest-ref oelf-sym name s)))
                     (libc-patch-nid-p *sym-nid*))
            (let ((h (hle-resolve (aref *lib-hash* *sym-lib*) *sym-nid*)))
              (when (and (>= h 0) (not (hle-todo-p (wrap 32 h))))
                (if (export-conflict-p m s h)
                    (setq shared (+ shared 1))
                    (let ((a (+ (aref *mod-base* m) (guest-ref oelf-sym value s))))
                      (mem-write 8 a #xE9)
                      (mem-write 32 (+ a 1) (wrap 32 (- (+ +thunk-base+ (* 16 h)) (+ a 5))) :le)
                      (setq k (+ k 1)))))))))
      (isa.x86:x86-cache-flush)
      (say 1 "orbis: libc.prx: " (udec k) " functions taken over by the HLE")
      (when (> shared 0)
        (say 1 "orbis: libc.prx: " (udec shared) " functions not taken over: another function the HLE has"
             " shares their address")))))

;;; ---- start-up and C++ run time ------------------------------------------------------------------
;;; atexit handlers never run (the program's end is the run's); a static guard's first byte says
;;; that its object is constructed (the Itanium C++ ABI, 3.3.2 [CXXABI]).

(defhle "libc" "atexit" :ret :i32 :args ((fn :addr)) 0)
(defhle "libc" "__cxa_atexit" :ret :i32 :args ((fn :addr) (arg :addr) (dso :addr)) 0)
(defhle "libc" "__cxa_guard_acquire" :ret :i32 :args ((g :addr)) (if (= (mem-read 8 g) 0) 1 0))
(defhle "libc" "__cxa_guard_release" :ret :void :args ((g :addr)) (mem-write 8 g 1) 0)
(defhle "libc" "__cxa_guard_abort" :ret :void :args ((g :addr)) 0)
;; the destructors __cxa_atexit would have kept: none, so finalizing runs nothing (CXXABI 3.3.5), nor
;; does libkernel's thread finalizer (NID kbw4UHHSYy0, (dso): [KYTYPS5] src/libs/libKernel.cpp calls it
;; pthread_cxa_finalize, a name whose NID is another) or libc's per-thread ones
;; (_sceLibcInternalThreadAtexit keeps nothing, as atexit does; _sceLibcInternalThreadDtors runs what it
;; kept)
(defhle "libc" "__cxa_finalize" :ret :void :args ((dso :addr)) 0)
(defhle "libkernel" "#kbw4UHHSYy0" :ret :void :args ((dso :addr)) 0)
(defhle "libSceLibcInternalExt" "_sceLibcInternalThreadAtexit" :ret :i32 :args ((fn :addr) (arg :addr) (dso-symbol :addr)) 0)
(defhle "libSceLibcInternalExt" "_sceLibcInternalThreadDtors" :ret :void :args () 0)
;; an import of libc.prx's from libSceLibcInternalExt (_sceLibcInternalForceTlsDestructor): no TLS
;; destructors are queued here, so forcing them succeeds immediately

;; a variable of libSceLibcInternal's (its name not known: the NID's): a u32 that libc.prx reads as a
;; flag, set
(defhle-object "libSceLibcInternal" "#ZT4ODD2Ts9o" 4 (a) (mem-write 32 a 1 :le))
;; (the heap's report of a misuse, for the game): said
(defhle "libSceLibcInternalExt" "sceLibcInternalHeapErrorReportForGame" :ret :void :args ((a :addr) (b :addr) (c :u32))
  (say 1 "libc: heap error report for the game (" (hex a 8) " " (hex b 8) " " (hex c 8) ")")
  0)
;; (heap name): a backtrace the game asks for, said with the heap's name and the caller ([ANYPS5]
;; src/HeapDiagnostics.cpp prints them to stderr)
(defhle "libSceLibcInternalExt" "sceLibcInternalBacktraceForGame" :ret :void :args ((heap-name :addr))
  (say 1 "libc: backtrace for the game, heap " (text heap-name (if (= heap-name 0) 0 (cstr-len heap-name 64)))
       ", from " (hex (mem-read 64 (gpr 4) :le) 8))
  0)
;; the malloc parameters of the game's: none ([ANYPS5] src/FileAndHeap.cpp returns null)
(defhle "libSceLibcInternal" "_sceLibcGetMallocParam" :ret :addr :args () 0)

;; _Stoul(s, *endptr, base): Dinkumware's strtoul (C11 7.22.1.4 [C11]): spaces skipped, a sign, then
;; digits of BASE (2..36; 0: "0x" hexadecimal, "0" octal, else decimal; 16 may have "0x"). No digits:
;; 0, *ENDPTR = S. Too large: ULONG_MAX and ERANGE (34). A minus negates the value modulo 2^64.
(defun digit-value (c)
  "the value of the digit or letter C, or 99"
  (declare (type u64 c))
  (cond ((and (>= c 48) (<= c 57)) (- c 48))
        ((and (>= c 97) (<= c 122)) (- c 87))
        ((and (>= c 65) (<= c 90)) (- c 55))
        (t 99)))

(defhle "libc" "_Stoul" :ret :u64 :args ((str :addr) (endp :addr) (base :i32))
  (let ((p str) (neg 0) (b (wrap 32 base)) (v 0) (any 0) (over 0))
    (declare (type u64 p neg b v any over))
    (loop while (let ((c (mem-read 8 p))) (or (= c 32) (and (>= c 9) (<= c 13)))) do (setq p (+ p 1)))
    (cond ((= (mem-read 8 p) 45) (setq neg 1 p (+ p 1)))
          ((= (mem-read 8 p) 43) (setq p (+ p 1))))
    (when (and (or (= b 0) (= b 16)) (= (mem-read 8 p) 48) (= (logior (mem-read 8 (+ p 1)) 32) 120)
               (< (digit-value (mem-read 8 (+ p 2))) 16))
      (setq b 16 p (+ p 2)))
    (when (= b 0) (setq b (if (= (mem-read 8 p) 48) 8 10)))
    (if (or (< b 2) (> b 36))
        (progn (unless (= endp 0) (mem-write 64 endp str :le)) (set-errno 22) 0)
        (progn
          (loop while (< (digit-value (mem-read 8 p)) b) do
            (let ((d (digit-value (mem-read 8 p))))
              (declare (type u64 d))
              (if (> v (floor (- #xFFFFFFFFFFFFFFFF d) b))
                  (setq over 1)
                  (setq v (+ (* v b) d)))
              (setq any 1 p (+ p 1))))
          (unless (= endp 0) (mem-write 64 endp (if (= any 1) p str) :le))
          (cond ((= over 1) (set-errno 34) #xFFFFFFFFFFFFFFFF)
                ((= neg 1) (wrap 64 (- 0 v)))
                (t v))))))
(defhle "libc" "abort" :ret :addr :args ((arg0 :u64) (arg1 :u64) (arg2 :u64) (arg3 :u64) (arg4 :u64) (arg5 :u64))
  (say 0 "libc: abort")
  (setq *cpu-stopped* 1 *exit-code* 134)
  0)
(defhle "libc" "exit" :ret :void :args ((code :i32))
  (say 1 "libc: exit (" (udec code) ")")
  (setq *cpu-stopped* 1 *exit-code* code)
  0)

;;; ---- the heap ------------------------------------------------------------------------------------
;;; Blocks of power-of-two sizes from 32 bytes up, from an arena of the kernel's range; a block's
;;; 16 bytes before the pointer hold where the block starts and its size class, so free and
;;; realloc find them (memalign's pointer may lie further in). Free blocks go on a list per class.

(defconstant +heap-arena+ #x10000000)          ; 256 MiB at a time
(declaim (type (simple-array u64 (64)) *heap-free*) (type u64 *heap-next* *heap-end*)
         (type u64 *heap-system* *heap-inuse* *heap-max-inuse*))
(defparameter *heap-free* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *heap-next* 0)
(defparameter *heap-end* 0)
(defparameter *heap-system* 0)       ; the bytes of the arenas taken from the kernel
(defparameter *heap-inuse* 0)        ; the bytes of the blocks given out, and their most
(defparameter *heap-max-inuse* 0)

(defun heap-class (n)
  "the size class of a block holding N bytes and its header"
  (declare (type u64 n))
  (max 5 (integer-length (- (+ n 16) 1))))

(defun heap-block (c)
  "a free block of class C -> its address, 0 when the heap is full"
  (declare (type u64 c))
  (let ((b (aref *heap-free* c)))
    (if (/= b 0)
        (progn (setf (aref *heap-free* c) (mem-read 64 b :le)) b)
        (let ((size (ash 1 c)))
          (when (> (+ *heap-next* size) *heap-end*)
            (setq *heap-next* (kmem-alloc (max size +heap-arena+) #x4000)
                  *heap-end* (+ *heap-next* (max size +heap-arena+)))
            (unless (= *heap-next* 0) (setq *heap-system* (+ *heap-system* (max size +heap-arena+)))))
          (if (= *heap-next* 0)
              0
              (let ((p *heap-next*)) (setq *heap-next* (+ p size)) p))))))

(defconstant +heap-magic+ #xA110C0DE00)          ; a block's class word: the class in its low byte

(defun heap-alloc (n align)
  "N bytes, ALIGN-aligned (a power of two, at least 16) -> the address, 0 when full"
  (declare (type u64 n align))
  (let* ((c (heap-class (+ n (- align 16)))) (b (heap-block c)))
    (if (= b 0)
        0
        (let ((p (logand (+ b 16 (- align 1)) (lognot (- align 1)))))
          (mem-write 64 (- p 16) b :le)
          (mem-write 64 (- p 8) (logior +heap-magic+ c) :le)
          (setq *heap-inuse* (+ *heap-inuse* (ash 1 c)) *heap-max-inuse* (max *heap-max-inuse* *heap-inuse*))
          p))))

(defun heap-p (p)
  "is P a block heap-alloc gave (its words before it as it wrote them)?"
  (declare (type u64 p))
  (and (>= p 16) (= (logand (mem-read 64 (- p 8) :le) (lognot 255)) +heap-magic+)
       (let ((b (mem-read 64 (- p 16) :le)))
         (and (< b p) (>= (+ b (ash 1 (logand 63 (mem-read 64 (- p 8) :le)))) p)))))

(declaim (type u32 *heap-bad-frees*))
(defparameter *heap-bad-frees* 0)

(defun heap-free (p)
  "give block P back; a pointer heap-alloc didn't give is left alone (said once)"
  (declare (type u64 p))
  (when (/= p 0)
    (if (heap-p p)
        (let ((b (mem-read 64 (- p 16) :le)) (c (logand 63 (mem-read 64 (- p 8) :le))))
          (mem-write 64 (- p 8) 0 :le)                    ; freed twice: left alone too
          (setq *heap-inuse* (- *heap-inuse* (ash 1 c)))
          (mem-write 64 b (aref *heap-free* c) :le)
          (setf (aref *heap-free* c) b))
        (progn
          (when (= *heap-bad-frees* 0)
            (say 1 "libc: free of " (hex p 8) ", not the heap's, from " (hex (mem-read 64 (gpr 4) :le) 8)))
          (setq *heap-bad-frees* (wrap 32 (+ *heap-bad-frees* 1)))))))

(defun heap-size (p)
  "the bytes block P can hold from P"
  (declare (type u64 p))
  (- (+ (mem-read 64 (- p 16) :le) (ash 1 (logand 63 (mem-read 64 (- p 8) :le)))) p))

(defun heap-realloc (p n)
  (declare (type u64 p n))
  (cond ((= p 0) (heap-alloc n 16))
        ((<= n (heap-size p)) p)
        (t (let ((q (heap-alloc n 16)))
             (when (/= q 0)
               (guest-move (wrap 32 q) (wrap 32 p) (heap-size p))
               (heap-free p))
             q))))

;;; ---- the game's own allocator ------------------------------------------------------------------
;;; A program may bring its own malloc and operators new and delete: its process parameters
;;; (PT_SCE_PROCPARAM: size u64 at 0, "ORBI" at 8) point at #x38 to the C library's, which point at
;;; #x30 to the malloc replacement table (its size u64 at 0, a version at 8, initialise at #x10,
;;; finalise at #x18, then from #x20 malloc, free, calloc, realloc, memalign, reallocalign,
;;; posix_memalign, malloc_stats, malloc_stats_fast, malloc_usable_size) and at #x38 to the new
;;; replacement table (from #x10: new, new nothrow, new[], new[] nothrow, delete, delete nothrow,
;;; delete[], delete[] nothrow, sized delete, its nothrow, sized delete[], its nothrow); a null entry
;;; is not replaced. The layout is [ANYPS5]'s core/libs/prx/libc/src/ApplicationHeap.cpp and
;;; core/libs/SceTypes.hpp (MallocReplace, NewReplace); a Unity game's tables are of size #x78 and
;;; #xC0 (the new table's entries past the twelfth *unverified*). libc.prx's own start calls the
;;; initialise entry. With a replacement, these functions jump to the game's (its arguments
;;; untouched, it returns to the caller): one heap, the game's, as on the console. A Unity game's
;;; free aborts on a block of the HLE's heap. Read once, at the first call (after the relocations).

(declaim (type (simple-array u64 (22)) *repl*) (type u8 *repl-read*))
(defparameter *repl* (make-array 22 :element-type 'u64 :initial-element 0))
(defparameter *repl-read* 0)

(defun repl-table (tab first n at)
  "the N entries from FIRST of the table at TAB (as many as its size word holds) into *REPL* from AT"
  (declare (type u64 tab first n at))
  (when (/= tab 0)
    (let ((size (mem-read 64 tab :le)))
      (dotimes (i n)
        (when (<= (+ first (* 8 i) 8) size)
          (setf (aref *repl* (+ at i)) (mem-read 64 (+ tab first (* 8 i)) :le)))))))

(defun repl-load ()
  (setq *repl-read* 1)
  (let ((pp (if (> *mod-count* 0) (aref *mod-procparam* 0) 0)))
    (when (and (/= pp 0) (>= (mem-read 64 pp :le) #x40) (= (mem-read 32 (+ pp 8) :le) #x4942524F))
      (let ((lp (mem-read 64 (+ pp #x38) :le)))
        (when (and (/= lp 0) (>= (mem-read 64 lp :le) #x38))
          (repl-table (mem-read 64 (+ lp #x30) :le) #x20 10 0)
          (when (>= (mem-read 64 lp :le) #x40)
            (repl-table (mem-read 64 (+ lp #x38) :le) #x10 12 10)))))))

(defun repl (i)
  "the game's replacement of function I (0 to 9 the malloc table's, 10 to 21 the new table's), or 0"
  (declare (type u32 i))
  (when (= *repl-read* 0) (repl-load))
  (aref *repl* i))

;; (repl-or (i ...) body...): when the game replaces the first of the functions I, a jump to it;
;; else BODY, the HLE's own
(defmacro repl-or (is &body body)
  (let ((g (gensym "G")))
    `(let ((,g ,(reduce (lambda (i rest) `(let ((r (repl ,i))) (if (/= r 0) r ,rest))) is :from-end t
                        :initial-value 0)))
       (if (/= ,g 0)
           (progn (setf (isa.x86:x86-rip cpu) ,g) (setq *cpu-rip-set* 1) 0)
           (progn ,@body)))))

;; _new_setup (table): the game's operators new and delete given at start-up, a table as the new
;; replacement table ([ANYPS5] src/RuntimeSupport.cpp, CrtNewSetup: size u64 at 0, eight entries at
;; #x10, four (the sized deletes) at #x50, ten (the aligned forms) at #x70). The eight all set or all
;; null, else 1; set, they and the four's set entries replace *REPL*'s; the ten all set or all null,
;; else 1 (when set: said, the aligned forms here call the game's memalign). A null table: 0
(defun repl-uniform-p (tab n)
  "are the N slots at TAB all null or all set"
  (declare (type u64 tab n))
  (let ((k 0))
    (declare (type u64 k))
    (dotimes (i n) (when (/= (mem-read 64 (+ tab (* 8 i)) :le) 0) (setq k (+ k 1))))
    (or (= k 0) (= k n))))
(defun new-setup (tab)
  (declare (type u64 tab))
  (when (= *repl-read* 0) (repl-load))
  (when (= tab 0) (return-from new-setup 0))
  (let ((size (mem-read 64 tab :le)) (set (/= (mem-read 64 (+ tab #x10) :le) 0)))
    (declare (type u64 size))
    (when (or (< size #x50) (not (repl-uniform-p (+ tab #x10) 8))) (return-from new-setup 1))
    (when set (dotimes (i 8) (setf (aref *repl* (+ 10 i)) (mem-read 64 (+ tab #x10 (* 8 i)) :le))))
    (when (< size #x70) (return-from new-setup 0))
    (when set
      (dotimes (i 4)
        (let ((v (mem-read 64 (+ tab #x50 (* 8 i)) :le)))
          (when (/= v 0) (setf (aref *repl* (+ 18 i)) v)))))
    (when (< size #xC0) (return-from new-setup 0))
    (unless (repl-uniform-p (+ tab #x70) 10) (return-from new-setup 1))
    (when (/= (mem-read 64 (+ tab #x70) :le) 0)
      (say 1 "libc: _new_setup: the game's aligned operators new and delete not used"))
    0))
(defhle "libSceLibcInternal" "_new_setup" :ret :i32 :args ((table :addr)) (new-setup table))

(defun repl-malloc (n)
  "N bytes from the game's malloc when it has one (a call of it), else the HLE's heap"
  (declare (type u64 n))
  (let ((g (repl 0)))
    (if (= g 0) (heap-alloc n 16) (guest-call g n 0 0 0))))

(defhle "libc" "malloc" :ret :addr :args ((n :usize)) (repl-or (0) (heap-alloc n 16)))
(defhle "libc" "free" :ret :void :args ((p :addr)) (repl-or (1) (heap-free p) 0))
(defhle "libc" "calloc" :ret :addr :args ((k :usize) (n :usize))
  (repl-or (2)
    (let ((p (heap-alloc (* k n) 16)))
      (when (/= p 0) (guest-zero (wrap 32 p) (* k n)))
      p)))
(defhle "libc" "realloc" :ret :addr :args ((p :addr) (n :usize)) (repl-or (3) (heap-realloc p n)))
(defhle "libc" "memalign" :ret :addr :args ((align :usize) (n :usize)) (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "reallocalign" :ret :addr :args ((p :addr) (n :usize) (align :usize))
  (repl-or (5) (if (and (/= p 0) (= (logand p (- (max 16 align) 1)) 0)) (heap-realloc p n) (heap-alloc n (max 16 align)))))
(defhle "libc" "posix_memalign" :ret :i32 :args ((out :addr) (align :usize) (n :usize))
  (repl-or (6)
    (let ((p (heap-alloc n (max 16 align))))
      (mem-write 64 out p :le)
      (if (= p 0) 12 0))))
(defun heap-write-stats (st)
  "fill SceLibcMallocManagedSize (at least #x28 bytes) at ST -> 0 or EINVAL"
  (declare (type u64 st))
  (if (or (= st 0) (< (mem-read 16 st :le) #x28))
      22
      (progn (mem-write 64 (+ st 8) *heap-system* :le)
             (mem-write 64 (+ st 16) *heap-system* :le)
             (mem-write 64 (+ st 24) *heap-max-inuse* :le)
             (mem-write 64 (+ st 32) *heap-inuse* :le)
             0)))
(defhle "libc" "malloc_stats" :ret :i32 :args ((st :addr)) (repl-or (7) (heap-write-stats st)))
(defhle "libc" "malloc_stats_fast" :ret :i32 :args ((st :addr)) (repl-or (8) (heap-write-stats st)))
(defhle "libc" "aligned_alloc" :ret :addr :args ((align :usize) (n :usize))
  (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "malloc_usable_size" :ret :usize :args ((p :addr)) (repl-or (9) (if (= p 0) 0 (heap-size p))))
;; the mspaces (sceLibcMspace*: a heap of the game's own, over memory it gives) share the one heap, so
;; the memory given is not used: when it is the kernel range's latest, it is given back (a Unity game
;; maps 2 GiB for its heap and 2 GiB of graphics memory, which together don't fit the 4 GiB)
(defhle "libc" "sceLibcMspaceCreate" :ret :u64 :args ((name :u64) (base :u64) (size :u64) (flag :u64))
  (kmem-forget base size)
  (cond ((= (+ base size) *kmem2-next*) (setq *kmem2-next* base))
        ((= (+ base size) *kmem-next*) (setq *kmem-next* base)))
  (say 2 "libc: mspace over " (hex base 8) " size " (hex size 8) " (the one heap)")
  1)
(defhle "libc" "sceLibcMspaceDestroy" :ret :i32 :args ((m :addr)) 0)
(defhle "libc" "sceLibcMspaceMalloc" :ret :addr :args ((m :addr) (n :usize)) (heap-alloc n 16))
(defhle "libc" "sceLibcMspaceFree" :ret :void :args ((m :addr) (p :addr)) (heap-free p) 0)
(defhle "libc" "sceLibcMspaceCalloc" :ret :addr :args ((m :addr) (k :usize) (n :usize))
  (let ((p (heap-alloc (* k n) 16)))
    (when (/= p 0) (guest-zero (wrap 32 p) (* k n)))
    p))
(defhle "libc" "sceLibcMspaceRealloc" :ret :addr :args ((m :addr) (p :addr) (n :usize)) (heap-realloc p n))
(defhle "libc" "sceLibcMspaceMemalign" :ret :addr :args ((m :addr) (align :usize) (n :usize)) (heap-alloc n (max 16 align)))
(defhle "libc" "sceLibcMspaceReallocalign" :ret :addr :args ((m :addr) (p :addr) (align :usize) (n :usize))
  (if (and (/= p 0) (= (logand p (- (max 16 align) 1)) 0)) (heap-realloc p n) (heap-alloc n (max 16 align))))
(defhle "libc" "sceLibcMspacePosixMemalign" :ret :i32 :args ((m :addr) (out :addr) (align :usize) (n :usize))
  (let ((p (heap-alloc n (max 16 align))))
    (mem-write 64 out p :le)
    (if (= p 0) 12 0)))
(defhle "libc" "sceLibcMspaceMallocUsableSize" :ret :usize :args ((p :addr)) (if (= p 0) 0 (heap-size p)))
;; (mspace *SceLibcMallocManagedSize): {size u16 (the caller's, at least #x28), version u16, reserved
;; u32, maxSystemSize, currentSystemSize, maxInuseSize, currentInuseSize}: the one heap's; else EINVAL
(defhle "libc" "sceLibcMspaceMallocStats" :ret :i32 :args ((m :addr) (st :addr)) (heap-write-stats st))
(defhle "libc" "sceLibcMspaceMallocStatsFast" :ret :i32 :args ((m :addr) (st :addr)) (heap-write-stats st))
(defhle "libc" "_Znwm" :ret :addr :args ((n :usize)) (repl-or (10) (heap-alloc n 16)))
(defhle "libc" "_Znam" :ret :addr :args ((n :usize)) (repl-or (12) (heap-alloc n 16)))
(defhle "libc" "_ZdlPv" :ret :void :args ((p :addr)) (repl-or (14) (heap-free p) 0))
(defhle "libc" "_ZdaPv" :ret :void :args ((p :addr)) (repl-or (16) (heap-free p) 0))
;; the other operators new and delete of the C++ library ([CXX17] 21.6.2): sized deletes (the size
;; unused), nothrow forms (no exception: null when there is no memory), the aligned forms (the
;; alignment, std::align_val_t, the argument after the size). Each must reach the one heap: a block
;; _Znwm gives that libc.prx's own _ZdlPvm frees goes to the game's replacement heap (a Unity game's
;; dlmalloc), which aborts on a block not its own
(defhle "libc" "_ZdlPvm" :ret :void :args ((p :addr) (n :usize)) (repl-or (18 14) (heap-free p) 0))
(defhle "libc" "_ZdaPvm" :ret :void :args ((p :addr) (n :usize)) (repl-or (20 16) (heap-free p) 0))
(defhle "libc" "_ZnwmRKSt9nothrow_t" :ret :addr :args ((n :usize) (nt :addr)) (repl-or (11) (heap-alloc n 16)))
(defhle "libc" "_ZnamRKSt9nothrow_t" :ret :addr :args ((n :usize) (nt :addr)) (repl-or (13) (heap-alloc n 16)))
(defhle "libc" "_ZdlPvRKSt9nothrow_t" :ret :void :args ((p :addr) (nt :addr)) (repl-or (15) (heap-free p) 0))
(defhle "libc" "_ZdaPvRKSt9nothrow_t" :ret :void :args ((p :addr) (nt :addr)) (repl-or (17) (heap-free p) 0))
(defhle "libc" "_ZnwmSt11align_val_t" :ret :addr :args ((n :usize) (align :usize))
  (when (/= (repl 4) 0) (setf (gpr 7) align (gpr 6) n))   ; memalign (align, n)
  (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "_ZnamSt11align_val_t" :ret :addr :args ((n :usize) (align :usize))
  (when (/= (repl 4) 0) (setf (gpr 7) align (gpr 6) n))   ; memalign (align, n)
  (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "_ZnwmSt11align_val_tRKSt9nothrow_t" :ret :addr :args ((n :usize) (align :usize) (nt :addr))
  (when (/= (repl 4) 0) (setf (gpr 7) align (gpr 6) n))   ; memalign (align, n)
  (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "_ZnamSt11align_val_tRKSt9nothrow_t" :ret :addr :args ((n :usize) (align :usize) (nt :addr))
  (when (/= (repl 4) 0) (setf (gpr 7) align (gpr 6) n))   ; memalign (align, n)
  (repl-or (4) (heap-alloc n (max 16 align))))
(defhle "libc" "_ZdlPvSt11align_val_t" :ret :void :args ((p :addr) (align :usize)) (repl-or (1) (heap-free p) 0))
(defhle "libc" "_ZdaPvSt11align_val_t" :ret :void :args ((p :addr) (align :usize)) (repl-or (1) (heap-free p) 0))
(defhle "libc" "_ZdlPvmSt11align_val_t" :ret :void :args ((p :addr) (n :usize) (align :usize)) (repl-or (1) (heap-free p) 0))
(defhle "libc" "_ZdaPvmSt11align_val_t" :ret :void :args ((p :addr) (n :usize) (align :usize)) (repl-or (1) (heap-free p) 0))

;;; ---- memory and strings ([C11] 7.24) ------------------------------------------------------------

(defun c-memmove (d s n)
  (declare (type u64 d s n))
  (if (or (<= d s) (>= d (+ s n)))
      (dotimes (i n) (mem-write 8 (+ d i) (mem-read 8 (+ s i))))
      (let ((i n)) (declare (type u64 i))
        (loop while (> i 0) do (setq i (- i 1)) (mem-write 8 (+ d i) (mem-read 8 (+ s i))))))
  d)

(defun c-strlen (s)
  (declare (type u64 s))
  (let ((n 0)) (declare (type u64 n))
    (loop while (/= (mem-read 8 (+ s n)) 0) do (setq n (+ n 1)))
    n))

(defun c-strncmp (a b n)
  "as strncmp, the difference of the first differing bytes (as unsigned char)"
  (declare (type u64 a b n))
  (let ((i 0) (r 0)) (declare (type u64 i) (type (signed-byte 32) r))
    (loop while (and (< i n) (= r 0))
          do (let ((x (mem-read 8 (+ a i))) (y (mem-read 8 (+ b i))))
               (cond ((/= x y) (setq r (- x y)))
                     ((= x 0) (setq i n)))
               (setq i (+ i 1))))
    (wrap 64 r)))

(defun lower8 (c) (declare (type u64 c)) (if (and (>= c 65) (<= c 90)) (+ c 32) c))

(defun c-strncasecmp (a b n)
  (declare (type u64 a b n))
  (let ((i 0) (r 0)) (declare (type u64 i) (type (signed-byte 32) r))
    (loop while (and (< i n) (= r 0))
          do (let ((x (lower8 (mem-read 8 (+ a i)))) (y (lower8 (mem-read 8 (+ b i)))))
               (cond ((/= x y) (setq r (- x y)))
                     ((= x 0) (setq i n)))
               (setq i (+ i 1))))
    (wrap 64 r)))

(defhle "libc" "memcpy" :ret :addr :args ((d :addr) (s :addr) (n :usize)) :install :inline (guest-move (wrap 32 d) (wrap 32 s) n) d)
(defhle "libc" "memmove" :ret :addr :args ((d :addr) (s :addr) (n :usize)) :install :inline (c-memmove d s n))
(defhle "libc" "memset" :ret :addr :args ((d :addr) (c :i32) (n :usize)) :install :inline (dotimes (i n) (mem-write 8 (+ d i) (logand c 255))) d)
(defhle "libc" "memcmp" :ret :i32 :args ((a :addr) (b :addr) (n :usize)) :install :inline
  (let ((i 0) (r 0)) (declare (type u64 i) (type (signed-byte 32) r))
    (loop while (and (< i n) (= r 0))
          do (setq r (- (mem-read 8 (+ a i)) (mem-read 8 (+ b i))) i (+ i 1)))
    (wrap 64 r)))
(defhle "libc" "memchr" :ret :addr :args ((s :addr) (c :i32) (n :usize)) :install :inline
  (let ((i 0) (r 0)) (declare (type u64 i r))
    (loop while (and (< i n) (= r 0))
          do (when (= (mem-read 8 (+ s i)) (logand c 255)) (setq r (+ s i)))
             (setq i (+ i 1)))
    r))
(defhle "libc" "strlen" :ret :usize :args ((s :addr)) :install :inline (c-strlen s))
(defhle "libc" "strcmp" :ret :i32 :args ((a :addr) (b :addr)) :install :inline (c-strncmp a b #xFFFFFFFF))
(defhle "libc" "strncmp" :ret :i32 :args ((a :addr) (b :addr) (n :usize)) :install :inline (c-strncmp a b n))
(defhle "libc" "strcasecmp" :ret :i32 :args ((a :addr) (b :addr)) (c-strncasecmp a b #xFFFFFFFF))
(defhle "libc" "strncasecmp" :ret :i32 :args ((a :addr) (b :addr) (n :usize)) (c-strncasecmp a b n))
(defhle "libc" "strcpy" :ret :addr :args ((d :addr) (s :addr)) :install :inline (guest-move (wrap 32 d) (wrap 32 s) (+ (c-strlen s) 1)) d)
(defhle "libc" "strncpy" :ret :addr :args ((d :addr) (s :addr) (n :usize)) :install :inline
  (let ((k (min n (c-strlen s))))
    (guest-move (wrap 32 d) (wrap 32 s) k)
    (dotimes (i (- n k)) (mem-write 8 (+ d k i) 0))
    d))
(defhle "libc" "strcat" :ret :addr :args ((d :addr) (s :addr)) :install :inline (guest-move (wrap 32 (+ d (c-strlen d))) (wrap 32 s) (+ (c-strlen s) 1)) d)
(defhle "libc" "strncat" :ret :addr :args ((d :addr) (s :addr) (n :usize)) :install :inline
  (let ((e (+ d (c-strlen d))) (k (min n (c-strlen s))))
    (guest-move (wrap 32 e) (wrap 32 s) k)
    (mem-write 8 (+ e k) 0)
    d))
(defhle "libc" "strchr" :ret :addr :args ((s :addr) (c :i32)) :install :inline
  (let ((i 0) (r 0) (go t)) (declare (type u64 i r))
    (loop while go
          do (let ((x (mem-read 8 (+ s i))))
               (when (= x (logand c 255)) (setq r (+ s i) go nil))
               (when (= x 0) (setq go nil))
               (setq i (+ i 1))))
    r))
(defhle "libc" "strrchr" :ret :addr :args ((s :addr) (c :i32)) :install :inline
  (let ((r 0)) (declare (type u64 r))
    (dotimes (i (+ (c-strlen s) 1)) (when (= (mem-read 8 (+ s i)) (logand c 255)) (setq r (+ s i))))
    r))
(defhle "libc" "strstr" :ret :addr :args ((h :addr) (n :addr))
  (let ((ln (c-strlen n)) (lh (c-strlen h)) (r 0)) (declare (type u64 r))
    (if (= ln 0)
        h
        (progn
          (when (>= lh ln)
            (dotimes (i (+ (- lh ln) 1))
              (when (and (= r 0) (= (c-strncmp (+ h i) n ln) 0)) (setq r (+ h i)))))
          r))))
(defhle "libc" "strdup" :ret :addr :args ((s :addr))
  (let* ((n (+ (c-strlen s) 1)) (p (repl-malloc n)))     ; the guest frees it
    (when (/= p 0) (guest-move (wrap 32 p) (wrap 32 s) n))
    p))
(defhle "libc" "time" :ret :i64 :args ((out :addr))
  (let ((t1 (+ 1500000000 (floor (guest-usec) 1000000))))
    (when (/= out 0) (mem-write 64 out t1 :le))
    t1))

;;; ---- formatted output ([C11] 7.21.6.1) --------------------------------------------------------------
;;; The conversions d i u o x X c s p f F e E g G and %%, with the flags, a width and a precision
;;; (or *), and the length modifiers hh h l ll j z t L. e and g are written as f (a known
;;; difference). The arguments come from the call's registers and stack (System V's variable
;;; argument passing: integers in RDI.. R9 then the stack, doubles in XMM0..7 then the stack,
;;; [X8664ABI] 3.5.7) or from a va_list (gp_offset, fp_offset, overflow_arg_area, reg_save_area).

(defconstant +fmt-scratch+ (+ +hle-data+ #x10000))   ; 256 KiB the console's output is formatted in
(defconstant +fmt-scratch-size+ #x40000)

(declaim (type u64 *fo-dst* *fo-n* *fo-max* *va-list* *va-stack*) (type u32 *va-gp* *va-fp*)
         (type u8 *va-mode*))
(defparameter *fo-dst* 0)
(defparameter *fo-n* 0)
(defparameter *fo-max* 0)
(defparameter *va-mode* 0)        ; 0: the call's registers and stack, 1: a va_list
(defparameter *va-gp* 0)
(defparameter *va-fp* 0)
(defparameter *va-stack* 0)
(defparameter *va-list* 0)

(defun fo-char (c)
  (declare (type u64 c))
  (when (< (+ *fo-n* 1) *fo-max*) (mem-write 8 (+ *fo-dst* *fo-n*) c))
  (setq *fo-n* (+ *fo-n* 1)))

(defun va-from-regs (cpu first)
  "the variable arguments of the call CPU is in, after its FIRST integer arguments"
  (declare (type isa.x86:x86 cpu) (type u32 first))
  (setq *va-mode* 0 *va-gp* first *va-fp* 0 *va-stack* (+ (aref (isa.x86:x86-gprs cpu) 4) 8)))

(defun va-from-list (va)
  (declare (type u64 va))
  (setq *va-mode* 1 *va-list* va))

(defun va-int ()
  (if (= *va-mode* 0)
      (if (< *va-gp* 6)
          (let ((v (aref (isa.x86:x86-gprs *cpu*) (nth-arg-reg *va-gp*)))) (setq *va-gp* (+ *va-gp* 1)) v)
          (let ((v (mem-read 64 *va-stack* :le))) (setq *va-stack* (+ *va-stack* 8)) v))
      (let ((gp (mem-read 32 *va-list* :le)))
        (if (< gp 48)
            (progn (mem-write 32 *va-list* (+ gp 8) :le) (mem-read 64 (+ (mem-read 64 (+ *va-list* 16) :le) gp) :le))
            (let ((o (mem-read 64 (+ *va-list* 8) :le)))
              (mem-write 64 (+ *va-list* 8) (+ o 8) :le)
              (mem-read 64 o :le))))))

(defun va-dbl ()
  "the next double argument's bits"
  (if (= *va-mode* 0)
      (if (< *va-fp* 8)
          (let ((v (wrap 64 (aref (isa.x86:x86-xmm *cpu*) *va-fp*)))) (setq *va-fp* (+ *va-fp* 1)) v)
          (let ((v (mem-read 64 *va-stack* :le))) (setq *va-stack* (+ *va-stack* 8)) v))
      (let ((fp (mem-read 32 (+ *va-list* 4) :le)))
        (if (< fp 176)
            (progn (mem-write 32 (+ *va-list* 4) (+ fp 16) :le)
                   (mem-read 64 (+ (mem-read 64 (+ *va-list* 16) :le) fp) :le))
            (let ((o (mem-read 64 (+ *va-list* 8) :le)))
              (mem-write 64 (+ *va-list* 8) (+ o 8) :le)
              (mem-read 64 o :le))))))

(defun nth-arg-reg (i) (declare (type u32 i)) (case i (0 7) (1 6) (2 2) (3 1) (4 8) (t 9)))

(declaim (type (simple-array u8 (80)) *fo-digits*))
(defparameter *fo-digits* (make-array 80 :element-type 'u8 :initial-element 0))

(defun fo-pad (n c) (declare (type u64 n c)) (dotimes (i n) (fo-char c)))

(defun fo-number (v base upper neg flags width prec)
  "the unsigned V in BASE, NEG its sign; FLAGS bit 0 '-', 1 '0', 2 '+', 3 ' ', 4 '#'; PREC -1 none"
  (declare (type u64 v base upper neg flags width) (type (signed-byte 32) prec))
  (let ((k 0) (x v) (sign 0) (pre 0))
    (declare (type u32 k) (type u64 x sign pre))
    (loop while (and (> x 0) (< k 70))
          do (let ((d (mod x base)))
               (setf (aref *fo-digits* k) (if (< d 10) (+ 48 d) (+ d (if (= upper 1) 55 87))))
               (setq x (floor x base) k (+ k 1))))
    (when (and (= k 0) (/= prec 0)) (setf (aref *fo-digits* 0) 48) (setq k 1))
    (setq sign (cond ((= neg 1) 45) ((logbitp 2 flags) 43) ((logbitp 3 flags) 32) (t 0)))
    (when (and (logbitp 4 flags) (= base 16) (/= v 0)) (setq pre 2))
    (let* ((zeros (if (and (>= prec 0) (> prec k)) (- prec k) 0))
           (len (+ k zeros (if (/= sign 0) 1 0) pre))
           (fill (if (> width len) (- width len) 0)))
      (when (and (= (logand flags 3) 0)) (fo-pad fill 32))
      (when (/= sign 0) (fo-char sign))
      (when (= pre 2) (fo-char 48) (fo-char (if (= upper 1) 88 120)))
      (when (and (= (logand flags 1) 0) (logbitp 1 flags) (< prec 0)) (fo-pad fill 48))
      (when (and (= (logand flags 1) 0) (logbitp 1 flags) (>= prec 0)) (fo-pad fill 32))
      (fo-pad zeros 48)
      (let ((i k)) (declare (type u32 i))
        (loop while (> i 0) do (setq i (- i 1)) (fo-char (aref *fo-digits* i))))
      (when (logbitp 0 flags) (fo-pad fill 32)))))

(defun fo-double (bits flags width prec)
  "the double of BITS as %f"
  (declare (type u64 bits flags width) (type (signed-byte 32) prec))
  (let ((neg (ldb (byte 1 63) bits)) (e (ldb (byte 11 52) bits)) (p (if (< prec 0) 6 (min prec 17))))
    (if (= e 2047)
        (progn (when (= neg 1) (fo-char 45))
               (if (= (ldb (byte 52 0) bits) 0) (progn (fo-char 105) (fo-char 110) (fo-char 102))
                   (progn (fo-char 110) (fo-char 97) (fo-char 110))))
        (let* ((x (abs (bits-f64 bits))) (scale (expt 10d0 p)))
          (if (>= x 1d18)
              (progn (when (= neg 1) (fo-char 45)) (fo-char 98) (fo-char 105) (fo-char 103))
              (let* ((ip (floor x)) (fr (floor (+ (* (- x ip) scale) 0.5d0))) (ipart ip) (frac fr))
                (declare (type (signed-byte 64) ip fr) (type u64 ipart frac))
                (when (>= fr (floor scale)) (setq ipart (+ ipart 1) frac 0))
                (fo-number ipart 10 0 neg (logand flags 14) (if (> width (+ p 1)) (- width (+ p 1)) 0) -1)
                (when (> p 0)
                  (fo-char 46)
                  (fo-number frac 10 0 0 0 0 p))))))))

(defun fo-format (f)
  "format the string at F with the current arguments"
  (declare (type u64 f))
  (let ((i 0) (go t))
    (declare (type u64 i))
    (loop while go
          do (let ((c (mem-read 8 (+ f i))))
               (setq i (+ i 1))
               (cond ((= c 0) (setq go nil))
                     ((/= c 37) (fo-char c))
                     (t
                      (let ((flags 0) (width 0) (prec -1) (len 0) (more t))
                        (declare (type u64 flags width len) (type (signed-byte 32) prec))
                        (loop while more
                              do (let ((d (mem-read 8 (+ f i))))
                                   (cond ((= d 45) (setq flags (logior flags 1)))
                                         ((= d 48) (setq flags (logior flags 2)))
                                         ((= d 43) (setq flags (logior flags 4)))
                                         ((= d 32) (setq flags (logior flags 8)))
                                         ((= d 35) (setq flags (logior flags 16)))
                                         (t (setq more nil)))
                                   (when more (setq i (+ i 1)))))
                        (if (= (mem-read 8 (+ f i)) 42)
                            (let ((w (sext 32 (va-int))))
                              (setq i (+ i 1))
                              (if (< w 0) (setq flags (logior flags 1) width (min 4096 (- w))) (setq width (min 4096 w))))
                            (loop while (and (>= (mem-read 8 (+ f i)) 48) (<= (mem-read 8 (+ f i)) 57))
                                  do (setq width (min 4096 (+ (* width 10) (- (mem-read 8 (+ f i)) 48))) i (+ i 1))))
                        (when (= (mem-read 8 (+ f i)) 46)
                          (setq i (+ i 1) prec 0)
                          (if (= (mem-read 8 (+ f i)) 42)
                              (let ((w (sext 32 (va-int)))) (setq i (+ i 1) prec (if (< w 0) -1 (min 4096 w))))
                              (loop while (and (>= (mem-read 8 (+ f i)) 48) (<= (mem-read 8 (+ f i)) 57))
                                    do (setq prec (min 4096 (+ (* prec 10) (- (mem-read 8 (+ f i)) 48))) i (+ i 1)))))
                        ;; length: 1 hh, 2 h, 3 l ll j z t (64 bits), 4 L
                        (loop for k from 0 below 2
                              do (let ((d (mem-read 8 (+ f i))))
                                   (cond ((= d 104) (setq len (if (= len 2) 1 2) i (+ i 1)))
                                         ((or (= d 108) (= d 106) (= d 122) (= d 116) (= d 113)) (setq len 3 i (+ i 1)))
                                         ((= d 76) (setq len 4 i (+ i 1))))))
                        (let ((cv (mem-read 8 (+ f i))))
                          (setq i (+ i 1))
                          (case cv
                            ((100 105)
                             (let* ((raw (va-int))
                                    (v (case len (1 (sext 8 raw)) (2 (sext 16 raw)) (3 (sext 64 raw)) (t (sext 32 raw)))))
                               (fo-number (wrap 64 (abs v)) 10 0 (if (< v 0) 1 0) flags width prec)))
                            ((117 111 120 88)
                             (let* ((raw (va-int))
                                    (v (case len (1 (wrap 8 raw)) (2 (wrap 16 raw)) (3 raw) (t (wrap 32 raw)))))
                               (fo-number v (case cv (117 10) (111 8) (t 16)) (if (= cv 88) 1 0) 0 flags width prec)))
                            (112 (fo-number (va-int) 16 0 0 (logior flags 16) width prec))
                            (99 (fo-pad (if (and (> width 1) (= (logand flags 1) 0)) (- width 1) 0) 32)
                                (fo-char (wrap 8 (va-int)))
                                (fo-pad (if (and (> width 1) (logbitp 0 flags)) (- width 1) 0) 32))
                            (115
                             (let* ((s (va-int)) (n (if (= s 0) 0 (c-strlen s)))
                                    (k (if (and (>= prec 0) (< prec n)) prec n))
                                    (fill (if (> width k) (- width k) 0)))
                               (declare (type u64 k))
                               (unless (logbitp 0 flags) (fo-pad fill 32))
                               (dotimes (j k) (fo-char (mem-read 8 (+ s j))))
                               (when (logbitp 0 flags) (fo-pad fill 32))))
                            ((102 70 101 69 103 71) (fo-double (va-dbl) flags width prec))
                            (37 (fo-char 37))
                            (110 (va-int))
                            (otherwise (fo-char 37) (fo-char cv)))))))))
    *fo-n*))

(defun fo-to-buffer (buf max f)
  "format F into BUF (at most MAX bytes with the NUL) -> the length it would have"
  (declare (type u64 buf max f))
  (setq *fo-dst* buf *fo-n* 0 *fo-max* max)
  (let ((n (fo-format f)))
    (when (> max 0) (mem-write 8 (+ buf (min n (- max 1))) 0))
    n))

(defun fo-to-console (f)
  (let ((n (fo-to-buffer +fmt-scratch+ +fmt-scratch-size+ f)))
    (host-write-bytes (wrap 32 +fmt-scratch+) (wrap 32 (min n (- +fmt-scratch-size+ 1))))
    n))

(defhle "libc" "printf" :ret :i32 :args ((f :addr)) :variadic 1 (va-from-regs cpu 1) (fo-to-console f))
(defhle "libc" "vprintf" :ret :i32 :args ((f :addr) (va :addr)) (va-from-list va) (fo-to-console f))
(defhle "libc" "sprintf" :ret :i32 :args ((buf :addr) (f :addr)) :variadic 1 (va-from-regs cpu 2) (fo-to-buffer buf #x7FFFFFFF f))
(defhle "libc" "snprintf" :ret :i32 :args ((buf :addr) (n :usize) (f :addr)) :variadic 1 (va-from-regs cpu 3) (fo-to-buffer buf n f))
(defhle "libc" "vsprintf" :ret :i32 :args ((buf :addr) (f :addr) (va :addr)) (va-from-list va) (fo-to-buffer buf #x7FFFFFFF f))
(defhle "libc" "vsnprintf" :ret :i32 :args ((buf :addr) (n :usize) (f :addr) (va :addr)) (va-from-list va) (fo-to-buffer buf n f))
(defhle "libc" "puts" :ret :i32 :args ((s :addr))
  (host-write-bytes (wrap 32 s) (wrap 32 (c-strlen s)))
  (host-newline)
  1)
(defhle "libc" "putchar" :ret :i32 :args ((c :i32))
  (mem-write 8 +fmt-scratch+ (logand c 255))
  (host-write-bytes (wrap 32 +fmt-scratch+) 1)
  (logand c 255))

;;; ---- additional C / POSIX string, wide-string and integer functions ([C11] 7.22, 7.24, 7.29)
;;; rand, srand and strtok are left to the guest's shipped libc.prx.

(defun c-strnlen (s maxlen)
  (declare (type u64 s maxlen))
  (let ((n 0))
    (declare (type u64 n))
    (loop while (and (< n maxlen) (/= (mem-read 8 (+ s n)) 0)) do (setq n (+ n 1)))
    n))

(defun c-in-set-p (set c)
  (declare (type u64 set c))
  (let ((i 0) (hit 0))
    (declare (type u64 i hit))
    (loop while (and (= hit 0) (/= (mem-read 8 (+ set i)) 0)) do
      (when (= (mem-read 8 (+ set i)) c) (setq hit 1))
      (setq i (+ i 1)))
    (= hit 1)))

(defun c-strtok-r (str delim saveptr)
  (declare (type u64 str delim saveptr))
  (let ((p (if (/= str 0) str (if (= saveptr 0) 0 (mem-read 64 saveptr :le)))))
    (declare (type u64 p))
    (when (= p 0) (return-from c-strtok-r 0))
    (loop while (and (/= (mem-read 8 p) 0) (c-in-set-p delim (mem-read 8 p))) do (setq p (+ p 1)))
    (if (= (mem-read 8 p) 0)
        (progn (when (/= saveptr 0) (mem-write 64 saveptr p :le)) 0)
        (let ((tok p))
          (declare (type u64 tok))
          (loop while (and (/= (mem-read 8 p) 0) (not (c-in-set-p delim (mem-read 8 p)))) do (setq p (+ p 1)))
          (when (/= (mem-read 8 p) 0) (mem-write 8 p 0) (setq p (+ p 1)))
          (when (/= saveptr 0) (mem-write 64 saveptr p :le))
          tok))))

(defhle "libc" "strnlen" :ret :usize :args ((s :addr) (maxlen :usize)) (c-strnlen s maxlen))
(defhle "libc" "strndup" :ret :addr :args ((s :addr) (n :usize))
  (let* ((k (c-strnlen s n)) (p (repl-malloc (+ k 1))))
    (when (/= p 0) (guest-move (wrap 32 p) (wrap 32 s) k) (mem-write 8 (+ p k) 0))
    p))
(defhle "libc" "strspn" :ret :usize :args ((s :addr) (accept :addr))
  (let ((i 0))
    (declare (type u64 i))
    (loop while (and (/= (mem-read 8 (+ s i)) 0) (c-in-set-p accept (mem-read 8 (+ s i)))) do (setq i (+ i 1)))
    i))
(defhle "libc" "strcspn" :ret :usize :args ((s :addr) (reject :addr))
  (let ((i 0))
    (declare (type u64 i))
    (loop while (and (/= (mem-read 8 (+ s i)) 0) (not (c-in-set-p reject (mem-read 8 (+ s i))))) do (setq i (+ i 1)))
    i))
(defhle "libc" "strpbrk" :ret :addr :args ((s :addr) (accept :addr))
  (let ((i 0) (r 0))
    (declare (type u64 i r))
    (loop while (and (= r 0) (/= (mem-read 8 (+ s i)) 0)) do
      (when (c-in-set-p accept (mem-read 8 (+ s i))) (setq r (+ s i)))
      (setq i (+ i 1)))
    r))
(defhle "libc" "strtok_r" :ret :addr :args ((str :addr) (delim :addr) (saveptr :addr))
  (c-strtok-r str delim saveptr))
(defhle "libc" "memrchr" :ret :addr :args ((s :addr) (c :i32) (n :usize))
  (let ((i n) (r 0))
    (declare (type u64 i r))
    (loop while (and (> i 0) (= r 0)) do
      (setq i (- i 1))
      (when (= (mem-read 8 (+ s i)) (logand c 255)) (setq r (+ s i))))
    r))
(defhle "libc" "bzero" :ret :void :args ((s :addr) (n :usize))
  (dotimes (i n) (mem-write 8 (+ s i) 0)) 0)
(defhle "libc" "bcmp" :ret :i32 :args ((a :addr) (b :addr) (n :usize))
  (let ((i 0) (r 0))
    (declare (type u64 i) (type (signed-byte 32) r))
    (loop while (and (< i n) (= r 0)) do
      (setq r (- (mem-read 8 (+ a i)) (mem-read 8 (+ b i))) i (+ i 1)))
    (wrap 64 r)))
(defhle "libc" "bcopy" :ret :void :args ((src :addr) (dst :addr) (n :usize))
  (c-memmove dst src n) 0)
(defhle "libc" "strlcpy" :ret :usize :args ((dst :addr) (src :addr) (size :usize))
  (let ((slen (c-strlen src)))
    (declare (type u64 slen))
    (when (> size 0)
      (let ((k (min slen (- size 1))))
        (guest-move (wrap 32 dst) (wrap 32 src) k)
        (mem-write 8 (+ dst k) 0)))
    slen))
(defhle "libc" "strlcat" :ret :usize :args ((dst :addr) (src :addr) (size :usize))
  (let ((dlen (c-strnlen dst size)) (slen (c-strlen src)))
    (declare (type u64 dlen slen))
    (when (< dlen size)
      (let ((k (min slen (- size dlen 1))))
        (guest-move (wrap 32 (+ dst dlen)) (wrap 32 src) k)
        (mem-write 8 (+ dst dlen k) 0)))
    (+ dlen slen)))

;; 16-bit wchar_t string functions (Orbis wchar_t is uint16_t)
(defun c-wcslen (s)
  (declare (type u64 s))
  (let ((n 0)) (declare (type u64 n))
    (loop while (/= (mem-read 16 (+ s (* 2 n)) :le) 0) do (setq n (+ n 1)))
    n))
(defun c-wcsncmp (a b n)
  (declare (type u64 a b n))
  (let ((i 0) (r 0))
    (declare (type u64 i) (type (signed-byte 32) r))
    (loop while (and (< i n) (= r 0)) do
      (let ((x (mem-read 16 (+ a (* 2 i)) :le)) (y (mem-read 16 (+ b (* 2 i)) :le)))
        (cond ((/= x y) (setq r (- x y)))
              ((= x 0) (setq i n)))
        (setq i (+ i 1))))
    (wrap 64 r)))
(defhle "libc" "wcslen" :ret :usize :args ((s :addr)) (c-wcslen s))
(defhle "libc" "wcsnlen" :ret :usize :args ((s :addr) (maxlen :usize))
  (let ((n 0)) (declare (type u64 n))
    (loop while (and (< n maxlen) (/= (mem-read 16 (+ s (* 2 n)) :le) 0)) do (setq n (+ n 1)))
    n))
(defhle "libc" "wcscmp" :ret :i32 :args ((a :addr) (b :addr)) (c-wcsncmp a b #xFFFFFFFF))
(defhle "libc" "wcsncmp" :ret :i32 :args ((a :addr) (b :addr) (n :usize)) (c-wcsncmp a b n))
(defhle "libc" "wcscpy" :ret :addr :args ((d :addr) (s :addr))
  (let ((n (c-wcslen s)))
    (dotimes (i (+ n 1)) (mem-write 16 (+ d (* 2 i)) (mem-read 16 (+ s (* 2 i)) :le) :le))
    d))
(defhle "libc" "wcsncpy" :ret :addr :args ((d :addr) (s :addr) (n :usize))
  (let ((k (min n (c-wcslen s))))
    (dotimes (i k) (mem-write 16 (+ d (* 2 i)) (mem-read 16 (+ s (* 2 i)) :le) :le))
    (dotimes (i (- n k)) (mem-write 16 (+ d (* 2 (+ k i))) 0 :le))
    d))
(defhle "libc" "wcscat" :ret :addr :args ((d :addr) (s :addr))
  (let ((e (+ d (* 2 (c-wcslen d)))) (n (c-wcslen s)))
    (dotimes (i (+ n 1)) (mem-write 16 (+ e (* 2 i)) (mem-read 16 (+ s (* 2 i)) :le) :le))
    d))
(defhle "libc" "wcschr" :ret :addr :args ((s :addr) (c :u16))
  (let ((i 0) (r 0) (go t) (ch (wrap 16 c)))
    (declare (type u64 i r ch))
    (loop while go do
      (let ((x (mem-read 16 (+ s (* 2 i)) :le)))
        (when (= x ch) (setq r (+ s (* 2 i)) go nil))
        (when (= x 0) (setq go nil))
        (setq i (+ i 1))))
    r))
(defhle "libc" "wcsrchr" :ret :addr :args ((s :addr) (c :u16))
  (let ((r 0) (ch (wrap 16 c)))
    (declare (type u64 r ch))
    (dotimes (i (+ (c-wcslen s) 1))
      (when (= (mem-read 16 (+ s (* 2 i)) :le) ch) (setq r (+ s (* 2 i)))))
    r))

;; integer absolute values ([C11] 7.22.6)
(defhle "libc" "abs" :ret :i32 :args ((x :i32))
  (let ((v (sext 32 (wrap 32 x)))) (wrap 32 (if (< v 0) (- 0 v) v))))
(defhle "libc" "labs" :ret :i64 :args ((x :i64))
  (let ((v (sext 64 x))) (wrap 64 (if (< v 0) (- 0 v) v))))
(defhle "libc" "llabs" :ret :i64 :args ((x :i64))
  (let ((v (sext 64 x))) (wrap 64 (if (< v 0) (- 0 v) v))))

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceLibcInternalExt"
  "#tB59hFLH3SA" :ret :i32 :args ((handle :i32)))
