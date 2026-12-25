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
;;;;
;;;; Joliet: a machine that reads a disc by its Joliet names (the PS3: its
;;;; games open names the primary volume's d-characters cannot hold, a
;;;; hyphen read as an underscore) sets *ISO-JOLIET-WANTED*; when a
;;;; supplementary volume descriptor (type 2) carries a Joliet escape
;;;; sequence ("%/@", "%/C" or "%/E" at byte 88) [JOLIET], its root is
;;;; used instead, and directory names are UCS-2, big-endian, compared
;;;; with the ASCII path ignoring case. RPCS3's ISO.cpp reads PS3 discs by
;;;; their Joliet tree too [RPCS3].

(in-package :lib)

(defconstant iso-sector 2048)

(declaim (type (signed-byte 32) *iso-handle*)
         (type u32 *iso-sectors* *iso-root-lba* *iso-root-size*
               *iso-file-lba* *iso-file-size* *iso-buf* *iso-rec-size*)
         (type s64 *iso-root-mtime* *iso-file-mtime* *iso-rec-mtime*)
         (type (unsigned-byte 1) *iso-file-dir* *iso-joliet* *iso-joliet-wanted*))
(defparameter *iso-handle* -1)
(defparameter *iso-sectors* 0)
(defparameter *iso-buf* 0)             ; a 4 KiB staging buffer
(defparameter *iso-root-lba* 0)
(defparameter *iso-root-size* 0)
(defparameter *iso-root-mtime* 0)
(defparameter *iso-file-lba* 0)
(defparameter *iso-file-size* 0)
(defparameter *iso-file-mtime* 0)
(defparameter *iso-file-dir* 0)        ; 1: what ISO-LOOKUP found is a directory
(defparameter *iso-rec-size* 0)        ; the size ISO-FIND-IN-DIR found (TODO: files of 4 GiB and more)
(defparameter *iso-rec-mtime* 0)       ; the recording time ISO-FIND-IN-DIR found (seconds since Unix epoch)
(defparameter *iso-joliet-wanted* 0)   ; 1: the machine reads discs by their Joliet tree when there is one
(defparameter *iso-joliet* 0)          ; 1: the directories read are Joliet's (UCS-2 names)

;; a machine defines ISO-READ again (encrypted sectors): no direct calls
(declaim (notinline iso-read))

;; Raw images. A CD image of whole sectors (a .bin of 2352-byte sectors,
;; CD-ROM XA mode 2 form 1: 12 bytes sync, 4 header, 8 subheader, then
;; the 2048 bytes of user data [ECMA130] 14.3) keeps each sector's data
;; *ISO-RAW-SKIP* bytes into its *ISO-RAW-SIZE*; set both before
;; ISO-ATTACH. The default is a plain image of 2048-byte sectors.
(declaim (type u32 *iso-raw-size* *iso-raw-skip* *iso-chd-stride*)
         (type (unsigned-byte 1) *iso-chd*))
(defparameter *iso-raw-size* iso-sector)
(defparameter *iso-raw-skip* 0)
(defparameter *iso-chd* 0)              ; 1: sectors are read from the open CHD (chd.lisp)
(defparameter *iso-chd-stride* iso-sector)

(defun iso-read-raw (lba n ea)
  "read N bytes from sector LBA on, as they lie on the image -> 0 or an error"
  (declare (type u32 lba n ea))
  (cond
    ((= *iso-chd* 1)
     (if (and (= *iso-chd-stride* iso-sector) (= *iso-raw-skip* 0))
         (chd-read-bytes (* (the u64 lba) iso-sector) ea n)
         (let ((done 0) (s lba))
           (declare (type u32 done s))
           (loop while (< done n) do
             (let ((k (min iso-sector (- n done))))
               (when (< (chd-read-bytes (+ (* (the u64 s) *iso-chd-stride*) *iso-raw-skip*) (+ ea done) k) 0)
                 (return-from iso-read-raw fmt-e-io))
               (setq done (+ done k) s (+ s 1))))
           0)))
    ((= *iso-raw-size* iso-sector)
     (if (= (host-file-read *iso-handle* (* (the u64 lba) iso-sector) ea n) n) 0 fmt-e-io))
    (t
     (let ((done 0) (s lba))
       (declare (type u32 done s))
       (loop while (< done n) do
         (let ((k (min iso-sector (- n done))))
           (unless (= (host-file-read *iso-handle* (+ (* (the u64 s) *iso-raw-size*) *iso-raw-skip*) (+ ea done) k) k)
             (return-from iso-read-raw fmt-e-io))
           (setq done (+ done k) s (+ s 1))))
       0))))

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

(defun iso-name-char (n at unit)
  "the character at byte AT of the record name at N: a byte (UNIT 1), or a
   UCS-2 big-endian unit (UNIT 2), #xFFFF when its high byte is not 0"
  (declare (type u32 n at unit))
  (cond ((= unit 1) (mem-read 8 (+ n at)))
        ((= (mem-read 8 (+ n at)) 0) (mem-read 8 (+ n at 1)))
        (t #xFFFF)))

(defun iso-name-end-p (n nlen at unit)
  "T when the record name at N (NLEN bytes) ends at byte AT: nothing
   follows, or a version (\";1\"), or the separator of an empty extension
   with or without one (\".\", \".;1\"), which a name without an extension
   is recorded with [ECMA119] 7.5.1"
  (declare (type u32 n nlen at unit))
  (or (>= at nlen)
      (= (iso-name-char n at unit) 59)
      (and (= (iso-name-char n at unit) 46)
           (or (>= (+ at unit) nlen) (= (iso-name-char n (+ at unit) unit) 59)))))

(defun iso-name-equal (n nlen name len)
  "T when the record name at N (NLEN bytes) is the LEN-byte ASCII NAME,
   ignoring case, and ends there (ISO-NAME-END-P): bytes in a primary
   tree, UCS-2 big-endian units in a Joliet one"
  (declare (type u32 n nlen name len))
  (if (= *iso-joliet* 0)
      (and (>= nlen len) (bytes-equal-ci n name len) (iso-name-end-p n nlen len 1))
      (and (>= nlen (* 2 len))
           (dotimes (i len t)
             (unless (and (= (mem-read 8 (+ n (* 2 i))) 0)
                          (= (upcase8 (mem-read 8 (+ n (* 2 i) 1))) (upcase8 (mem-read 8 (+ name i)))))
               (return nil)))
           (iso-name-end-p n nlen (* 2 len) 2))))

(defun iso-record-mtime (rec)
  "the recording date and time at bytes 18..24 of directory record REC [ECMA119] 9.1.5
   -> seconds since the Unix epoch (UTC), or 0 when the fields are out of range"
  (declare (type u32 rec))
  (let ((y (+ 1900 (mem-read 8 (+ rec 18))))
        (m (mem-read 8 (+ rec 19)))
        (d (mem-read 8 (+ rec 20)))
        (hh (mem-read 8 (+ rec 21)))
        (mm (mem-read 8 (+ rec 22)))
        (ss (mem-read 8 (+ rec 23)))
        (tz (sext 8 (mem-read 8 (+ rec 24)))))
    (declare (type s64 y m d hh mm ss tz))
    (if (or (< m 1) (> m 12) (< d 1) (> d 31) (> hh 23) (> mm 59) (> ss 59))
        0
        (let ((days (civil-to-days y m d +civil-epoch-1970+)))
          (declare (type s64 days))
          (+ (* days 86400) (* hh 3600) (* mm 60) ss (- (* tz 900)))))))

(defun iso-find-in-dir (lba size name len)
  "the directory record of the LEN-byte NAME in the directory at LBA ->
   the record's guest address, or 0, with the file's size (all its
   extents) in *ISO-REC-SIZE* and recording time in *ISO-REC-MTIME*;
   the directory is read to staging"
  (declare (type u32 lba size name len))
  (let ((dir (stage-alloc (* iso-sector (ceiling size iso-sector)))) (off 0))
    (declare (type u32 off))
    (when (or (= dir 0) (< (iso-read lba size dir) 0)) (return-from iso-find-in-dir 0))
    (when (= (mem-read 8 dir) 0) (setq off (iso-next-record dir 0 size)))
    (loop while (< off size) do
      (let* ((rec (+ dir off)) (nlen (mem-read 8 (+ rec 32))) (n (+ rec 33)))
        (when (iso-name-equal n nlen name len)
          (setq *iso-rec-size* (if (logbitp 7 (mem-read 8 (+ rec 25)))
                                   (iso-extents-size dir off size rec)
                                   (mem-read 32 (+ rec 14)))
                *iso-rec-mtime* (iso-record-mtime rec))
          (return-from iso-find-in-dir rec))
        (setq off (iso-next-record dir off size))))
    0))

(defun iso-record-name-len (n nlen unit)
  "the length in characters of the record name at N (NLEN bytes; UNIT 1 bytes, UNIT 2 UCS-2),
   stopping before a version (\";1\") or the dot of an empty extension"
  (declare (type u32 n nlen unit))
  (let ((at 0) (count 0))
    (declare (type u32 at count))
    (loop while (< at nlen) do
      (when (iso-name-end-p n nlen at unit) (return))
      (setq at (+ at unit) count (+ count 1)))
    count))

(defun iso-dirent (lba size index name max)
  "entry INDEX of the directory at LBA (SIZE bytes), skipping '.' and '..' and coalescing
   multi-extent records: writes its name at guest NAME (at most MAX bytes, no NUL) -> its
   written length with *ISO-FILE-DIR* set (1 directory, 0 file), or FMT-E-NOTFOUND past the end"
  (declare (type u32 lba size index name max))
  (let ((dir (stage-alloc (* iso-sector (ceiling size iso-sector))))
        (off 0) (seen 0) (unit (if (= *iso-joliet* 0) 1 2)))
    (declare (type u32 dir off seen unit))
    (when (or (= dir 0) (< (iso-read lba size dir) 0))
      (return-from iso-dirent fmt-e-notfound))
    (when (= (mem-read 8 dir) 0) (setq off (iso-next-record dir 0 size)))
    (loop while (< off size) do
      (let* ((rec (+ dir off))
             (flags (mem-read 8 (+ rec 25)))
             (nlen (mem-read 8 (+ rec 32)))
             (n (+ rec 33))
             (dot (and (= nlen 1) (<= (mem-read 8 n) 1))))
        (unless dot
          (when (= seen index)
            (let* ((chars (iso-record-name-len n nlen unit))
                   (k (min max chars)))
              (declare (type u32 chars k))
              (dotimes (i k)
                (let ((c (iso-name-char n (* i unit) unit)))
                  (mem-write 8 (+ name i) (if (<= c #xFF) c 63))))
              (setq *iso-file-dir* (if (logbitp 1 flags) 1 0))
              (return-from iso-dirent (the s32 k))))
          (setq seen (+ seen 1)))
        (loop while (and (logbitp 7 (mem-read 8 (+ dir off 25)))
                         (< (setq off (iso-next-record dir off size)) size)))
        (when (< off size)
          (setq off (iso-next-record dir off size)))))
    fmt-e-notfound))

(defun iso-lookup (path len)
  "find the file whose '/'-separated PATH is LEN guest bytes -> 0, with
   *ISO-FILE-LBA*, *ISO-FILE-SIZE*, *ISO-FILE-MTIME* and *ISO-FILE-DIR*,
   or LDR-E-NOTFOUND"
  (declare (type u32 path len))
  (let ((lba *iso-root-lba*) (size *iso-root-size*) (mtime *iso-root-mtime*) (start 0) (dir 1))
    (declare (type u32 lba size start) (type s64 mtime) (type (unsigned-byte 1) dir))
    (loop while (< start len) do
      (let ((end start))
        (declare (type u32 end))
        (loop while (and (< end len) (/= (mem-read 8 (+ path end)) 47)) do (setq end (+ end 1)))
        (let ((rec (iso-find-in-dir lba size (+ path start) (- end start))))
          (when (= rec 0) (return-from iso-lookup fmt-e-notfound))
          (setq lba (mem-read 32 (+ rec 6)) size *iso-rec-size* mtime *iso-rec-mtime*
                dir (if (logbitp 1 (mem-read 8 (+ rec 25))) 1 0))
          (when (and (< end len) (not (logbitp 1 (mem-read 8 (+ rec 25)))))
            (return-from iso-lookup fmt-e-notfound)))
        (setq start (+ end 1))))
    (setq *iso-file-lba* lba *iso-file-size* size *iso-file-mtime* mtime *iso-file-dir* dir)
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
        *iso-chd* 0
        *iso-chd-stride* iso-sector
        *iso-sectors* (floor (max 0 (host-file-size h)) *iso-raw-size*)
        *iso-buf* (stage-alloc 4096))
  nil)

(defun iso-attach-chd (h sectors stride skip)
  "take the open CHD on host file H as the ISO 9660 backing store (STRIDE bytes per sector,
   user data starting at SKIP within each sector)"
  (declare (type s32 h) (type u32 sectors stride skip))
  (setq *iso-handle* h
        *iso-chd* 1
        *iso-chd-stride* stride
        *iso-raw-size* (if (= stride +chd-cd-frame+) +chd-cd-sector+ iso-sector)
        *iso-raw-skip* skip
        *iso-sectors* sectors
        *iso-buf* (stage-alloc 4096))
  nil)

(defun iso-read-volume ()
  "the primary volume descriptor (left in *ISO-BUF*): its root directory
   record at 156; with *ISO-JOLIET-WANTED*, a Joliet supplementary
   descriptor's root instead, when the set has one -> 0 or an error"
  (when (< (iso-read-raw 16 iso-sector *iso-buf*) 0) (return-from iso-read-volume fmt-e-io))
  (unless (and (= (mem-read 8 *iso-buf*) 1) (bytes= (+ *iso-buf* 1) "CD001"))
    (return-from iso-read-volume fmt-e-format))
  (setq *iso-root-lba* (mem-read 32 (+ *iso-buf* 156 6))
        *iso-root-size* (mem-read 32 (+ *iso-buf* 156 14))
        *iso-root-mtime* (iso-record-mtime (+ *iso-buf* 156))
        *iso-joliet* 0)
  (when (= *iso-joliet-wanted* 1)
    ;; the descriptors after the primary one, up to the set terminator (255)
    (let ((d (+ *iso-buf* iso-sector)) (s 17))
      (declare (type u32 s))
      (loop while (and (< s 32) (< s *iso-sectors*)) do
        (when (< (iso-read-raw s iso-sector d) 0) (return-from iso-read-volume fmt-e-io))
        (unless (bytes= (+ d 1) "CD001") (return))
        (when (= (mem-read 8 d) 255) (return))
        (when (and (= (mem-read 8 d) 2) (= (mem-read 8 (+ d 88)) 37) (= (mem-read 8 (+ d 89)) 47)
                   (let ((e (mem-read 8 (+ d 90)))) (or (= e 64) (= e 67) (= e 69))))
          (setq *iso-root-lba* (mem-read 32 (+ d 156 6))
                *iso-root-size* (mem-read 32 (+ d 156 14))
                *iso-root-mtime* (iso-record-mtime (+ d 156))
                *iso-joliet* 1)
          (return))
        (setq s (+ s 1)))))
  0)

(defun iso-volume-name-length ()
  "the length of the volume identifier (32 bytes at 40 of the volume
   descriptor in *ISO-BUF*) without its trailing spaces"
  (let ((n 32))
    (declare (type u32 n))
    (loop while (and (> n 0) (= (mem-read 8 (+ *iso-buf* 40 n -1)) 32)) do (setq n (- n 1)))
    n))
