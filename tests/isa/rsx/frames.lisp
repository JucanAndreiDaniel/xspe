;; what makes a frame, counted by the RSX with no presenter: copies (NV0039),
;; blits (NV308A, NV3089), draws, clears, and the flips that show bytes the
;; CPU wrote into a display buffer (after util.lisp)

(in-package :isa.rsx)

(defconstant +fb0+ #xC0000000)          ; display buffer 0: local offset 0, 8x4, pitch 32
(defconstant +fb1+ #xC0001000)          ; display buffer 1: local offset #x1000, 7x4 (an odd width)

(defparameter *source*
  `(f0
    (GCM_FLIP_COMMAND 0)                                            ; all one colour
    f1
    (NV4097_SET_SURFACE_COLOR_TARGET 1)
    (NV4097_CLEAR_SURFACE #xF0)
    (NV4097_SET_BEGIN_END 5)
    (NV4097_DRAW_ARRAYS ,(ash 2 24))
    (NV4097_SET_BEGIN_END 0)
    (GCM_FLIP_COMMAND 0)                                            ; the PPU wrote a pixel
    f2
    (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0000)        ; main memory to local
    (NV0039_OFFSET_IN #x8000 #x1000 8 32 8 1 #x101 0)
    (GCM_FLIP_COMMAND 1)                                            ; buffer 1's first flip
    (NV0039_OFFSET_IN #x8010 #x1000 8 32 8 1 #x101 0)
    (GCM_FLIP_COMMAND 1)                                            ; changed by the RSX's copy
    f3
    (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0001)        ; a copy elsewhere
    (NV0039_OFFSET_IN #x8000 #x9000 8 32 8 1 #x101 0)
    (GCM_FLIP_COMMAND 1)                                            ; and the PPU wrote buffer 1
    f4
    (NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN #xFEED0000)
    (NV3062_SET_COLOR_FORMAT 10 ,(logior (ash 32 16) 32) 0 0)       ; format, pitch, source, destination
    (NV308A_POINT ,(logior (ash 1 16) 2) ,(logior (ash 1 16) 2) ,(logior (ash 1 16) 2))
    (NV308A_COLOR #x11223344 #x55667788)
    (GCM_FLIP_COMMAND 0)                                            ; changed by the RSX's upload
    (NV3089_IMAGE_IN 0)
    (GCM_FLIP_COMMAND 0)                                            ; unchanged
    done
    (:jump done)))
(defparameter *commands* (rsx-assemble #x1000 *source*))
(defun at (label) (cdr (assoc label (rsx-assemble-labels #x1000 *source*))))

(defvar *rsx* (new-rsx))
(load-commands #x1000 *commands*)
(dotimes (i 8) (mem-write 8 (+ +io-base+ #x8000 i) (+ #xA0 i)) (mem-write 8 (+ +io-base+ #x8010 i) (+ #xB0 i)))
(dotimes (b 2)
  (setf (aref (rsx-display-offset *rsx*) b) (* b #x1000) (aref (rsx-display-pitch *rsx*) b) 32
        (aref (rsx-display-width *rsx*) b) (- 8 b) (aref (rsx-display-height *rsx*) b) 4))
(setf (rsx-display-count *rsx*) 2)

(defun counts (what)
  (format t "~A: flips ~D transfers ~D blits ~D draws ~D clears ~D first draw ~D first content ~D cpu frames ~D~%"
          what (rsx-flips *rsx*) (rsx-transfers *rsx*) (rsx-blits *rsx*) (rsx-draws *rsx*) (rsx-clears *rsx*)
          (rsx-first-draw *rsx*) (rsx-first-content *rsx*) (rsx-cpu-frames *rsx*)))

(set-put (at 'f1)) (run *rsx*)
(counts "a buffer of one colour")
(mem-write 32 (+ +fb0+ 4) #x00FF0000)
(set-put (at 'f2)) (run *rsx*)
(counts "the PPU's pixel, a clear and a draw")
(set-put (at 'f3)) (run *rsx*)
(counts "two copies into buffer 1")
(mem-write 32 (+ +fb1+ 24) #x0000FF00)                      ; the last pixel of the row: x 6
(set-put (at 'f4)) (run *rsx*)
(counts "a copy elsewhere, the PPU's pixel in buffer 1")
(set-put (at 'done)) (run *rsx*)
(counts "an upload into buffer 0, a scaled blit")
(format t "buffer 0 row 1: ~8,'0X ~8,'0X~%" (mem-read 32 (+ +fb0+ 32 8)) (mem-read 32 (+ +fb0+ 32 12)))
(rsx-reset *rsx*)
(counts "after a reset")
