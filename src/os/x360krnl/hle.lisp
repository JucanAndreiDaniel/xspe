;;;; hle.lisp - xboxkrnl.exe and xam.xex ordinal HLE dispatch and thunk installation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Ordinals follow public Xbox 360 kernel / XAM export tables ([XENIA], [FREE60]); svc.lisp declares them.
;;;; Calling convention: PowerPC64 big-endian (r3..r10 arguments, r3 return value).
;;;; Thunks live at +hle-thunk-base+ + slot*8 (8 bytes each: hletrap <slot>; blr).

(in-package :os.x360krnl)

;;; ---- what a board gives (src/sys/x360/krnlhw.lisp) -------------------------------------------

(declaim (notinline x360-hw-exit x360-hw-delay x360-hw-clock-usec x360-hw-tb-hz x360-hw-phys-size x360-phys-translate
                    x360-hw-mode-width x360-hw-mode-height x360-hw-mode-format x360-hw-set-mode x360-hw-swap
                    x360-hw-pad))

(defun x360-hw-exit (code)
  "the program is over with status CODE"
  (declare (ignorable code))
  (error "X360-HW-EXIT: the board defines none"))

(defun x360-hw-delay ()
  "the time that KeDelayExecutionThread takes"
  (error "X360-HW-DELAY: the board defines none"))

(defun x360-hw-clock-usec ()
  "the guest's clock in microseconds"
  (error "X360-HW-CLOCK-USEC: the board defines none"))

(defun x360-hw-tb-hz ()
  "the time base's frequency"
  (error "X360-HW-TB-HZ: the board defines none"))

(defun x360-hw-phys-size ()
  "the bytes of physical memory"
  (error "X360-HW-PHYS-SIZE: the board defines none"))

(defun x360-phys-translate (va)
  "the physical address of VA"
  (declare (ignorable va))
  (error "X360-PHYS-TRANSLATE: the board defines none"))

(defun x360-hw-mode-width ()
  "the display's width"
  (error "X360-HW-MODE-WIDTH: the board defines none"))

(defun x360-hw-mode-height ()
  "the display's height"
  (error "X360-HW-MODE-HEIGHT: the board defines none"))

(defun x360-hw-mode-format ()
  "the front buffer's format"
  (error "X360-HW-MODE-FORMAT: the board defines none"))

(defun x360-hw-set-mode (w h stride fmt)
  "VdSetDisplayMode's mode"
  (declare (ignorable w h stride fmt))
  (error "X360-HW-SET-MODE: the board defines none"))

(defun x360-hw-swap (fb)
  "show the front buffer FB (0: the one shown) and end the frame"
  (declare (ignorable fb))
  (error "X360-HW-SWAP: the board defines none"))

(defun x360-hw-pad ()
  "the pad's buttons, as XInput gives them"
  (error "X360-HW-PAD: the board defines none"))

(defconstant +max-thunks+ 512)
(defconstant +max-tls+    64)
(defconstant +dbg-cap+    1024)

(declaim (type u32 *thunk-count* *next-thread-id* *next-handle* *dbg-len* *xinput-packet*)
         (type u64 *krnl-calls* *krnl-unknown-calls*)
         (type (simple-array (unsigned-byte 8) (512)) *thunk-lib*)
         (type (simple-array (unsigned-byte 16) (512)) *thunk-ord*)
         (type (simple-array (unsigned-byte 8) (64)) *tls-used*)
         (type (simple-array (unsigned-byte 32) (64)) *tls-val*)
         (type (simple-array (unsigned-byte 8) (1024)) *dbg-buf*))
(defparameter *thunk-count* 0)
(defparameter *next-thread-id* 1)
(defparameter *next-handle* #x80000100)
(defparameter *dbg-len* 0)
(defparameter *xinput-packet* 1)
(defparameter *krnl-calls* 0)
(defparameter *krnl-unknown-calls* 0)
(defparameter *thunk-lib* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *thunk-ord* (make-array 512 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *tls-used* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *tls-val* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *dbg-buf* (make-array 1024 :element-type '(unsigned-byte 8) :initial-element 0))

(defun krnl-init-kdata ()
  "Populate kernel exported data structures in +kdata-base+."
  ;; XboxKrnlVersion: major=2, minor=0, build=17559, qfe=0
  (let ((va (+ +kdata-base+ +kdata-krnl-version+)))
    (declare (type u32 va))
    (mem-write 16 va 2)
    (mem-write 16 (+ va 2) 0)
    (mem-write 16 (+ va 4) 17559)
    (mem-write 16 (+ va 6) 0))
  ;; XboxHardwareInfo: flags=#x00000020, num_cpus=6, pcibridge/reserved=0
  (let ((va (+ +kdata-base+ +kdata-hw-info+)))
    (declare (type u32 va))
    (mem-write 32 va #x00000020)
    (mem-write 8 (+ va 4) 6)
    (mem-write 8 (+ va 5) 0)
    (mem-write 8 (+ va 6) 0)
    (mem-write 8 (+ va 7) 0))
  ;; KeTimeStampBundle: initial tick count and system time
  (let ((va (+ +kdata-base+ +kdata-ts-bundle+)))
    (declare (type u32 va))
    (mem-write 64 va #x01D0000000000000)
    (mem-write 64 (+ va 8) 0)
    (mem-write 32 (+ va 16) 0))
  ;; ExConsoleGameRegion: #x00FF (North America / region-free)
  (mem-write 32 (+ +kdata-base+ +kdata-game-region+) #x000000FF)
  ;; VdGlobalDevice / VdGlobalXamDevice placeholders
  (mem-write 32 (+ +kdata-base+ +kdata-vd-device+) (+ +kdata-base+ +kdata-vd-device+ 4))
  (mem-write 32 (+ +kdata-base+ +kdata-vd-xam-device+) (+ +kdata-base+ +kdata-vd-xam-device+ 4))
  nil)

(defun krnl-reset ()
  (setq *thunk-count* 0
        *next-thread-id* 1
        *next-handle* #x80000100
        *dbg-len* 0
        *xinput-packet* 1
        *krnl-calls* 0
        *krnl-unknown-calls* 0)
  (dotimes (i +max-thunks+)
    (setf (aref *thunk-lib* i) 0
          (aref *thunk-ord* i) 0))
  (dotimes (i +max-tls+)
    (setf (aref *tls-used* i) 0
          (aref *tls-val* i) 0))
  (krnl-init-kdata)
  nil)

(defun krnl-thunk-addr (lib-id ordinal)
  "Return (or install) an 8-byte HLE thunk (hletrap <slot>; blr) for LIB-ID and ORDINAL."
  (declare (type u8 lib-id) (type u16 ordinal))
  ;; Reuse an existing slot if already registered (slots are 1-based; 0 = empty)
  (let ((n *thunk-count*))
    (declare (type u32 n))
    (dotimes (i n)
      (let ((slot (+ i 1)))
        (declare (type u32 slot))
        (when (and (< slot +max-thunks+)
                   (= (aref *thunk-lib* slot) lib-id)
                   (= (aref *thunk-ord* slot) ordinal))
          (return-from krnl-thunk-addr (wrap 32 (+ +hle-thunk-base+ (* slot 8))))))))
  (when (>= (+ *thunk-count* 1) +max-thunks+)
    (return-from krnl-thunk-addr 0))
  (setq *thunk-count* (+ *thunk-count* 1))
  (let* ((slot *thunk-count*)
         (va (wrap 32 (+ +hle-thunk-base+ (* slot 8)))))
    (declare (type u32 slot va))
    (setf (aref *thunk-lib* slot) lib-id
          (aref *thunk-ord* slot) ordinal)
    ;; Primary opcode 1 (hletrap slot) followed by blr (#x4E800020)
    (mem-write 32 va (logior #x04000000 (logand slot #x03FFFFFF)))
    (mem-write 32 (wrap 32 (+ va 4)) #x4E800020)
    va))

(defun krnl-export-data-addr (lib-id ordinal)
  "Return guest VA of a kernel/XAM data export variable."
  (declare (type u8 lib-id) (type u16 ordinal))
  (cond ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-xbox-krnl-version+))
         (+ +kdata-base+ +kdata-krnl-version+))
        ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-xbox-hardware-info+))
         (+ +kdata-base+ +kdata-hw-info+))
        ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-ke-timestamp-bundle+))
         (+ +kdata-base+ +kdata-ts-bundle+))
        ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-ex-console-game-region+))
         (+ +kdata-base+ +kdata-game-region+))
        ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-vd-global-device+))
         (+ +kdata-base+ +kdata-vd-device+))
        ((and (= lib-id +lib-xboxkrnl+) (= ordinal +ord-vd-global-xam-device+))
         (+ +kdata-base+ +kdata-vd-xam-device+))
        (t (+ +kdata-base+ +kdata-unknown-export+))))

(defun dbg-capture-cstr (va)
  "Copy a NUL-terminated guest string at VA into *dbg-buf*."
  (declare (type u32 va))
  (when (= va 0) (return-from dbg-capture-cstr 0))
  (let ((i 0))
    (declare (type u32 i))
    (loop
      (when (>= i 256) (return))
      (let ((ch (mem-read 8 (wrap 32 (+ va i)))))
        (declare (type u8 ch))
        (when (= ch 0) (return))
        (when (< *dbg-len* +dbg-cap+)
          (setf (aref *dbg-buf* *dbg-len*) ch)
          (setq *dbg-len* (+ *dbg-len* 1)))
        (setq i (+ i 1))))
    i))

(defun x360-cstr-len (va)
  (declare (type u32 va))
  (if (= va 0) 0 (cstr-len va 4096)))

(defun x360-wstr-len (va)
  (declare (type u32 va))
  (when (= va 0) (return-from x360-wstr-len 0))
  (let ((n 0))
    (declare (type u32 n))
    (loop
      (when (or (>= n 4096) (= (mem-read 16 (wrap 32 (+ va (* n 2)))) 0))
        (return n))
      (setq n (+ n 1)))))

(defun krnl-set-r3 (cpu val)
  (declare (type ppu cpu) (type u64 val))
  (setf (aref (ppu-gpr cpu) 3) val)
  nil)

(define-swi-hook-macro defx360-krnl
  :abi :ppc64-elf
  :at +hle-thunk-base+
  :selector "R11"
  :selector-mask #xFFFF
  :prefix "X360/KRNL-"
  :package :os.x360krnl
  :outcomes (:go :ended)
  :cpu-sym cpu
  :cpu-type ppu
  :arg-type u32
  :reg-form (lambda (idx) `(wrap 32 (aref (ppu-gpr cpu) ,(+ 3 idx))))
  :stack-form (lambda (off) `(mem-read 32 (wrap 32 (+ (wrap 32 (aref (ppu-gpr cpu) 1)) 48 ,off))))
  :ret-form (lambda (place val) (declare (ignore place)) `(krnl-set-r3 cpu ,val)))

(define-swi-hook-macro defx360-xam
  :abi :ppc64-elf
  :at +xam-thunk-base+
  :selector "R11"
  :selector-mask #xFFFF
  :prefix "X360/XAM-"
  :package :os.x360krnl
  :outcomes (:go :ended)
  :cpu-sym cpu
  :cpu-type ppu
  :arg-type u32
  :reg-form (lambda (idx) `(wrap 32 (aref (ppu-gpr cpu) ,(+ 3 idx))))
  :stack-form (lambda (off) `(mem-read 32 (wrap 32 (+ (wrap 32 (aref (ppu-gpr cpu) 1)) 48 ,off))))
  :ret-form (lambda (place val) (declare (ignore place)) `(krnl-set-r3 cpu ,val)))

;; DEFXBOXKRNL takes a call's prototype from its declaration (svc.lisp); a list of names declared alike has one body
(defmacro defxboxkrnl (names &body body)
  "Implement the declared call or calls NAMES as a hook of its library"
  (let* ((decls (mapcar (lambda (n)
                          (or (svc-decl-by-name n)
                              (error "DEFXBOXKRNL: ~S is not declared (svc.lisp)" n)))
                        (if (listp names) names (list names))))
         (decl (first decls))
         (props (fourth decl))
         (ords (mapcar (lambda (d) (logand (first d) #xFFFF)) decls)))
    `(,(if (= (ash (first decl) -16) 1) 'defx360-krnl 'defx360-xam)
      ,(if (listp names) ords (first ords))
      ,(third decl)
      ,@(loop for k in '(:ret :args :outcomes)
              when (member k props) append (list k (getf props k)))
      ,@body)))

;;; ---- xboxkrnl.exe ordinals -----------------------------------------------------------------

(defxboxkrnl (dbg-breakpoint dbg-breakpoint-status)
  0)

(defxboxkrnl dbg-print
  (dbg-capture-cstr fmt)
  +status-success+)

(defxboxkrnl ex-create-thread
  (let ((tid *next-thread-id*)
        (hdl *next-handle*))
    (declare (type u32 tid hdl))
    (setq *next-thread-id* (+ *next-thread-id* 1)
          *next-handle* (+ *next-handle* 4))
    (when (/= p-hdl 0) (mem-write 32 p-hdl hdl))
    (when (/= p-tid 0) (mem-write 32 p-tid tid))
    +status-success+))

(defxboxkrnl ex-terminate-thread
  (x360-hw-exit code)
  +status-success+)

(defxboxkrnl ex-get-xconfig-setting
  (when (and (/= buf 0) (>= buf-size 4))
    (mem-write 32 buf 1))
  (when (/= req-size 0)
    (mem-write 32 req-size 4))
  +status-success+)

(defxboxkrnl ke-delay-exec-thread
  (x360-hw-delay)
  +status-success+)

(defxboxkrnl ke-get-cur-proc-type
  1) ; title/user process

(defxboxkrnl ke-query-perf-freq
  (x360-hw-tb-hz))

(defxboxkrnl ke-query-sys-time
  (when (/= p-ft 0)
    ;; 100-ns ticks since 1601-01-01 base + virtual microseconds * 10
    (let ((ft (+ #x01D0000000000000 (* (x360-hw-clock-usec) 10))))
      (declare (type u64 ft))
      (mem-write 64 p-ft ft)
      (mem-write 64 (+ +kdata-base+ +kdata-ts-bundle+) ft)))
  +status-success+)

(defxboxkrnl (ke-set-base-prio-thread ke-set-affinity-thread)
  0)

(defxboxkrnl ke-tls-alloc
  (let ((found #xFFFFFFFF))
    (declare (type u32 found))
    (dotimes (i +max-tls+)
      (when (= (aref *tls-used* i) 0)
        (setf (aref *tls-used* i) 1
              (aref *tls-val* i) 0)
        (setq found i)
        (return)))
    found))

(defxboxkrnl ke-tls-free
  (if (< idx +max-tls+)
      (progn
        (setf (aref *tls-used* idx) 0
              (aref *tls-val* idx) 0)
        1)
      0))

(defxboxkrnl ke-tls-get-value
  (if (and (< idx +max-tls+) (= (aref *tls-used* idx) 1))
      (aref *tls-val* idx)
      0))

(defxboxkrnl ke-tls-set-value
  (if (and (< idx +max-tls+) (= (aref *tls-used* idx) 1))
      (progn
        (setf (aref *tls-val* idx) val)
        1)
      0))

(defxboxkrnl mm-alloc-phys
  (x360-phys-alloc size #x1000))

(defxboxkrnl mm-alloc-phys-ex
  (let ((al (if (= align 0) #x1000 align)))
    (declare (type u32 al))
    (x360-phys-alloc size al)))

(defxboxkrnl mm-free-phys
  (x360-phys-free base)
  0)

(defxboxkrnl mm-get-phys-addr
  (x360-phys-translate va))

(defxboxkrnl mm-query-alloc-size
  (x360-alloc-size va))

(defxboxkrnl mm-query-statistics
  ;; MM_STATISTICS: +0 length, +4 total_phys_pages (512 MiB / 4 KiB = 131072), +8 kernel_pages, +12 avail_pages
  (when (/= p-stat 0)
    (let* ((total (ash (x360-hw-phys-size) -12))
           (used (ash *phys-used* -12))
           (avail (if (> total used) (- total used) 0)))
      (declare (type u32 total used avail))
      (mem-write 32 (+ p-stat 4) total)
      (mem-write 32 (+ p-stat 8) 4096)
      (mem-write 32 (+ p-stat 12) avail)))
  +status-success+)

(defxboxkrnl nt-alloc-virt
  (if (or (= p-base 0) (= p-size 0))
      +status-invalid-parameter+
      (let* ((req (mem-read 32 p-size))
             (va (x360-virt-alloc req #x10000)))
        (declare (type u32 req va))
        (if (= va 0)
            +status-no-memory+
            (progn
              (mem-write 32 p-base va)
              (mem-write 32 p-size (x360-alloc-size va))
              +status-success+)))))

(defxboxkrnl nt-free-virt
  (when (/= p-base 0)
    (x360-virt-free (mem-read 32 p-base)))
  +status-success+)

(defxboxkrnl nt-yield-execution
  +status-success+)

(defxboxkrnl rtl-init-ansi-string
  (when (/= p-str 0)
    (let ((len (x360-cstr-len cstr)))
      (declare (type u32 len))
      (mem-write 16 p-str (wrap 16 len))
      (mem-write 16 (+ p-str 2) (wrap 16 (if (= cstr 0) 0 (+ len 1))))
      (mem-write 32 (+ p-str 4) cstr)))
  0)

(defxboxkrnl rtl-init-unicode-string
  (when (/= p-str 0)
    (let ((bytes (* (x360-wstr-len wstr) 2)))
      (declare (type u32 bytes))
      (mem-write 16 p-str (wrap 16 bytes))
      (mem-write 16 (+ p-str 2) (wrap 16 (if (= wstr 0) 0 (+ bytes 2))))
      (mem-write 32 (+ p-str 4) wstr)))
  0)

(defxboxkrnl xex-check-priv
  1)

(defxboxkrnl xex-get-module-handle
  (when (/= p-hdl 0) (mem-write 32 p-hdl +lib-xboxkrnl+))
  +status-success+)

(defxboxkrnl xex-get-proc-addr
  (let ((lib (if (= hdl +lib-xam+) +lib-xam+ +lib-xboxkrnl+)))
    (declare (type u8 lib))
    (when (/= p-out 0)
      (mem-write 32 p-out (krnl-thunk-addr lib (wrap 16 ordinal))))
    +status-success+))

(defxboxkrnl vd-get-cur-display-info
  (when (/= p-info 0)
    (mem-write 32 (+ p-info 0) (x360-hw-mode-width))
    (mem-write 32 (+ p-info 4) (x360-hw-mode-height))
    (mem-write 32 (+ p-info 8) (x360-hw-mode-format)))
  0)

(defxboxkrnl (vd-init-engines vd-init-ring-buffer vd-init-scaler-cmd-buf vd-persist-display vd-enable-clock-gating vd-set-gfx-irq-cb)
  0)

(defxboxkrnl vd-query-video-flags
  #x00000003) ; widescreen + HD

(defxboxkrnl vd-query-video-mode
  ;; XVIDEO_MODE: +0 width, +4 height, +8 interlaced, +12 widescreen, +16 hidef, +20 refresh(f32=60.0), +24 std
  (when (/= p-mode 0)
    (mem-write 32 (+ p-mode 0) (x360-hw-mode-width))
    (mem-write 32 (+ p-mode 4) (x360-hw-mode-height))
    (mem-write 32 (+ p-mode 8) 0)
    (mem-write 32 (+ p-mode 12) 1)
    (mem-write 32 (+ p-mode 16) 1)
    (mem-write 32 (+ p-mode 20) #x42700000) ; IEEE float 60.0
    (mem-write 32 (+ p-mode 24) 1))         ; NTSC_M
  0)

(defxboxkrnl vd-set-display-mode
  (x360-hw-set-mode w h stride fmt)
  0)

(defxboxkrnl vd-swap
  (x360-hw-swap fb-va)
  0)

;;; ---- xam.xex ordinals ----------------------------------------------------------------------

(defxboxkrnl xam-input-get-caps
  (if (= user 0) 0 +error-device-not-conn+))

(defxboxkrnl xam-input-get-state
  (if (/= user 0)
      +error-device-not-conn+
      (progn
        (when (/= p-state 0)
          (mem-write 32 p-state *xinput-packet*)
          (mem-write 16 (+ p-state 4) (wrap 16 (x360-hw-pad)))
          (mem-write 16 (+ p-state 6) 0)
          (mem-write 64 (+ p-state 8) 0))
        (setq *xinput-packet* (+ *xinput-packet* 1))
        0)))

(defxboxkrnl xam-input-set-state
  (if (= user 0) 0 +error-device-not-conn+))

(defxboxkrnl xam-get-system-version
  0)

(defxboxkrnl xam-loader-terminate-title
  (x360-hw-exit 0)
  0)

(defxboxkrnl xam-notify-create-listener
  (let ((hdl *next-handle*))
    (declare (type u32 hdl))
    (setq *next-handle* (+ *next-handle* 4))
    hdl))

;;; ---- Generated dispatchers (DEFINE-SWI-DISPATCH) -------------------------------------------

(define-swi-dispatch krnl-dispatch-xboxkrnl
  :abi :ppc64-elf
  :at +hle-thunk-base+
  :mask #xFFFF
  :cpu-sym cpu
  :cpu-type ppu
  :num-sym ord
  :num-type u16
  :doc "Dispatch an xboxkrnl.exe ordinal call on CPU."
  :otherwise ((setq *krnl-unknown-calls* (+ *krnl-unknown-calls* 1))
              (when (>= *fmt-verbose* 1)
                (say 0 "x360: unimplemented xboxkrnl ordinal " (udec ord)))
              (krnl-set-r3 cpu +status-not-implemented+)))

(define-swi-dispatch krnl-dispatch-xam
  :abi :ppc64-elf
  :at +xam-thunk-base+
  :mask #xFFFF
  :cpu-sym cpu
  :cpu-type ppu
  :num-sym ord
  :num-type u16
  :doc "Dispatch an xam.xex ordinal call on CPU."
  :otherwise ((setq *krnl-unknown-calls* (+ *krnl-unknown-calls* 1))
              (when (>= *fmt-verbose* 1)
                (say 0 "x360: unimplemented xam ordinal " (udec ord)))
              (krnl-set-r3 cpu +status-not-implemented+)))

(defun krnl-dispatch (cpu lib-id ord)
  "Dispatch an ordinal HLE call for LIB-ID (+lib-xboxkrnl+ or +lib-xam+)."
  (declare (type ppu cpu) (type u8 lib-id) (type u16 ord))
  (setq *krnl-calls* (+ *krnl-calls* 1))
  (cond ((= lib-id +lib-xam+) (krnl-dispatch-xam cpu ord))
        (t (krnl-dispatch-xboxkrnl cpu ord)))
  nil)

;;; ---- ISA.PPC trap hooks (redefine ISA.PPC:HLE-TRAP and ISA.PPC:LV2-SYSCALL) ----------------

(defun hle-trap (cpu index)
  (declare (type ppu cpu) (type (unsigned-byte 26) index))
  (let ((slot (wrap 32 index)))
    (declare (type u32 slot))
    (if (and (> slot 0) (<= slot *thunk-count*) (< slot +max-thunks+))
        (krnl-dispatch cpu (aref *thunk-lib* slot) (aref *thunk-ord* slot))
        (progn
          (setq *krnl-unknown-calls* (+ *krnl-unknown-calls* 1))
          (krnl-set-r3 cpu +status-not-implemented+))))
  nil)

(defun lv2-syscall (cpu)
  "Direct PPC64 syscall dispatch: r11 low 16 bits = ordinal, bits 16..23 = lib-id (0/1=xboxkrnl, 2=xam)."
  (declare (type ppu cpu))
  (let* ((r11 (wrap 32 (aref (ppu-gpr cpu) 11)))
         (lib (ldb (byte 8 16) r11))
         (ord (ldb (byte 16 0) r11)))
    (declare (type u32 r11) (type u8 lib) (type u16 ord))
    (krnl-dispatch cpu (if (= lib +lib-xam+) +lib-xam+ +lib-xboxkrnl+) ord))
  nil)
