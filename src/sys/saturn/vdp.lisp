;;;; vdp.lisp - Saturn VDP1 (command processor & sprite/polygon framebuffer) and VDP2 (CRAM, NBG0, compositor).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.saturn)

(declaim (type u32 *screen-w* *screen-h* *vdp1-cmds-run*)
         (type (signed-byte 32) *vdp1-local-x* *vdp1-local-y* *vdp1-clip-x2* *vdp1-clip-y2*)
         (type (simple-array (unsigned-byte 16) (256)) *vdp2-regs*))

(defparameter *screen-w* 320)
(defparameter *screen-h* 224)
(defparameter *vdp1-cmds-run* 0)

(defparameter *vdp1-local-x* 0)
(defparameter *vdp1-local-y* 0)
(defparameter *vdp1-clip-x2* 319)
(defparameter *vdp1-clip-y2* 223)

(defparameter *vdp2-regs* (make-array 256 :element-type '(unsigned-byte 16) :initial-element 0))

;; VDP1's registers (05D00000h): PTMR's low bits start the drawing, a write of ENDR sets EDSR's end bit
(defdevice vdp1 :size #x20 :width 16)
(defdevreg vdp1 tvmr #x00 :var *vdp1-tvmr*)
(defdevreg vdp1 fbcr #x02 :var *vdp1-fbcr*)
(defdevreg vdp1 ptmr #x04 :var *vdp1-ptmr* :write ((when (/= (logand v 3) 0) (vdp1-exec))))
(defdevreg vdp1 ewdr #x06 :var *vdp1-ewdr*)
(defdevreg vdp1 ewlr #x08 :var *vdp1-ewlr*)
(defdevreg vdp1 ewrr #x0A :var *vdp1-ewrr* :reset #x50DF)
(defdevreg vdp1 endr #x0C :access :wo :write ((setq *vdp1-edsr* (logior *vdp1-edsr* 2))))
(defdevreg vdp1 edsr #x10 :var *vdp1-edsr* :access :ro)
(defdevreg vdp1 lopr #x12 :var *vdp1-lopr* :access :ro)
(defdevreg vdp1 copr #x14 :var *vdp1-copr* :access :ro)
(defdevreg vdp1 modr #x16 :access :ro :read #x1000)     ; VDP1 rev 1
(define-device-access vdp1 :read vdp1-read16 :write vdp1-write16)

;; VDP2's registers (05F80000h): all 256 words are kept in *VDP2-REGS*; the ones below do more than that
(defdevice vdp2 :size #x200 :width 16
  :rest (aref *vdp2-regs* (logand (ash off -1) 255))
  :rest-write ((setf (aref *vdp2-regs* (logand (ash off -1) 255)) v)))
(defdevreg vdp2 tvmd #x000 :var *vdp2-tvmd*
  :read (aref *vdp2-regs* 0)
  :write ((setf (aref *vdp2-regs* 0) v)
          (setq *screen-w* (case (logand v 7) (1 352) (2 640) (3 704) (t 320))
                *screen-h* (if (/= (logand v #x10) 0) 240 224))))
;; TVSTAT and VCNT read the scan; a write is kept in the array, where no read sees it
(defdevreg vdp2 tvstat #x004 :access :ro :read (if (>= *scanline* +vblank-start+) #x0008 #x0000))
(defdevreg vdp2 tvstat-kept #x004 :access :wo :place (aref *vdp2-regs* 2))
(defdevreg vdp2 vcnt #x00A :access :ro :read (wrap 16 *scanline*))
(defdevreg vdp2 vcnt-kept #x00A :access :wo :place (aref *vdp2-regs* 5))
(define-device-access vdp2 :read vdp2-read16 :write vdp2-write16)

(defun vdp-reset ()
  (setq *screen-w* 320 *screen-h* 224 *vdp1-cmds-run* 0
        *vdp1-local-x* 0 *vdp1-local-y* 0 *vdp1-clip-x2* 319 *vdp1-clip-y2* 223)
  (vdp1-registers-reset)
  (vdp2-registers-reset)
  (dotimes (i 256) (setf (aref *vdp2-regs* i) 0))
  nil)

(defun bgr555-to-rgb888 (c)
  "Convert Saturn 15-bit BGR555 colour to 24-bit #x00RRGGBB."
  (declare (type u16 c))
  (let* ((r5 (ldb (byte 5 0) c))
         (g5 (ldb (byte 5 5) c))
         (b5 (ldb (byte 5 10) c))
         (r (logior (ash r5 3) (ash r5 -2)))
         (g (logior (ash g5 3) (ash g5 -2)))
         (b (logior (ash b5 3) (ash b5 -2))))
    (declare (type u8 r5 g5 b5 r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun vdp1-plot (x y col)
  (declare (type (signed-byte 32) x y) (type u16 col))
  (when (and (>= x 0) (>= y 0) (<= x *vdp1-clip-x2*) (<= y *vdp1-clip-y2*)
             (< x 512) (< y 256))
    (mem-write 16 (+ +vdp1-fb+ (* 2 (+ x (* y 512)))) col))
  nil)

(defun vdp1-clear-fb ()
  (let ((w (min *screen-w* 512))
        (h (min *screen-h* 256))
        (fill *vdp1-ewdr*))
    (declare (type u32 w h) (type u16 fill))
    (dotimes (y h)
      (let ((row (+ +vdp1-fb+ (* y 1024))))
        (declare (type u32 row))
        (dotimes (x w)
          (mem-write 16 (+ row (* x 2)) fill)))))
  nil)

(defun vdp1-draw-poly (col ax ay bx by cx cy dx dy)
  "fill the box of the corners A to D, each word a signed offset from the local origin"
  (declare (type u16 col ax ay bx by cx cy dx dy))
  (let* ((xa (+ *vdp1-local-x* (sext 16 ax)))
         (ya (+ *vdp1-local-y* (sext 16 ay)))
         (xb (+ *vdp1-local-x* (sext 16 bx)))
         (yb (+ *vdp1-local-y* (sext 16 by)))
         (xc (+ *vdp1-local-x* (sext 16 cx)))
         (yc (+ *vdp1-local-y* (sext 16 cy)))
         (xd (+ *vdp1-local-x* (sext 16 dx)))
         (yd (+ *vdp1-local-y* (sext 16 dy)))
         (x0 (max 0 (min xa xb xc xd)))
         (x1 (min *vdp1-clip-x2* (max xa xb xc xd)))
         (y0 (max 0 (min ya yb yc yd)))
         (y1 (min *vdp1-clip-y2* (max ya yb yc yd))))
    (declare (type (signed-byte 32) xa ya xb yb xc yc xd yd x0 x1 y0 y1))
    (when (and (<= x0 x1) (<= y0 y1))
      (loop for y from y0 to y1 do
        (loop for x from x0 to x1 do
          (vdp1-plot x y col)))))
  nil)

(defun vdp1-draw-sprite (pmod col srca w h x y)
  "the W by H sprite (in pixels) of the VRAM at SRCA, at the local origin plus X, Y"
  (declare (type u16 pmod col x y) (type u32 srca w h))
  (let* ((xa (+ *vdp1-local-x* (sext 16 x)))
         (ya (+ *vdp1-local-y* (sext 16 y)))
         (cmode (logand (ash pmod -3) 7)))
    (declare (type u16 cmode) (type (signed-byte 32) xa ya))
    (dotimes (dy h)
      (dotimes (dx w)
        (let ((px (if (= cmode 5)
                      (mem-read 16 (+ +vdp1-vram+ (logand (+ srca (* 2 (+ dx (* dy w)))) #x7FFFE)))
                      (let ((idx (mem-read 8 (+ +vdp1-vram+ (logand (+ srca dx (* dy w)) #x7FFFF)))))
                        (declare (type u8 idx))
                        (if (= idx 0) 0 (logior #x8000 (logand (+ col idx) #x7FFF)))))))
          (declare (type u16 px))
          (when (/= px 0)
            (vdp1-plot (+ xa dx) (+ ya dy) px))))))
  nil)

;;; VDP1's command table: 16 words a command, CMDCTRL first (bit 15 ends the table, bits 12-13 say where the next is),
;;; then CMDLINK, CMDPMOD, CMDCOLR, CMDSRCA, CMDSIZE and the corners
(defcommands vdp1-table :width 16 :with ((a u32)) :items ((k) (mem-read 16 (+ a (* 2 k))))
  :doc "VDP1's drawing commands, one by CMDCTRL's low four bits")

(definsn vdp1-table normal-sprite
    "------------0000 ---------------- pmod:16 colr:16 srca:16 -- width:6 height:8 xa:16 ya:16"
  (:doc "0h: a sprite of WIDTH times 8 by HEIGHT pixels, its texture at SRCA times 8")
  (vdp1-draw-sprite pmod colr (* srca 8) (* width 8) height xa ya))
(definsn vdp1-table polygon
    "------------0100 ---------------- ---------------- colr:16 -------------------------------- xa:16 ya:16 xb:16 yb:16 xc:16 yc:16 xd:16 yd:16"
  (:doc "4h: a filled polygon of the colour COLR")
  (vdp1-draw-poly colr xa ya xb yb xc yc xd yd))
(definsn vdp1-table user-clip "------------100-" (:doc "8h, 9h: the clip's far corner, words 10 and 11")
  (setq *vdp1-clip-x2* (min 511 (sext 16 (item 10)))
        *vdp1-clip-y2* (min 255 (sext 16 (item 11)))))
(definsn vdp1-table local-coordinate "------------1010" (:doc "Ah: the origin of what follows, words 6 and 7")
  (setq *vdp1-local-x* (sext 16 (item 6))
        *vdp1-local-y* (sext 16 (item 7))))
(define-commands vdp1-table :run vdp1-command)

(defun vdp1-exec ()
  "Execute VDP1 command table starting at VRAM offset 0."
  (vdp1-clear-fb)
  (setq *vdp1-edsr* (logand *vdp1-edsr* #xFFFD))
  (let ((off 0) (steps 0))
    (declare (type u32 off steps))
    (loop while (< steps 512) do
      (let* ((a (+ +vdp1-vram+ (logand off #x7FFE0)))
             (ctrl (mem-read 16 a))
             (link (mem-read 16 (+ a 2)))
             (jp   (logand (ash ctrl -12) 3)))
        (declare (type u32 a) (type u16 ctrl link jp))
        (setq *vdp1-lopr* *vdp1-copr*
              *vdp1-copr* (wrap 16 (ash (logand off #x7FFE0) -3)))
        (when (/= (logand ctrl #x8000) 0) (return))
        (setq *vdp1-cmds-run* (+ *vdp1-cmds-run* 1))
        (vdp1-command a)
        (setq off (if (= jp 1) (* link 8) (+ off 32))
              steps (+ steps 1)))))
  (setq *vdp1-edsr* (logior *vdp1-edsr* 2))
  (scu-raise-irq +scu-irq-vdp1+)
  nil)

;;; ---- VDP2 (05F80000h..05F801FFh) -----------------------------------------------------------

(defun vdp2-cram-rgb (idx)
  (declare (type u32 idx))
  (bgr555-to-rgb888 (mem-read 16 (+ +vdp2-cram+ (logand (* idx 2) #xFFE)))))

(defun vdp2-render-frame ()
  "Composite VDP2 Back Screen + NBG0 bitmap + VDP1 framebuffer into +screen+."
  (let* ((disp (/= (logand *vdp2-tvmd* #x8000) 0))
         (bgon (aref *vdp2-regs* #x10))        ; 0x020 BGON
         (chctla (aref *vdp2-regs* #x14))      ; 0x028 CHCTLA
         (mpofn (aref *vdp2-regs* #x1E))       ; 0x03C MPOFN
         (bktau (aref *vdp2-regs* #x56))       ; 0x0AC BKTAU
         (bktal (aref *vdp2-regs* #x57))       ; 0x0AE BKTAL
         (bk-off (logand (* (logior (ash (logand bktau 7) 16) bktal) 2) #x7FFFE))
         (bk-rgb (if disp (bgr555-to-rgb888 (mem-read 16 (+ +vdp2-vram+ bk-off))) 0))
         (nbg0-bm (and disp (/= (logand bgon 1) 0) (/= (logand chctla 2) 0)))
         (nbg0-fmt (logand (ash chctla -4) 7))
         (nbg0-base (* (logand mpofn 7) #x20000))
         (w *screen-w*)
         (h *screen-h*))
    (declare (type u16 bgon chctla mpofn bktau bktal nbg0-fmt)
             (type u32 bk-off bk-rgb nbg0-base w h))
    (dotimes (y h)
      (let ((srow (+ +screen+ (* y w 4)))
            (v1row (+ +vdp1-fb+ (* y 1024))))
        (declare (type u32 srow v1row))
        (dotimes (x w)
          (let ((rgb bk-rgb))
            (declare (type u32 rgb))
            ;; NBG0 bitmap layer (512px stride)
            (when nbg0-bm
              (cond ((= nbg0-fmt 1) ; 256-colour paletted bitmap
                     (let ((idx (mem-read 8 (+ +vdp2-vram+ (logand (+ nbg0-base x (* y 512)) #x7FFFF)))))
                       (declare (type u8 idx))
                       (when (/= idx 0) (setq rgb (vdp2-cram-rgb idx)))))
                    ((= nbg0-fmt 3) ; 15-bit RGB555 direct bitmap
                     (let ((c (mem-read 16 (+ +vdp2-vram+ (logand (+ nbg0-base (* 2 (+ x (* y 512)))) #x7FFFE)))))
                       (declare (type u16 c))
                       (when (/= c 0) (setq rgb (bgr555-to-rgb888 c)))))))
            ;; VDP1 sprite/polygon overlay
            (when disp
              (let ((sp (mem-read 16 (+ v1row (* x 2)))))
                (declare (type u16 sp))
                (when (/= sp 0)
                  (setq rgb (if (/= (logand sp #x8000) 0)
                                (bgr555-to-rgb888 sp)
                                (vdp2-cram-rgb (logand sp #x7FF)))))))
            (mem-write 32 (+ srow (* x 4)) rgb :le))))))
  nil)
