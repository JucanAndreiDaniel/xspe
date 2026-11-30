;;;; iso.lisp - ISO 9660 images: volume, directories, extents, files by path.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An ISO 9660 image of 2048-byte sectors, open as a host file. The
;;;; primary volume descriptor is sector 16; its root directory record (at
;;;; byte 156) gives the root's extent. Directory records do not cross
;;;; sectors; a file may span several extents (flag bit 7: more follow).
;;;;
;;;; (iso-attach h) takes the image open as host file H; (iso-read-volume)
;;;; reads its primary volume descriptor -> 0 or an error; (iso-lookup path
;;;; len) finds a file by its path (LEN guest bytes, '/'-separated, no
;;;; leading slash, no ";1") -> 0 with *ISO-FILE-LBA* and *ISO-FILE-SIZE*
;;;; set; (iso-read lba n ea) reads N bytes from sector LBA on to EA, which
;;;; must have room for the whole sectors. A machine whose discs encrypt
;;;; sectors defines ISO-READ again (src/sys/ps3/loader/disc.lisp).

(in-package :lib)

(defconstant iso-sector 2048)

(declaim (type (signed-byte 32) *iso-handle*)
         (type u32 *iso-sectors* *iso-root-lba* *iso-root-size*
               *iso-file-lba* *iso-file-size* *iso-buf* *iso-rec-size*)
         (type (unsigned-byte 1) *iso-file-dir*))
(defparameter *iso-handle* -1)
(defparameter *iso-sectors* 0)
(defparameter *iso-buf* 0)             ; a 4 KiB staging buffer
(defparameter *iso-root-lba* 0)
(defparameter *iso-root-size* 0)
(defparameter *iso-file-lba* 0)
(defparameter *iso-file-size* 0)
(defparameter *iso-file-dir* 0)        ; 1: what ISO-LOOKUP found is a directory
(defparameter *iso-rec-size* 0)        ; the size ISO-FIND-IN-DIR found (TODO: files of 4 GiB and more)

;; a machine defines ISO-READ again (encrypted sectors): no direct calls
(declaim (notinline iso-read))

;; Raw images. A CD image of whole sectors (a .bin of 2352-byte sectors,
;; CD-ROM XA mode 2 form 1: 12 bytes sync, 4 header, 8 subheader, then
;; the 2048 bytes of user data [ECMA130] 14.3) keeps each sector's data
;; *ISO-RAW-SKIP* bytes into its *ISO-RAW-SIZE*; set both before
;; ISO-ATTACH. The default is a plain image of 2048-byte sectors.
(declaim (type u32 *iso-raw-size* *iso-raw-skip*))
(defparameter *iso-raw-size* iso-sector)
(defparameter *iso-raw-skip* 0)

(defun iso-read-raw (lba n ea)
  "read N bytes from sector LBA on, as they lie on the image -> 0 or an error"
  (declare (type u32 lba n ea))
  (if (= *iso-raw-size* iso-sector)
      (if (= (host-file-read *iso-handle* (* lba iso-sector) ea n) n) 0 fmt-e-io)
      (let ((done 0) (s lba))
        (declare (type u32 done s))
        (loop while (< done n) do
          (let ((k (min iso-sector (- n done))))
            (unless (= (host-file-read *iso-handle* (+ (* s *iso-raw-size*) *iso-raw-skip*) (+ ea done) k) k)
              (return-from iso-read-raw fmt-e-io))
            (setq done (+ done k) s (+ s 1))))
        0)))

(defun iso-read (lba n ea)
  "read N bytes from sector LBA on to EA, whole sectors"
  (declare (type u32 lba n ea))
  (let ((r (iso-read-raw lba (* (ceiling n iso-sector) iso-sector) ea)))
    (if (< r 0) r 0)))

;;; ---- directories ---------------------------------------------------------------------------

(defun iso-next-record (dir off size)
  "the offset of the record after the one at OFF in the directory at DIR
   (records do not cross sectors: a zero length is padding to the next
   sector), or SIZE"
  (declare (type u32 dir off size))
  (let ((at (+ off (mem-read 8 (+ dir off)))))
    (declare (type u32 at))
    (loop while (and (< at size) (= (mem-read 8 (+ dir at)) 0)) do
      (setq at (* iso-sector (+ 1 (floor at iso-sector)))))
    (min at size)))

(defun iso-extents-size (dir off size rec)
  "the size of the file whose first directory record REC (at OFF) says more
   extents follow (flag bit 7): the extents' sizes added up, as the
   following records give them; they must lie one after the other"
  (declare (type u32 dir off size rec))
  (let ((total (mem-read 32 (+ rec 14)))
        (next (+ (mem-read 32 (+ rec 6)) (ceiling (mem-read 32 (+ rec 14)) iso-sector)))
        (r rec) (at off))
    (declare (type u64 total) (type u32 next r at))
    (loop while (and (logbitp 7 (mem-read 8 (+ r 25))) (< (setq at (iso-next-record dir at size)) size)) do
      (setq r (+ dir at))
      (unless (= (mem-read 32 (+ r 6)) next)
        (say 1 "iso: the extents of a file are not contiguous; it is read as one"))
      (setq total (+ total (mem-read 32 (+ r 14)))
            next (+ (mem-read 32 (+ r 6)) (ceiling (mem-read 32 (+ r 14)) iso-sector))))
    (min total #xFFFFFFFF)))

(defun iso-find-in-dir (lba size name len)
  "the directory record of the LEN-byte NAME in the directory at LBA ->
   the record's guest address, or 0, with the file's size (all its
   extents) in *ISO-REC-SIZE*; the directory is read to staging"
  (declare (type u32 lba size name len))
  (let ((dir (stage-alloc (* iso-sector (ceiling size iso-sector)))) (off 0))
    (declare (type u32 off))
    (when (or (= dir 0) (< (iso-read lba size dir) 0)) (return-from iso-find-in-dir 0))
    (when (= (mem-read 8 dir) 0) (setq off (iso-next-record dir 0 size)))
    (loop while (< off size) do
      (let* ((rec (+ dir off)) (nlen (mem-read 8 (+ rec 32))) (n (+ rec 33)))
        (when (and (>= nlen len) (bytes-equal-ci n name len)
                   (or (= nlen len) (= (mem-read 8 (+ n len)) 59))) ; ";1"
          (setq *iso-rec-size* (if (logbitp 7 (mem-read 8 (+ rec 25)))
                                   (iso-extents-size dir off size rec)
                                   (mem-read 32 (+ rec 14))))
          (return-from iso-find-in-dir rec))
        (setq off (iso-next-record dir off size))))
    0))

(defun iso-lookup (path len)
  "find the file whose '/'-separated PATH is LEN guest bytes -> 0, with
   *ISO-FILE-LBA* and *ISO-FILE-SIZE*, or LDR-E-NOTFOUND"
  (declare (type u32 path len))
  (let ((lba *iso-root-lba*) (size *iso-root-size*) (start 0) (dir 1))
    (declare (type u32 lba size start) (type (unsigned-byte 1) dir))
    (loop while (< start len) do
      (let ((end start))
        (declare (type u32 end))
        (loop while (and (< end len) (/= (mem-read 8 (+ path end)) 47)) do (setq end (+ end 1)))
        (let ((rec (iso-find-in-dir lba size (+ path start) (- end start))))
          (when (= rec 0) (return-from iso-lookup fmt-e-notfound))
          (setq lba (mem-read 32 (+ rec 6)) size *iso-rec-size*
                dir (if (logbitp 1 (mem-read 8 (+ rec 25))) 1 0))
          (when (and (< end len) (not (logbitp 1 (mem-read 8 (+ rec 25)))))
            (return-from iso-lookup fmt-e-notfound)))
        (setq start (+ end 1))))
    (setq *iso-file-lba* lba *iso-file-size* size *iso-file-dir* dir)
    0))

;; (iso-lookup-literal "PS3_GAME/PARAM.SFO")
(defmacro iso-lookup-literal (path)
  `(let ((p *iso-buf*))
     (iso-lookup p (put-literal p ,path))))

;;; ---- opening ---------------------------------------------------------------------------------

(defun iso-attach (h)
  "take the image open as host file H, with a 4 KiB staging buffer"
  (declare (type s32 h))
  (setq *iso-handle* h
        *iso-sectors* (floor (max 0 (host-file-size h)) *iso-raw-size*)
        *iso-buf* (stage-alloc 4096))
  nil)

(defun iso-read-volume ()
  "the primary volume descriptor: its root directory record at 156 -> 0 or
   an error"
  (when (< (iso-read-raw 16 iso-sector *iso-buf*) 0) (return-from iso-read-volume fmt-e-io))
  (unless (and (= (mem-read 8 *iso-buf*) 1) (bytes= (+ *iso-buf* 1) "CD001"))
    (return-from iso-read-volume fmt-e-format))
  (setq *iso-root-lba* (mem-read 32 (+ *iso-buf* 156 6))
        *iso-root-size* (mem-read 32 (+ *iso-buf* 156 14)))
  0)

(defun iso-volume-name-length ()
  "the length of the volume identifier (32 bytes at 40 of the volume
   descriptor in *ISO-BUF*) without its trailing spaces"
  (let ((n 32))
    (declare (type u32 n))
    (loop while (and (> n 0) (= (mem-read 8 (+ *iso-buf* 40 n -1)) 32)) do (setq n (- n 1)))
    n))
