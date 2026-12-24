;;;; hle.lisp - Symbian OS 6.1 (EKA1) executive SWI HLE (HAL, heap/chunk, LCD flush, keypad, audio, exit).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.symbian)

;;; ---- what a board gives (src/sys/ngage/symbhw.lisp) ------------------------------------------

(declaim (notinline symbian-hw-exit symbian-hw-ticks symbian-hw-wait symbian-hw-uid symbian-hw-ram-size symbian-hw-width symbian-hw-height
                    symbian-hw-fb symbian-hw-fb-format symbian-hw-flush symbian-hw-keys symbian-hw-read8 symbian-hw-audio-open symbian-hw-audio-write))

(defun symbian-hw-exit (reason)
  "the program is over with status REASON"
  (declare (ignorable reason))
  (error "SYMBIAN-HW-EXIT: the board defines none"))

(defun symbian-hw-ticks ()
  "the tick count"
  (error "SYMBIAN-HW-TICKS: the board defines none"))

(defun symbian-hw-wait (usec)
  "USEC microseconds of the guest clock pass"
  (declare (ignorable usec))
  (error "SYMBIAN-HW-WAIT: the board defines none"))

(defun symbian-hw-uid ()
  "HAL's machine UID"
  (error "SYMBIAN-HW-UID: the board defines none"))

(defun symbian-hw-ram-size ()
  "the bytes of RAM"
  (error "SYMBIAN-HW-RAM-SIZE: the board defines none"))

(defun symbian-hw-width ()
  "the screen's width"
  (error "SYMBIAN-HW-WIDTH: the board defines none"))

(defun symbian-hw-height ()
  "the screen's height"
  (error "SYMBIAN-HW-HEIGHT: the board defines none"))

(defun symbian-hw-fb ()
  "the screen's scan-out address"
  (error "SYMBIAN-HW-FB: the board defines none"))

(defun symbian-hw-fb-format ()
  "the pixel format: 2 is 32 bits a pixel, another 16"
  (error "SYMBIAN-HW-FB-FORMAT: the board defines none"))

(defun symbian-hw-flush ()
  "show the screen and end the frame"
  (error "SYMBIAN-HW-FLUSH: the board defines none"))

(defun symbian-hw-keys ()
  "the keypad"
  (error "SYMBIAN-HW-KEYS: the board defines none"))

(defun symbian-hw-read8 (a)
  "the byte at guest address A"
  (declare (ignorable a))
  (error "SYMBIAN-HW-READ8: the board defines none"))

(defun symbian-hw-audio-open (rate)
  "open the audio output at RATE Hz (0: keep the rate)"
  (declare (ignorable rate))
  (error "SYMBIAN-HW-AUDIO-OPEN: the board defines none"))

(defun symbian-hw-audio-write (samples)
  "count SAMPLES samples written"
  (declare (ignorable samples))
  (error "SYMBIAN-HW-AUDIO-WRITE: the board defines none"))

(defconstant +heap-start+ #x00400000)
(defconstant +heap-end+   #x00F00000)

(declaim (type u32 *symbian-calls* *heap-ptr* *debug-len*)
         (type (simple-array (unsigned-byte 8) (512)) *debug-buf*))
(defparameter *symbian-calls* 0)
(defparameter *heap-ptr* +heap-start+)
(defparameter *debug-len* 0)
(defparameter *debug-buf* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))

(defun symbian-reset ()
  (setq *symbian-calls* 0 *heap-ptr* +heap-start+ *debug-len* 0)
  (dotimes (i 512) (setf (aref *debug-buf* i) 0))
  nil)

(defun symbian-alloc (sz)
  (declare (type u32 sz))
  (let ((n (logand (+ (if (> sz 0) sz 4) 15) #xFFFFFFF0))
        (p *heap-ptr*))
    (declare (type u32 n p))
    (if (> (+ p n) +heap-end+)
        0
        (progn (setq *heap-ptr* (+ p n)) p))))

(defun symbian-screen-clear (col)
  (declare (type u32 col))
  (let ((fmt (symbian-hw-fb-format))
        (base (symbian-hw-fb))
        (total (* (symbian-hw-width) (symbian-hw-height))))
    (declare (type u8 fmt) (type u32 base total))
    (if (= fmt 2)
        (dotimes (i total) (mem-write 32 (wrap 32 (+ base (* i 4))) col :le))
        (dotimes (i total) (mem-write 16 (wrap 32 (+ base (* i 2))) (logand col #xFFFF) :le))))
  nil)

(defun symbian-put-pixel (x y col)
  (declare (type u32 x y col))
  (when (and (< x (symbian-hw-width)) (< y (symbian-hw-height)))
    (let ((fmt (symbian-hw-fb-format))
          (idx (+ x (* y (symbian-hw-width))))
          (base (symbian-hw-fb)))
      (declare (type u8 fmt) (type u32 idx base))
      (if (= fmt 2)
          (mem-write 32 (wrap 32 (+ base (* idx 4))) col :le)
          (mem-write 16 (wrap 32 (+ base (* idx 2))) (logand col #xFFFF) :le))))
  nil)

(define-arm-swi-hooks defsymbian cpu +thunk-base+ "SYMBIAN/SWI-")

;; DEFEXEC takes a call's prototype from its declaration (svc.lisp)
(defmacro defexec (name &body body)
  "Implement the declared executive call NAME"
  (let* ((decl (or (svc-decl-by-name name) (error "DEFEXEC: ~S is not declared (svc.lisp)" name)))
         (props (fourth decl)))
    `(defsymbian ,(first decl) ,(third decl)
       ,@(loop for k in '(:ret :args :outcomes)
               when (member k props) append (list k (getf props k)))
       ,@body)))

(defexec user-exit
  (symbian-hw-exit reason)
  nil)

(defexec tick-count
  (symbian-hw-ticks))

(defexec user-after
  (symbian-hw-wait usec)
  0)

(defexec hal-get
  (case attr
    (0 (symbian-hw-uid))
    (1 (symbian-hw-width))
    (2 (symbian-hw-height))
    (3 (symbian-hw-fb))
    (4 4096)
    (5 (symbian-hw-ram-size))
    (t 0)))

(defexec chunk-create
  (symbian-alloc size))

(defexec screen-flush
  (symbian-hw-flush)
  0)

(defexec keypad-read
  (symbian-hw-keys))

(defexec debug-print
  (let ((p cstr) (n 0))
    (declare (type u32 p n))
    (loop
      (let ((b (symbian-hw-read8 p)))
        (declare (type u8 b))
        (when (or (= b 0) (>= n 128)) (return))
        (when (< *debug-len* 512)
          (setf (aref *debug-buf* *debug-len*) b
                *debug-len* (+ *debug-len* 1)))
        (setq p (wrap 32 (+ p 1)) n (+ n 1)))))
  0)

(defexec audio-open
  (symbian-hw-audio-open rate)
  0)

(defexec audio-write
  (symbian-hw-audio-write samples)
  samples)

(defexec screen-set-pixel
  (symbian-put-pixel x y colour)
  0)

(defexec screen-clear
  (symbian-screen-clear colour)
  0)

(define-swi-dispatch symbian-swi
  :abi :aapcs32
  :at +thunk-base+
  :mask #xFF
  :cpu-sym cpu
  :cpu-type arm
  :num-sym imm
  :doc "Handle Symbian OS 6.1 executive SWI IMM on ARMv4T CPU."
  :prologue ((setq *symbian-calls* (+ *symbian-calls* 1)))
  :otherwise ((setf (aref (arm-r cpu) 0) 0)))
