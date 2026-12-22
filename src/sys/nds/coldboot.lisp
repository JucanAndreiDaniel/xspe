;;;; coldboot.lisp - lle: the DS from its reset, on the user's own BIOSes and firmware (the build without the services switch).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; -DXSPE_MODE=lle has no BIOS of xspe's (bios/) and no HLE ARM7 (arm7/):
;;;; both CPUs start at their reset vectors, in the images the user gives,
;;;;
;;;;   --bios9 FILE     the ARM9's BIOS, 4 KiB, at FFFF0000h (bus.lisp)
;;;;   --bios7 FILE     the ARM7's BIOS, 16 KiB, at 0 (bus7.lisp)
;;;;   --firmware FILE  the firmware's flash, 256 KiB (spi.lisp): each
;;;;                    console's own, so no CRC to hold it to
;;;;
;;;; (a BIOS whose CRC-32 is not the DS's is said, and taken as it is)
;;;;
;;;; which are the console's own code: never in the tree, a golden or a log.
;;;; The ARM7's BIOS reads the firmware's programs from the flash and starts
;;;; both. A write to the flash lasts for the run; the file is not written.
;;;;
;;;; The registers at the reset are [MELONDS] src/NDS.cpp's (NDS::Reset) and
;;;; src/CP15.cpp's (CP15Reset): WRAMCNT 0, EXMEMCNT 6000h, both POSTFLGs 0,
;;;; CP15's control 2078h (the vectors high, no TCM), Supervisor mode with the
;;;; interrupts masked.
;;;;
;;;; The card slot is empty: a card's commands from the reset on are encrypted
;;;; (KEY1, then KEY2), which card.lisp does not answer, so an IMAGE is refused.

(in-package :sys.nds)

(defmacro def-load-image (name what option at size)
  "NAME: the file of command-line argument ARG, SIZE bytes, to guest address AT -> 0, or an error (said)"
  `(defun ,name (arg)
     (declare (type u32 arg))
     (if (= arg +no-arg+)
         (progn (say 0 ,(format nil "nds: lle starts in the DS's own ~A: give the image of it (~A FILE, ~D bytes)" what
                                option size))
                fmt-e-nokey)
         (let* ((name (stage-alloc 4096)) (len (host-arg arg name 4000)) (h (if (< len 0) -1 (host-file-open name len))))
           (if (< h 0)
               (progn (say 0 ,(format nil "nds: cannot open the ~A (~A)" what option)) fmt-e-io)
               (let* ((bytes (host-file-size h)) (got (if (= bytes ,size) (host-file-read h 0 ,at ,size) 0)))
                 (host-file-close h)
                 (cond ((/= bytes ,size)
                        (say 0 ,(format nil "nds: the file ~A names is not the DS's ~A: " option what) (dec bytes)
                             ,(format nil " bytes, not ~D" size))
                        fmt-e-format)
                       ((/= got ,size)
                        (say 0 ,(format nil "nds: the ~A (~A) could not be read whole" what option))
                        fmt-e-io)
                       (t 0))))))))

(def-load-image load-bios9 "ARM9 BIOS" "--bios9" +bios9-store+ #x1000)
(def-load-image load-bios7 "ARM7 BIOS" "--bios7" +bios7-store+ #x4000)
(def-load-image load-firmware "firmware" "--firmware" +flash-store+ #x40000)

(defun nds-load-firmware (image bios9 bios7 firmware)
  "the arguments' files into memory: the two BIOSes and the firmware -> 0, or an error (said)"
  (declare (type u32 image bios9 bios7 firmware))
  (setq *arm7-lle* 1 *card-size* 0 *chip-id* #xFFFFFFFF *gamecode* 0)
  (if (/= image +no-arg+)
      (progn (say 0 "nds: lle takes no card image yet: a card's encrypted start is not described (hle and mle run it)")
             fmt-e-format)
      (let ((r (load-bios9 bios9)))
        (when (= r 0) (setq r (load-bios7 bios7)))
        (when (= r 0) (setq r (load-firmware firmware)))
        (when (= r 0)
          (let ((crc9 (crc32 +bios9-store+ #x1000)) (crc7 (crc32 +bios7-store+ +bios7-size+)))
            (unless (= crc9 #x2AB23573)
              (say 0 "nds: the ARM9 BIOS's CRC-32 is " (hex crc9 8) ", the DS's is 2AB23573 (taken as it is)"))
            (unless (= crc7 +bios7-crc32+)
              (say 0 "nds: the ARM7 BIOS's CRC-32 is " (hex crc7 8) ", the DS's is 1280F0D5 (taken as it is)"))))
        r)))

(defun cold-boot ()
  "both CPUs at their reset vectors, the board's registers as the reset has them"
  (devices-reset)
  (setq *wramcnt* 0 *exmemcnt* #x6000 *exmemcnt7* 0 *postflg* 0 *others-at* 0)
  (let* ((c *cpu*) (r (arm-cp15 c)))
    (dotimes (i 32) (setf (aref r i) 0))
    (setf (aref r +cp15-control+) #x2078)
    (cp15-sync)
    (dotimes (i 15) (setf (gr i) 0))
    (arm-reset c)
    (setf (arm-exc c) 0 (arm-irq-line c) 0 (arm-fiq-line c) 0 (arm-halted c) 0))
  (ipc2-reset)
  (io7-reset)
  (setq *postflg7* 0 *rcnt7* 0)
  (setq *arm7-cycles* *cycles* *arm7-insns* 0 *arm7-halted* 0 *arm7-bus* 0)
  (let ((c *arm7*))
    (dotimes (i 15) (setf (aref (arm-r c) i) 0))
    (setf (arm-vbase c) 0)
    (arm-reset c)
    (setf (arm-exc c) 0 (arm-irq-line c) 0 (arm-fiq-line c) 0 (arm-halted c) 0))
  nil)

(defun board-boot ()
  "the run's start: the direct boot of a card, or in lle the console's reset"
  (build-case (:services (direct-boot)) (t (cold-boot)))
  nil)

(defun board-load-say ()
  (build-case (:services (card-load-say))
              (t (say 1 "nds: from the reset, on the BIOSes and the firmware given; the card slot is empty")))
  nil)
