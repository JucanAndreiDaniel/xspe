;;;; rsxarena.lisp - GPU-free regression test of RSX VRAM arena reclamation, LV2 scaling,
;;;; >255-vertex draw chunking, and VRAM readback byte accounting (src/present/rsxraster.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(defconstant +argb+ (texfmt-code isa.rsx::rsx-surf-a8r8g8b8))
(defconstant +z16+ (texfmt-code isa.rsx::rsx-surf-z16))
(defconstant +z24s8+ (texfmt-code isa.rsx::rsx-surf-z24s8))

(defvar *g* (make-gfx))
(defparameter *bad* 0)
(defparameter *tri-mode* 0 "0: single quad at *quad*, 1: 100-triangle grid (>255 vertices)")
(defparameter *quad* nil)
(defparameter *fp-mode* 0 "0: passthrough input0, 1: input0 * bank-1 constant *scale*")
(defparameter *scale* 1.0)

(defun check (what ok)
  (unless ok
    (incf *bad*)
    (format t "FAIL ~A~%" what)))

(defun present-sw-program-begin (gfx)
  (declare (ignore gfx))
  (setq *sw-varying-mask* 1 *sw-fs-kills* 0 *sw-fs-writes-depth* 0)
  (setf (aref *sw-varying-interp* 0) (gfx-code shade-interp smooth))
  1)

(defun present-sw-vertex (gfx w v)
  (declare (ignore gfx))
  (if (= *tri-mode* 0)
      (destructuring-bind (x0 x1 z r g b) *quad*
        (let ((right (aref #(0 1 0 0 1 1) v)) (low (aref #(0 0 1 1 0 1) v)))
          (setf (sw-vs-out w 0 0) (- (/ (if (= right 1) x1 x0) 4.0) 1.0)
                (sw-vs-out w 0 1) (- (* 2.0 low) 1.0)
                (sw-vs-out w 0 2) z
                (sw-vs-out w 0 3) 1.0
                (sw-vs-out w 1 0) r
                (sw-vs-out w 1 1) g
                (sw-vs-out w 1 2) b
                (sw-vs-out w 1 3) 1.0)))
      ;; 100 triangles (300 vertices > 256):
      ;;   tri 0..83: top-left 4x4 in red;
      ;;   tri 84 (v252..254, last in first 255-vert packet): top-right 4x4 in blue;
      ;;   tri 85 (v255..257, first in second packet across seam): bottom-left 4x4 in yellow;
      ;;   tri 86..98: degenerate;
      ;;   tri 99 (v297..299, second IO chunk when io-len holds 90 tris): bottom-right 4x4 in green.
      (let* ((ti (floor v 3))
             (c (mod v 3))
             (x0 (cond ((= ti 84) 4.0) ((= ti 99) 4.0) (t 0.0)))
             (x1 (cond ((= ti 84) 8.0) ((= ti 99) 8.0) ((and (> ti 85) (< ti 99)) 0.0) (t 4.0)))
             (y0 (cond ((or (= ti 85) (= ti 99)) 4.0) (t 0.0)))
             (y1 (cond ((or (= ti 85) (= ti 99)) 8.0) ((and (> ti 85) (< ti 99)) 0.0) (t 4.0)))
             (px (case c (0 x0) (1 x1) (t x0)))
             (py (case c (0 y0) (1 y0) (t y1)))
             (r  (cond ((or (= ti 84) (= ti 99)) 0.0) (t 1.0)))
             (g  (cond ((or (= ti 85) (= ti 99)) 1.0) (t 0.0)))
             (b  (if (= ti 84) 1.0 0.0)))
        (setf (sw-vs-out w 0 0) (- (/ px 4.0) 1.0)
              (sw-vs-out w 0 1) (- (/ py 4.0) 1.0)
              (sw-vs-out w 0 2) 0.5
              (sw-vs-out w 0 3) 1.0
              (sw-vs-out w 1 0) r
              (sw-vs-out w 1 1) g
              (sw-vs-out w 1 2) b
              (sw-vs-out w 1 3) 1.0)))
  nil)

(defun present-sw-fragment (w)
  (dotimes (c 4) (setf (sw-fs-out w 0 c) (sw-fs-in w 0 c)))
  1)

(defun present-grv-fp-hash ()
  (if (= *fp-mode* 1) #x3333333300000002 #x3333333300000001))
(defun present-grv-fp-input (input back) (declare (ignore back)) (if (= input 0) 0 255))
(defun present-grv-fp-writes-depth () 0)
(defun present-grv-fp-constants (banks)
  (let ((bits (f32-bits *scale*)))
    (dotimes (c 4) (setf (aref banks (+ 2048 c)) bits)))
  nil)

(defun present-grv-fp-graph ()
  (grv-reset)
  (let ((st (grv "state0" :imm 0)))
    (dotimes (c 4)
      (let ((v (grv "input" :imm c)))
        (when (= *fp-mode* 1)
          (setq v (grv "fmul" v (grv "cbank" (grv "const" :imm c) :imm 1))))
        (setq st (grv "output" st v :imm c))))
    (grv-root st))
  1)

(defun check-no-overlap (depth)
  "Assert all currently allocated slots in arena DEPTH are 64-byte aligned, in bounds, and pairwise disjoint."
  (let ((alloc (if (= depth 0) *rsxr-sf-alloc* *rsxr-df-alloc*))
        (soff  (if (= depth 0) *rsxr-sf-off* *rsxr-df-off*))
        (scap  (if (= depth 0) *rsxr-sf-cap* *rsxr-df-cap*))
        (base  (if (= depth 0) *rsxr-sf-base* *rsxr-df-base*))
        (limit (if (= depth 0) *rsxr-sf-limit* *rsxr-df-limit*)))
    (dotimes (i 64)
      (when (= (aref alloc i) 1)
        (let ((a0 (aref soff i)) (a1 (+ (aref soff i) (aref scap i))))
          (check "aligned-64" (and (= (logand a0 63) 0) (= (logand (aref scap i) 63) 0)))
          (check "in-arena-bounds" (and (>= a0 base) (<= a1 limit) (> a1 a0)))
          (loop for j from (+ i 1) below 64 do
            (when (= (aref alloc j) 1)
              (let ((b0 (aref soff j)) (b1 (+ (aref soff j) (aref scap j))))
                (check "disjoint-spans" (or (<= a1 b0) (<= b1 a0)))))))))))

(defun setup-pass (col-addr dep-addr)
  (let ((gfx *g*))
    (setf (gs pass x) 0 (gs pass y) 0 (gs pass width) 8 (gs pass height) 8 (gs color-target count) 1
          (gs color-target 0 format) +argb+ (gs attachment 0 address) col-addr (gs attachment 0 pitch) 32
          (gs depth-target format) +z24s8+ (gs depth-attachment address) dep-addr (gs depth-attachment pitch) 32
          (gs blend 0 write-enable) 1 (gs blend 0 write-mask) 15 (gs blend 0 enable) 0
          (gs depth test) 1 (gs depth write) 1 (gs depth compare) (gfx-code compare-op less)
          (gs stencil test) 0 (gs alpha-test enable) 0 (gs logic-op enable) 0 (gs texture 0 enable) 0
          (gs viewport 0 x) 0.0 (gs viewport 0 y) 0.0 (gs viewport 0 width) 8.0 (gs viewport 0 height) 8.0
          (gs viewport 0 min-depth) 0.0 (gs viewport 0 max-depth) 1.0
          (gs scissor count) 1 (gs scissor 0 x) 0 (gs scissor 0 y) 0 (gs scissor 0 width) 8 (gs scissor 0 height) 8
          (gs primitive topology) (gfx-code topology triangle-list) (gs draw kind) (gfx-code draw-kind direct)
          (gs draw first) 0 (gs draw count) 6 (gs draw instances) 1)))

(defun rsxarena-run ()
  ;; 1. Verify dynamic VRAM partitioning for 16 MiB reference and 218 MiB LV2
  (rsxr-open)
  (check "ref-16m-sf-base" (= *rsxr-sf-base* +rsxr-sf-base+))
  (check "ref-16m-sf-limit" (= *rsxr-sf-limit* +rsxr-sf-limit+))
  (check "ref-16m-df-base" (= *rsxr-df-base* +rsxr-df-base+))
  (check "ref-16m-df-limit" (= *rsxr-df-limit* +rsxr-df-limit+))
  (rsxr-layout-vram #xDA00000) ; 218 MiB real LV2 host VRAM
  (check "lv2-218m-aligned"
         (and (= (logand *rsxr-tex-base* 63) 0) (= (logand *rsxr-tex-limit* 63) 0)
              (= (logand *rsxr-sf-base* 63) 0) (= (logand *rsxr-sf-limit* 63) 0)
              (= (logand *rsxr-df-base* 63) 0) (= (logand *rsxr-df-limit* 63) 0)))
  (check "lv2-218m-tex-32m" (= (- *rsxr-tex-limit* *rsxr-tex-base*) 33554432))
  (check "lv2-218m-sf-gt-128m" (> (- *rsxr-sf-limit* *rsxr-sf-base*) 134217728))
  (check "lv2-218m-df-gt-50m" (> (- *rsxr-df-limit* *rsxr-df-base*) 52428800))
  (check "lv2-218m-pr-offsets" (and (= *rsxr-pr-col-off* *rsxr-sf-base*)
                                    (= *rsxr-pr-raw-off* (+ *rsxr-sf-base* 2097152))))
  (rsxr-layout-vram +rsxr-vram-size+)
  (format t "ok   VRAM layout scaling (16 MiB ref + 218 MiB LV2)~%")

  ;; 2. Stress 40 N64-sized colour & depth surfaces (320x240 and 640x480 > 8 MiB SF / 3.5 MiB DF caps)
  ;;    verifying reclamation, resize, LRU eviction, alignment, non-overlap, and 0 arena-full failures
  (dotimes (i 40)
    (let* ((slot (mod i 32))
           (big (= (mod i 7) 0))
           (w (if big 640 320))
           (h (if big 480 240)))
      (setf (aref *sw-sf-width* slot) w (aref *sw-sf-height* slot) h)
      (check "ensure-sf-n64" (= (rsxr-ensure-surface slot 0) 1))
      (check "ensure-df-n64" (= (rsxr-ensure-surface slot 1) 1))
      (when (= (mod i 3) 1)
        (present-sw-gpu-forget-slot (mod (+ slot 15) 32)))
      (check-no-overlap 0)
      (check-no-overlap 1)))
  ;; Forget all slots -> bump cursors snap all the way back to base with 0 leaked free spans
  (dotimes (i 64) (present-sw-gpu-forget-slot i))
  (check "sf-reclaimed-to-base" (and (= *rsxr-sf-next* *rsxr-sf-base*) (= *rsxr-sf-nfree* 0)))
  (check "df-reclaimed-to-base" (and (= *rsxr-df-next* *rsxr-df-base*) (= *rsxr-df-nfree* 0)))
  (format t "ok   40x 320x240/640x480 colour+depth reclamation & LRU eviction (0 leaks)~%")

  ;; 3. End-to-end RSX render + LRU eviction pixel/depth parity under tight 4-surface VRAM cap (1024 B)
  (setq *rsxr-sf-limit* (+ *rsxr-sf-base* 1024)
        *rsxr-df-limit* (+ *rsxr-df-base* 1024)
        *rsxr-readbacks* 0 *rsxr-readback-bytes* 0
        *tri-mode* 0)
  (dotimes (k 12)
    (let* ((col-addr (+ #x10000 (* k #x1000)))
           (dep-addr (+ #x30000 (* k #x1000)))
           (r (/ (float (+ 1 (* k 20)) 1.0) 255.0))
           (g (/ (float (- 250 (* k 18)) 1.0) 255.0))
           (b (/ (float (+ 40 (* k 15)) 1.0) 255.0)))
      (setup-pass col-addr dep-addr)
      (gfx-clear *g* 3 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
      (present-sw-clear *g*)
      ;; Near quad on left half, far quad everywhere -> depth test keeps near colour on left, far on right
      (let ((*quad* (list 0 4 0.25 r g b)))
        (check "evict-draw-near" (= (present-sw-draw *g*) 1)))
      (let ((*quad* (list 0 8 0.75 b r g)))
        (check "evict-draw-far" (= (present-sw-draw *g*) 1)))))
  (check "evict-triggered-readbacks" (> *rsxr-readbacks* 0))
  ;; Verify EVERY pixel of ALL 12 surfaces (both evicted and still-resident) matches exact expected colour
  (let ((wrong 0))
    (dotimes (k 12)
      (let* ((col-addr (+ #x10000 (* k #x1000)))
             (r8 (+ 1 (* k 20))) (g8 (- 250 (* k 18))) (b8 (+ 40 (* k 15)))
             (want-left  (logior #xFF000000 (ash b8 16) (ash g8 8) r8))
             (want-right (logior #xFF000000 (ash g8 16) (ash r8 8) b8)))
        (dotimes (y 8)
          (dotimes (x 8)
            (let ((got (present-sw-surface-pixel col-addr x y))
                  (want (if (< x 4) want-left want-right)))
              (unless (= got want) (incf wrong)))))))
    (check "evict-12-surfaces-exact-pixels" (= wrong 0)))
  (format t "ok   12-surface end-to-end RSX LRU eviction pixel/depth parity~%")

  ;; 3b. Post-eviction mixed-format (Z16 evicted under Z24S8 pass) depth-tested draw round-trip
  (let ((gfx *g*) (c0 #x70000) (d0 #x80000))
    (setup-pass c0 d0)
    (setf (gs depth-target format) +z16+)
    (gfx-clear *g* 3 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
    (present-sw-clear *g*)
    ;; Left half: z = 0.25 red; right half remains cleared at z = 1.0
    (let ((*quad* (list 0 4 0.25 1.0 0.0 0.0)))
      (check "z16-evict-near" (= (present-sw-draw *g*) 1)))
    ;; Evict c0/d0 while Z24S8 depth surfaces are active
    (dotimes (k 5)
      (setup-pass (+ #x71000 (* k #x1000)) (+ #x81000 (* k #x1000)))
      (gfx-clear *g* 3 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
      (present-sw-clear *g*)
      (let ((*quad* (list 0 8 0.5 0.0 0.0 1.0)))
        (check "z24-evictor-draw" (= (present-sw-draw *g*) 1))))
    ;; Re-bind evicted Z16 surface without clearing, draw full-screen z = 0.50 cyan:
    ;; preserved Z16 depth must reject left (0.50 < 0.25 false -> stays red) and accept right (cyan)
    (setup-pass c0 d0)
    (setf (gs depth-target format) +z16+)
    (let ((*quad* (list 0 8 0.50 0.0 1.0 1.0)))
      (check "z16-reupload-draw" (= (present-sw-draw *g*) 1)))
    (check "z16-evict-roundtrip-left-kept" (= (present-sw-surface-pixel c0 1 1) #xFF0000FF))
    (check "z16-evict-roundtrip-right-lit" (= (present-sw-surface-pixel c0 6 6) #xFFFFFF00)))
  (format t "ok   post-eviction Z16 depth-tested draw round-trip under Z24S8 eviction~%")

  ;; 4. Multi-IO-chunk + >255-vertex draw chunking (100 tris = 300 verts across tri 84/85 seam + 2 IO chunks)
  (setq *rsxr-sf-limit* +rsxr-sf-limit+
        *rsxr-df-limit* +rsxr-df-limit+)
  (let ((gfx *g*) (col-addr #x50000) (dep-addr #x60000) (saved-io *rsxr-io-len*))
    ;; 90 triangles * 3 verts * 32 B = 8640 B -> chunk 1 has 90 tris (split 255 + 15 at tri 84/85),
    ;; chunk 2 has the remaining 10 tris (tri 90..99).
    (setq *rsxr-io-len* (+ +rsxr-vtx-io+ (* 90 3 32)))
    (setup-pass col-addr dep-addr)
    (setf (gs depth test) 0 (gs depth write) 0 (gs draw count) 300)
    (gfx-clear *g* 1 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
    (present-sw-clear *g*)
    (setq *tri-mode* 1)
    (check "chunk-300v-draw" (= (present-sw-draw *g*) 1))
    (setq *rsxr-io-len* saved-io)
    (check "chunk-300v-early-tri" (= (present-sw-surface-pixel col-addr 0 0) #xFF0000FF))
    (check "chunk-300v-tri84-pre-seam" (= (present-sw-surface-pixel col-addr 4 0) #xFFFF0000))
    (check "chunk-300v-tri85-post-seam" (= (present-sw-surface-pixel col-addr 0 4) #xFF00FFFF))
    (check "chunk-300v-tri99-chunk2" (= (present-sw-surface-pixel col-addr 4 4) #xFF00FF00)))
  (format t "ok   300-vertex multi-IO-chunk + tri 84/85 seam RSX draw exact parity~%")

  ;; 4b. 3D FIFO + IO vertex batching and FP constant-patch hazard flush
  (setq *tri-mode* 0 *fp-mode* 0)
  (let ((gfx *g*) (col-addr #xA0000) (dep-addr #xA1000))
    (rsxr-sw-flush)
    (let ((s0 *rsxr-submits*))
      (setup-pass col-addr dep-addr)
      (setf (gs depth test) 0 (gs depth write) 0)
      (gfx-clear *g* 1 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
      (present-sw-clear *g*)
      ;; 1 clear + 8 distinct column draws must buffer in *RSXR-FIFO* with 0 submits until readback
      (dotimes (col 8)
        (let ((*quad* (list col (+ col 1) 0.5 (/ (float (+ 10 (* col 30)) 1.0) 255.0) 0.0 0.0)))
          (check "batch-col-draw" (= (present-sw-draw *g*) 1))))
      (check "batch-buffered-zero-submits" (= *rsxr-submits* s0))
      (check "batch-ref-flip-fallback" (= (present-sw-gpu-flip col-addr 8 8) 0))
      ;; Reading back triggers exactly 1 submit for all 9 buffered commands
      (dotimes (col 8)
        (let ((want (logior #xFF000000 (+ 10 (* col 30)))))
          (check "batch-col-pixel" (= (present-sw-surface-pixel col-addr col 3) want))))
      (check "batch-single-submit" (= *rsxr-submits* (+ s0 1))))
    ;; FP constant-patch hazard flush: changing bank-1 constant on an in-batch FP flushes before patching;
    ;; repeating the same constant writes 0 words and triggers 0 extra flushes.
    (setq *fp-mode* 1 *scale* 1.0)
    (let ((s1 *rsxr-submits*))
      (setup-pass col-addr dep-addr)
      (setf (gs depth test) 0 (gs depth write) 0)
      (gfx-clear *g* 1 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
      (present-sw-clear *g*)
      (let ((*quad* (list 0 4 0.5 1.0 0.0 0.0)))
        (check "cbank-draw-1.0" (= (present-sw-draw *g*) 1)))
      (check "cbank-first-buffered" (= *rsxr-submits* s1))
      ;; Change *scale* -> must flush the 1.0 draw before patching VRAM to 0.5
      (setq *scale* 0.5)
      (let ((*quad* (list 4 6 0.5 1.0 0.0 0.0)))
        (check "cbank-draw-0.5a" (= (present-sw-draw *g*) 1)))
      (check "cbank-change-flushed-once" (= *rsxr-submits* (+ s1 1)))
      ;; Repeat *scale* = 0.5 -> must stay buffered with 0 extra submits
      (let ((*quad* (list 6 8 0.5 0.0 1.0 0.0)))
        (check "cbank-draw-0.5b" (= (present-sw-draw *g*) 1)))
      (check "cbank-same-const-no-flush" (= *rsxr-submits* (+ s1 1)))
      ;; Readback submits the two 0.5 draws together -> exact 1.0 left, 0.5 mid-right, 0.5 far-right
      (check "cbank-left-1.0-preserved" (= (present-sw-surface-pixel col-addr 1 2) #xFF0000FF))
      (check "cbank-mid-0.5-exact" (= (present-sw-surface-pixel col-addr 5 2) #x80000080))
      (check "cbank-right-0.5-exact" (= (present-sw-surface-pixel col-addr 7 2) #x80008000))
      (check "cbank-final-submit" (= *rsxr-submits* (+ s1 2))))
    (setq *fp-mode* 0))
  (format t "ok   3D FIFO/IO vertex batching and FP constant-patch hazard flush~%")

  ;; 4c. Multi-strip NV0039 M2MF colour and depth readback under constrained *RSXR-IO-LEN*
  ;;     (rb-room = 64 B -> 2-row strips for 8x8 surface; guard sentinel at +rsxr-rb-io+ + 64 untouched)
  (present-sw-gpu-sync)
  (let ((gfx *g*) (col-addr #xB0000) (dep-addr #xB1000)
        (saved-io *rsxr-io-len*) (rb0 *rsxr-readbacks*) (rbb0 *rsxr-readback-bytes*))
    (setup-pass col-addr dep-addr)
    (gfx-clear *g* 3 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
    (present-sw-clear *g*)
    (let ((*quad* (list 0 4 0.25 1.0 0.0 0.0)))
      (check "m2mf-draw-near" (= (present-sw-draw *g*) 1)))
    (let ((*quad* (list 0 8 0.75 0.0 1.0 0.0)))
      (check "m2mf-draw-far" (= (present-sw-draw *g*) 1)))
    (setq *rsxr-force-m2mf* 1
          *rsxr-io-len* (+ +rsxr-rb-io+ 64))
    (rsxr-io-write32 (+ +rsxr-rb-io+ 64) #xDEADBEEF)
    (present-sw-gpu-sync)
    (check "m2mf-no-io-overrun" (= (rsxr-io-read32 (+ +rsxr-rb-io+ 64)) #xDEADBEEF))
    (setq *rsxr-force-m2mf* 0
          *rsxr-io-len* saved-io)
    (check "m2mf-readback-count" (= (- *rsxr-readbacks* rb0) 2))
    (check "m2mf-readback-bytes" (= (- *rsxr-readback-bytes* rbb0) 512))
    (let ((wrong 0))
      (dotimes (y 8)
        (dotimes (x 8)
          (let ((got (present-sw-surface-pixel col-addr x y))
                (want (if (< x 4) #xFF0000FF #xFF00FF00)))
            (unless (= got want) (incf wrong)))))
      (check "m2mf-color-all-64-pixels" (= wrong 0)))
    ;; Verify downloaded Z24S8 depth preserved left=0.25 vs right=0.75 via a depth-tested draw at z=0.50
    (setup-pass col-addr dep-addr)
    (let ((*quad* (list 0 8 0.50 0.0 0.0 1.0)))
      (check "m2mf-depth-retest-draw" (= (present-sw-draw *g*) 1)))
    (check "m2mf-depth-left-kept-red" (= (present-sw-surface-pixel col-addr 1 5) #xFF0000FF))
    (check "m2mf-depth-right-overwritten-blue" (= (present-sw-surface-pixel col-addr 6 5) #xFFFF0000)))
  (format t "ok   multi-strip NV0039 M2MF colour+depth readback under constrained IO aperture~%")

  ;; 4d. FIFO-full clear batch flushes proactively with 0 RSX-HD buffer-overflow refusals
  (let ((gfx *g*) (col-addr #xC0000) (dep-addr #xC1000)
        (ref0 isa.rsx:*rsx-hd-refusals*) (s0 *rsxr-submits*))
    (setup-pass col-addr dep-addr)
    (dotimes (i 200)
      (let ((r (/ (float (mod i 256) 1.0) 255.0)))
        (gfx-clear *g* 1 0 r 0.5 0.25 1.0 1.0 0 (mod i 2) 0 (- 8 (mod i 2)) 8)
        (present-sw-clear *g*)))
    (check "fifo-clear-zero-hd-refusals" (= isa.rsx:*rsx-hd-refusals* ref0))
    (check "fifo-clear-auto-flushed" (> *rsxr-submits* s0))
    ;; Last clear was i=199 -> x=1..7, r=199/255, g=128/255, b=64/255
    (check "fifo-clear-final-pixel" (= (present-sw-surface-pixel col-addr 4 4) #xFF4080C7)))
  (format t "ok   FIFO-full clear batch proactive flush (0 RSX-HD refusals)~%")

  ;; 5. Verify 0 arena-full refusals so far and exact readback byte accounting
  (check "zero-refused-room" (= (aref *rsxr-refuse-n* +rsxr-r-room+) 0))
  (check "readback-bytes-exact" (= *rsxr-readback-bytes* (* 256 *rsxr-readbacks*)))

  ;; 6. Oversized-surface refusal: surface larger than arena returns 0 and falls back cleanly
  (setq *rsxr-sf-limit* (+ *rsxr-sf-base* 128)
        *tri-mode* 0)
  (let ((gfx *g*) (col-addr #x90000) (dep-addr #x91000))
    (setup-pass col-addr dep-addr)
    (setf (gs depth test) 0 (gs depth write) 0)
    (gfx-clear *g* 1 0 0.0 0.0 0.0 1.0 1.0 0 0 0 8 8)
    (present-sw-clear *g*)
    (let ((*quad* (list 0 8 0.5 0.0 1.0 0.0)))
      (check "oversize-fallback-draw" (= (present-sw-draw *g*) 1)))
    (check "oversize-refused-room" (= (aref *rsxr-refuse-n* +rsxr-r-room+) 1))
    (check "oversize-fallback-pixel" (= (present-sw-surface-pixel col-addr 2 2) #xFF00FF00)))
  (setq *rsxr-sf-limit* +rsxr-sf-limit+)
  (format t "ok   oversized-surface refusal and CPU fallback~%")

  (present-sw-gpu-summary)
  (when (/= *bad* 0)
    (error "present_rsxarena failed: ~D check(s)" *bad*))
  (format t "present_rsxarena: all checks passed~%"))

(rsxarena-run)
