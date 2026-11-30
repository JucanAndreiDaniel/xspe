;;;; disc.lisp - PS1 disc images: CUE sheets with their BIN tracks, raw sectors, the ISO 9660 file system.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A PS1 disc is a CD-ROM XA ([ECMA130]; [PSXSPX] "CDROM Disk Format"):
;;;; sectors of 2352 bytes, 75 a second, addressed by absolute sector
;;;; number (LBA 0 is 00:00:00; the first track's data starts at 00:02:00,
;;;; LBA 150). A data sector of Mode 2 Form 1 is 12 sync bytes, a 4-byte
;;;; header (minute, second, sector in BCD, mode), an 8-byte subheader
;;;; (file, channel, submode, coding info, twice), 2048 bytes of user data
;;;; and EDC/ECC; Form 2 has 2324 bytes of data (XA-ADPCM audio, video);
;;;; an audio track's sectors are 588 stereo 16-bit samples at 44.1 kHz.
;;;;
;;;; An image is a CUE sheet whose FILE lines name raw (2352-byte sector)
;;;; BIN files, each with TRACK n MODE2/2352, MODE1/2352 or AUDIO and their
;;;; INDEX lines (as Redump makes them: one file a track), or a single raw
;;;; BIN, or an ISO of 2048-byte sectors. (disc-open i) opens command-line
;;;; argument I; (disc-read-sector lba ea) reads absolute sector LBA, raw,
;;;; to guest EA (the flat memory past the PS1's: the staging area); the
;;;; ISO 9660 reader of src/lib/iso.lisp reads user data through ISO-READ,
;;;; defined again here: LBAs there are the file system's (sector 0 is
;;;; absolute 150).

(in-package :sys.ps1)

(defconstant disc-max-tracks 99)
(defconstant raw-sector 2352)

(declaim (type u32 *disc-tracks* *disc-sector-buf* *disc-end*)
         (type u8 *disc-open* *disc-iso*)
         (type (simple-array (signed-byte 32) (100)) *disc-file*)
         (type (simple-array (unsigned-byte 32) (100)) *disc-start* *disc-file-base* *disc-index0*)
         (type (simple-array (unsigned-byte 8) (100)) *disc-type*))
(defparameter *disc-tracks* 0)         ; tracks 1..*disc-tracks*
(defparameter *disc-open* 0)           ; 1: a disc is in the drive
(defparameter *disc-iso* 0)            ; 1: the image has 2048-byte sectors (an ISO)
(defparameter *disc-end* 0)            ; the absolute LBA after the last sector (the lead-out)
(defparameter *disc-sector-buf* 0)     ; a raw sector in staging memory
;; per track (index 1..99): the host file, the absolute LBA of its INDEX 01
;; (its start) and of INDEX 00 (its pregap), the absolute LBA of the
;; file's first sector, the type (0 Mode 2, 1 Mode 1, 2 audio)
(defparameter *disc-file* (make-array 100 :element-type '(signed-byte 32) :initial-element -1))
(defparameter *disc-start* (make-array 100 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *disc-index0* (make-array 100 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *disc-file-base* (make-array 100 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *disc-type* (make-array 100 :element-type '(unsigned-byte 8) :initial-element 0))

(defun disc-track-start (n) (declare (type u32 n)) (aref *disc-start* (min n 99)))
(defun disc-track-type (n) (declare (type u32 n)) (aref *disc-type* (min n 99)))
(defun disc-end-lba () *disc-end*)

;;; ---- CUE sheets --------------------------------------------------------------------------

(defun cue-skip-space (p end)
  (declare (type u32 p end))
  (loop while (and (< p end) (or (= (mem-read 8 p) 32) (= (mem-read 8 p) 9))) do (setq p (+ p 1)))
  p)

(defun cue-word-end (p end)
  (declare (type u32 p end))
  (loop while (and (< p end) (> (mem-read 8 p) 32)) do (setq p (+ p 1)))
  p)

(defun cue-line-end (p end)
  (declare (type u32 p end))
  (loop while (and (< p end) (/= (mem-read 8 p) 10) (/= (mem-read 8 p) 13)) do (setq p (+ p 1)))
  p)

(defun cue-number (p end)
  "the decimal number at P -> its value (digits up to END or a non-digit)"
  (declare (type u32 p end))
  (let ((v 0))
    (declare (type u32 v))
    (loop while (and (< p end) (>= (mem-read 8 p) 48) (<= (mem-read 8 p) 57)) do
      (setq v (+ (* v 10) (- (mem-read 8 p) 48)) p (+ p 1)))
    v))

(defun cue-msf (p end)
  "mm:ss:ff at P -> sectors"
  (declare (type u32 p end))
  (let* ((m (cue-number p end)) (q (+ p 3)) (s (cue-number q end)) (f (cue-number (+ q 3) end)))
    (+ (* (+ (* m 60) s) 75) f)))

(defmacro word-is (p s)
  "T when the bytes at P are the literal S, case ignored"
  (let ((e (gensym "P")))
    `(let ((,e ,p))
       (and ,@(loop for c across s for k from 0
                    collect `(= (upcase8 (mem-read 8 (+ ,e ,k))) ,(char-code (char-upcase c))))))))

(defun disc-open-file (dir dlen name nlen path)
  "open DIR (DLEN bytes, the CUE's directory with its /) + NAME as a host file; PATH is scratch"
  (declare (type u32 dir dlen name nlen path))
  (guest-move path dir dlen)
  (guest-move (+ path dlen) name nlen)
  (host-file-open path (+ dlen nlen)))

(defun disc-parse-cue (cue len dir dlen)
  "the CUE sheet of LEN bytes at CUE; its files relative to DIR -> 0 or an error"
  (declare (type u32 cue len dir dlen))
  (let ((p cue) (end (+ cue len)) (file -1) (base 0) (track 0) (path (stage-alloc 4096)))
    (declare (type u32 p end base track path) (type s32 file))
    (loop while (< p end) do
      (let* ((s (cue-skip-space p end)) (e (cue-line-end s end)))
        (cond
          ((word-is s "FILE ")
           ;; the next file starts where the last one ends
           (when (>= file 0)
             (setq base (+ base (floor (host-file-size file) raw-sector))))
           (let* ((q (cue-skip-space (+ s 5) e)) (nstart (if (= (mem-read 8 q) 34) (+ q 1) q))
                  (nend nstart))
             (declare (type u32 q nstart nend))
             (if (= (mem-read 8 q) 34)
                 (loop while (and (< nend e) (/= (mem-read 8 nend) 34)) do (setq nend (+ nend 1)))
                 (setq nend (cue-word-end nstart e)))
             (setq file (disc-open-file dir dlen nstart (- nend nstart) path))
             (when (< file 0)
               (say 0 "disc: cannot open " (text nstart (- nend nstart)))
               (return-from disc-parse-cue fmt-e-io))))
          ((word-is s "TRACK ")
           (let ((q (cue-skip-space (+ s 6) e)))
             (setq track (min 99 (cue-number q e)))
             (let ((ty (cue-skip-space (cue-word-end q e) e)))
               (setf (aref *disc-file* track) file
                     (aref *disc-file-base* track) (+ 150 base)
                     (aref *disc-type* track) (cond ((word-is ty "AUDIO") 2) ((word-is ty "MODE1") 1) (t 0))))
             (setq *disc-tracks* (max *disc-tracks* track))))
          ((word-is s "INDEX ")
           (let* ((q (cue-skip-space (+ s 6) e)) (n (cue-number q e))
                  (at (+ 150 base (cue-msf (cue-skip-space (cue-word-end q e) e) e))))
             (when (> track 0)
               (when (= n 1) (setf (aref *disc-start* track) at))
               (when (= n 0) (setf (aref *disc-index0* track) at))))))
        (setq p (+ e 1))))
    (when (>= file 0)
      (setq *disc-end* (+ 150 base (floor (host-file-size file) raw-sector))))
    ;; a track without INDEX 00 has no pregap in its file
    (loop for i from 1 to *disc-tracks* do
      (when (= (aref *disc-index0* i) 0)
        (setf (aref *disc-index0* i) (aref *disc-start* i))))
    (if (= *disc-tracks* 0) fmt-e-format 0)))

(defun disc-open (i)
  "open command-line argument I: a .cue, a raw .bin or a 2048-byte .iso -> 0 or an error"
  (declare (type u32 i))
  (let* ((name (stage-alloc 4096)) (len (host-arg i name 4000)))
    (setq *disc-sector-buf* (stage-alloc raw-sector) *disc-tracks* 0 *disc-open* 0 *disc-iso* 0)
    (when (< len 0) (return-from disc-open fmt-e-io))
    (let ((h (host-file-open name len)))
      (when (< h 0)
        (say 0 "disc: cannot open " (text name len))
        (return-from disc-open fmt-e-io))
      (if (and (> len 4) (= (upcase8 (mem-read 8 (+ name len -1))) 69)        ; ".cue"
               (= (upcase8 (mem-read 8 (+ name len -2))) 85)
               (= (upcase8 (mem-read 8 (+ name len -3))) 67)
               (= (mem-read 8 (+ name len -4)) 46))
          (let* ((size (min 65536 (max 0 (host-file-size h)))) (cue (stage-alloc (+ size 1)))
                 (dlen len))
            (declare (type u32 dlen))
            (host-file-read h 0 cue size)
            (host-file-close h)
            (loop while (and (> dlen 0) (/= (mem-read 8 (+ name dlen -1)) 47)) do (setq dlen (- dlen 1)))
            (let ((r (disc-parse-cue cue size name dlen)))
              (unless (= r 0) (return-from disc-open r))))
          ;; one raw track, or an ISO: 2048-byte sectors when the volume
          ;; descriptor is at 16 * 2048
          (let ((size (max 0 (host-file-size h))))
            (host-file-read h (* 16 2048) *disc-sector-buf* 8)
            (setq *disc-iso* (if (and (= (mem-read 8 *disc-sector-buf*) 1)
                                      (= (mem-read 8 (+ *disc-sector-buf* 1)) 67))        ; "\1CD001"
                                 1 0)
                  *disc-tracks* 1)
            (setf (aref *disc-file* 1) h (aref *disc-start* 1) 150 (aref *disc-index0* 1) 150
                  (aref *disc-file-base* 1) 150 (aref *disc-type* 1) 0)
            (setq *disc-end* (+ 150 (floor size (if (= *disc-iso* 1) 2048 raw-sector)))))))
    (setq *disc-open* 1)
    0))

;;; ---- sectors -------------------------------------------------------------------------------

(defun disc-track-of (lba)
  "the track whose sectors (pregap included) hold absolute LBA, 0 for none"
  (declare (type u32 lba))
  (let ((n 0))
    (declare (type u32 n))
    (loop for i from 1 to *disc-tracks* do
      (when (>= lba (aref *disc-index0* i)) (setq n i)))
    n))

(defun bcd (v)
  (declare (type u32 v))
  (+ (* 16 (floor (mod v 100) 10)) (mod v 10)))

(defun disc-read-sector (lba ea)
  "absolute sector LBA, 2352 raw bytes, to guest EA -> its track, 0 when
   none holds it (the bytes are then zero)"
  (declare (type u32 lba ea))
  (let ((tr (disc-track-of lba)))
    (if (or (= tr 0) (>= lba *disc-end*) (< (aref *disc-file* tr) 0))
        (progn (guest-zero ea raw-sector) 0)
        (let ((h (aref *disc-file* tr)) (rel (- lba (aref *disc-file-base* tr))))
          (if (= *disc-iso* 1)
              ;; an ISO's sector made raw: sync, header (Mode 2), subheader of Form 1, data
              (progn
                (guest-zero ea 24)
                (dotimes (k 10) (mem-write 8 (+ ea 1 k) #xFF))
                (mem-write 8 (+ ea 12) (bcd (floor lba 4500)))
                (mem-write 8 (+ ea 13) (bcd (mod (floor lba 75) 60)))
                (mem-write 8 (+ ea 14) (bcd (mod lba 75)))
                (mem-write 8 (+ ea 15) 2)
                (mem-write 8 (+ ea 18) 8) (mem-write 8 (+ ea 22) 8)
                (host-file-read h (* rel 2048) (+ ea 24) 2048))
              (host-file-read h (* rel raw-sector) ea raw-sector))
          tr))))

(defun disc-read-user (lba ea)
  "the 2048 user bytes of data sector LBA (absolute) to EA: from byte 24
   (Mode 2 Form 1) or 16 (Mode 1)"
  (declare (type u32 lba ea))
  (let ((tr (disc-read-sector lba *disc-sector-buf*)))
    (guest-move ea (+ *disc-sector-buf* (if (and (> tr 0) (= (aref *disc-type* tr) 1)) 16 24)) 2048)
    nil))

;; the ISO 9660 reader's sectors are the file system's: absolute LBA - 150
(defun iso-read (lba n ea)
  "read N bytes from file-system sector LBA on to EA, whole sectors"
  (declare (type u32 lba n ea))
  (dotimes (i (ceiling n iso-sector))
    (disc-read-user (+ lba 150 i) (+ ea (* i iso-sector))))
  0)

(defun disc-root ()
  "the primary volume descriptor (file-system sector 16): the root
   directory for iso-lookup -> 0 or an error"
  (setq *iso-buf* (stage-alloc 4096))
  (iso-read 16 iso-sector *iso-buf*)
  (unless (and (= (mem-read 8 *iso-buf*) 1) (bytes= (+ *iso-buf* 1) "CD001"))
    (return-from disc-root fmt-e-format))
  (setq *iso-root-lba* (mem-read 32 (+ *iso-buf* 156 6))
        *iso-root-size* (mem-read 32 (+ *iso-buf* 156 14)))
  0)
