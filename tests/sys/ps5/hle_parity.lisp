;;;; hle_parity.lisp - regression tests for Orbis HLE parity fixes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Covers: FT_MulFix 128-bit symmetric rounding, libc.prx non-override for rand/srand/strtok/math,
;;;; hle-patch-module intercept vs fallback split, POSIX statfs magic / sched_setscheduler / openat
;;;; dirfd refusal, GPO register persistence, thread name & bounded CPU usage queries, zlib init
;;;; guard, AudioOut volume/reopen reset, barrier wait-kind disjointness, NGS2 FFT error codes,
;;;; TTS offline error codes, C11 Annex K overlap checks, flexible memory null-addr checks,
;;;; VideoOut gamma ABI, and defhle-todo logging.

(in-package :os.orbis)

(defconstant +t-mem+ #x00100000)

(defmacro t-call-name (name &optional (a0 0) (a1 0) (a2 0) (a3 0) (a4 0) (a5 0))
  "call Orbis HLE function NAME directly with integer arguments in RDI..R9 -> RAX"
  (let ((base (find (compute-orbis-nid name) *hle-defs* :key #'hd-nid)))
    (unless (and base (not (hd-todo base))) (error "t-call-name: no HLE function ~A" name))
    `(let ((c *cpu*) (x0 ,a0) (x1 ,a1) (x2 ,a2) (x3 ,a3) (x4 ,a4) (x5 ,a5))
       (declare (type u64 x0 x1 x2 x3 x4 x5))
       (setf (gpr 7) x0 (gpr 6) x1 (gpr 2) x2 (gpr 1) x3 (gpr 8) x4 (gpr 9) x5 (gpr 0) #xDEAD)
       (,(hd-sym base) c)
       (gpr 0))))

(defmacro t-expect (label value expected)
  `(let ((v (wrap 64 ,value)) (e (wrap 64 ,expected)))
     (declare (type u64 v e))
     (say 0 ,label " " (hex v 1))
     (when (/= v e)
       (host-console-error 1)
       (say 0 "MISMATCH " ,label ": got=" (hex v 1) " want=" (hex e 1))
       (host-console-error 0)
       (host-exit-status 1))))

;; no guest code here: keep the lowered call graph within HLE tests
(defun guest-call (addr a0 a1 a2 a3)
  (declare (type u64 addr a0 a1 a2 a3) (ignorable addr a0 a1 a2 a3))
  0)

(define-entry main "main" ()
  (stage-reset)
  (let ((p (+ +t-mem+ #x100)) (q (+ +t-mem+ #x400)) (r (+ +t-mem+ #x800)))
    (guest-zero (wrap 32 p) 2048)

    ;; FT_MulFix: 128-bit product without 64-bit overflow trap, symmetric round-half-away-from-zero
    (t-expect "FT_MulFix(1, -1)" (t-call-name "FT_MulFix" 1 #xFFFFFFFFFFFFFFFF) 0)
    (t-expect "FT_MulFix(1, -32768)" (t-call-name "FT_MulFix" 1 (wrap 64 -32768)) #xFFFFFFFFFFFFFFFF)
    (t-expect "FT_MulFix(2^32, 2^32)" (t-call-name "FT_MulFix" #x100000000 #x100000000) #x1000000000000)

    ;; libc.prx non-override: rand, srand, strtok and math stay guest LLE;
    ;; hle-patch-module intercepts essential heap ops (malloc, aligned_alloc)
    ;; while non-essential libc helpers (strnlen, wcslen, abs, strcat_s) stay fallback-only
    (t-expect "no-hle rand" (if (< (hle-resolve 0 (orbis-nid "rand")) 0) 1 0) 1)
    (t-expect "no-hle srand" (if (< (hle-resolve 0 (orbis-nid "srand")) 0) 1 0) 1)
    (t-expect "no-hle strtok" (if (< (hle-resolve 0 (orbis-nid "strtok")) 0) 1 0) 1)
    (t-expect "no-hle log2" (if (< (hle-resolve 0 (orbis-nid "log2")) 0) 1 0) 1)
    (t-expect "no-hle log10" (if (< (hle-resolve 0 (orbis-nid "log10")) 0) 1 0) 1)
    (t-expect "no-hle cbrt" (if (< (hle-resolve 0 (orbis-nid "cbrt")) 0) 1 0) 1)
    (t-expect "patch malloc" (if (libc-patch-nid-p (orbis-nid "malloc")) 1 0) 1)
    (t-expect "patch aligned_alloc" (if (libc-patch-nid-p (orbis-nid "aligned_alloc")) 1 0) 1)
    (t-expect "nopatch strnlen" (if (libc-patch-nid-p (orbis-nid "strnlen")) 1 0) 0)
    (t-expect "fallback strnlen" (if (>= (hle-resolve 0 (orbis-nid "strnlen")) 0) 1 0) 1)
    (t-expect "nopatch wcslen" (if (libc-patch-nid-p (orbis-nid "wcslen")) 1 0) 0)
    (t-expect "nopatch abs" (if (libc-patch-nid-p (orbis-nid "abs")) 1 0) 0)
    (t-expect "nopatch strcat_s" (if (libc-patch-nid-p (orbis-nid "strcat_s")) 1 0) 0)

    ;; POSIX: sched_setscheduler -> 0, statfs FreeBSD 9 magic, openat rejects non-AT_FDCWD relative
    (t-expect "sched_setscheduler" (t-call-name "sched_setscheduler" 0 0 p) 0)
    (mem-write 8 p 47) (mem-write 8 (+ p 1) 0)
    (t-expect "statfs" (t-call-name "statfs" p q) 0)
    (t-expect "statfs version" (mem-read 32 q :le) #x20030518)
    (let ((n (put-literal p "rel.txt"))) (mem-write 8 (+ p n) 0))
    (t-expect "openat dirfd=5" (t-call-name "openat" 5 p 0 0) #xFFFFFFFFFFFFFFFF)
    (t-expect "openat errno" (mem-read 32 (errno-ea) :le) 9)

    ;; GPO persistence & thread name & bounded CPU usage
    (t-call-name "sceKernelSetGPO" #x12345678)
    (t-expect "sceKernelGetGPO" (t-call-name "sceKernelGetGPO") #x12345678)
    (t-expect "sceKernelGetGpo" (t-call-name "sceKernelGetGpo" r) 0)
    (t-expect "  gpo value" (mem-read 32 r :le) #x12345678)
    (let ((n (put-literal p "worker1"))) (mem-write 8 (+ p n) 0))
    (t-call-name "scePthreadRename" (t-call-name "scePthreadSelf") p)
    (guest-zero (wrap 32 q) 64)
    (t-expect "sceKernelGetThreadName" (t-call-name "sceKernelGetThreadName" 0 q) 0)
    (say 0 "  name " (text (wrap 32 q) (cstr-len (wrap 32 q) 32)))
    (t-expect "sceKernelGetThreadName bad" (t-call-name "sceKernelGetThreadName" 999 q) #x80020003)
    (dotimes (i 16) (mem-write 8 (+ q i) #xAA))
    (mem-write 32 r 8 :le)
    (t-expect "sceKernelGetCpuUsage" (t-call-name "sceKernelGetCpuUsage" q r) 0)
    (t-expect "  cpu size out" (mem-read 32 r :le) 0)
    (t-expect "  cpu byte 0" (mem-read 8 q) 0)
    (t-expect "  cpu byte 8 sentinel" (mem-read 8 (+ q 8)) #xAA)

    ;; Zlib init guard
    (t-expect "sceZlibInflate uninit" (t-call-name "sceZlibInflate" p 16 q 16 r) #x80C90002)
    (t-expect "sceZlibWaitForDone uninit" (t-call-name "sceZlibWaitForDone" r 0) #x80C90002)
    (t-expect "sceZlibGetResult uninit" (t-call-name "sceZlibGetResult" r p q) #x80C90002)

    ;; AudioOut open/setVolume/close/reopen volume reset
    (let ((h (t-call-name "sceAudioOutOpen" 1 0 0 256 48000 1)))
      (t-expect "sceAudioOutOpen" h 1)
      (mem-write 32 r 16384 :le)
      (mem-write 32 (+ r 4) 8192 :le)
      (t-expect "sceAudioOutSetVolume" (t-call-name "sceAudioOutSetVolume" h 3 r) 0)
      (t-expect "  vol ch0" (aref *aout-vol* (+ (* h 8) 0)) #x4000)
      (t-expect "  vol ch1" (aref *aout-vol* (+ (* h 8) 1)) #x2000)
      (t-expect "sceAudioOutClose" (t-call-name "sceAudioOutClose" h) 0)
      (let ((h2 (t-call-name "sceAudioOutOpen" 1 0 0 256 48000 1)))
        (t-expect "  reopen vol ch0" (aref *aout-vol* (+ (* h2 8) 0)) #x8000)
        (t-call-name "sceAudioOutClose" h2)))

    ;; Barrier wait-kind disjoint from netsync (25) and kpthr barrier (23)
    (t-expect "wait-sce-barrier" +wait-sce-barrier+ 28)

    ;; NGS2 FFT verified error codes
    (t-expect "sceNgs2FftQuerySize null" (t-call-name "sceNgs2FftQuerySize" 8 0 0) #x804A8010)
    (t-expect "sceNgs2FftQuerySize badlen" (t-call-name "sceNgs2FftQuerySize" 0 0 r) #x804A8011)

    ;; TTS offline refusal
    (t-expect "sceTextToSpeechInitialize" (t-call-name "sceTextToSpeechInitialize" p) #x814900FF)
    (t-expect "sceTextToSpeechGetStatus" (t-call-name "sceTextToSpeechGetStatus" r) #x81490020)

    ;; C11 Annex K overlap check & flexible memory null addr check
    (let ((n (put-literal p "abcd"))) (mem-write 8 (+ p n) 0))
    (t-expect "strcat_s overlap" (t-call-name "strcat_s" p 16 (+ p 2)) 22)
    (t-expect "sceKernelMapFlexibleMemoryInternal null" (t-call-name "sceKernelMapFlexibleMemoryInternal" 0 4096 3 0) #x80020016)

    ;; VideoOut gamma ABI (pointer to 3 floats)
    (t-expect "sceVideoOutColorSettingsSetGamma null" (t-call-name "sceVideoOutColorSettingsSetGamma" q 0) #x80290002)
    (mem-write 32 r #x3FC00000 :le)
    (mem-write 32 (+ r 4) #x40000000 :le)
    (mem-write 32 (+ r 8) #x3F800000 :le)
    (t-expect "sceVideoOutColorSettingsSetGamma ok" (t-call-name "sceVideoOutColorSettingsSetGamma" q r) 0)
    (t-expect "  gamma[0]" (mem-read 32 q :le) #x3FC00000)
    (t-expect "  gamma[1]" (mem-read 32 (+ q 4) :le) #x40000000)

    ;; defhle-todo restoration on unimplemented exports
    (t-expect "todo FT_New_Face" (if (hle-todo-p (wrap 32 (hle-resolve 0 (orbis-nid "FT_New_Face")))) 1 0) 1)
    (t-expect "todo scePthreadSuspend" (if (hle-todo-p (wrap 32 (hle-resolve 0 (orbis-nid "scePthreadSuspend")))) 1 0) 1)
    (t-expect "todo sceSaveDataMount5" (if (hle-todo-p (wrap 32 (hle-resolve 0 (orbis-nid "sceSaveDataMount5")))) 1 0) 1)
    (t-expect "todo sceFiosIOFilterCache" (if (hle-todo-p (wrap 32 (hle-resolve 0 (orbis-nid "sceFiosIOFilterCache")))) 1 0) 1)
    (t-expect "todo sceVideoOutAddBuffer" (if (hle-todo-p (wrap 32 (hle-resolve 0 (orbis-nid "sceVideoOutAddBuffer")))) 1 0) 1))
  nil)
#-ctil (main)
