;;;; card.lisp - memory cards: 128 KiB of 128-byte frames, read and written through SIO0.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Controllers and Memory Cards": "Memory Card Read/Write
;;;; Commands" (after the address byte 81h: 52h "R" read a frame, 57h "W"
;;;; write one, 53h "S" get the ID; the FLAG byte, bit 3 set until the first
;;;; write: "new card"; IDs 5Ah 5Dh, acknowledges 5Ch 5Dh, the checksum (MSB
;;;; xor LSB xor the data), the end byte 47h "G" good, 4Eh bad checksum, FFh
;;;; bad frame) and "Memory Card Data Format" (a blank card: the header frame
;;;; "MC", fifteen free directory frames A0h, twenty broken-sector frames
;;;; FFFFFFFFh, the write test frame 63 as frame 0; each with its checksum at
;;;; 7Fh). With --cards the two cards are the files ps1/card1.mcd and
;;;; ps1/card2.mcd of the platform's file system root (KIT_FS_ROOT; made
;;;; blank when absent), written back a frame at a time; without, no card
;;;; answers (the default: a run then never depends on files).

(in-package :sys.ps1)

(defconstant card-bytes #x20000)

(declaim (type (simple-array (unsigned-byte 8) (262144)) *card-data*)
         (type (simple-array (unsigned-byte 8) (2)) *card-on* *card-flag*)
         (type u32 *card-buf*))
(defparameter *card-data* (make-array 262144 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *card-on* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *card-flag* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 8))
(defparameter *card-buf* 0)             ; staging: a path, a frame

;; the platform's guest file system (unix: below KIT_FS_ROOT; the same
;; host functions as the PS3's, src/sys/ps3/lv2/hosts.lisp, declared again)
(defhost host-fs-open ((path u32) (len u32) (flags u32)) s32 -1)
(defhost host-fs-close ((h u32)) s32 0)
(defhost host-fs-read ((h u32) (ea u32) (n u64)) s64 0)
(defhost host-fs-write ((h u32) (ea u32) (n u64)) s64 n)
(defhost host-fs-seek ((h u32) (off s64) (whence u32)) s64 off)
(defhost host-fs-mkdir ((path u32) (len u32)) s32 0)

(defun card-path (port)
  "\"/ps1/cardN.mcd\" in staging -> its length"
  (declare (type u8 port))
  (let ((n (put-literal *card-buf* "/ps1/card1.mcd")))
    (mem-write 8 (+ *card-buf* 9) (+ 49 port))
    n))

(defun card-frame-checksum (port frame)
  (declare (type u8 port) (type u32 frame))
  (let ((x 0) (b (+ (* port card-bytes) (* frame 128))))
    (declare (type u8 x))
    (dotimes (i 127) (setq x (logxor x (aref *card-data* (+ b i)))))
    (setf (aref *card-data* (+ b 127)) x))
  nil)

(defun card-format (port)
  "a blank card in slot PORT"
  (declare (type u8 port))
  (let ((b (* port card-bytes)))
    (dotimes (i card-bytes) (setf (aref *card-data* (+ b i)) 0))
    (setf (aref *card-data* b) 77 (aref *card-data* (+ b 1)) 67)          ; "MC"
    (card-frame-checksum port 0)
    (loop for f from 1 to 15 do
      (let ((o (+ b (* f 128))))
        (setf (aref *card-data* o) #xA0 (aref *card-data* (+ o 8)) #xFF (aref *card-data* (+ o 9)) #xFF)
        (card-frame-checksum port f)))
    (loop for f from 16 to 35 do
      (let ((o (+ b (* f 128))))
        (dotimes (k 4) (setf (aref *card-data* (+ o k)) #xFF))
        (setf (aref *card-data* (+ o 8)) #xFF (aref *card-data* (+ o 9)) #xFF)
        (card-frame-checksum port f)))
    (dotimes (i 128) (setf (aref *card-data* (+ b (* 63 128) i)) (aref *card-data* (+ b i)))))
  nil)

(defun card-open (port)
  "insert card PORT from its file (made blank when there is none)"
  (declare (type u8 port))
  (when (= *card-buf* 0) (setq *card-buf* (stage-alloc 256)))
  (put-literal *card-buf* "/ps1")
  (host-fs-mkdir *card-buf* 4)
  (let* ((len (card-path port)) (h (host-fs-open *card-buf* len 0)) (data (stage-alloc card-bytes)))
    (if (and (>= h 0) (= (host-fs-read h data card-bytes) card-bytes))
        (dotimes (i card-bytes) (setf (aref *card-data* (+ (* port card-bytes) i)) (mem-read 8 (+ data i))))
        (progn
          (card-format port)
          (let ((w (host-fs-open *card-buf* (card-path port) #o101)))    ; write, create
            (when (>= w 0)
              (dotimes (i card-bytes) (mem-write 8 (+ data i) (aref *card-data* (+ (* port card-bytes) i))))
              (host-fs-write w data card-bytes)
              (host-fs-close w)))))
    (when (>= h 0) (host-fs-close h)))
  (setf (aref *card-on* port) 1 (aref *card-flag* port) 8)
  nil)

(defun card-save-frame (port frame)
  "frame FRAME of card PORT back to its file"
  (declare (type u8 port) (type u32 frame))
  (let ((h (host-fs-open *card-buf* (card-path port) 1)))
    (when (>= h 0)
      (let ((data (+ *card-buf* 64)))
        (dotimes (i 128) (mem-write 8 (+ data i) (aref *card-data* (+ (* port card-bytes) (* frame 128) i))))
        (host-fs-seek h (* frame 128) 0)
        (host-fs-write h data 128))
      (host-fs-close h)))
  nil)

;;; ---- the SIO sequences --------------------------------------------------------------------

(declaim (type u32 *mc-cmd* *mc-addr* *mc-chk* *mc-port*))
(defparameter *mc-cmd* 0)
(defparameter *mc-addr* 0)
(defparameter *mc-chk* 0)
(defparameter *mc-port* 0)

(defun card-answer (port step b)
  "card PORT's answer to byte B at STEP (1: the command) of its sequence ->
   the byte + 256 when it acknowledges"
  (declare (type u8 port) (type u32 step b))
  (let ((base (* port card-bytes)))
    (if (= step 1)
        (progn (setq *mc-cmd* b *mc-port* port) (+ 256 (aref *card-flag* port)))
        (case *mc-cmd*
          (#x52                                   ; read
           (cond ((= step 2) (+ 256 #x5A))
                 ((= step 3) (+ 256 #x5D))
                 ((= step 4) (setq *mc-addr* (ash (logand b 3) 8)) (+ 256 0))
                 ((= step 5) (setq *mc-addr* (logior *mc-addr* b)) (+ 256 (ash *mc-addr* -8)))
                 ((= step 6) (+ 256 #x5C))
                 ((= step 7) (+ 256 #x5D))
                 ((= step 8) (setq *mc-chk* (logxor (ash *mc-addr* -8) (logand *mc-addr* #xFF)))
                  (+ 256 (ash *mc-addr* -8)))
                 ((= step 9) (+ 256 (logand *mc-addr* #xFF)))
                 ((< step 138) (let ((d (aref *card-data* (+ base (* 128 (logand *mc-addr* #x3FF)) (- step 10)))))
                                 (setq *mc-chk* (logxor *mc-chk* d))
                                 (+ 256 d)))
                 ((= step 138) (+ 256 *mc-chk*))
                 (t #x47)))
          (#x57                                   ; write
           (cond ((= step 2) (+ 256 #x5A))
                 ((= step 3) (+ 256 #x5D))
                 ((= step 4) (setq *mc-addr* (ash (logand b 3) 8) *mc-chk* b) (+ 256 0))
                 ((= step 5) (setq *mc-addr* (logior *mc-addr* b) *mc-chk* (logxor *mc-chk* b)) (+ 256 0))
                 ((< step 134) (setf (aref *card-data* (+ base (* 128 (logand *mc-addr* #x3FF)) (- step 6))) b)
                  (setq *mc-chk* (logxor *mc-chk* b))
                  (+ 256 0))
                 ((= step 134) (setq *mc-chk* (logxor *mc-chk* b)) (+ 256 0))
                 ((= step 135) (+ 256 #x5C))
                 ((= step 136) (+ 256 #x5D))
                 (t (setf (aref *card-flag* port) 0)
                    (card-save-frame port (logand *mc-addr* #x3FF))
                    (if (= *mc-chk* 0) #x47 #x4E))))
          (#x53                                   ; get ID
           (case step
             (2 (+ 256 #x5A)) (3 (+ 256 #x5D)) (4 (+ 256 #x5C)) (5 (+ 256 #x5D))
             (6 (+ 256 4)) (7 (+ 256 0)) (8 (+ 256 0)) (t #x80)))
          (t #xFF)))))
