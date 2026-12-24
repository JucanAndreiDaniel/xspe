;;;; gdrom.lisp - Sega Dreamcast GD-ROM ATA/SPI interface (005F7000h) and G1 DMA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dreamcast)

;;; ---------------------------------------------------------------------------
;;; State variables
;;; ---------------------------------------------------------------------------

(declaim (type (simple-array u8 (2048)) *gd-pio-buf*))
(defparameter *gd-pio-buf* (make-array 2048 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u16 (6)) *gd-pkt*))
(defparameter *gd-pkt* (make-array 6 :element-type 'u16 :initial-element 0))

(declaim (type u8 *gd-pkt-pos*))
(defparameter *gd-pkt-pos* 0)

(declaim (type u8 *gd-wait-pkt*))
(defparameter *gd-wait-pkt* 0)

(declaim (type u32 *gd-pio-len*))
(defparameter *gd-pio-len* 0)

(declaim (type u32 *gd-pio-pos*))
(defparameter *gd-pio-pos* 0)

(declaim (type u8 *gd-status*))
(defparameter *gd-status* #x50)

(declaim (type u8 *gd-ireason*))
(defparameter *gd-ireason* 0)

(declaim (type u8 *gd-error*))
(defparameter *gd-error* 0)

(declaim (type u8 *gd-features*))
(defparameter *gd-features* 0)

(declaim (type u8 *gd-sectcnt*))
(defparameter *gd-sectcnt* 0)

(declaim (type u8 *gd-sectnum*))
(defparameter *gd-sectnum* #x11)

(declaim (type u16 *gd-byctl*))
(defparameter *gd-byctl* 0)

(declaim (type u8 *gd-drvsel*))
(defparameter *gd-drvsel* #xA0)

(declaim (type u32 *gd-dma-fad*))
(defparameter *gd-dma-fad* 150)

(declaim (type u32 *gd-dma-secs*))
(defparameter *gd-dma-secs* 0)

;;; ---------------------------------------------------------------------------
;;; gdrom-reset - zero all buffers and state, restore defaults
;;; ---------------------------------------------------------------------------

(defun gdrom-reset ()
  "Reset GD-ROM controller state to power-on defaults."
  (dotimes (i 2048)
    (setf (aref *gd-pio-buf* i) 0))
  (dotimes (i 6)
    (setf (aref *gd-pkt* i) 0))
  (setf *gd-pkt-pos* 0)
  (setf *gd-wait-pkt* 0)
  (setf *gd-pio-len* 0)
  (setf *gd-pio-pos* 0)
  (setf *gd-status* #x50)
  (setf *gd-ireason* 0)
  (setf *gd-error* 0)
  (setf *gd-features* 0)
  (setf *gd-sectcnt* 0)
  (setf *gd-sectnum* #x11)
  (setf *gd-byctl* 0)
  (setf *gd-drvsel* #xA0)
  (setf *gd-dma-fad* 150)
  (setf *gd-dma-secs* 0)
  nil)

;;; ---------------------------------------------------------------------------
;;; gdrom-read-sector - load one 2048-byte sector from disc image into PIO buf
;;; ---------------------------------------------------------------------------

(defun gdrom-read-sector (fad)
  "Read a single GD-ROM sector at FAD into *gd-pio-buf*."
  (declare (type u32 fad))
  (if (= *dc-disc-open* 1)
      (progn
        (dc-disc-read-sector fad *dc-disc-buf*)
        (dotimes (i 2048)
          (setf (aref *gd-pio-buf* i) (mem-read 8 (+ *dc-disc-buf* i)))))
      (let* ((adj-fad (if (>= fad 150) (- fad 150) fad))
             (offset (logand (* adj-fad 2048) #x007FFFFF)))
        (if (< offset *disc-size*)
            (let* ((remaining (- *disc-size* offset))
                   (copy-len (if (< remaining 2048) remaining 2048)))
              (dotimes (i copy-len)
                (setf (aref *gd-pio-buf* i)
                      (mem-read 8 (+ +gd-buf+ offset i))))
              (dotimes (i (- 2048 copy-len))
                (setf (aref *gd-pio-buf* (+ copy-len i)) 0)))
          ;; Offset beyond disc image: zero-fill entire buffer
          (dotimes (i 2048)
            (setf (aref *gd-pio-buf* i) 0)))))
  (setf *gd-sectors-read* (+ *gd-sectors-read* 1))
  nil)

;;; ---------------------------------------------------------------------------
;;; gdrom-start-pio - begin a PIO data transfer of nbytes
;;; ---------------------------------------------------------------------------

(defun gdrom-start-pio (nbytes)
  "Start a GD-ROM PIO transfer of NBYTES bytes."
  (declare (type u32 nbytes))
  (setf *gd-pio-len* nbytes)
  (setf *gd-pio-pos* 0)
  (setf *gd-byctl* nbytes)
  ;; IO=1, CoD=0 -> ireason = 2
  (setf *gd-ireason* 2)
  ;; DRDY | DSC | DRQ = #x50 | #x08 = #x58
  (setf *gd-status* #x58)
  (holly-raise-ext +ist-ext-gdrom+)
  nil)

;;; ---------------------------------------------------------------------------
;;; gdrom-exec-spi - decode and execute one SPI command packet
;;; ---------------------------------------------------------------------------

(defun gdrom-exec-spi ()
  "Execute the SPI command assembled in *gd-pkt*."
  (let* ((cmd-byte (logand (aref *gd-pkt* 0) #xFF))
         (cmd-high (ash (aref *gd-pkt* 0) -8)))
    (cond
      ;; TEST_UNIT_READY (0x00)
      ((= cmd-byte #x00)
       (setf *gd-status* #x50)
       (setf *gd-ireason* 3)
       (holly-raise-ext +ist-ext-gdrom+)
       nil)

      ;; REQUEST_SENSE (0x10) - return disc format info
      ((= cmd-byte #x10)
       ;; Zero first 10 bytes then fill sense data
       (dotimes (i 10)
         (setf (aref *gd-pio-buf* i) 0))
       ;; byte0 = #x01 (PAUSE), byte1 = #x10 (GD format)
       (setf (aref *gd-pio-buf* 0) #x01)
       (setf (aref *gd-pio-buf* 1) #x10)
       ;; bytes 2..4 = FAD 150 = #x96, LE: byte2=#x96 byte3=#x00 byte4=#x00
       ;; Actually spec says bytes 2..4 = #x00 #x00 #x96 (big-endian FAD)
       (setf (aref *gd-pio-buf* 2) #x00)
       (setf (aref *gd-pio-buf* 3) #x00)
       (setf (aref *gd-pio-buf* 4) #x96)
       ;; bytes 5..9 remain zero
       (gdrom-start-pio 10)
       nil)

      ;; REQUEST_MODE (0x11) - return 32-byte mode page
      ((= cmd-byte #x11)
       (dotimes (i 32)
         (setf (aref *gd-pio-buf* i) 0))
       ;; Inquiry/version string at offset 0x10 ("SEGA GD-ROM     ")
       (setf (aref *gd-pio-buf* 16) 83 (aref *gd-pio-buf* 17) 69
             (aref *gd-pio-buf* 18) 71 (aref *gd-pio-buf* 19) 65
             (aref *gd-pio-buf* 20) 32 (aref *gd-pio-buf* 21) 71
             (aref *gd-pio-buf* 22) 68 (aref *gd-pio-buf* 23) 45)
       (gdrom-start-pio 32)
       nil)

      ;; SET_MODE (0x12) - accept mode parameters and complete
      ((= cmd-byte #x12)
       (setf *gd-status* #x50)
       (setf *gd-ireason* 3)
       (holly-raise-ext +ist-ext-gdrom+)
       nil)

      ;; GET_SES (0x15) - return 6-byte session info
      ((= cmd-byte #x15)
       (let* ((ses (logand (aref *gd-pkt* 1) #xFF))
              (fad (cond ((= ses 0) *dc-disc-end*)
                         ((= ses 1) 150)
                         (t (aref *dc-tr-fad* (max 1 *dc-disc-hd-start*)))))
              (tr (cond ((= ses 0) 2)
                        ((= ses 1) 1)
                        (t (max 1 *dc-disc-hd-start*)))))
         (declare (type u32 ses fad tr))
         (setf (aref *gd-pio-buf* 0) #x02
               (aref *gd-pio-buf* 1) 0
               (aref *gd-pio-buf* 2) (wrap 8 tr)
               (aref *gd-pio-buf* 3) (ldb (byte 8 16) fad)
               (aref *gd-pio-buf* 4) (ldb (byte 8 8) fad)
               (aref *gd-pio-buf* 5) (ldb (byte 8 0) fad)))
       (gdrom-start-pio 6)
       nil)

      ;; CD_PLAY (0x20) - start CDDA playback over FAD range
      ((= cmd-byte #x20)
       (let* ((b2 (logand (aref *gd-pkt* 1) #xFF))
              (b3 (ash (aref *gd-pkt* 1) -8))
              (b4 (logand (aref *gd-pkt* 2) #xFF))
              (sfad (logior (ash b2 16) (ash b3 8) b4))
              (b8 (logand (aref *gd-pkt* 4) #xFF))
              (b9 (ash (aref *gd-pkt* 4) -8))
              (b10 (logand (aref *gd-pkt* 5) #xFF))
              (efad (logior (ash b8 16) (ash b9 8) b10)))
         (declare (type u32 b2 b3 b4 sfad b8 b9 b10 efad))
         (setq *cdda-start* sfad *cdda-fad* sfad
               *cdda-end* (if (> efad sfad) efad *dc-disc-end*)
               *cdda-repeat* (logand (ash (aref *gd-pkt* 3) -8) #xF)
               *cdda-pos* 588
               *cdda-playing* (if (= *dc-disc-open* 1) 1 0)))
       (setf *gd-status* #x50 *gd-ireason* 3)
       (holly-raise-ext +ist-ext-gdrom+)
       nil)

      ;; CD_SEEK (0x21) - pause/stop/seek CDDA
      ((= cmd-byte #x21)
       (let ((ptype (logand cmd-high #xF)))
         (declare (type u32 ptype))
         (cond ((= ptype 3) (setq *cdda-playing* 2))
               ((= ptype 4) (when (= *cdda-playing* 2) (setq *cdda-playing* 1)))
               (t (setq *cdda-playing* 0 *cdda-pos* 588))))
       (setf *gd-status* #x50 *gd-ireason* 3)
       (holly-raise-ext +ist-ext-gdrom+)
       nil)

      ;; GET_SCD (0x40) - return 14-byte subchannel Q audio status
      ((= cmd-byte #x40)
       (dotimes (i 14) (setf (aref *gd-pio-buf* i) 0))
       (setf (aref *gd-pio-buf* 1) (case *cdda-playing* (1 #x11) (2 #x12) (3 #x13) (t #x15))
             (aref *gd-pio-buf* 4) #x01
             (aref *gd-pio-buf* 5) (wrap 8 (max 1 (dc-disc-track-of *cdda-fad*)))
             (aref *gd-pio-buf* 6) 1
             (aref *gd-pio-buf* 8) (ldb (byte 8 16) *cdda-fad*)
             (aref *gd-pio-buf* 9) (ldb (byte 8 8) *cdda-fad*)
             (aref *gd-pio-buf* 10) (ldb (byte 8 0) *cdda-fad*))
       (gdrom-start-pio 14)
       nil)

      ;; GET_TOC (0x14) - return 408-byte Table of Contents
      ((= cmd-byte #x14)
       (if (= *dc-disc-open* 1)
           (let ((ses (logand cmd-high 1)))
             (declare (type u32 ses))
             (dc-disc-fill-toc ses *dc-disc-buf*)
             (dotimes (i 408)
               (setf (aref *gd-pio-buf* i) (mem-read 8 (+ *dc-disc-buf* i)))))
           (progn
             ;; Zero entire 408 bytes
             (dotimes (i 408)
               (setf (aref *gd-pio-buf* i) 0))
             ;; Track 1 entry at offset 0: start FAD = 150 (#x96), ctrl=4, track#=1
             (setf (aref *gd-pio-buf* 0) #x96)
             (setf (aref *gd-pio-buf* 1) #x00)
             (setf (aref *gd-pio-buf* 2) #x01)
             (setf (aref *gd-pio-buf* 3) #x41)
             ;; Lead-out track entry at offset 99*4 = 396
             (setf (aref *gd-pio-buf* (+ (* 99 4) 0)) #x96)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 1)) #x00)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 2)) #x01)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 3)) #x41)
             ;; First/last session info at offset 99*4+4 = 400
             (setf (aref *gd-pio-buf* (+ (* 99 4) 4)) #x00)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 5)) #x00)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 6)) #x01)
             (setf (aref *gd-pio-buf* (+ (* 99 4) 7)) #x01)))
       (gdrom-start-pio 408)
       nil)

      ;; CD_READ (0x30) - read sectors via DMA or PIO
      ((= cmd-byte #x30)
       (let* ((b2 (logand (aref *gd-pkt* 1) #xFF))
              (b3 (ash (aref *gd-pkt* 1) -8))
              (b4 (logand (aref *gd-pkt* 2) #xFF))
              (fad (logior (ash b2 16) (ash b3 8) b4))
              (b8 (logand (aref *gd-pkt* 4) #xFF))
              (b9 (ash (aref *gd-pkt* 4) -8))
              (b10 (logand (aref *gd-pkt* 5) #xFF))
              (secs (logior (ash b8 16) (ash b9 8) b10)))
         (setf *gd-dma-fad* fad)
         ;; Ensure at least 1 sector
         (setf *gd-dma-secs* (if (< secs 1) 1 secs))
         ;; Check DMA mode: features bit 0 set
         (if (= (logand *gd-features* 1) 1)
             ;; DMA mode: set status, raise GD-ROM interrupt for G1 DMA
             (progn
               (setf *gd-status* #x50)
               (holly-raise-ext +ist-ext-gdrom+)
               nil)
           ;; PIO mode: read first sector and start PIO transfer
           (progn
             (gdrom-read-sector fad)
             (gdrom-start-pio 2048)
             nil))))

      ;; Sega check commands (0x70, 0x71)
      ((or (= cmd-byte #x70) (= cmd-byte #x71))
       (setf *gd-status* #x50)
       (setf *gd-ireason* 3)
       (holly-raise-ext +ist-ext-gdrom+)
       nil)

      ;; Unknown command: just set status and raise interrupt
      (t
       (setf *gd-status* #x50)
       (holly-raise-ext +ist-ext-gdrom+)
       nil))))

;;; ---------------------------------------------------------------------------
;;; gdrom-dma-start - G1 DMA transfer from GD-ROM buffer to Main RAM
;;; ---------------------------------------------------------------------------

(defun gdrom-dma-start ()
  "Perform GD-ROM G1 DMA transfer when *sb-gden* is active."
  (if (= *sb-gden* 1)
      (let* ((raw-len *sb-gdlen*)
             (len (logand raw-len #x00FFFFE0))
             (dst-off (logand *sb-gdstar* #x00FFFFFF))
             (dst-addr (+ +ram+ dst-off)))
        (declare (type u32 raw-len len dst-off dst-addr))
        (if (= *dc-disc-open* 1)
            (let ((secs (floor (+ len 2047) 2048))
                  (done 0))
              (declare (type u32 secs done))
              (dotimes (s secs)
                (dc-disc-read-sector (+ *gd-dma-fad* s) *dc-disc-buf*)
                (let ((take (min 2048 (- len done))))
                  (declare (type u32 take))
                  (dc-note-ram-range (logand (+ dst-off done) #x00FFFFFF) take)
                  (guest-move (+ +ram+ (logand (+ dst-off done) #x00FFFFFF)) *dc-disc-buf* take)
                  (setq done (+ done take)))))
            (let* ((adj-fad (if (>= *gd-dma-fad* 150) (- *gd-dma-fad* 150) *gd-dma-fad*))
                   (src-offset (logand (* adj-fad 2048) #x007FFFFF)))
              (declare (type u32 adj-fad src-offset))
              (dotimes (i len)
                (let* ((cur-src (logand (+ src-offset i) (- +gd-buf-size+ 1))))
                  (mem-write 8 (+ dst-addr i)
                             (mem-read 8 (+ +gd-buf+ cur-src)))))))
        (let ((sectors (ash len -11)))
          (declare (type u32 sectors))
          (setf *gd-sectors-read*
                (+ *gd-sectors-read* (if (< sectors 1) 1 sectors))))
        (setf *sb-gdst* 0)
        (setf *gd-status* #x50)
        (holly-raise-nrm +ist-gdrom-dma+))
      nil))

;;; ---------------------------------------------------------------------------
;;; The registers: the ATA task file at 005F7000h, 256 bytes
;;; ---------------------------------------------------------------------------

(defun gd-data-read ()
  "the next 16-bit little-endian word of the PIO buffer; the last one ends the transfer"
  (let* ((pos *gd-pio-pos*)
         (lo-byte (if (< pos 2048) (aref *gd-pio-buf* pos) 0))
         (hi-byte (if (and (< (+ pos 1) *gd-pio-len*) (< (+ pos 1) 2048))
                      (aref *gd-pio-buf* (+ pos 1))
                      0)))
    (declare (type u32 pos) (type u8 lo-byte hi-byte))
    (setf *gd-pio-pos* (+ pos 2))
    (when (>= *gd-pio-pos* *gd-pio-len*)
      (setf *gd-status* #x50)
      (setf *gd-ireason* 3)
      (holly-raise-ext +ist-ext-gdrom+))
    (logior lo-byte (ash hi-byte 8))))

(defun gd-data-write (v)
  "a 16-bit word of an SPI packet; the sixth runs the command"
  (declare (type u32 v))
  (when (= *gd-wait-pkt* 1)
    (let ((pos *gd-pkt-pos*))
      (setf (aref *gd-pkt* pos) (logand v #xFFFF))
      (setf *gd-pkt-pos* (+ pos 1))
      (when (= *gd-pkt-pos* 6)
        (setf *gd-wait-pkt* 0)
        (gdrom-exec-spi))))
  nil)

(defun gd-command (cmd)
  "an ATA command written to GD_COMMAND"
  (declare (type u32 cmd))
  (cond
    ;; PACKET (A0h): the SPI packet's words come next; DRDY | DSC | DRQ = 58h, CoD 1 IO 0
    ((= cmd #xA0)
     (setf *gd-wait-pkt* 1)
     (setf *gd-pkt-pos* 0)
     (setf *gd-status* #x58)
     (setf *gd-ireason* 1))
    ;; IDENTIFY_PACKET_DEVICE (08h), PACKET (EFh), STANDBY IMMEDIATE (ECh)
    ((or (= cmd #x08) (= cmd #xEF) (= cmd #xEC))
     (setf *gd-status* #x50)
     (setf *gd-ireason* 3)
     (holly-raise-ext +ist-ext-gdrom+))
    (t
     (setf *gd-status* #x50)
     (holly-raise-ext +ist-ext-gdrom+)))
  nil)

(defdevice gdrom :size #x100 :aligned t)
(defdevreg gdrom alt-status    #x18 :access :ro :read *gd-status*)
(defdevreg gdrom devctl        #x18 :access :wo :write ((when (logbitp 2 v) (gdrom-reset))))   ; bit 2: SRST
(defdevreg gdrom data-in       #x80 :access :ro :read (gd-data-read) :read-acts t)
(defdevreg gdrom data-out      #x80 :access :wo :write ((gd-data-write v)))
(defdevreg gdrom error         #x84 :access :ro :read *gd-error*)
(defdevreg gdrom features      #x84 :access :wo :place *gd-features* :keep #xFF)
(defdevreg gdrom ireason       #x88 :access :ro :read *gd-ireason*)
(defdevreg gdrom sector-count  #x88 :access :wo :place *gd-sectcnt* :keep #xFF)
(defdevreg gdrom sector-number #x8C :place *gd-sectnum* :keep #xFF)
(defdevreg gdrom byctl-lo      #x90 :place (ldb (byte 8 0) *gd-byctl*) :keep #xFF)
(defdevreg gdrom byctl-hi      #x94 :place (ldb (byte 8 8) *gd-byctl*) :keep #xFF)
(defdevreg gdrom drive-select  #x98 :place *gd-drvsel* :keep #xFF)
;; a read of the status clears the interrupt
(defdevreg gdrom status        #x9C :access :ro :read (progn (holly-clear-ext +ist-ext-gdrom+) *gd-status*) :read-acts t)
(defdevreg gdrom command       #x9C :access :wo :write ((gd-command (logand v #xFF))))
(define-device-access gdrom :read gdrom-read32 :write gdrom-write32)

