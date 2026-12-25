;;;; rsxfill.lisp - verify PS1 GP0(02h) Quick Rectangle Fill routes to RSX PRESENT-RASTER-DRAW
;;;; with 0 VRAM uploads, exact cycle/pixel accounting, saved/restored gfx state, edge wrapping,
;;;; and clean fallback on refusal or closed presenter (src/sys/ps1/show.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps1)

(defun rfill-chk (name ok)
  (declare (type string name))
  (unless ok
    (host-write-string "FAIL: ")
    (host-write-string name)
    (host-newline))
  nil)

(defun rfill-gp0 (w)
  (declare (type u32 w))
  (io-write32 #x1F801810 w)
  nil)

(defun rfill-gp0-fill (x y w h color)
  (declare (type u32 x y w h color))
  (rfill-gp0 (logior #x02000000 (logand color #xFFFFFF)))
  (rfill-gp0 (logior (ash (logand y #x1FF) 16) (logand x #x3FF)))
  (rfill-gp0 (logior (ash (logand h #x1FF) 16) (logand w #x3FF)))
  nil)

(defun rfill-gp0-download (x y w h)
  (declare (type u32 x y w h))
  (rfill-gp0 #xC0000000)
  (rfill-gp0 (logior (ash (logand y #x1FF) 16) (logand x #x3FF)))
  (rfill-gp0 (logior (ash (logand h #x1FF) 16) (logand w #x3FF)))
  nil)

(defun test-ps1-rsxfill ()
  (ps1-reset)
  (ps1-raster-open)
  (rfill-chk "open-vk-raster" (= *vk-raster* 1))

  ;; Set restrictive drawing area, dither=1, mask-bit test=1 & force=1, texture enabled
  ;; GP0(02h) must ignore all of them and restore every gfx field afterward.
  (rfill-gp0 (logior #xE1000200 #x10))      ; dither=1, texpage
  (rfill-gp0 (logior #xE3000000 (ash 10 10) 10))
  (rfill-gp0 (logior #xE4000000 (ash 30 10) 30))
  (rfill-gp0 #xE6000003)                    ; mask-bit force=1, test=1
  (let ((gfx (gpu-gfx *gpu*)))
    (setf (gs texture 0 enable) 1
          (gs combine enable) 1
          (gs raster dither) 1))

  ;; 1. Normal 320x240 screen clear: routes to RSX PRESENT-RASTER-DRAW (1 draw, 0 uploads!)
  ;;    color = #xF88040 -> R5=#x08 (0x40>>3), G5=#x10 (0x80>>3), B5=#x1F (0xF8>>3) -> #x7E08
  (setq present::*mock-draw-fill* 0
        present::*mock-draw-rc* 1)
  (let ((u0 present::*mock-uploads*)
        (d0 present::*mock-draws*)
        (p0 (gpu-pixels *gpu*))
        (w0 (gpu-work *gpu*)))
    (declare (type u32 u0 d0) (type u64 p0 w0))
    (rfill-gp0-fill 16 32 320 240 #xF88040)
    (rfill-chk "fill-uses-rsx-draw" (= present::*mock-draws* (+ d0 1)))
    (rfill-chk "fill-zero-uploads" (= present::*mock-uploads* u0))
    (rfill-chk "fill-pixel-count-exact" (= (- (gpu-pixels *gpu*) p0) (* 320 240)))
    (rfill-chk "fill-cycle-charge-exact" (= (- (gpu-work *gpu*) w0) (+ 46 (* 240 (+ (ash 320 -3) 9)))))
    ;; Verify saved gfx state restored cleanly
    (let ((gfx (gpu-gfx *gpu*)))
      (rfill-chk "fill-restores-scissor" (and (= (gs scissor 0 x) 10) (= (gs scissor 0 y) 10)
                                              (= (gs scissor 0 width) 21) (= (gs scissor 0 height) 21)))
      (rfill-chk "fill-restores-mask" (and (= (gs mask-bit force) 1) (= (gs mask-bit test) 1)))
      (rfill-chk "fill-restores-dither" (= (gs raster dither) 1))
      (rfill-chk "fill-restores-tex-comb" (and (= (gs texture 0 enable) 1) (= (gs combine enable) 1))))
    ;; Verify GPU-owned pixels land accurately via GP0(C0h) readback (ignoring mask-bit force=1 -> bit 15 = 0!)
    (rfill-gp0-download 16 32 4 2)
    (rfill-chk "fill-readback-exact-rgb555" (= (io-read32 #x1F801810) #x7E087E08)))

  ;; 2. Wrapped fill across (1024, 512) edges splits into 4 RSX draws with 0 uploads
  (let ((u1 present::*mock-uploads*)
        (d1 present::*mock-draws*))
    (declare (type u32 u1 d1))
    (rfill-gp0-fill 1008 504 32 16 #x00F800) ; G5=31 -> #x03E0
    (rfill-chk "wrap-fill-4-rsx-draws" (= present::*mock-draws* (+ d1 4)))
    (rfill-chk "wrap-fill-zero-uploads" (= present::*mock-uploads* u1))
    (rfill-gp0-download 1020 510 4 2)
    (rfill-chk "wrap-fill-br-corner" (= (io-read32 #x1F801810) #x03E003E0))
    (rfill-gp0-download 0 0 4 2)
    (rfill-chk "wrap-fill-tl-corner" (= (io-read32 #x1F801810) #x03E003E0)))

  ;; 3. Zero-width / zero-height fill: 0 RSX draws, 0 uploads, still charges 46 cycles
  (let ((u2 present::*mock-uploads*)
        (d2 present::*mock-draws*)
        (w2 (gpu-work *gpu*)))
    (declare (type u32 u2 d2) (type u64 w2))
    (rfill-gp0-fill 0 0 0 16 #xFFFFFF)
    (rfill-chk "zero-w-no-draw" (= present::*mock-draws* d2))
    (rfill-chk "zero-w-no-upload" (= present::*mock-uploads* u2))
    (rfill-chk "zero-w-charges-46" (= (- (gpu-work *gpu*) w2) 46)))

  ;; 4. Refusal fallback (present-raster-draw returns 2): falls back to px-draw-block without double-charging
  (setq present::*mock-draw-rc* 2)
  (let ((u3 present::*mock-uploads*)
        (w3 (gpu-work *gpu*))
        (p3 (gpu-pixels *gpu*)))
    (declare (type u32 u3) (type u64 w3 p3))
    (rfill-gp0-fill 64 64 32 16 #x0000F8) ; R5=31 -> #x001F
    (rfill-chk "refuse-fallback-uploaded" (= present::*mock-uploads* (+ u3 1)))
    (rfill-chk "refuse-fallback-vram-cpu" (= (vram-ref *gpu* 64 64) #x001F))
    (rfill-chk "refuse-fallback-pixels-exact" (= (- (gpu-pixels *gpu*) p3) (* 32 16)))
    (rfill-chk "refuse-fallback-cycles-no-double" (= (- (gpu-work *gpu*) w3) (+ 46 (* 16 (+ (ash 32 -3) 9))))))
  (setq present::*mock-draw-rc* 1)

  ;; 5. Closed presenter fallback (present-raster-draw returns 0): lands VRAM, disables *vk-raster*, draws on CPU
  (setq present::*mock-draw-rc* 0)
  (rfill-gp0-fill 128 64 16 8 #xF80000) ; B5=31 -> #x7C00
  (rfill-chk "closed-fallback-disables-raster" (= *vk-raster* 0))
  (rfill-chk "closed-fallback-vram-cpu" (= (vram-ref *gpu* 128 64) #x7C00))
  (setq present::*mock-draw-rc* 1)

  (host-write-string "ps1_rsxfill: ok")
  (host-newline)
  nil)

(define-entry main "main" ()
  (test-ps1-rsxfill))

(main)
