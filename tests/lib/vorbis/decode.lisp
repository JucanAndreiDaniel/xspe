;;;; decode.lisp - an Ogg Vorbis file through VORBIS-OGG-DECODE.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The command line: a mode and a file.
;;;; - f32, s16: the samples to stdout, interleaved and little-endian;
;;;; - info: a line of what the stream is and what was decoded;
;;;; - cut N FILE: that line for the file without its last N bytes;
;;;; - fuzz SEED FILE ROUNDS: each round changes bytes of a copy of the file
;;;;   (chosen by xorshift from SEED), puts the pages' CRCs right again so
;;;;   that the decoder sees the change, and decodes it.
;;;; Every stream must end: a trap, or more faults than a stream of the tests
;;;; can hold, fails. With guard.lisp before the decoder (vorbis_fuzz), an
;;;; access outside the file, the packet or the samples fails too, and so does
;;;; a floor with more posts than its row of the tables holds.

(in-package :lib.vorbis)

(defconstant +t-packet+ #x10000000)    ; wide
(defconstant +t-out+ #x20000000)       ; wide
(defconstant +t-cap+ #x1000000)
(defconstant +t-max+ 8192)
(defconstant +t-faults+ 1000)          ; each one passes over a page or a packet, and no stream here has as many

(declaim (type vorbis-ogg *vs*))
(defparameter *vs* (make-vorbis-ogg))

(declaim (type u32 *at* *size* *rng*))
(defparameter *at* 0)
(defparameter *size* 0)
(defparameter *rng* 0)

(defun arg-number (i)
  (declare (type u32 i))
  (let* ((ea (stage-alloc 64)) (len (host-arg i ea 32)) (n 0))
    (declare (type s32 len) (type u32 n))
    (dotimes (k (max len 0))
      (let ((d (mem-read 8 (+ ea k))))
        (when (and (>= d 48) (<= d 57)) (setq n (wrap 32 (+ (* n 10) (- d 48)))))))
    n))

(defun load-file (i)
  (declare (type u32 i))
  (arg-file-load (size i (stage-alloc size) 27 #x4000000) "vorbis" "Ogg file"
    (setq *at* (- *stage-top* (* 64 (ceiling size 64))) *size* size)
    size))

(defmacro guarded (&rest body)
  "BODY in the build that has guard.lisp, else nothing"
  (when (fboundp 'guard-access) `(progn ,@body)))

(defun fail (what)
  "the test fails: say WHAT"
  (host-write-string what) (host-newline)
  (host-exit-status 1))

(defun check-floors ()
  "a floor 1 with a post past its row writes over the next floor's: 7.2.2 allows 65"
  (let ((fl (vd-floors (vog-dec *vs*))))
    (dotimes (f (fl-count fl))
      (when (and (= (aref (fl-type fl) f) 1) (> (aref (fl-posts fl) f) +vb-posts+))
        (fail "a floor has more posts than its row holds")))))

(defun decode-next (max format)
  "VORBIS-OGG-DECODE, and what it wrote is what it says"
  (declare (type u32 max format))
  (guarded (setq *guard-out* +t-out+ *guard-written* 0))
  (let ((links (vog-links *vs*))
        (n (vorbis-ogg-decode *vs* +t-out+ max format)))
    (declare (type u32 links) (type s32 n))
    (guarded
     (unless (= *guard-written* (* (max n 0) (vorbis-channels (vog-dec *vs*)) (if (= format +vorbis-s16+) 2 4)))
       (fail "the samples written are not as many as VORBIS-DECODE says")))
    (when (and (> n 0) (> n max)) (fail "more samples than the buffer holds"))
    (unless (= links (vog-links *vs*)) (check-floors))
    n))

(defun decode-all (mode max cap)
  "decode the file at *AT* through a packet buffer of CAP bytes and a sample buffer of MAX -> the samples a
channel; MODE 0 writes f32, 1 s16, 2 nothing"
  (declare (type u32 mode max cap))
  (guarded (setq *guard-file* *at* *guard-file-size* *size*))
  (let ((r (vorbis-ogg-open *vs* *at* *size* +t-packet+ cap))
        (total 0)
        (faults 0)
        (buf (stage-alloc (* +t-max+ 8 4))))
    (declare (type s32 r) (type u32 total faults buf))
    (unless (= r 0)
      (when (= mode 3)
        (host-write-string "refused: ") (host-write-udec (- r)) (host-newline))
      (return-from decode-all 0))
    (check-floors)
    (loop
      (let ((n (decode-next max (if (= mode 1) +vorbis-s16+ +vorbis-f32+))))
        (declare (type s32 n))
        (cond ((= n +vorbis-end+) (return))
              ((< n 0)
               (incf faults)
               (when (> faults +t-faults+) (fail "the stream does not end") (return)))
              (t
               (incf total n)
               (when (< mode 2)
                 (let ((bytes (* n (vorbis-channels (vog-dec *vs*)) (if (= mode 1) 2 4))))
                   (declare (type u32 bytes))
                   (dotimes (i bytes) (mem-write 8 (+ buf i) (wmem-read 8 (+ +t-out+ i))))
                   (host-write-bytes buf bytes)))))))
    (when (= mode 3)
      (let* ((vd (vog-dec *vs*))
             (fl (vd-floors vd))
             (rs (vd-residues vd))
             (floors 0)
             (residues 0))
        (declare (type u32 floors residues))
        (dotimes (i (fl-count fl)) (setq floors (logior floors (ash 1 (aref (fl-type fl) i)))))
        (dotimes (i (rs-count rs)) (setq residues (logior residues (ash 1 (aref (rs-type rs) i)))))
        (host-write-udec (vorbis-channels vd)) (host-write-string " channels, ")
        (host-write-udec (vorbis-rate vd)) (host-write-string " Hz, blocks ")
        (host-write-udec (vd-block0 vd)) (host-write-string "/") (host-write-udec (vd-block1 vd))
        (host-write-string ", floor type bits ") (host-write-udec floors)
        (host-write-string ", residue type bits ") (host-write-udec residues)
        (host-write-string ", ") (host-write-udec (vog-links *vs*)) (host-write-string " links, ")
        (host-write-udec total) (host-write-string " samples, ")
        (host-write-udec (vog-bad-packets *vs*)) (host-write-string " bad packets, ")
        (host-write-udec faults) (host-write-string " faults") (host-newline)))
    total))

(defun rnd (n)
  (declare (type u32 n))
  (setq *rng* (logxor *rng* (wrap 32 (ash *rng* 13))))
  (setq *rng* (logxor *rng* (ash *rng* -17)))
  (setq *rng* (logxor *rng* (wrap 32 (ash *rng* 5))))
  (mod *rng* n))

(defun fix-crcs ()
  "give each page of the file at *AT* the CRC of what it now holds"
  (let ((at *at*) (end (wrap 32 (+ *at* *size*))))
    (declare (type u32 at end))
    (loop while (<= (+ at 27) end) do
      (if (ogg-capture-p at)
          (let ((size (+ 27 (mem-read 8 (+ at 26)))))
            (declare (type u32 size))
            (dotimes (i (mem-read 8 (+ at 26)))
              (when (< (+ at 27 i) end) (incf size (mem-read 8 (+ at 27 i)))))
            (when (> (+ at size) end) (return))
            (mem-write 32 (+ at 22) (ogg-page-crc at size) :le)
            (incf at size))
          (incf at)))))

(defun fuzz (seed rounds)
  (declare (type u32 seed rounds))
  (let ((src *at*)
        (size *size*)
        (copy (stage-alloc *size*))
        (decoded 0)
        (top *stage-top*))
    (declare (type u32 src size copy top) (type u64 decoded))
    (setq *rng* (logior seed 1))
    (dotimes (round rounds)
      (dotimes (i size) (mem-write 8 (+ copy i) (mem-read 8 (+ src i))))
      (setq *at* copy *size* size)
      (let ((changes (+ 1 (rnd (if (evenp round) 4 64))))
            ;; half of the rounds change the headers, which are in the first 8 KiB
            (span (if (< (rnd 2) 1) (min size 8192) size)))
        (declare (type u32 changes span))
        (dotimes (k changes)
          (let ((at (+ copy (rnd span))))
            (declare (type u32 at))
            (mem-write 8 at (logxor (mem-read 8 at) (ash 1 (rnd 8)))))))
      (when (= (rnd 8) 0) (setq *size* (+ 27 (rnd (- size 27)))))   ; cut short
      (guarded (setq *guard-file* *at* *guard-file-size* *size*))
      (fix-crcs)
      (setq *stage-top* top)
      ;; some rounds have too little room for a packet or for its samples
      (incf decoded (decode-all 2 (if (= (rnd 4) 0) (rnd +t-max+) +t-max+) (if (= (rnd 8) 0) (rnd 4096) +t-cap+))))
    (host-write-udec rounds) (host-write-string " changed streams decoded to their end, ")
    (host-write-udec decoded) (host-write-string " samples") (host-newline)))

(defun run ()
  (let* ((ea (stage-alloc 64))
         (len (host-arg 0 ea 8))
         (c (if (> len 0) (mem-read 8 ea) 0))
         (c1 (if (> len 1) (mem-read 8 (+ ea 1)) 0)))
    (declare (type s32 len) (type u32 c c1))
    (cond ((and (= c 102) (= c1 117))              ; fuzz
           (let ((seed (arg-number 1)) (rounds (arg-number 3)))
             (declare (type u32 seed rounds))
             (when (> (load-file 2) 0) (fuzz seed rounds))))
          ((and (= c 99) (= c1 117))               ; cut
           (when (> (load-file 2) 0)
             (decf *size* (min *size* (arg-number 1)))
             (decode-all 3 +t-max+ +t-cap+)))
          ((> (load-file 1) 0)
           (decode-all (cond ((= c 102) 0) ((= c 115) 1) (t 3)) +t-max+ +t-cap+)))))

(define-entry main "main" ()
  (host-wmem-reserve 39)
  (run))

#-ctil (main)
