;;;; madam.lisp - 3DO MADAM ASIC registers and SPORT VRAM page fill/copy engine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Mapped at $03300000-$033FFFFF (word-aligned 32-bit registers):
;;;;   +$0000  MADAM_REV   ($01020000: Green revision)
;;;;   +$0004  MSYSBITS    (memory config; bit 0 = boot ROM overlay at $00000000)
;;;;   +$0008  MCTL        (DMA control: bit 5 = VDL DMA, bit 4 = CEL engine)
;;;;   +$0040  SPORT_SRC   (VRAM source offset for SPORT copy)
;;;;   +$0044  SPORT_COLOR (32-bit colour fill pattern: two RGB555 pixels)
;;;;   +$0048  SPORT_MASK  (32-bit write mask)
;;;;   +$004C  SPORT_CTRL  (write 1 = 2 KiB page fill, 2 = 2 KiB page copy)
;;;;   +$0050  SPORT_DST   (VRAM destination offset)
;;;;   +$0100  CEL_CTRL    (CEL engine control stub)
;;;;   +$0104  CEL_NEXT    (CCB pointer stub)
;;;;   +$0580  VDL_HEAD    (VDL list head pointer, mirrors CLIO VDLPTR)

(in-package :sys.threedo)

(defconstant +madam-rev+ #x01020000)

;; a write of 1 to SPORT_CTRL fills a page, of 2 copies one

(defdevice madam :size #x10000)
(defdevreg madam rev         #x0000 :access :ro :read +madam-rev+)
(defdevreg madam sysbits     #x0004 :var *madam-sysbits* :reset #x00000038 ; 2 MiB DRAM + 1 MiB VRAM
  :write ((setq *rom-overlay* (if (and (> *rom-size* 0) (= (logand v 1) 1)) 1 0))))
(defdevreg madam mctl        #x0008 :var *madam-mctl*)
(defdevreg madam sport-src   #x0040 :var *sport-src*)
(defdevreg madam sport-color #x0044 :var *sport-color*)
(defdevreg madam sport-mask  #x0048 :var *sport-mask* :reset #xFFFFFFFF)
(defdevreg madam sport-ctrl  #x004C :access :wo :keep 0
  :write ((cond ((= v 1) (sport-fill *sport-dst* *sport-color* *sport-mask*))
                ((= v 2) (sport-copy *sport-src* *sport-dst* *sport-mask*)))))
(defdevreg madam sport-dst   #x0050 :var *sport-dst*)
(defdevreg madam cel-ctrl    #x0100 :var *cel-ctrl*)
(defdevreg madam cel-next    #x0104 :var *cel-next*)
(defdevreg madam vdl-head    #x0580 :var *vdl-head*)
(define-device-access madam :read madam-read32 :write madam-write32)

(defun madam-power-on ()
  (madam-registers-reset)
  (when (> *rom-size* 0) (setq *madam-sysbits* #x00000039)) ; the boot ROM lies over address 0
  nil)

(defun sport-fill (dst-off color mask)
  "SPORT 2 KiB VRAM page colour fill at VRAM offset DST-OFF with MASK"
  (declare (type u32 dst-off color mask))
  (let ((base (logand dst-off #x000FF800))
        (inv (logxor mask #xFFFFFFFF)))
    (declare (type u32 base inv))
    (dotimes (i 512)
      (let* ((a (+ +vram+ base (* i 4)))
             (old (mem-read 32 a :be))
             (val (logior (logand old inv) (logand color mask))))
        (declare (type u32 a old val))
        (mem-write 32 a val :be))))
  nil)

(defun sport-copy (src-off dst-off mask)
  "SPORT 2 KiB VRAM-to-VRAM page copy from SRC-OFF to DST-OFF with MASK"
  (declare (type u32 src-off dst-off mask))
  (let ((sbase (logand src-off #x000FF800))
        (dbase (logand dst-off #x000FF800))
        (inv (logxor mask #xFFFFFFFF)))
    (declare (type u32 sbase dbase inv))
    (dotimes (i 512)
      (let* ((sa (+ +vram+ sbase (* i 4)))
             (da (+ +vram+ dbase (* i 4)))
             (src (mem-read 32 sa :be))
             (old (mem-read 32 da :be))
             (val (logior (logand old inv) (logand src mask))))
        (declare (type u32 sa da src old val))
        (mem-write 32 da val :be))))
  nil)
