;;;; hle.lisp - Cafe OS's calls that are implemented (svc.lisp), via declarative hooks and 8-byte sc;blr thunks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each registered Cafe OS symbol gets a fixed thunk slot at (+ +hle-thunk-base+ (* id 8)):
;;;;   +0: 44000002h  (sc)
;;;;   +4: 4E800020h  (blr)
;;;; When Espresso executes sc inside [+hle-thunk-base+, +hle-thunk-base+ + +hle-thunk-size+),
;;;; the board's run loop calls (cafe-dispatch cpu id), clears ppu-exc and advances pc to +4 (blr)
;;;; so control returns cleanly to the caller with r3/r4 set.
;;;;
;;;; DEFCAFE takes a call's prototype from its declaration and registers it on src/core/hook.lisp
;;;; (hook-declare-syscall, hook-layout, hook-ret-place, and define-swi-dispatch on :ppc32-eabi),
;;;; which generates both CAFE-LOOKUP-IMPORT and CAFE-DISPATCH.

(in-package :os.cafe)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cafe-fnv32-string (s)
    (let ((h #x811C9DC5))
      (dotimes (i (length s) h)
        (setq h (logand (* (logxor h (char-code (char s i))) #x01000193) #xFFFFFFFF))))))

;;; ---- what a board gives (src/sys/wiiu/cafehw.lisp) -------------------------------------------
;;; The screen is 0 (the TV) or 1 (the GamePad). The TV's format is 0 (RGBA8888) or 1 (RGB565).

(declaim (notinline cafe-hw-read8 cafe-hw-read32 cafe-hw-write32 cafe-hw-backing cafe-hw-exit
                    cafe-hw-fb cafe-hw-fb-width cafe-hw-fb-height cafe-hw-fb-stride cafe-hw-set-fb
                    cafe-hw-set-screen-buffer cafe-hw-set-tv-size cafe-hw-set-tv-format cafe-hw-set-enable
                    cafe-hw-flip cafe-hw-vsync cafe-hw-swap-count cafe-hw-flip-count cafe-hw-vbl-count
                    cafe-hw-pad-hold))

(defun cafe-hw-read8 (ea)
  "the byte at effective address EA"
  (declare (ignorable ea))
  (error "CAFE-HW-READ8: the board defines none"))

(defun cafe-hw-read32 (ea)
  "the word at effective address EA"
  (declare (ignorable ea))
  (error "CAFE-HW-READ32: the board defines none"))

(defun cafe-hw-write32 (ea v)
  "write the word V at effective address EA"
  (declare (ignorable ea v))
  (error "CAFE-HW-WRITE32: the board defines none"))

(defun cafe-hw-backing (addr)
  "the backing address of guest RAM at ADDR, or #xFFFFFFFF"
  (declare (ignorable addr))
  (error "CAFE-HW-BACKING: the board defines none"))

(defun cafe-hw-exit (code)
  "the program is over with status CODE"
  (declare (ignorable code))
  (error "CAFE-HW-EXIT: the board defines none"))

(defun cafe-hw-fb (disp)
  "the scan-out address of screen DISP"
  (declare (ignorable disp))
  (error "CAFE-HW-FB: the board defines none"))

(defun cafe-hw-fb-width (disp)
  "the width of screen DISP"
  (declare (ignorable disp))
  (error "CAFE-HW-FB-WIDTH: the board defines none"))

(defun cafe-hw-fb-height (disp)
  "the height of screen DISP"
  (declare (ignorable disp))
  (error "CAFE-HW-FB-HEIGHT: the board defines none"))

(defun cafe-hw-fb-stride (disp)
  "the stride of screen DISP, in pixels"
  (declare (ignorable disp))
  (error "CAFE-HW-FB-STRIDE: the board defines none"))

(defun cafe-hw-set-fb (disp addr)
  "set the scan-out address of screen DISP"
  (declare (ignorable disp addr))
  (error "CAFE-HW-SET-FB: the board defines none"))

(defun cafe-hw-set-screen-buffer (disp addr)
  "set screen DISP's OSScreen buffer: the TV's is RGBA8888"
  (declare (ignorable disp addr))
  (error "CAFE-HW-SET-SCREEN-BUFFER: the board defines none"))

(defun cafe-hw-set-tv-size (w h)
  "set the TV's width, height and stride"
  (declare (ignorable w h))
  (error "CAFE-HW-SET-TV-SIZE: the board defines none"))

(defun cafe-hw-set-tv-format (fmt)
  "set the TV's format"
  (declare (ignorable fmt))
  (error "CAFE-HW-SET-TV-FORMAT: the board defines none"))

(defun cafe-hw-set-enable (disp on)
  "turn screen DISP on (1) or off (0)"
  (declare (ignorable disp on))
  (error "CAFE-HW-SET-ENABLE: the board defines none"))

(defun cafe-hw-flip ()
  "count a swap and a flip, raise the vblank and end the frame"
  (error "CAFE-HW-FLIP: the board defines none"))

(defun cafe-hw-vsync ()
  "raise the vblank"
  (error "CAFE-HW-VSYNC: the board defines none"))

(defun cafe-hw-swap-count ()
  "the swaps so far"
  (error "CAFE-HW-SWAP-COUNT: the board defines none"))

(defun cafe-hw-flip-count ()
  "the flips so far"
  (error "CAFE-HW-FLIP-COUNT: the board defines none"))

(defun cafe-hw-vbl-count ()
  "the vblanks so far"
  (error "CAFE-HW-VBL-COUNT: the board defines none"))

(defun cafe-hw-pad-hold ()
  "the GamePad's held buttons"
  (error "CAFE-HW-PAD-HOLD: the board defines none"))

(defconstant +heap-start+ #x12000000)
(defconstant +heap-end+ #x4E000000)

(declaim (type u32 *cafe-calls* *os-report-len* *heap-ptr*)
         (type (simple-array (unsigned-byte 8) (1024)) *os-report-buf*))
(defparameter *cafe-calls* 0)
(defparameter *os-report-len* 0)
(defparameter *os-report-buf* (make-array 1024 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *heap-ptr* +heap-start+)

(defun cafe-thunk-addr (id)
  "Guest address of Cafe OS HLE thunk slot ID."
  (declare (type u32 id))
  (+ +hle-thunk-base+ (* id 8)))

(defun cafe-install-thunks ()
  "Populate 8-byte (sc; blr) stubs at +hle-thunk-base+ for all Cafe OS IDs."
  (dotimes (i +cafe-max-id+)
    (let ((a (cafe-thunk-addr i)))
      (declare (type u32 a))
      (mem-write 32 a #x44000002)        ; sc
      (mem-write 32 (+ a 4) #x4E800020))) ; blr
  nil)

(defun cafe-reset ()
  (setq *cafe-calls* 0 *os-report-len* 0 *heap-ptr* +heap-start+)
  (dotimes (i 1024) (setf (aref *os-report-buf* i) 0))
  (cafe-install-thunks)
  nil)

(defun cafe-fnv32-guest (addr)
  "32-bit FNV-1a hash of NUL-terminated ASCII string at guest backing address ADDR."
  (declare (type u32 addr))
  (let ((h #x811C9DC5) (p addr) (n 0))
    (declare (type u32 h p n))
    (loop
      (let ((b (mem-read 8 p)))
        (declare (type u8 b))
        (when (or (= b 0) (>= n 128)) (return h))
        (setq h (wrap 32 (* (logxor h b) #x01000193))
              p (wrap 32 (+ p 1))
              n (+ n 1))))))

;;; ---- HLE helpers ---------------------------------------------------------------------------

(defun cafe-alloc (size align)
  (declare (type u32 size align))
  (let* ((al (if (and (> align 0) (= (logand align (- align 1)) 0)) align 64))
         (p (logand (+ *heap-ptr* (- al 1)) (lognot (- al 1))))
         (sz (if (> size 0) size 4)))
    (declare (type u32 al p sz))
    (if (> (+ p sz) +heap-end+)
        0
        (progn (setq *heap-ptr* (+ p sz)) p))))

(defun cafe-capture-report (ea)
  "Copy NUL-terminated message from guest EA into *os-report-buf*."
  (declare (type u32 ea))
  (let ((p ea) (n 0))
    (declare (type u32 p n))
    (loop
      (let ((b (cafe-hw-read8 p)))
        (declare (type u8 b))
        (when (or (= b 0) (>= n 256)) (return))
        (when (< *os-report-len* 1024)
          (setf (aref *os-report-buf* *os-report-len*) b)
          (setq *os-report-len* (+ *os-report-len* 1)))
        (setq p (wrap 32 (+ p 1)) n (+ n 1)))))
  nil)

(defun cafe-screen-clear (disp colour)
  (declare (type u32 disp colour))
  (let* ((fb (cafe-hw-fb disp))
         (w (cafe-hw-fb-width disp))
         (h (cafe-hw-fb-height disp))
         (stride (cafe-hw-fb-stride disp))
         (ba (cafe-hw-backing fb)))
    (declare (type u32 fb w h stride ba))
    (when (and (/= fb 0) (/= ba #xFFFFFFFF))
      (dotimes (y h)
        (let ((row (+ ba (* y stride 4))))
          (declare (type u32 row))
          (dotimes (x w)
            (mem-write 32 (wrap 32 (+ row (* x 4))) colour))))))
  nil)

(defun cafe-screen-put-pixel (disp x y colour)
  (declare (type u32 disp x y colour))
  (let* ((fb (cafe-hw-fb disp))
         (w (cafe-hw-fb-width disp))
         (h (cafe-hw-fb-height disp))
         (stride (cafe-hw-fb-stride disp))
         (ba (cafe-hw-backing fb)))
    (declare (type u32 fb w h stride ba))
    (when (and (/= fb 0) (/= ba #xFFFFFFFF) (< x w) (< y h))
      (mem-write 32 (wrap 32 (+ ba (* (+ x (* y stride)) 4))) colour)))
  nil)

;;; ---- declarative Cafe OS HLE hooks (src/core/hook.lisp) ------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *cafe-outcomes* '(:go :ended)
    "the outcomes a Cafe OS HLE hook's body may have, :go its normal return")
  (defvar *cafe-imports* nil
    "((fnv32-hash . id) ...) collected by DEFCAFE for CAFE-LOOKUP-IMPORT")

  (defun cafe-handler-sym (id)
    (intern (format nil "CAFE/ID-~2,'0D" id) :os.cafe))

  (defun cafe-arg-form (place)
    "Turn a :ppc32-eabi HOOK-LAYOUT PLACE into an Espresso guest-state read form."
    (ecase (first place)
      (:r `(wrap 32 (aref (ppu-gpr cpu) ,(+ 3 (second place)))))
      (:rr `(logior (ash (wrap 32 (aref (ppu-gpr cpu) ,(+ 3 (second place)))) 32)
                    (wrap 32 (aref (ppu-gpr cpu) ,(+ 4 (second place))))))
      (:stack `(cafe-hw-read32 (wrap 32 (+ (wrap 32 (aref (ppu-gpr cpu) 1)) 8 ,(second place)))))))

  (defun cafe-ret-form (place form)
    "Turn a :ppc32-eabi HOOK-RET-PLACE PLACE and body FORM into an Espresso result write."
    (cond ((null place) form)
          ((eq (first place) :r)
           `(setf (aref (ppu-gpr cpu) ,(+ 3 (second place))) (wrap 32 ,form)))
          ((eq (first place) :rr)
           `(let ((res ,form))
              (declare (type u64 res))
              (setf (aref (ppu-gpr cpu) ,(+ 3 (second place))) (ldb (byte 32 32) res)
                    (aref (ppu-gpr cpu) ,(+ 4 (second place))) (ldb (byte 32 0) res))))
          (t (error "DEFCAFE: unsupported :ppc32-eabi return place ~S" place)))))

(defmacro defcafe (name &body body)
  "Implement the declared call NAME (svc.lisp) as a Cafe OS HLE hook on src/core/hook.lisp (:ppc32-eabi)."
  (let ((decl (svc-decl-by-name name)))
    (unless decl
      (error "DEFCAFE: ~S is not declared (svc.lisp)" name))
    (let* ((id (first decl))
           (props (fourth decl))
           (plist (loop for k in '(:ret :args :variadic :outcomes)
                        when (member k props) append (list k (getf props k))))
           (sym-names (cons (third decl) (getf props :aliases)))
           (primary (first sym-names))
           (where (format nil "~A (Cafe ID ~D)" primary id))
           (h (cafe-handler-sym id))
           (args (getf plist :args))
           (ret (getf plist :ret))
           (ret-place (hook-ret-place :ppc32-eabi ret)))
      (hook-declare-syscall where primary :ppc32-eabi +hle-thunk-base+
                            (list :imm id) h plist
                            :selector-mask nil :outcomes *cafe-outcomes*)
      (dolist (s sym-names)
        (let ((hv (cafe-fnv32-string s)))
          (setq *cafe-imports* (acons hv id (remove hv *cafe-imports* :key #'car)))))
      `(defun ,h (cpu)
         (declare (type ppu cpu) (ignorable cpu))
         (let ,(loop for a in args for place in (hook-layout :ppc32-eabi args)
                     collect (list (first a) (cafe-arg-form place)))
           ,@(when args
               `((declare ,@(loop for a in args
                                  collect `(type ,(if (member (second a) '(:u64 :i64)) 'u64 'u32) ,(first a)))
                          (ignorable ,@(mapcar #'first args)))))
           ,(cafe-ret-form ret-place `(progn ,@body)))
         nil))))

(defcafe exit
  (cafe-hw-exit code)
  nil)

(defcafe os-get-core-id
  (aref (ppu-spr cpu) +spr-pir+))

(defcafe os-get-core-count
  3)

(defcafe os-get-time
  (ppu-timebase))

(defcafe os-get-tick
  (wrap 32 (ppu-timebase)))

(defcafe os-report
  (cafe-capture-report fmt)
  0)

(defcafe os-alloc
  (cafe-alloc size align))

(defcafe os-free
  0)

(defcafe os-screen-init
  0)

(defcafe os-screen-get-buf-size
  (* (cafe-hw-fb-stride disp) (cafe-hw-fb-height disp) 4))

(defcafe os-screen-set-buf
  (cafe-hw-set-screen-buffer disp addr)
  0)

(defcafe os-screen-enable
  (cafe-hw-set-enable disp (if (/= enable 0) 1 0))
  0)

(defcafe os-screen-clear
  (cafe-screen-clear disp colour)
  0)

(defcafe os-screen-put-pixel
  (cafe-screen-put-pixel disp x y colour)
  0)

(defcafe os-screen-flip
  (when (= disp 0) (cafe-hw-flip))
  0)

(defcafe gx2-init
  0)

(defcafe gx2-shutdown
  0)

(defcafe gx2-set-tv-buf
  (cafe-hw-set-fb 0 addr)
  (case mode
    (0 (cafe-hw-set-tv-size 640 480))
    (1 (cafe-hw-set-tv-size 854 480))
    (2 (cafe-hw-set-tv-size 1280 720))
    (3 (cafe-hw-set-tv-size 1920 1080)))
  (when (= fmt #x08) (cafe-hw-set-tv-format 1))
  (when (= fmt #x1A) (cafe-hw-set-tv-format 0))
  0)

(defcafe gx2-set-drc-buf
  (cafe-hw-set-fb 1 addr)
  0)

(defcafe gx2-set-tv-enable
  (cafe-hw-set-enable 0 (if (/= enable 0) 1 0))
  0)

(defcafe gx2-set-drc-enable
  (cafe-hw-set-enable 1 (if (/= enable 0) 1 0))
  0)

(defcafe gx2-copy-color
  ;; GX2ColorBuffer.surface.imagePtr is at offset +0x2C in GX2Surface
  (when (/= cbuf 0)
    (let ((img (cafe-hw-read32 (wrap 32 (+ cbuf #x2C)))))
      (declare (type u32 img))
      (when (/= img 0)
        (cafe-hw-set-fb (if (= target 1) 0 1) img))))
  0)

(defcafe gx2-swap
  (cafe-hw-flip)
  0)

(defcafe gx2-flush
  0)

(defcafe gx2-wait-vsync
  (cafe-hw-vsync)
  0)

(defcafe gx2-get-swap-status
  (when (/= swap-ptr 0) (cafe-hw-write32 swap-ptr (cafe-hw-swap-count)))
  (when (/= flip-ptr 0) (cafe-hw-write32 flip-ptr (cafe-hw-flip-count)))
  (when (/= time-ptr 0) (cafe-hw-write32 time-ptr (wrap 32 (ppu-timebase))))
  (when (/= vbl-ptr 0) (cafe-hw-write32 vbl-ptr (cafe-hw-vbl-count)))
  0)

(defcafe vpad-init
  0)

(defcafe vpad-read
  ;; Write VPADStatus: hold at +0, trigger at +4, release at +8; error=0 at *err-ptr
  (when (and (/= buf 0) (> count 0))
    (cafe-hw-write32 buf (cafe-hw-pad-hold))
    (cafe-hw-write32 (wrap 32 (+ buf 4)) 0)
    (cafe-hw-write32 (wrap 32 (+ buf 8)) 0))
  (when (/= err-ptr 0) (cafe-hw-write32 err-ptr 0))
  1)

(defcafe procui-init
  0)

(defcafe procui-process
  0) ; PROCUI_STATUS_IN_FOREGROUND

(defcafe procui-shutdown
  0)

(defmacro define-cafe-imports ()
  "Generate CAFE-LOOKUP-IMPORT and CAFE-REGISTER-IMPORT from DEFCAFE's import hash table."
  `(progn
     (defun cafe-lookup-import (name-backing-addr)
       "Map a Cafe OS import symbol name at NAME-BACKING-ADDR to its HLE function ID."
       (declare (type u32 name-backing-addr))
       (let ((h (cafe-fnv32-guest name-backing-addr)))
         (declare (type u32 h))
         (case h
           ,@(loop for (hv . id) in (reverse *cafe-imports*)
                   collect `((,hv) ,id))
           (otherwise +cafe-unknown-stub+))))
     (defun cafe-register-import (name-backing-addr)
       "Return the guest thunk address for Cafe OS import symbol at NAME-BACKING-ADDR."
       (declare (type u32 name-backing-addr))
       (cafe-thunk-addr (cafe-lookup-import name-backing-addr)))))

(define-cafe-imports)

(define-swi-dispatch cafe-dispatch
  :abi :ppc32-eabi
  :at +hle-thunk-base+
  :mask nil
  :cpu-sym cpu
  :cpu-type ppu
  :num-sym id
  :num-type u32
  :doc "Execute Cafe OS HLE function ID on Espresso CPU, updating r3/r4 per PowerPC EABI."
  :prologue ((setq *cafe-calls* (+ *cafe-calls* 1)))
  :otherwise ((setf (aref (ppu-gpr cpu) 3) 0)))
