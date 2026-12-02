;; cellGcmSys driving the RSX lowered to C: init, the IO map, a frame
;; written into the default context, the old flip command, the FIFO run by
;; gcm-service, flip status and handlers, the segment wrap; against golden output
(in-package :sys.ps3.lv2)

;; the program's addresses as +...+ constants: a short name made a constant in the HLE's package would make
;; every binding of that name there an error (obj-create's parameter is OUT)
(defconstant +ctxp+ #x00200700)
(defconstant +out+ #x00200800)
(defconstant +io+ #x30100000)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *frame-source*
    `((NV4097_SET_SURFACE_CLIP_HORIZONTAL ,(ash 64 16) ,(ash 32 16) #x128 256 0)
      (NV4097_SET_COLOR_CLEAR_VALUE #xFF204080)
      (NV4097_SET_CLEAR_RECT_HORIZONTAL ,(ash 64 16) ,(ash 32 16))
      (NV4097_CLEAR_SURFACE #xF0)
      (NV406E_SET_REFERENCE 7))))

(defmacro define-frame ()
  (let ((words (rsx-assemble 0 *frame-source*)))
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,(length words))) *frame*))
       (defparameter *frame* (make-array ,(length words) :element-type '(unsigned-byte 32)
                                                         :initial-contents ',words)))))
(define-frame)

(declaim (type ppu *cpu*))
(defvar *cpu* (make-ppu))

(defun line (label x)
  (declare (type (unsigned-byte 64) x))
  (host-write-string label)
  (host-write-string " ")
  (host-write-hex x 8)
  (host-newline))

(defun ctx () (mem-read 32 +ctxp+))
(defun ctx-current () (mem-read 32 (+ (ctx) 8)))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (hle-reset)
    (line "init" (call-hle "cellGcmSys" "_cellGcmInitBody" cpu +ctxp+ #x10000 #x100000 +io+))
    (line "begin" (mem-read 32 (ctx)))
    (line "map" (call-hle "cellGcmSys" "cellGcmMapMainMemory" cpu #x40000000 #x200000 +out+))
    (line "  at" (mem-read 32 +out+))
    (call-hle "cellGcmSys" "cellGcmAddressToOffset" cpu #x40123456 +out+)
    (line "offset" (mem-read 32 +out+))
    (call-hle "cellGcmSys" "cellGcmSetDisplayBuffer" cpu 0 0 256 64 32)
    (call-hle "cellGcmSys" "cellGcmResetFlipStatus" cpu)
    (call-hle "cellGcmSys" "cellGcmSetFlipHandler" cpu #x12340)
    ;; the game writes its frame at current, then the flip, then flushes
    (let ((at (ctx-current)))
      (dotimes (i (length *frame*)) (mem-write 32 (+ at (* 4 i)) (aref *frame* i)))
      (mem-write 32 (+ (ctx) 8) (+ at (* 4 (length *frame*)))))
    (call-hle "cellGcmSys" "_cellGcmSetFlipCommand" cpu (ctx) 0)
    (line "flip status before" (call-hle "cellGcmSys" "cellGcmGetFlipStatus" cpu))
    (mem-write 32 *gcm-control* (- (ctx-current) +io+))
    (line "service" (gcm-service))
    (line "flip status" (call-hle "cellGcmSys" "cellGcmGetFlipStatus" cpu))
    (line "flips" (rsx-flips *gcm-rsx*))
    (line "ref" (mem-read 32 (+ *gcm-control* 8)))
    (line "clear r" (f32-bits (gfx-clear-r (rsx-gfx *gcm-rsx*))))
    (line "handler" (gcm-next-handler))
    (line "  arg" *gcm-handler-arg*)
    (line "label 1" (mem-read 32 (call-hle "cellGcmSys" "cellGcmGetLabelAddress" cpu 1)))
    ;; the wrap
    (mem-write 32 (+ (ctx) 8) (- (mem-read 32 (+ (ctx) 4)) 4))
    (line "callback" (call-hle "cellGcmSys" "cellGcmCallback" cpu (ctx) 8))
    (line "next begin" (mem-read 32 (ctx)))
    (line "jump" (mem-read 32 #x30107FF8))
    (line "commands" (rsx-commands *gcm-rsx*))))

#-ctil (main)

;; the HLE's macros bind their parameters after the constants above exist: obj-create's binds OUT
(eval-when (:compile-toplevel :load-toplevel :execute)
  (macroexpand-1 '(obj-create obj-mem 0 0 nil)))
