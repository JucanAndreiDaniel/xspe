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

(defun vdp1-draw-poly (cmd-addr col)
  (declare (type u32 cmd-addr) (type u16 col))
  (let* ((xa (+ *vdp1-local-x* (sext 16 (mem-read 16 (+ cmd-addr #x0C)))))
         (ya (+ *vdp1-local-y* (sext 16 (mem-read 16 (+ cmd-addr #x0E)))))
         (xb (+ *vdp1-local-x* (sext 16 (mem-read 16 (+ cmd-addr #x10)))))
         (yb (+ *vdp1-local-y* (sext 16 (mem-read 16 (+ cmd-addr #x12)))))
         (xc (+ *vdp1-local-x* (sext 16 (mem-read 16 (+ cmd-addr #x14)))))
         (yc (+ *vdp1-local-y* (sext 16 (mem-read 16 (+ cmd-addr #x16)))))
         (xd (+ *vdp1-local-x* (sext 16 (mem-read 16 (+ cmd-addr #x18)))))
         (yd (+ *vdp1-local-y* (sext 16 (mem-read 16 (+ cmd-addr #x1A)))))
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

(defun vdp1-draw-sprite (cmd-addr pmod col)
  (declare (type u32 cmd-addr) (type u16 pmod col))
  (let* ((srca (* (mem-read 16 (+ cmd-addr #x08)) 8))
         (sz (mem-read 16 (+ cmd-addr #x0A)))
         (w (* (logand (ash sz -8) #x3F) 8))
         (h (logand sz #xFF))
         (xa (+ *vdp1-local-x* (sext 16 (mem-read 16 (+ cmd-addr #x0C)))))
         (ya (+ *vdp1-local-y* (sext 16 (mem-read 16 (+ cmd-addr #x0E)))))
         (cmode (logand (ash pmod -3) 7)))
    (declare (type u32 srca w h) (type u16 sz cmode) (type (signed-byte 32) xa ya))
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
             (pmod (mem-read 16 (+ a 4)))
             (col  (mem-read 16 (+ a 6)))
             (cmd  (logand ctrl #xF))
             (jp   (logand (ash ctrl -12) 3)))
        (declare (type u32 a) (type u16 ctrl link pmod col cmd jp))
        (setq *vdp1-lopr* *vdp1-copr*
              *vdp1-copr* (wrap 16 (ash (logand off #x7FFE0) -3)))
        (when (/= (logand ctrl #x8000) 0) (return))
        (setq *vdp1-cmds-run* (+ *vdp1-cmds-run* 1))
        (cond ((= cmd #x0) (vdp1-draw-sprite a pmod col))
              ((= cmd #x4) (vdp1-draw-poly a col))
              ((or (= cmd #x8) (= cmd #x9))
               (setq *vdp1-clip-x2* (min 511 (sext 16 (mem-read 16 (+ a #x14))))
                     *vdp1-clip-y2* (min 255 (sext 16 (mem-read 16 (+ a #x16))))))
              ((= cmd #xA)
               (setq *vdp1-local-x* (sext 16 (mem-read 16 (+ a #x0C)))
                     *vdp1-local-y* (sext 16 (mem-read 16 (+ a #x0E))))))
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
