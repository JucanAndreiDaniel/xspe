;;;; gpuown.lisp - GameCube GX EFB & kept-copy ownership transitions via gpupresent.lisp + core:*gpuown*.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(declaim (type u32 *gcown-bad*))
(defparameter *gcown-bad* 0)

(defun gcown-check (label got want)
  (declare (type string label) (type u64 got want))
  (if (= got want)
      (progn
        (host-write-string "ok ")
        (host-write-string label)
        (host-newline))
      (progn
        (setq *gcown-bad* (+ *gcown-bad* 1))
        (host-write-string "FAIL ")
        (host-write-string label)
        (host-write-string ": got ")
        (host-write-udec got)
        (host-write-string ", want ")
        (host-write-udec want)
        (host-newline)))
  nil)

(defun gcown-reg-kept (p g dest span mode w h stride cimg simg age tag)
  (declare (type present p) (type isa.gx:flipper g)
           (type u32 dest span mode w h stride cimg simg age tag))
  (let ((slot (gv-keep-slot p g dest span mode w h stride))
        (vx *vkgfx*))
    (declare (type u32 slot))
    (setf (aref *gk-dest* slot) dest (aref *gk-span* slot) span (aref *gk-ctl* slot) #x000060
          (aref *gk-stride* slot) stride (aref *gk-w* slot) w (aref *gk-h* slot) h
          (aref *gk-xfb-h* slot) h (aref *gk-mode* slot) mode
          (aref *gk-cimg* slot) cimg (aref *gk-simg* slot) simg (aref *gk-age* slot) age
          (aref (vgx-kept-used vx) slot) 1)
    (gpuown-begin *gpuown* (wrap 64 dest) (wrap 64 span) (+ slot 1) tag (wrap 64 age))
    slot))

(defun test-gc-gpuown ()
  (sys.gc:gc-reset)
  (let ((g sys.gc:*gx*) (p *present*) (vx *vkgfx*))
    (setf (pr-open p) 1)
    (gv-own-reset)
    (setq *mock-reads* 0 *mock-zreads* 0 *mock-sampled* 0
          *gv-writebacks* 0 *gv-xfb-shown* 0 *gv-reused* 0 *gv-copy-number* 0)
    (dotimes (i +gv-keep+) (setf (aref (vgx-kept-used vx) i) 0))
    (setf (vgx-efb-dirty vx) 0 (vgx-efb-zdirty vx) 0)

    (gcown-check "reset-granule" (go-granule-shift *gpuown*) 12)
    (gcown-check "reset-page-size" (go-page-size *gpuown*) 0)
    (gcown-check "reset-owners" (go-owners-active *gpuown*) 0)

    ;; 1. EFB colour + depth clear arms both +gv-own-efb+ and +gv-own-zbuf+ in core:*gpuown*
    (setf (aref (isa.gx:fl-bp g) #x41) #x000018) ; BLEND_MODE color+alpha update
    (setf (aref (isa.gx:fl-bp g) #x40) #x000011) ; Z_MODE enable+update
    (gv-efb-clear p g 0 0 640 480)
    (gcown-check "efb-clear-owners" (go-owners-active *gpuown*) 2)
    (gcown-check "efb-color-owned" (if (< (gpuown-lookup *gpuown* +gv-efb+ 4) +gpuown-max+) 1 0) 1)
    (gcown-check "efb-depth-owned" (if (< (gpuown-lookup *gpuown* +gv-zbuf+ 4) +gpuown-max+) 1 0) 1)

    ;; 2. present-gx-sync lands ONLY colour EFB via gpuown-touch; depth remains card-owned
    (present-gx-sync g)
    (gcown-check "sync-color-reads" *mock-reads* 1)
    (gcown-check "sync-color-cleared" (if (= (gpuown-lookup *gpuown* +gv-efb+ 4) +gpuown-max+) 1 0) 1)
    (gcown-check "sync-depth-still-owned" (if (< (gpuown-lookup *gpuown* +gv-zbuf+ 4) +gpuown-max+) 1 0) 1)
    (gcown-check "sync-lands-1" (go-lands *gpuown*) 1)

    ;; 3. present-gx-sync-depth lands depth EFB
    (present-gx-sync-depth g)
    (gcown-check "sync-depth-reads" *mock-zreads* 1)
    (gcown-check "sync-depth-cleared" (if (= (gpuown-lookup *gpuown* +gv-zbuf+ 4) +gpuown-max+) 1 0) 1)
    (gcown-check "sync-owners-zero" (go-owners-active *gpuown*) 0)

    ;; 4. Register two disjoint kept copies: slot 0 = texture copy (tag 1) at 0x100000, slot 1 = XFB copy (tag 2) at 0x200000
    (let* ((tex-dest #x100000) (tex-w 16) (tex-h 16) (tex-fmt 6) ; RGBA8
           (tex-stride (isa.gx:gx-texture-units tex-fmt tex-w))
           (tex-mode tex-fmt)
           (tex-span (isa.gx:gx-copy-span tex-mode tex-w tex-h tex-stride))
           (xfb-dest #x200000) (xfb-w 640) (xfb-h 480) (xfb-stride 40) ; 40 * 32 = 1280 bytes/line
           (xfb-mode #x40) ; bit 6 = XFB display copy
           (xfb-span (* xfb-h 1280))
           (s0 (gcown-reg-kept p g tex-dest tex-span tex-mode tex-w tex-h tex-stride 301 401 1 1))
           (s1 (gcown-reg-kept p g xfb-dest xfb-span xfb-mode xfb-w xfb-h xfb-stride 302 402 2 2)))
      (declare (type u32 tex-dest tex-w tex-h tex-fmt tex-stride tex-mode tex-span
                     xfb-dest xfb-w xfb-h xfb-stride xfb-mode xfb-span s0 s1))
      (setf (aref *gk-ctl* s1) #x004000)
      (gcown-check "kept-two-owners" (go-owners-active *gpuown*) 2)

      ;; 5. gv-kept-texture matches texture copy (tag 1) via gpuown-lookup and ignores XFB copy (tag 2)
      (setf (aref (isa.gx:fl-bp g) #x88) (logior (- tex-w 1) (ash (- tex-h 1) 10) (ash tex-fmt 20))
            (aref (isa.gx:fl-bp g) #x94) (ash tex-dest -5))
      (gcown-check "kept-tex-match-image" (gv-kept-texture p g 0) 401)
      (gcown-check "kept-tex-sampled" *mock-sampled* 401)
      (setf (aref (isa.gx:fl-bp g) #x94) (ash xfb-dest -5))
      (gcown-check "kept-tex-ignores-xfb" (gv-kept-texture p g 0) 0)

      ;; 6. present-gx-xfb-image advances present-seq and matches XFB copy via gpuown-lookup (tag 2)
      (let ((seq0 (go-present-seq *gpuown*))
            (img (present-gx-xfb-image xfb-dest xfb-dest 1280 640 480 0)))
        (declare (type u32 seq0 img))
        (gcown-check "xfb-match-image" img 402)
        (gcown-check "xfb-advances-present" (go-present-seq *gpuown*) (+ seq0 1))
        (gcown-check "xfb-ignores-tex-copy" (present-gx-xfb-image tex-dest tex-dest 64 16 16 0) 0))

      ;; 7. Ranged present-gx-write-back overlapping ONLY tex-dest lands ONLY slot 0; slot 1 stays card-owned
      (let ((wb0 *gv-writebacks*))
        (declare (type u32 wb0))
        (present-gx-write-back g (+ tex-dest 64) 32)
        (gcown-check "wb-tex-incremented" *gv-writebacks* (+ wb0 1))
        (gcown-check "wb-tex-dropped" (aref (vgx-kept-used vx) s0) 0)
        (gcown-check "wb-xfb-kept" (aref (vgx-kept-used vx) s1) 1)
        (gcown-check "wb-owners-1" (go-owners-active *gpuown*) 1))

      ;; 8. gv-keep-slot with same XFB geometry reuses slot 1 without writeback
      (let ((wb1 *gv-writebacks*)
            (reused (gv-keep-slot p g xfb-dest xfb-span xfb-mode xfb-w xfb-h xfb-stride)))
        (declare (type u32 wb1 reused))
        (gcown-check "reuse-same-slot" reused s1)
        (gcown-check "reuse-no-wb" *gv-writebacks* wb1)
        (gcown-check "reuse-counter" *gv-reused* 1))

      ;; 9. present-gx-forget-all clears all kept copies and resets core:*gpuown*
      (present-gx-forget-all g)
      (gcown-check "forget-all-owners-zero" (go-owners-active *gpuown*) 0)
      (gcown-check "forget-all-slot1-dropped" (aref (vgx-kept-used vx) s1) 0)

      ;; 10. Dirty 0 -> 1 guard: repeated gv-efb-clear and gv-draw do not re-register EFB/ZBUF or inflate bytes-saved
      (gv-efb-clear p g 0 0 640 480)
      (let ((saved-efb (go-bytes-saved *gpuown*)))
        (declare (type u64 saved-efb))
        (gv-efb-clear p g 0 0 640 480)
        (gcown-check "efb-clear-repeat-saved" (go-bytes-saved *gpuown*) saved-efb)
        (setf (gfx-ref *present-gfx* depth write) 1
              (vgx-batch-count vx) 3)
        (gv-draw g)
        (gcown-check "draw-already-dirty-saved" (go-bytes-saved *gpuown*) saved-efb)
        (present-gx-sync g)
        (present-gx-sync-depth g))
      (setf (vgx-efb-dirty vx) 0 (vgx-efb-zdirty vx) 0)
      (setf (vgx-batch-count vx) 3)
      (gv-draw g)
      (let ((saved-draw1 (go-bytes-saved *gpuown*)))
        (declare (type u64 saved-draw1))
        (gcown-check "draw-first-arms-two" (go-owners-active *gpuown*) 2)
        (setf (vgx-batch-count vx) 3)
        (gv-draw g)
        (gcown-check "draw-repeat-no-rescan" (go-bytes-saved *gpuown*) saved-draw1))
      (present-gx-forget-all g)

      ;; 11. Non-overlapping same-page writeback, span=0 guard, partial-overlap, and full-containment
      (setq *gv-writebacks* 0 *gv-reused* 0)
      (let* ((sa (gcown-reg-kept p g tex-dest tex-span tex-mode tex-w tex-h tex-stride 301 401 1 1))
             (sd (gcown-reg-kept p g xfb-dest (* 16 128) xfb-mode 64 16 4 302 402 2 2))
             (traps0 (go-cpu-traps *gpuown*))
             (lands0 (go-lands *gpuown*)))
        (declare (type u32 sa sd) (type u64 traps0 lands0))
        ;; Non-overlapping writeback in same 4 KiB page [#x100000, #x101000) after [#x100000, #x100400)
        (present-gx-write-back g (+ tex-dest tex-span 256) 32)
        (gcown-check "samepage-no-wb" *gv-writebacks* 0)
        (gcown-check "samepage-kept" (aref (vgx-kept-used vx) sa) 1)
        (gcown-check "samepage-traps-unchanged" (go-cpu-traps *gpuown*) traps0)
        (gcown-check "samepage-lands-unchanged" (go-lands *gpuown*) lands0)
        ;; gv-keep-slot with span=0 must not evict active owners
        (gv-keep-slot p g tex-dest 0 tex-mode tex-w tex-h tex-stride)
        (gcown-check "span0-no-wb" *gv-writebacks* 0)
        (gcown-check "span0-owners-2" (go-owners-active *gpuown*) 2)
        ;; Partial overlap [#x100200, #x100600) evicts & writes back A while preserving disjoint D
        (let ((sb (gcown-reg-kept p g (+ tex-dest 512) tex-span tex-mode tex-w tex-h tex-stride 303 403 3 1)))
          (declare (type u32 sb))
          (gcown-check "partial-wb-1" *gv-writebacks* 1)
          (gcown-check "partial-a-dropped"
                       (if (and (= (gpuown-lookup *gpuown* tex-dest 4) +gpuown-max+)
                                (or (= sb sa) (= (aref (vgx-kept-used vx) sa) 0)))
                           1 0)
                       1)
          (gcown-check "partial-d-kept" (aref (vgx-kept-used vx) sd) 1)
          (gcown-check "partial-owners-2" (go-owners-active *gpuown*) 2)
          ;; Full containment [#x100300, #x100400) inside B evicts & writes back B while preserving disjoint D
          (let ((sc (gcown-reg-kept p g (+ tex-dest 768) 256 tex-mode 8 8 (isa.gx:gx-texture-units tex-mode 8)
                                    304 404 4 1)))
            (declare (type u32 sc))
            (gcown-check "contain-wb-2" *gv-writebacks* 2)
            (gcown-check "contain-b-dropped" (if (or (= sc sb) (= (aref (vgx-kept-used vx) sb) 0)) 1 0) 1)
            (gcown-check "contain-c-kept" (aref (vgx-kept-used vx) sc) 1)
            (gcown-check "contain-d-kept" (aref (vgx-kept-used vx) sd) 1)
            (gcown-check "contain-owners-2" (go-owners-active *gpuown*) 2)

            ;; 12. present-gx-write-back-all writes back & drops all kept copies while preserving dirty EFB/ZBUF
            (gv-efb-clear p g 0 0 640 480)
            (gcown-check "wball-before-owners-4" (go-owners-active *gpuown*) 4)
            (present-gx-write-back-all g)
            (gcown-check "wball-wb-4" *gv-writebacks* 4)
            (gcown-check "wball-c-dropped" (aref (vgx-kept-used vx) sc) 0)
            (gcown-check "wball-d-dropped" (aref (vgx-kept-used vx) sd) 0)
            (gcown-check "wball-efb-kept" (go-owners-active *gpuown*) 2))))
      (present-gx-forget-all g)

      ;; 13. 32-slot full eviction: filling all 32 slots and requesting a 33rd evicts oldest (slot 0)
      (setq *gv-writebacks* 0)
      (dotimes (k +gv-keep+)
        (gcown-reg-kept p g (+ #x300000 (* k #x1000)) tex-span tex-mode tex-w tex-h tex-stride
                        (+ 200 k) (+ 300 k) (+ k 1) 1))
      (gcown-check "full32-owners" (go-owners-active *gpuown*) 32)
      (let ((evicted (gv-keep-slot p g #x400000 tex-span tex-mode tex-w tex-h tex-stride)))
        (declare (type u32 evicted))
        (gcown-check "full32-evicts-oldest-0" evicted 0)
        (gcown-check "full32-wb-1" *gv-writebacks* 1)
        (gcown-check "full32-slot0-dropped" (aref (vgx-kept-used vx) 0) 0)
        (gcown-check "full32-slot1-kept" (aref (vgx-kept-used vx) 1) 1)
        (gcown-check "full32-owners-31" (go-owners-active *gpuown*) 31)
        (gcown-check "full32-old0-unowned" (if (= (gpuown-lookup *gpuown* #x300000 4) +gpuown-max+) 1 0) 1))
      (gcown-reg-kept p g #x400000 tex-span tex-mode tex-w tex-h tex-stride 232 332 33 1)
      (gcown-check "full32-rearmed-32" (go-owners-active *gpuown*) 32)
      (present-gx-forget-all g))
    (setf (pr-open p) 0))

  (when (/= *gcown-bad* 0)
    (host-write-string "FAIL gc_gpuown")
    (host-newline))
  nil)

(define-entry main "main" ()
  (test-gc-gpuown))

(main)
