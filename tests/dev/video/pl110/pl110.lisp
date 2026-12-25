;;;; pl110.lisp - tests of PL110/PL111 RGB/BGR channel order and 1:5:5:5 vs 5:6:5 decoding.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.video.pl110)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun run-pl110-tests ()
  (host-wmem-reserve 36)
  (let ((d (make-pl110)))
    (pl110-set-variant d +pl111-variant+)
    (pl110-reset d)
    ;; 16x1 panel at PA 0x10000
    (pl110-write d #x000 0 #xFFFFFFFF)
    (pl110-write d #x004 0 #xFFFFFFFF)
    (pl110-write d #x010 #x10000 #xFFFFFFFF)
    ;; ---- 1. 24bpp (LcdBpp=5): BGR=0 is R in bits 7:0 (+fb-abgr8888+), BGR=1 is R in bits 23:16 (+fb-argb8888+) ----
    ;; Control: LcdEn (0) | LcdPwr (11) | LcdBpp=5 (bits 3:1 = #x0A) -> #x80B (BGR=0), #x90B (BGR=1)
    (dev-dma-write32 #x10000 #xFF0000CC) ; byte 0 = 0xCC, byte 2 = 0x00, alpha = 0xFF
    (pl110-write d #x018 #x80B #xFFFFFFFF)
    (check "PL111 24bpp BGR=0 -> +fb-abgr8888+ and R=0xCC B=0x00"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000))
           (list +fb-abgr8888+ #xFF0000CC))
    (dev-dma-write32 #x10000 #xFFCC0011) ; byte 0 = 0x11 (B), byte 2 = 0xCC (R)
    (pl110-write d #x018 #x90B #xFFFFFFFF)
    (check "PL111 24bpp BGR=1 -> +fb-argb8888+ and R=0xCC B=0x11"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000))
           (list +fb-argb8888+ #xFF1100CC))

    ;; ---- 2. 16bpp 1:5:5:5 (LcdBpp=4, bits 3:1 = #x08) vs 5:6:5 (LcdBpp=6, bits 3:1 = #x0C) ----
    ;; 1:5:5:5 BGR=0 (R=4:0, G=9:5, B=14:10): put pure red (0x001F) and pure green (0x03E0)
    (dev-dma-write32 #x10000 (logior #x001F (ash #x03E0 16)))
    (pl110-write d #x018 #x809 #xFFFFFFFF)
    (check "PL111 1:5:5:5 BGR=0 -> +fb-bgr555+, pure red and 5-bit pure green"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000) (fb-rgba (fb-format d) #x10002))
           (list +fb-bgr555+ #xFF0000FF #xFF00FF00))
    ;; 1:5:5:5 BGR=1 (B=4:0, G=9:5, R=14:10): put pure red (0x7C00) and pure blue (0x001F)
    (dev-dma-write32 #x10000 (logior #x7C00 (ash #x001F 16)))
    (pl110-write d #x018 #x909 #xFFFFFFFF)
    (check "PL111 1:5:5:5 BGR=1 -> +fb-rgb555+, pure red and pure blue"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000) (fb-rgba (fb-format d) #x10002))
           (list +fb-rgb555+ #xFF0000FF #xFFFF0000))
    ;; 5:6:5 BGR=0 (R=4:0, G=10:5, B=15:11): put pure red (0x001F) and 6-bit pure green (0x07E0)
    (dev-dma-write32 #x10000 (logior #x001F (ash #x07E0 16)))
    (pl110-write d #x018 #x80D #xFFFFFFFF)
    (check "PL111 5:6:5 BGR=0 -> +fb-bgr565+, pure red and 6-bit pure green"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000) (fb-rgba (fb-format d) #x10002))
           (list +fb-bgr565+ #xFF0000FF #xFF00FF00))
    ;; 5:6:5 BGR=1 (B=4:0, G=10:5, R=15:11): put pure red (0xF800) and pure blue (0x001F)
    (dev-dma-write32 #x10000 (logior #xF800 (ash #x001F 16)))
    (pl110-write d #x018 #x90D #xFFFFFFFF)
    (check "PL111 5:6:5 BGR=1 -> +fb-rgb565+, pure red and pure blue"
           (list (fb-format d) (fb-rgba (fb-format d) #x10000) (fb-rgba (fb-format d) #x10002))
           (list +fb-rgb565+ #xFF0000FF #xFFFF0000))))

(run-pl110-tests)
