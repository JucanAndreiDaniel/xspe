;;;; hle.lisp - BREW vtable + SWI HLE (IShell, IDisplay, IHeap, ISound, IGLES).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Builds in-memory BREW COM-style interface instances and vtables at +BREW-OBJ-BASE+
;;;; whose vtable entries point to ARMv6 trampoline stubs (SWI #imm; BX LR) at +BREW-STUB-BASE+.
;;;; A BREW .MOD entry point receives R0 = +ISHELL-PTR+ (IShell*), R1 = module class ID.

(in-package :os.brew)

;;; ---- what a board gives (src/sys/zeebo/brewhw.lisp) ------------------------------------------

(declaim (notinline brew-hw-write32 brew-hw-write16 brew-hw-fb brew-hw-width brew-hw-height brew-hw-stride
                    brew-hw-ram-size brew-hw-clock-usec brew-hw-exit brew-hw-present brew-hw-frames
                    brew-hw-audio-write brew-hw-clear-rgb565 brew-hw-set-clear-rgb565 brew-hw-drew))

(defun brew-hw-write32 (a v)
  "write the word V at guest address A"
  (declare (ignorable a v))
  (error "BREW-HW-WRITE32: the board defines none"))

(defun brew-hw-write16 (a v)
  "write the halfword V at guest address A"
  (declare (ignorable a v))
  (error "BREW-HW-WRITE16: the board defines none"))

(defun brew-hw-fb ()
  "the display's frame buffer"
  (error "BREW-HW-FB: the board defines none"))

(defun brew-hw-width ()
  "the display's width"
  (error "BREW-HW-WIDTH: the board defines none"))

(defun brew-hw-height ()
  "the display's height"
  (error "BREW-HW-HEIGHT: the board defines none"))

(defun brew-hw-stride ()
  "the display's bytes a row"
  (error "BREW-HW-STRIDE: the board defines none"))

(defun brew-hw-ram-size ()
  "the bytes of RAM"
  (error "BREW-HW-RAM-SIZE: the board defines none"))

(defun brew-hw-clock-usec ()
  "the guest's clock in microseconds"
  (error "BREW-HW-CLOCK-USEC: the board defines none"))

(defun brew-hw-exit (code)
  "the applet is over with status CODE"
  (declare (ignorable code))
  (error "BREW-HW-EXIT: the board defines none"))

(defun brew-hw-present ()
  "count a frame and a vblank and show the display"
  (error "BREW-HW-PRESENT: the board defines none"))

(defun brew-hw-frames ()
  "the frames so far"
  (error "BREW-HW-FRAMES: the board defines none"))

(defun brew-hw-audio-write (samples)
  "count SAMPLES samples written -> all so far"
  (declare (ignorable samples))
  (error "BREW-HW-AUDIO-WRITE: the board defines none"))

(defun brew-hw-clear-rgb565 ()
  "the GPU's clear colour"
  (error "BREW-HW-CLEAR-RGB565: the board defines none"))

(defun brew-hw-set-clear-rgb565 (colour)
  "set the GPU's clear colour"
  (declare (ignorable colour))
  (error "BREW-HW-SET-CLEAR-RGB565: the board defines none"))

(defun brew-hw-drew ()
  "count a draw"
  (error "BREW-HW-DREW: the board defines none"))

(defconstant +heap-init+ #x00800000)
(defconstant +heap-top+  #x01E00000)

(declaim (type u32 *brew-heap* *brew-class-id*))
(defparameter *brew-heap* +heap-init+)
(defparameter *brew-class-id* 0)
(declaim (type u64 *brew-calls*))
(defparameter *brew-calls* 0)

(defun brew-reset ()
  (setq *brew-heap* +heap-init+ *brew-class-id* 0)
  nil)

(defun emit-trampoline (slot swi-num)
  "Write two-word ARM trampoline at +BREW-STUB-BASE+ + 8*SLOT: SWI #swi-num; BX LR -> address."
  (declare (type u32 slot swi-num))
  (let ((addr (+ +brew-stub-base+ (* slot 8))))
    (declare (type u32 addr))
    (brew-hw-write32 addr (logior #xEF000000 (logand swi-num #xFFFFFF)))
    (brew-hw-write32 (+ addr 4) #xE12FFF1E)       ; BX LR
    addr))

(defun install-iface (obj-ptr base-slot base-swi count)
  "Build a BREW interface object at OBJ-PTR with vtable at OBJ-PTR+16 and COUNT method trampolines."
  (declare (type u32 obj-ptr base-slot base-swi count))
  (let ((vtbl (+ obj-ptr 16)))
    (declare (type u32 vtbl))
    (brew-hw-write32 obj-ptr vtbl)                ; obj->pvtbl = vtbl
    (brew-hw-write32 (+ obj-ptr 4) 1)             ; refcount = 1
    (dotimes (i count)
      (brew-hw-write32 (+ vtbl (* i 4)) (emit-trampoline (+ base-slot i) (+ base-swi i)))))
  nil)

(defun fb-fill-rect (x y w h rgb565)
  "Fill an RGB565 rectangle clipped to the active MDP framebuffer."
  (declare (type u32 x y w h) (type u16 rgb565))
  (let ((x1 (min (brew-hw-width) (+ x w)))
        (y1 (min (brew-hw-height) (+ y h)))
        (base (brew-hw-fb))
        (stride (brew-hw-stride)))
    (declare (type u32 x1 y1 base stride))
    (loop for py from y below y1 do
      (let ((row (+ base (* py stride))))
        (declare (type u32 row))
        (loop for px from x below x1 do
          (brew-hw-write16 (wrap 32 (+ row (* px 2))) rgb565)))))
  nil)

(defun rgb888-to-rgb565 (r g b)
  (declare (type u8 r g b))
  (logior (ash (ash r -3) 11) (ash (ash g -2) 5) (ash b -3)))

(define-arm-swi-hooks defbrew cpu +brew-stub-base+ "BREW/SWI-")

;; DEFMETHOD-BREW takes a method's prototype from its declaration (svc.lisp); a list of names declared alike has one body
(defmacro defmethod-brew (names &body body)
  "Implement the declared method or methods NAMES"
  (let* ((decls (mapcar (lambda (n)
                          (or (svc-decl-by-name n)
                              (error "DEFMETHOD-BREW: ~S is not declared (svc.lisp)" n)))
                        (if (listp names) names (list names))))
         (props (fourth (first decls))))
    `(defbrew ,(if (listp names) (mapcar #'first decls) (first (first decls)))
       ,(third (first decls))
       ,@(loop for k in '(:ret :args :outcomes)
               when (member k props) append (list k (getf props k)))
       ,@body)))

;;; ---- Shared COM AddRef / Release across IShell, IDisplay, IHeap, ISound, IGLES ----

(defmethod-brew (ishell-add-ref idisplay-add-ref iheap-add-ref isound-add-ref igles-add-ref)
  2)

(defmethod-brew (ishell-release idisplay-release iheap-release isound-release igles-release)
  1)

;;; ---- IShell ----

(defmethod-brew ishell-create-instance
  (let ((ptr (case clsid
               (#.+clsid-display+ +idisplay-ptr+)
               (#.+clsid-heap+    +iheap-ptr+)
               (#.+clsid-sound+   +isound-ptr+)
               (#.+clsid-gles+    +igles-ptr+)
               (otherwise 0))))
    (declare (type u32 ptr))
    (if (/= ptr 0)
        (progn (when (/= pp-obj 0) (brew-hw-write32 pp-obj ptr)) 0)  ; SUCCESS
        1)))                                                     ; ECLASSNOTSUPPORT

(defmethod-brew ishell-get-device-info
  (when (/= p-info 0)
    (brew-hw-write32 p-info (brew-hw-width))
    (brew-hw-write32 (wrap 32 (+ p-info 4)) (brew-hw-height))
    (brew-hw-write32 (wrap 32 (+ p-info 8)) (brew-hw-ram-size))
    (brew-hw-write32 (wrap 32 (+ p-info 12)) *brew-class-id*))
  0)

(defmethod-brew ishell-get-up-time-ms
  (wrap 32 (floor (brew-hw-clock-usec) 1000)))

(defmethod-brew ishell-close-applet
  (brew-hw-exit code)
  0)

;;; ---- IDisplay ----

(defmethod-brew idisplay-get-device-bitmap
  (brew-hw-fb))

(defmethod-brew idisplay-clear-screen
  (fb-fill-rect 0 0 (brew-hw-width) (brew-hw-height) (logand rgb565 #xFFFF))
  0)

(defmethod-brew idisplay-fill-rect
  (fb-fill-rect (logand xy #xFFFF) (ash xy -16)
                (logand wh #xFFFF) (ash wh -16)
                (logand rgb565 #xFFFF))
  0)

(defmethod-brew idisplay-update
  (brew-hw-present)
  (brew-hw-frames))

;;; ---- IHeap ----

(defmethod-brew iheap-malloc
  (let* ((sz (logand (+ (max size 16) 15) #xFFFFFFF0))
         (ptr *brew-heap*))
    (declare (type u32 sz ptr))
    (if (<= (+ ptr sz) +heap-top+)
        (progn (setq *brew-heap* (+ ptr sz)) ptr)
        0)))

(defmethod-brew iheap-free
  0)

;;; ---- ISound ----

(defmethod-brew isound-write-pcm
  (brew-hw-audio-write samples))

;;; ---- IGLES (Adreno 130 GLES 1.x HLE) ----

(defmethod-brew igles-gl-clear-color
  (brew-hw-set-clear-rgb565 (rgb888-to-rgb565 (logand r8 #xFF) (logand g8 #xFF) (logand b8 #xFF)))
  0)

(defmethod-brew igles-gl-clear
  (fb-fill-rect 0 0 (brew-hw-width) (brew-hw-height) (logand (brew-hw-clear-rgb565) #xFFFF))
  (brew-hw-drew)
  0)

(defmethod-brew igles-gl-draw-rect
  (fb-fill-rect (logand xy #xFFFF) (ash xy -16)
                (logand wh #xFFFF) (ash wh -16)
                (logand rgb565 #xFFFF))
  (brew-hw-drew)
  0)

(defmethod-brew igles-egl-swap-buffers
  (brew-hw-present)
  1)

(define-swi-dispatch brew-svc
  :abi :aapcs32
  :at +brew-stub-base+
  :mask #xFF
  :cpu-sym cpu
  :cpu-type arm
  :num-sym num
  :doc "Dispatch BREW vtable / SWI call NUM on CPU."
  :prologue ((setq *brew-calls* (+ *brew-calls* 1)))
  :otherwise ((setf (aref (arm-r cpu) 0) #xFFFFFFFF)))

;; Each interface owns eight trampoline slots. Its hooks start at the
;; selector's high nibble and must form a dense vtable from AddRef onward.
(defmacro define-brew-tables (&rest interfaces)
  (let ((ids (mapcar #'first (hook-syscalls :aapcs32 +brew-stub-base+))))
    `(defun brew-install-tables ()
       ,@(loop for (obj slot base) in interfaces
               for n = (count-if (lambda (id) (= (logand id #xF0) base)) ids)
               do (unless (and (<= 2 n 8) (loop for i below n always (member (+ base i) ids)))
                    (error "invalid BREW method selectors for ~S" obj))
               collect `(install-iface ,obj ,slot ,base ,n))
       nil)))

(define-brew-tables (+ishell-ptr+ 0 #x10) (+idisplay-ptr+ 8 #x20) (+iheap-ptr+ 16 #x30)
                    (+isound-ptr+ 24 #x40) (+igles-ptr+ 32 #x50))
