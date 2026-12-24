;;;; rsxquad.lisp - end-to-end RSX host draw test (#3422 step 5): grv VP/FP + rsx-plan-order + isa.rsx vs swraster.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Compiles vertex and fragment shaders from grv graphs via grvrsx-vp-compile / grvrsx-fp-compile,
;;;; emits RSX FIFO commands via src/isa/rsx/hostdraw.lisp (whose method order and cache invalidations
;;;; are derived at compile time from src/isa/rsx/effects.lisp by RSX-PLAN-ORDER), runs the FIFO through
;;;; isa.rsx (RSX-RUN -> VP-RUN / FP-RUN -> swraster), and compares all 64x64 pixels bit-for-bit against
;;;; direct swraster evaluation across three scenes:
;;;;   1. Textured quad (8x8 linear A8R8G8B8 texture, nearest filter)
;;;;   2. Scissored + alpha-blended modulated textured quad (tex * tint, SRC_ALPHA / ONE_MINUS_SRC_ALPHA)
;;;;   3. Depth-tested overlapping quads + texture reload (INVALIDATE_L2) + ROP-flushed NV0039 copy

(defpackage :present-rsx-quad
  (:use :cl :core :isa.rsx :isel :present))

(in-package :present-rsx-quad)

(defconstant +w+ 64)
(defconstant +h+ 64)
(defconstant +io+ #x10000000)
(defconstant +control+ #x0FFFF000)
(defconstant +labels+ #x0FF00000)
(defconstant +vram+ #xC0000000)
(defconstant +surf-off+ #x00000)
(defconstant +depth-off+ #x10000)
(defconstant +fp-off-0+ #x20000)
(defconstant +fp-off-1+ #x21000)
(defconstant +tex-off+ #x30000)
(defconstant +vbuf-io+ #x10000)
(defconstant +copy-io+ #x20000)
(defconstant +fifo-io+ #x01000)

(defvar *checks* 0)
(defun rq-assert (cond msg)
  (unless cond (error "present_rsxquad FAIL: ~A" msg))
  (setq *checks* (+ *checks* 1)))

;;; ---- 1. Verify all compile-time-derived hostdraw plans pass RSX-VERIFY-ORDER ----------------------

(defun verify-hostdraw-plans ()
  (dolist (name '(:init :clear :draw :copy))
    (let ((plan (cdr (assoc name *rsx-hd-plans*))))
      (rq-assert (not (null plan)) (format nil "plan ~S recorded" name))))
  ;; Verify the combined :init -> :clear -> :draw -> :copy sequence with :check-known t
  (let* ((combined (append (cdr (assoc :init *rsx-hd-plans*))
                           (cdr (assoc :clear *rsx-hd-plans*))
                           (cdr (assoc :draw *rsx-hd-plans*))
                           (cdr (assoc :copy *rsx-hd-plans*))))
         (ver (rsx-verify-order combined :check-known t)))
    (rq-assert (eq (car ver) :ok)
               (format nil "combined init->clear->draw->copy passes rsx-verify-order: ~S" (second ver))))
  ;; Verify :clear synthesized NV4097_WAIT_FOR_IDLE BEFORE NV4097_CLEAR_SURFACE
  (let* ((clear-plan (cdr (assoc :clear *rsx-hd-plans*)))
         (pos-wfi (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV4097_WAIT_FOR_IDLE")) clear-plan))
         (pos-clr (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV4097_CLEAR_SURFACE")) clear-plan)))
    (rq-assert (and pos-wfi pos-clr (< pos-wfi pos-clr)) "clear plan places WAIT_FOR_IDLE before CLEAR_SURFACE"))
  ;; Verify :draw synthesized WAIT_FOR_IDLE BEFORE INVALIDATE_L2, and both + INVALIDATE_VERTEX_CACHE_FILE BEFORE SET_BEGIN_END
  (let* ((draw-plan (cdr (assoc :draw *rsx-hd-plans*)))
         (pos-wfi (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV4097_WAIT_FOR_IDLE")) draw-plan))
         (pos-l2 (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV4097_INVALIDATE_L2")) draw-plan))
         (pos-vc (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV4097_INVALIDATE_VERTEX_CACHE_FILE")) draw-plan))
         (pos-be (position-if (lambda (it)
                                (and (string= (symbol-name (core::cmd-item-head it)) "NV4097_SET_BEGIN_END")
                                     (/= (first (core::cmd-item-args it)) 0)))
                              draw-plan)))
    (rq-assert (and pos-wfi pos-l2 (< pos-wfi pos-l2)) "draw plan places WAIT_FOR_IDLE before INVALIDATE_L2")
    (rq-assert (and pos-l2 pos-be (< pos-l2 pos-be)) "draw plan places INVALIDATE_L2 before SET_BEGIN_END")
    (rq-assert (and pos-vc pos-be (< pos-vc pos-be)) "draw plan places INVALIDATE_VERTEX_CACHE_FILE before SET_BEGIN_END"))
  ;; Verify :copy synthesized an actual ROP-flushing barrier before NV0039_BUFFER_NOTIFY
  (let* ((copy-plan (cdr (assoc :copy *rsx-hd-plans*)))
         (pos-not (position-if (lambda (it) (string= (symbol-name (core::cmd-item-head it)) "NV0039_BUFFER_NOTIFY")) copy-plan))
         (pos-flush (position-if (lambda (it)
                                   (let ((nm (symbol-name (core::cmd-item-head it))))
                                     (or (string= nm "NV4097_WAIT_FOR_IDLE")
                                         (string= nm "NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE"))))
                                 copy-plan)))
    (rq-assert (and pos-flush pos-not (< pos-flush pos-not)) "copy plan places ROP flush before NV0039_BUFFER_NOTIFY")))

(defun verify-emitter-edge-cases ()
  "Verify >32-word VP constants, >256-vertex DRAW_ARRAYS chunking, and tex-en 1->0 disabling."
  (let ((fifo (make-array 4096 :element-type 'u32 :initial-element 0)))
    ;; 1. >32-word VP constants advance NV4097_SET_TRANSFORM_CONSTANT_LOAD to slot 8 for chunk 2
    (rsx-hd-reset-hw)
    (setq *rsx-hd-vp-nconsts* 40)
    (dotimes (i 40) (setf (aref *rsx-hd-vp-consts* i) (+ #x1000 i)))
    (let* ((n (rsx-hd-emit-draw fifo 0))
           (load-hdr (isa.rsx::rsx-header (isa.rsx::rsx-item-address 'NV4097_SET_TRANSFORM_CONSTANT_LOAD) 1 nil))
           (load-slots nil))
      (dotimes (i (- n 1))
        (when (= (aref fifo i) load-hdr)
          (push (aref fifo (+ i 1)) load-slots)))
      (rq-assert (equal (nreverse load-slots) '(0 8))
                 (format nil ">32-word VP constants emit LOAD 0 and LOAD 8 (got ~S)" load-slots)))
    ;; 2. >256-vertex DRAW_ARRAYS emits two chunks: 256 vertices at 0, then 44 vertices at 256
    (rsx-hd-reset-hw)
    (setq *rsx-hd-first* 0 *rsx-hd-count* 300)
    (let* ((n (rsx-hd-emit-draw fifo 0))
           (da-hdr (isa.rsx::rsx-header (isa.rsx::rsx-item-address 'NV4097_DRAW_ARRAYS) 1 nil))
           (da-words nil))
      (dotimes (i (- n 1))
        (when (= (aref fifo i) da-hdr)
          (push (aref fifo (+ i 1)) da-words)))
      (rq-assert (equal (nreverse da-words)
                        (list (rsx-word NV4097_DRAW_ARRAYS :first 0 :count 255)
                              (rsx-word NV4097_DRAW_ARRAYS :first 256 :count 43)))
                 (format nil "300-vertex draw emits 256+44 DRAW_ARRAYS chunks (got ~S)" da-words)))
    ;; 3. *rsx-hd-tex-en* = 0 emits NV4097_SET_TEXTURE_CONTROL0 = 0 to disable prior texture unit
    (rsx-hd-reset-hw)
    (setq *rsx-hd-tex-en* 0 *rsx-hd-count* 3)
    (let* ((n (rsx-hd-emit-draw fifo 0))
           (tc0-hdr (isa.rsx::rsx-header (isa.rsx::rsx-item-address '(NV4097_SET_TEXTURE_CONTROL0 0)) 1 nil))
           (tc0-val nil))
      (dotimes (i (- n 1))
        (when (= (aref fifo i) tc0-hdr)
          (setq tc0-val (aref fifo (+ i 1)))))
      (rq-assert (eql tc0-val 0)
                 (format nil "tex-en=0 emits SET_TEXTURE_CONTROL0 = 0 (got ~S)" tc0-val)))
    ;; 4. Upload texture (*rsx-hd-tex-dirty* = 1), draw untextured, then draw textured:
    ;;    INVALIDATE_L2 must NOT be lost on the untextured draw and MUST fire on the textured draw.
    (let ((l2-hdr (isa.rsx::rsx-header (isa.rsx::rsx-item-address 'NV4097_INVALIDATE_L2) 1 nil)))
      (rsx-hd-reset-hw)
      (setq *rsx-hd-tex-dirty* 1 *rsx-hd-tex-en* 0 *rsx-hd-count* 3)
      (let* ((n1 (rsx-hd-emit-draw fifo 0))
             (has-l2-1 (loop for i below n1 thereis (= (aref fifo i) l2-hdr))))
        (rq-assert (not has-l2-1) "untextured draw emits no INVALIDATE_L2")
        (rq-assert (= *rsx-hd-tex-dirty* 1) "untextured draw preserves *rsx-hd-tex-dirty* = 1"))
      (setq *rsx-hd-tex-en* 1)
      (let* ((n2 (rsx-hd-emit-draw fifo 0))
             (has-l2-2 (loop for i below n2 thereis (= (aref fifo i) l2-hdr))))
        (rq-assert has-l2-2 "subsequent textured draw emits preserved INVALIDATE_L2")
        (rq-assert (= *rsx-hd-tex-dirty* 0) "textured draw clears *rsx-hd-tex-dirty* after INVALIDATE_L2"))
      (let* ((n3 (rsx-hd-emit-draw fifo 0))
             (has-l2-3 (loop for i below n3 thereis (= (aref fifo i) l2-hdr))))
        (rq-assert (not has-l2-3) "follow-up textured draw with clean texture emits no INVALIDATE_L2")))))

(defun decode-and-verify-fifo (label fifo nwords)
  "Decode emitted u32 FIFO words [0..NWORDS-1] and check them with (rsx-verify-order ... :check-known t)."
  (let* ((words (loop for i below nwords collect (aref fifo i)))
         (decoded (rsx-disassemble-fifo 0 words))
         (ver (rsx-verify-order decoded :check-known t)))
    (rq-assert (eq (car ver) :ok)
               (format nil "~A decoded FIFO (~D words, ~D items) passes rsx-verify-order: ~S"
                       label nwords (length decoded) (second ver)))
    decoded))

(defun count-decoded-method (decoded method-name)
  (count-if (lambda (it)
              (let ((h (core::cmd-item-head it)))
                (and h (not (keywordp h)) (string= (symbol-name h) method-name))))
            decoded))

(defun verify-decoded-cross-emitter-order ()
  "Decode actual emitted u32 words across multi-frame and aliasing sequences and pass to RSX-VERIFY-ORDER."
  (let ((fifo (make-array 4096 :element-type 'u32 :initial-element 0)))
    ;; 1. Two full frames: init -> clear -> draw -> copy -> clear -> draw -> copy
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-tex-en* 1 *rsx-hd-tex-off* #x30000
            *rsx-hd-tex-dirty* 1 *rsx-hd-va-dirty* 1 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (let ((p1-after-clear pos))
        (setq pos (rsx-hd-emit-draw fifo pos))
        (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 0 #x20000 256 256 256 64))
        ;; Frame 2 reuses same surface 0 and uploaded VP: clear MUST emit planner-derived WAIT_FOR_IDLE
        (setq *rsx-hd-vp-nwords* 0)
        (let ((p2-before-clear pos))
          (setq pos (rsx-hd-emit-clear fifo pos))
          (rq-assert (= (- pos p2-before-clear) (+ (- p1-after-clear 98) 2))
                     "frame 2 clear after copy emits exactly +2 words (WAIT_FOR_IDLE)")
          (setq pos (rsx-hd-emit-draw fifo pos))
          (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 0 #x20000 256 256 256 64))
          (let ((dec (decode-and-verify-fifo "two full frames" fifo pos)))
            ;; 2 copy flushes + 1 frame-2 clear DMA WAR wait = 3 WAIT_FOR_IDLE total
            (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 3)
                       "two full frames emit exactly 3 WAIT_FOR_IDLE (copy1, clear2, copy2)")))))

    ;; 2. Copy out of X then direct draw into X (no intervening clear): DMA WAR wait in draw
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 0 #x20000 256 256 256 64))
      (setq *rsx-hd-vp-nwords* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "copy->draw same surface" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 2)
                   "copy->draw emits WAIT_FOR_IDLE for copy and for post-copy draw")))

    ;; 3. Render-to-texture: draw into X (#x00000), then draw into Y (#x40000) sampling X with tex-dirty = 0
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-surf-off* #x00000 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq *rsx-hd-vp-nwords* 0 *rsx-hd-surf-off* #x40000 *rsx-hd-tex-en* 1
            *rsx-hd-tex-off* #x00000 *rsx-hd-tex-dirty* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "RTT draw->sample (tex-dirty=0)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 1)
                   "RTT draw->sample emits WAIT_FOR_IDLE")
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_L2") 1)
                   "RTT draw->sample emits INVALIDATE_L2 even when tex-dirty=0")))

    ;; 4. RTT across an intervening copy (copy flushes ROPs, but L2 remains stale until invalidated)
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-surf-off* #x00000 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 #x50000 #x20000 256 256 256 64))
      (setq *rsx-hd-vp-nwords* 0 *rsx-hd-surf-off* #x40000 *rsx-hd-tex-en* 1
            *rsx-hd-tex-off* #x00000 *rsx-hd-tex-dirty* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "RTT draw->copy->sample" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_L2") 1)
                   "RTT draw->copy->sample still invalidates L2")))

    ;; 5. Depth in X (#x10000), then X used as colour in draw AND in clear
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-surf-off* #x00000 *rsx-hd-depth-off* #x10000
            *rsx-hd-depth-en* 1 *rsx-hd-depth-write* 1 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (setq pos (rsx-hd-emit-draw fifo pos))
      ;; Reuse #x10000 as colour (depth moved to #x50000) -> draw must flush ROP-depth
      (setq *rsx-hd-vp-nwords* 0 *rsx-hd-surf-off* #x10000 *rsx-hd-depth-off* #x50000
            *rsx-hd-depth-en* 0 *rsx-hd-depth-write* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      ;; Clear depth at #x50000, then clear #x50000 as colour -> clear must flush ROP-depth
      (setq *rsx-hd-surf-off* #x00000 *rsx-hd-depth-off* #x50000 *rsx-hd-clear-mask* #x03)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (setq *rsx-hd-surf-off* #x50000 *rsx-hd-depth-off* #x60000 *rsx-hd-clear-mask* #xF0)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (let ((dec (decode-and-verify-fifo "depth->colour (draw and clear)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 2)
                   "depth->colour draw and depth->colour clear each emit WAIT_FOR_IDLE")))

    ;; 6. Unflushed target A + external texture B (INVALIDATE_L2 without WAIT_FOR_IDLE) -> later sample A
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-surf-off* #x00000 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-draw fifo pos))
      ;; Draw into C (#x40000) sampling external B (#x30000, tex-dirty=1): emits INVALIDATE_L2, no WAIT_FOR_IDLE
      (setq *rsx-hd-vp-nwords* 0 *rsx-hd-surf-off* #x40000 *rsx-hd-tex-en* 1
            *rsx-hd-tex-off* #x30000 *rsx-hd-tex-dirty* 1)
      (setq pos (rsx-hd-emit-draw fifo pos))
      ;; Draw into C (#x40000) sampling A (#x00000, tex-dirty=0): MUST still flush ROP and re-invalidate L2
      (setq *rsx-hd-tex-off* #x00000 *rsx-hd-tex-dirty* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "unflushed A + ext B -> sample A" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 1)
                   "unflushed A + ext B -> sample A emits 1 WAIT_FOR_IDLE")
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_L2") 2)
                   "unflushed A + ext B -> sample A emits 2 INVALIDATE_L2 (for B, then after flushing A)")))

    ;; 7. (#4643) Attribute 0 at #x200000, copy into #x200000 in local VRAM, then draw:
    ;;    MUST emit INVALIDATE_VERTEX_CACHE_FILE and pass rsx-verify-order.
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (rsx-hd-set-va 0 #x200000 2 4 16)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0001 #xFEED0000 #x10000 #x200000 96 96 96 1))
      (setq *rsx-hd-vp-nwords* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "copy into vertex buffer -> draw (#4643)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_VERTEX_CACHE_FILE") 1)
                   "copy into local vertex buffer emits INVALIDATE_VERTEX_CACHE_FILE before draw")))

    ;; 8. (#4643) Copy out of X, call rsx-hd-reset, then clear X:
    ;;    rsx-hd-reset preserves cross-emitter hazard trackers so clear X still emits WAIT_FOR_IDLE.
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-surf-off* #x00000 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 #x00000 #x20000 256 256 256 64))
      (rsx-hd-reset)
      (setq *rsx-hd-surf-off* #x00000)
      (setq pos (rsx-hd-emit-clear fifo pos))
      (let ((dec (decode-and-verify-fifo "copy out of X -> rsx-hd-reset -> clear X (#4643)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 2)
                   "copy -> rsx-hd-reset -> clear still emits WAIT_FOR_IDLE for both copy and clear")))

    ;; 9. (#4643) Texture sampled in main memory (location 2), copied over in main memory, sampled again:
    ;;    emits WAIT_FOR_IDLE + INVALIDATE_L2 and passes rsx-verify-order.
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-tex-en* 1 *rsx-hd-tex-loc* 2
            *rsx-hd-tex-off* #x20000 *rsx-hd-tex-dirty* 0 *rsx-hd-count* 6)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 #x00000 #x20000 32 32 32 8))
      (setq *rsx-hd-vp-nwords* 0)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "main-memory texture copy -> sample (#4643)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_WAIT_FOR_IDLE") 2)
                   "main-memory texture copy -> sample emits WAIT_FOR_IDLE for copy and draw")
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_L2") 1)
                   "main-memory texture copy -> sample emits INVALIDATE_L2 before second draw")))

    ;; 10. (#4643) Vertices at main X, draw, rsx-hd-reset, copy into main X, array at main X, draw:
    ;;     every copy marks *rsx-hd-va-dirty* so the second draw emits INVALIDATE_VERTEX_CACHE_FILE
    ;;     even when no main-memory vertex array was enabled at the moment of the copy.
    (rsx-hd-reset-hw)
    (let ((pos (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
      (setq *rsx-hd-vp-nwords* 4 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (rsx-hd-set-va 0 (logior #x80000000 #x20000) 2 4 16)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (rsx-hd-reset)
      (setq pos (rsx-hd-emit-copy fifo pos #xFEED0000 #xFEED0001 #x00000 #x20000 96 96 96 1))
      (setq *rsx-hd-vp-nwords* 0 *rsx-hd-tex-en* 0 *rsx-hd-count* 6)
      (rsx-hd-set-va 0 (logior #x80000000 #x20000) 2 4 16)
      (setq pos (rsx-hd-emit-draw fifo pos))
      (let ((dec (decode-and-verify-fifo "main-memory VA -> rsx-hd-reset -> copy -> VA -> draw (#4643)" fifo pos)))
        (rq-assert (= (count-decoded-method dec "NV4097_INVALIDATE_VERTEX_CACHE_FILE") 1)
                   "main-memory copy before VA reassignment emits INVALIDATE_VERTEX_CACHE_FILE before draw")))))

(defun verify-emitter-limits ()
  "Verify buffer capacity, VP word/const caps, surface dimension caps, and VA index checks refuse cleanly."
  (let ((fifo (make-array 4096 :element-type 'u32 :initial-element 0)))
    ;; 1. Two full 2048-word VP draws in one 4096-word buffer: first succeeds, second refuses without writing
    (rsx-hd-reset-hw)
    (setq *rsx-hd-vp-nwords* 2048 *rsx-hd-vp-nconsts* 256 *rsx-hd-count* 3)
    (let* ((p1 (rsx-hd-emit-draw fifo 0))
           (sentinel #xDEADBEEF))
      (rq-assert (and (> p1 2048) (< p1 4096) (= *rsx-hd-error* +rsx-hd-err-none+))
                 (format nil "full 2048-word VP + 256-const draw fits (~D words)" p1))
      (setf (aref fifo p1) sentinel)
      (let ((p2 (rsx-hd-emit-draw fifo p1)))
        (rq-assert (and (= p2 p1) (= *rsx-hd-error* +rsx-hd-err-buf-overflow+) (= (aref fifo p1) sentinel))
                   "second full VP draw refuses buf-overflow without writing past p1")))
    ;; 2. Tail buffer overflow on init, clear, copy
    (rsx-hd-reset-hw)
    (rq-assert (and (= (rsx-hd-emit-init fifo 4050 #xFEED0000 #xFEED0001) 4050)
                    (= *rsx-hd-error* +rsx-hd-err-buf-overflow+))
               "emit-init refuses when < 98 words remain")
    (rsx-hd-reset-hw)
    (rq-assert (and (= (rsx-hd-emit-clear fifo 4080) 4080)
                    (= *rsx-hd-error* +rsx-hd-err-buf-overflow+))
               "emit-clear refuses when < 38 words remain")
    (rsx-hd-reset-hw)
    (rq-assert (and (= (rsx-hd-emit-copy fifo 4090 #xFEED0000 #xFEED0001 0 0 256 256 256 64) 4090)
                    (= *rsx-hd-error* +rsx-hd-err-buf-overflow+))
               "emit-copy refuses when < 18 words remain")
    ;; 3. VP nwords > 2048, VP nconsts > 256, huge vertex count
    (rsx-hd-reset-hw)
    (setq *rsx-hd-vp-nwords* 2049)
    (rq-assert (and (= (rsx-hd-emit-draw fifo 0) 0) (= *rsx-hd-error* +rsx-hd-err-vp-words+))
               "vp-nwords=2049 refuses +rsx-hd-err-vp-words+")
    (rsx-hd-reset-hw)
    (setq *rsx-hd-vp-nconsts* 257)
    (rq-assert (and (= (rsx-hd-emit-draw fifo 0) 0) (= *rsx-hd-error* +rsx-hd-err-vp-consts+))
               "vp-nconsts=257 refuses +rsx-hd-err-vp-consts+")
    (rsx-hd-reset-hw)
    (setq *rsx-hd-count* #xFFFFFF80)
    (rq-assert (and (= (rsx-hd-emit-draw fifo 0) 0) (= *rsx-hd-error* +rsx-hd-err-buf-overflow+))
               "wrapping u32 vertex count refuses +rsx-hd-err-buf-overflow+")
    ;; 4. Surface height 4096 (wraps 12-bit SET_SHADER_WINDOW height to 0), width 4096, and 0
    (dolist (dims '((64 4096) (4096 64) (64 0) (0 64)))
      (rsx-hd-reset-hw)
      (setq *rsx-hd-surf-w* (first dims) *rsx-hd-surf-h* (second dims))
      (rq-assert (and (= (rsx-hd-emit-clear fifo 0) 0) (= *rsx-hd-error* +rsx-hd-err-surf-dim+))
                 (format nil "emit-clear refuses surface ~Dx~D" (first dims) (second dims)))
      (setq *rsx-hd-error* +rsx-hd-err-none+)
      (rq-assert (and (= (rsx-hd-emit-draw fifo 0) 0) (= *rsx-hd-error* +rsx-hd-err-surf-dim+))
                 (format nil "emit-draw refuses surface ~Dx~D" (first dims) (second dims))))
    ;; 5. Boundary 4095x4095 succeeds cleanly on both clear and draw
    (rsx-hd-reset-hw)
    (setq *rsx-hd-surf-w* 4095 *rsx-hd-surf-h* 4095 *rsx-hd-count* 3)
    (let ((pc (rsx-hd-emit-clear fifo 0)))
      (rq-assert (and (> pc 0) (= *rsx-hd-error* +rsx-hd-err-none+)) "4095x4095 clear succeeds")
      (let ((pd (rsx-hd-emit-draw fifo pc)))
        (rq-assert (and (> pd pc) (= *rsx-hd-error* +rsx-hd-err-none+)) "4095x4095 draw succeeds")))
    ;; 6. VA index >= 16 refuses cleanly
    (rsx-hd-reset-hw)
    (rsx-hd-set-va 16 0 2 4 16)
    (rq-assert (= *rsx-hd-error* +rsx-hd-err-va-index+) "rsx-hd-set-va idx=16 refuses +rsx-hd-err-va-index+")
    ;; 7. Exact word-count predictor matches actual emitted delta across configurations
    (dolist (cfg '((0 0 0 0 0 0) (1 4 40 300 1 1) (1 64 32 6 0 1) (0 2048 256 256 0 0)))
      (destructuring-bind (ten vpw vpc cnt td vd) cfg
        (rsx-hd-reset-hw)
        (setq *rsx-hd-tex-en* ten *rsx-hd-vp-nwords* vpw *rsx-hd-vp-nconsts* vpc
              *rsx-hd-count* cnt *rsx-hd-tex-dirty* td *rsx-hd-va-dirty* vd)
        (let* ((est (isa.rsx::rsx-hd-draw-word-count
                     (isa.rsx::rsx-hd-draw-needs-wait-p)
                     (isa.rsx::rsx-hd-draw-needs-l2-p)
                     vd))
               (got (rsx-hd-emit-draw fifo 0)))
          (rq-assert (= got est)
                     (format nil "draw word count matches estimate (~D vs ~D) for cfg ~S" got est cfg)))))))

;;; ---- 2. Build grv VP + FP shaders and compile via grvrsx ------------------------------------------

(defun compile-vp-pos-uv ()
  "grv vertex program: o[0] = input[0..3] (clip pos), o[7] (TEX0) = input[32..35] (attr 8 UV)."
  (grv-reset)
  (let ((s (grv "state0" :imm 0)))
    (dotimes (k 4) (setq s (grv "output" s (grv "input" :imm k) :imm k)))
    (dotimes (k 4) (setq s (grv "output" s (grv "input" :imm (+ 32 k)) :imm (+ (* 4 7) k))))
    (grv-root s))
  ;; output mask bit 0 (HPOS) | bit 7 (TEX0) = #x81
  (let ((n (isel::grvrsx-vp-compile 0 #x81)))
    (rq-assert (and (> n 0) (= isel::*grx-nlits* 0)) "VP pos+uv compiles cleanly with zero extra literals")
    (values (loop for i below (* 4 n) collect (aref isel::*grx-code* i)) n)))

(defun compile-fp-tex0 (mod-r mod-g mod-b mod-a)
  "grv fragment program: sample unit 0 at TEX0 (input 16..19), optionally multiply by (MOD-R..A)."
  (grv-reset)
  (let ((s (grv "state0" :imm 0)))
    (dotimes (k 4) (grv-stage k (grv "input" :imm (+ 16 k))))
    (let* ((smp (grv-sample 0 (gfx-code shade-dim dim-2d) (gfx-code shade-lod implicit) 0 4))
           (mods (list mod-r mod-g mod-b mod-a)))
      (dotimes (k 4)
        (let* ((tx (grv-out smp k +grv-u32+))
               (m (nth k mods))
               (val (if (= m 1.0) tx (grv "fmul" tx (grv "const" :imm (f32-bits m))))))
          (setq s (grv "output" s val :imm k)))))
    (grv-root s))
  (let ((n (isel::grvrsx-fp-compile 1)))
    (rq-assert (> n 0) "FP tex0 compiles cleanly")
    (values (loop for i below (* 4 n) collect (isel::grvrsx-fp-memory-word i))
            n
            (rsx-word NV4097_SET_SHADER_CONTROL :registers (max 2 isel::*grx-registers*) :bit-10 1 :whole 1))))

;;; ---- 3. Memory & RSX fixture helpers --------------------------------------------------------------

(defun setup-rsx ()
  (setf (present:pr-open present:*present*) 1)
  (let ((r (make-rsx)))
    (rsx-reset r)
    (setf (rsx-io-base r) +io+ (rsx-io-size r) #x100000 (rsx-local-base r) +vram+
          (rsx-control r) +control+ (rsx-label-base r) +labels+)
    (rsx-map-io r +io+ 0 #x100000)
    (mem-write 32 +control+ +fifo-io+)
    (mem-write 32 (+ +control+ 4) +fifo-io+)
    r))

(defun write-words-vram (off words)
  (loop for w in words for i from 0 do (mem-write 32 (+ +vram+ off (* 4 i)) w)))

(defun write-texture-8x8 (variant)
  "Write an 8x8 linear A8R8G8B8 texture into VRAM at +TEX-OFF+ (big-endian bytes: A R G B)."
  (dotimes (ty 8)
    (dotimes (tx 8)
      (let* ((r (if (= variant 0) (* tx 32) (* (- 7 tx) 32)))
             (g (if (= variant 0) (* ty 32) (* (- 7 ty) 32)))
             (b (if (= (logand (+ tx ty) 1) 0) #xE0 #x40))
             (a (if (= variant 0) #xFF #x80))
             (argb (logior (ash a 24) (ash r 16) (ash g 8) b)))
        (mem-write 32 (+ +vram+ +tex-off+ (* (+ (* ty 8) tx) 4)) argb)))))

(defun write-quad-verts (io-off x0 y0 x1 y1 z)
  "Write 6 vertices (2 triangles, 32 bytes/vert: float4 pos + float4 uv) into IO memory at IO-OFF."
  (let ((coords (list (list x0 y0 0.0 0.0) (list x1 y0 1.0 0.0) (list x1 y1 1.0 1.0)
                      (list x0 y0 0.0 0.0) (list x1 y1 1.0 1.0) (list x0 y1 0.0 1.0))))
    (loop for (x y u v) in coords for vi from 0 do
      (let ((base (+ +io+ io-off (* vi 32))))
        (mem-write 32 (+ base 0)  (f32-bits x))
        (mem-write 32 (+ base 4)  (f32-bits y))
        (mem-write 32 (+ base 8)  (f32-bits z))
        (mem-write 32 (+ base 12) (f32-bits 1.0))
        (mem-write 32 (+ base 16) (f32-bits u))
        (mem-write 32 (+ base 20) (f32-bits v))
        (mem-write 32 (+ base 24) (f32-bits 0.0))
        (mem-write 32 (+ base 28) (f32-bits 1.0))))))

(defun submit-fifo (r buf nwords)
  "Write NWORDS of FIFO commands at current PUT and run RSX-RUN to completion."
  (let ((put (mem-read 32 +control+)))
    (dotimes (i nwords)
      (mem-write 32 (+ +io+ put (* 4 i)) (aref buf i)))
    (mem-write 32 +control+ (+ put (* 4 nwords)))
    (rsx-run r 10000)
    (rq-assert (= (rsx-status r) +rsx-idle+) (format nil "RSX-RUN finished idle (status=~D)" (rsx-status r)))))

(defun snap-fb ()
  (let ((pix (make-array (* +w+ +h+) :element-type 'u32 :initial-element 0)))
    (dotimes (y +h+)
      (dotimes (x +w+)
        (setf (aref pix (+ (* y +w+) x)) (present-sw-surface-pixel (+ +vram+ +surf-off+) x y))))
    pix))

;;; ---- 4. Direct analytical/swraster pixel reference (independent of isa.rsx & hostdraw) ------------

(defun unorm8 (f)
  (let ((c (min 1.0 (max 0.0 f))))
    (round (* c 255.0))))

(defun pack-abgr (r g b a)
  (logior (ash a 24) (ash b 16) (ash g 8) r))

(defun sample-ref-texel (variant px py x0 y0 x1 y1)
  "Reference nearest-neighbour texel from 8x8 linear texture for pixel centre (px+0.5, py+0.5)."
  (let* ((ndc-x (- (/ (+ (float px 1.0) 0.5) 32.0) 1.0))
         (ndc-y (- (/ (+ (float py 1.0) 0.5) 32.0) 1.0))
         (u (min 1.0 (max 0.0 (/ (- ndc-x x0) (- x1 x0)))))
         (v (min 1.0 (max 0.0 (/ (- ndc-y y0) (- y1 y0)))))
         (tx (min 7 (max 0 (floor (* u 8.0)))))
         (ty (min 7 (max 0 (floor (* v 8.0)))))
         (r (if (= variant 0) (* tx 32) (* (- 7 tx) 32)))
         (g (if (= variant 0) (* ty 32) (* (- 7 ty) 32)))
         (b (if (= (logand (+ tx ty) 1) 0) #xE0 #x40))
         (a (if (= variant 0) #xFF #x80)))
    (values (/ (float r 1.0) 255.0) (/ (float g 1.0) 255.0)
            (/ (float b 1.0) 255.0) (/ (float a 1.0) 255.0))))

(defun ref-inside-quad-p (px py x0 y0 x1 y1)
  (let ((cx (+ (float px 1.0) 0.5))
        (cy (+ (float py 1.0) 0.5))
        (lx (* (+ x0 1.0) 32.0)) (rx (* (+ x1 1.0) 32.0))
        (ty (* (+ y0 1.0) 32.0)) (by (* (+ y1 1.0) 32.0)))
    (and (>= cx lx) (< cx rx) (>= cy ty) (< cy by))))

(defun compare-fb (label actual expected)
  (let ((diff 0))
    (dotimes (i (* +w+ +h+))
      (unless (= (aref actual i) (aref expected i))
        (incf diff)))
    (rq-assert (= diff 0) (format nil "~A: ~D/~D pixels differed" label diff (* +w+ +h+)))
    (format t "~A: ~D/~D pixels exact (corner ~8,'0X, mid ~8,'0X)~%"
            label (* +w+ +h+) (* +w+ +h+)
            (aref actual 0) (aref actual (+ (* 32 +w+) 32)))))

;;; ---- 5. Run all 3 scenes end-to-end ---------------------------------------------------------------

(defun load-vp-into-hd (vp-words)
  (setq *rsx-hd-vp-nwords* (length vp-words))
  (loop for w in vp-words for i from 0 do (setf (aref *rsx-hd-vp-words* i) w)))

(defun run-all-scenes ()
  (multiple-value-bind (vp-words vp-n) (compile-vp-pos-uv)
    (multiple-value-bind (fp0-words fp0-n fp0-ctrl) (compile-fp-tex0 1.0 1.0 1.0 1.0)
      (multiple-value-bind (fp1-words fp1-n fp1-ctrl) (compile-fp-tex0 0.75 0.5 1.0 0.5)
        (format t "compiled grv shaders: VP ~D insns, FP plain ~D slots, FP mod ~D slots~%" vp-n fp0-n fp1-n)
        (let ((r (setup-rsx))
              (fifo (make-array 4096 :element-type 'u32 :initial-element 0)))
          (write-words-vram +fp-off-0+ fp0-words)
          (write-words-vram +fp-off-1+ fp1-words)
          (write-texture-8x8 0)
          ;; Vertex buffers in IO memory:
          ;;   +vbuf-io+ + 0x000: full quad [-0.75, 0.75] x [-0.75, 0.75] at z = 0.4
          ;;   +vbuf-io+ + 0x100: near overlapping quad [-0.25, 0.50] x [-0.25, 0.50] at z = -0.4
          (write-quad-verts (+ +vbuf-io+ #x000) -0.75 -0.75 0.75 0.75 0.4)
          (write-quad-verts (+ +vbuf-io+ #x100) -0.25 -0.25 0.50 0.50 -0.4)

          ;; Init 3D context once
          (rsx-hd-reset-hw)
          (let ((n (rsx-hd-emit-init fifo 0 #xFEED0000 #xFEED0001)))
            (submit-fifo r fifo n))

          ;; === Scene 1: Textured quad (nearest 8x8 linear texture) ===
          (setq *rsx-hd-clear-color* #xFF204060 *rsx-hd-clear-zstencil* #xFFFFFF00 *rsx-hd-clear-mask* #xF3
                *rsx-hd-tex-en* 1 *rsx-hd-tex-off* +tex-off+ *rsx-hd-tex-loc* 1
                *rsx-hd-tex-fmt* #xA5 *rsx-hd-tex-w* 8 *rsx-hd-tex-h* 8 *rsx-hd-tex-pitch* 32
                *rsx-hd-tex-min* 1 *rsx-hd-tex-mag* 1 *rsx-hd-tex-dirty* 1
                *rsx-hd-vp-in-mask* (logior (ash 1 0) (ash 1 8))
                *rsx-hd-vp-out-mask* #x4020
                *rsx-hd-fp-off* +fp-off-0+ *rsx-hd-fp-loc* 1 *rsx-hd-fp-control* fp0-ctrl
                *rsx-hd-va-dirty* 1 *rsx-hd-first* 0 *rsx-hd-count* 6)
          (load-vp-into-hd vp-words)
          (rsx-hd-set-va 0 (logior #x80000000 (+ +vbuf-io+ #x000)) 2 4 32)
          (rsx-hd-set-va 8 (logior #x80000000 (+ +vbuf-io+ #x010)) 2 4 32)
          (let ((pos (rsx-hd-emit-clear fifo 0)))
            (setq pos (rsx-hd-emit-draw fifo pos))
            (submit-fifo r fifo pos))
          (let ((fb1 (snap-fb))
                (ref1 (make-array (* +w+ +h+) :element-type 'u32 :initial-element #xFF604020)))
            (dotimes (y +h+)
              (dotimes (x +w+)
                (when (ref-inside-quad-p x y -0.75 -0.75 0.75 0.75)
                  (multiple-value-bind (tr tg tb ta) (sample-ref-texel 0 x y -0.75 -0.75 0.75 0.75)
                    (setf (aref ref1 (+ (* y +w+) x))
                          (pack-abgr (unorm8 tr) (unorm8 tg) (unorm8 tb) (unorm8 ta)))))))
            (compare-fb "scene 1 (textured quad)" fb1 ref1)

            ;; === Scene 2: Scissored + alpha-blended modulated textured quad over Scene 1 ===
            (rsx-hd-set-scissor 16 16 32 32)
            (setq *rsx-hd-blend-en* 1
                  *rsx-hd-blend-sf* (logior (gfx->rsx blend-factor (gfx-code blend-factor src-alpha))
                                            (ash (gfx->rsx blend-factor (gfx-code blend-factor src-alpha)) 16))
                  *rsx-hd-blend-df* (logior (gfx->rsx blend-factor (gfx-code blend-factor one-minus-src-alpha))
                                            (ash (gfx->rsx blend-factor (gfx-code blend-factor one-minus-src-alpha)) 16))
                  *rsx-hd-fp-off* +fp-off-1+ *rsx-hd-fp-control* fp1-ctrl
                  *rsx-hd-vp-nwords* 0) ; reuse already-uploaded VP
            (let ((pos (rsx-hd-emit-draw fifo 0)))
              (submit-fifo r fifo pos))
            (let ((fb2 (snap-fb))
                  (ref2 (make-array (* +w+ +h+) :element-type 'u32 :initial-element 0)))
              (dotimes (i (* +w+ +h+)) (setf (aref ref2 i) (aref ref1 i)))
              (dotimes (y +h+)
                (dotimes (x +w+)
                  (when (and (>= x 16) (< x 48) (>= y 16) (< y 48)
                             (ref-inside-quad-p x y -0.75 -0.75 0.75 0.75))
                    (multiple-value-bind (tr tg tb ta) (sample-ref-texel 0 x y -0.75 -0.75 0.75 0.75)
                      (let* ((sr (* tr 0.75)) (sg (* tg 0.5)) (sb tb) (sa (* ta 0.5))
                             (dst (aref ref1 (+ (* y +w+) x)))
                             (dr (/ (float (ldb (byte 8 0) dst) 1.0) 255.0))
                             (dg (/ (float (ldb (byte 8 8) dst) 1.0) 255.0))
                             (db (/ (float (ldb (byte 8 16) dst) 1.0) 255.0))
                             (da (/ (float (ldb (byte 8 24) dst) 1.0) 255.0))
                             (inv (- 1.0 sa)))
                        (setf (aref ref2 (+ (* y +w+) x))
                              (pack-abgr (unorm8 (+ (* sr sa) (* dr inv)))
                                         (unorm8 (+ (* sg sa) (* dg inv)))
                                         (unorm8 (+ (* sb sa) (* db inv)))
                                         (unorm8 (+ (* sa sa) (* da inv))))))))))
              (compare-fb "scene 2 (scissored alpha-blended modulated quad)" fb2 ref2)))

          ;; === Scene 3: Depth-tested overlapping quads + texture reload (INVALIDATE_L2) + NV0039 copy ===
          (rsx-hd-set-scissor 0 0 +w+ +h+)
          (setq *rsx-hd-blend-en* 0 *rsx-hd-depth-en* 1 *rsx-hd-depth-write* 1
                *rsx-hd-depth-func* (gfx->rsx compare-op (gfx-code compare-op less))
                *rsx-hd-fp-off* +fp-off-0+ *rsx-hd-fp-control* fp0-ctrl)
          ;; Clear + draw near quad first (z = -0.4, variant 0 texture)
          (rsx-hd-set-va 0 (logior #x80000000 (+ +vbuf-io+ #x100)) 2 4 32)
          (rsx-hd-set-va 8 (logior #x80000000 (+ +vbuf-io+ #x110)) 2 4 32)
          (setq *rsx-hd-va-dirty* 1)
          (let ((pos (rsx-hd-emit-clear fifo 0)))
            (setq pos (rsx-hd-emit-draw fifo pos))
            (submit-fifo r fifo pos))
          ;; Update texture in VRAM to variant 1 and draw far quad (z = 0.4) with tex-dirty=1 (INVALIDATE_L2)
          (write-texture-8x8 1)
          (rsx-hd-set-va 0 (logior #x80000000 (+ +vbuf-io+ #x000)) 2 4 32)
          (rsx-hd-set-va 8 (logior #x80000000 (+ +vbuf-io+ #x010)) 2 4 32)
          (setq *rsx-hd-tex-dirty* 1 *rsx-hd-va-dirty* 1)
          (let ((pos (rsx-hd-emit-draw fifo 0)))
            (submit-fifo r fifo pos))
          (let ((fb3 (snap-fb))
                (ref3 (make-array (* +w+ +h+) :element-type 'u32 :initial-element #xFF604020)))
            (dotimes (y +h+)
              (dotimes (x +w+)
                (cond
                  ((ref-inside-quad-p x y -0.25 -0.25 0.50 0.50)
                   ;; Near quad (variant 0) wins depth LESS test
                   (multiple-value-bind (tr tg tb ta) (sample-ref-texel 0 x y -0.25 -0.25 0.50 0.50)
                     (setf (aref ref3 (+ (* y +w+) x))
                           (pack-abgr (unorm8 tr) (unorm8 tg) (unorm8 tb) (unorm8 ta)))))
                  ((ref-inside-quad-p x y -0.75 -0.75 0.75 0.75)
                   ;; Far quad (variant 1) visible outside near quad
                   (multiple-value-bind (tr tg tb ta) (sample-ref-texel 1 x y -0.75 -0.75 0.75 0.75)
                     (setf (aref ref3 (+ (* y +w+) x))
                           (pack-abgr (unorm8 tr) (unorm8 tg) (unorm8 tb) (unorm8 ta))))))))
            (compare-fb "scene 3 (depth-tested quads + texture reload)" fb3 ref3))

          ;; Write back swraster surface to VRAM and emit ROP-flushed NV0039 copy to IO memory
          (present-sw-write-back (+ +vram+ +surf-off+))
          (let ((pos (rsx-hd-emit-copy fifo 0 #xFEED0000 #xFEED0001 +surf-off+ +copy-io+ (* 4 +w+) (* 4 +w+) (* 4 +w+) +h+)))
            (submit-fifo r fifo pos))
          (let ((copy-diff 0))
            (dotimes (i (* +w+ +h+))
              (unless (= (mem-read 32 (+ +vram+ +surf-off+ (* 4 i)))
                         (mem-read 32 (+ +io+ +copy-io+ (* 4 i))))
                (incf copy-diff)))
            (rq-assert (= copy-diff 0) (format nil "NV0039 copy matched VRAM (~D diffs)" copy-diff)))
          (verify-hostdraw-plans)
          (verify-emitter-edge-cases)
          (verify-decoded-cross-emitter-order)
          (verify-emitter-limits)
          (format t "present_rsxquad: ~D checks passed, ~D draws, ~D clears, ~D transfers~%"
                  *checks* (rsx-draws r) (rsx-clears r) (rsx-transfers r)))))))

(run-all-scenes)
