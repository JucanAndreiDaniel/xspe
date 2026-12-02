;; lowering: a loop gathering N bytes big-endian from a byte array, wrapping
;; at its end (an SPU local store's load), becomes one load where it does not
;; wrap (be_gather_rewrite, lower.c); against the same gather written so that
;; it is not matched, for every start (some past the array's end) and every N
;; from 0 to 16, into a 128-bit and a 32-bit value
(in-package :core)
(declaim (type (simple-array (unsigned-byte 8) (64)) *gather-bytes*))
(defvar *gather-bytes* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))

(defun gather (base n)
  "matched: N bytes from BASE, wrapping at 64"
  (declare (type (unsigned-byte 32) base) (type (unsigned-byte 5) n))
  (let ((v 0))
    (declare (type (unsigned-byte 128) v))
    (dotimes (i n)
      (setq v (wrap 128 (logior (ash v 8) (aref *gather-bytes* (logand (+ base i) 63))))))
    v))

(defun gather-ref (base n)
  "not matched (+ for logior): the same bytes"
  (declare (type (unsigned-byte 32) base) (type (unsigned-byte 5) n))
  (let ((v 0))
    (declare (type (unsigned-byte 128) v))
    (dotimes (i n)
      (setq v (wrap 128 (+ (ash v 8) (aref *gather-bytes* (logand (+ base i) 63))))))
    v))

(defun gather32 (seed base n)
  "matched, into 32 bits after SEED: the bytes past the 4th push SEED's out"
  (declare (type (unsigned-byte 32) seed base) (type (unsigned-byte 5) n))
  (let ((v seed))
    (declare (type (unsigned-byte 32) v))
    (dotimes (i n)
      (setq v (wrap 32 (logior (ash v 8) (aref *gather-bytes* (logand (+ i base) 63))))))
    v))

(defun gather32-ref (seed base n)
  (declare (type (unsigned-byte 32) seed base) (type (unsigned-byte 5) n))
  (let ((v seed))
    (declare (type (unsigned-byte 32) v))
    (dotimes (i n)
      (setq v (wrap 32 (+ (ash v 8) (aref *gather-bytes* (logand (+ i base) 63))))))
    v))

(define-entry main "main" ()
  (dotimes (i 64) (setf (aref *gather-bytes* i) (wrap 8 (+ (* 37 i) 11))))
  (let ((ok 0) (bad 0))
    (declare (type (unsigned-byte 32) ok bad))
    (dotimes (base 80)
      (dotimes (n 17)
        (if (and (= (gather base n) (gather-ref base n))
                 (= (gather32 #xA1B2C3D4 base n) (gather32-ref #xA1B2C3D4 base n)))
            (setq ok (+ ok 1))
            (setq bad (+ bad 1)))))
    (host-write-string "gathers equal ") (host-write-udec ok) (host-write-string ", different ")
    (host-write-udec bad) (host-newline)
    (host-write-string "64..79 from 60: ") (host-write-hex (wrap 64 (ash (gather 60 16) -64)) 16)
    (host-write-hex (wrap 64 (gather 60 16)) 16) (host-newline))
  nil)
