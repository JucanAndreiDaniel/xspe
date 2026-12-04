;;;; romfs.lisp - the game's RomFS from its extracted folder: romfs.bin as it is, or an image made from romfs/.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/filesystem/fs.c ([SCARLETNX]: romfs_init,
;;;; romfs_build, rhash, hcount, romfs_read, at the commit before its fsp-srv
;;;; went, 3e55ae45), which is ported from Eden ([EDEN],
;;;; src/core/file_sys/fsmitm_romfsbuild.cpp):
;;;; SPDX-FileCopyrightText: Copyright 2018, 2019 yuzu Emulator Project (GPL-2.0-or-later)
;;;;
;;;; (romfs-init dir len): the game's folder, the LEN bytes at the flat
;;;; address DIR, as the extraction leaves it (exefs/, romfs/). Its
;;;; romfs.bin, when it has one, is the image, read in place. Else the image
;;;; is made from its romfs/ folder: the header and the tables here, each
;;;; file's data read from its host file when the game reads that part. No
;;;; romfs.bin and nothing in romfs/: no RomFS (said once).
;;;;
;;;; The image (the format as ScarletNX and Eden build it; the hash and the
;;;; bucket counts are the format's, which the game's own tables use): a header of
;;;; ten u64s (its size 0x50, then the offset and size of the directory
;;;; hash table, the directory table, the file hash table and the file
;;;; table, then the data's offset), the four tables, padding to 0x200,
;;;; then the files' data, each file at a multiple of 16.
;;;;
;;;;   * The folders go breadth first, so that each folder's subfolders are
;;;;     next to each other and chain as siblings; each folder's entries in
;;;;     byte order (host-file-dirent lists them so). The files go folder by
;;;;     folder in that order. An entry refers to another by its offset in
;;;;     its table; none is #xFFFFFFFF.
;;;;   * A directory entry: its parent, its next sibling, its first
;;;;     subfolder, its first file, the next entry in its hash bucket, its
;;;;     name's length, its name padded to 4 bytes. A file entry: its parent,
;;;;     its next sibling, its data's offset (u64, from the data's start), its
;;;;     size (u64), the next in its bucket, its name's length, its name.
;;;;   * The hash of a name in the folder at table offset P: P xor 123456789,
;;;;     then for each byte, rotated right by 5 and the byte xored in. The
;;;;     buckets: 3 for fewer than 3 entries, N | 1 for fewer than 19, else
;;;;     the first count from N up with no factor 2 to 17.
;;;;   * A zero-size file shares its offset with the next file.
;;;;
;;;; Limits: ROMFS-NODES folders and files, ROMFS-NAMES bytes of names,
;;;; ROMFS-META-MAX bytes of header and tables, ROMFS-DEPTH folders deep. A
;;;; folder past one has no RomFS, said once with the limit.
;;;; Not ported: the mods' RomFS laid over the game's, the update's, a
;;;; dump's read in place.

(in-package :sys.horizon.fs)

(defconstant +romfs-none+ 0)
(defconstant +romfs-image+ 1)            ; romfs.bin, read in place
(defconstant +romfs-built+ 2)            ; made from romfs/
(defconstant romfs-nodes 4096)
(defconstant romfs-names #x10000)
(defconstant romfs-meta-max #x40000)
(defconstant romfs-depth 64)
(defconstant romfs-game-max 512)         ; the game folder's path
(defconstant romfs-chunk #x10000)        ; a read's piece, through the staging area
(defconstant rom-none #xFFFFFFFF)
(defconstant rom-dir-entry #x18)
(defconstant rom-file-entry #x20)

(declaim (type u32 *romfs-kind* *romfs-n* *romfs-names-used* *romfs-dirs* *romfs-files* *romfs-meta-size*
               *romfs-game-len* *romfs-h* *romfs-open* *romfs-open-h* *romfs-path-len*)
         (type u64 *romfs-size* *romfs-data-off*)
         (type (simple-array u8 (512)) *romfs-game*)
         (type (simple-array u32 (4096)) *rn-parent* *rn-name* *rn-first* *rn-count* *rn-toff* *rn-file*)
         (type (simple-array u16 (4096)) *rn-nlen*)
         (type (simple-array u8 (4096)) *rn-dir*)
         (type (simple-array u64 (4096)) *rn-size* *rn-data*)
         (type (simple-array u8 (65536)) *rn-pool*)
         (type (simple-array u8 (262144)) *romfs-meta*)
         (type (simple-array u32 (64)) *rn-chain*))
(defparameter *romfs-kind* +romfs-none+)
(defparameter *romfs-size* 0)            ; the image's bytes
(defparameter *romfs-data-off* 0)        ; where the files' data starts (built)
(defparameter *romfs-meta-size* 0)       ; the header and tables (built)
(defparameter *romfs-dirs* 0)
(defparameter *romfs-files* 0)
(defparameter *romfs-game* (make-array 512 :element-type 'u8 :initial-element 0))
(defparameter *romfs-game-len* 0)
(defparameter *romfs-h* 0)               ; romfs.bin's host handle + 1
(defparameter *romfs-open* 0)            ; the node whose host file is open + 1
(defparameter *romfs-open-h* 0)          ; and its handle
(defparameter *romfs-path-len* 0)
;; the folders and files, in the order they were listed (breadth first): node 0 is the root
(defparameter *romfs-n* 0)
(defparameter *romfs-names-used* 0)
(defparameter *rn-parent* (make-array 4096 :element-type 'u32 :initial-element 0))
(defparameter *rn-name* (make-array 4096 :element-type 'u32 :initial-element 0))   ; its name's offset in the pool
(defparameter *rn-nlen* (make-array 4096 :element-type 'u16 :initial-element 0))
(defparameter *rn-dir* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *rn-first* (make-array 4096 :element-type 'u32 :initial-element 0))  ; a folder's first child node
(defparameter *rn-count* (make-array 4096 :element-type 'u32 :initial-element 0))  ; and how many
(defparameter *rn-size* (make-array 4096 :element-type 'u64 :initial-element 0))
(defparameter *rn-toff* (make-array 4096 :element-type 'u32 :initial-element 0))   ; the offset in its table
(defparameter *rn-data* (make-array 4096 :element-type 'u64 :initial-element 0))   ; a file's data in the image
(defparameter *rn-file* (make-array 4096 :element-type 'u32 :initial-element 0))   ; the files' nodes, in data order
(defparameter *rn-pool* (make-array 65536 :element-type 'u8 :initial-element 0))
(defparameter *romfs-meta* (make-array 262144 :element-type 'u8 :initial-element 0))
(defparameter *rn-chain* (make-array 64 :element-type 'u32 :initial-element 0))

;;; ---- the host's side ----------------------------------------------------------------------

(defun romfs-close-open ()
  (when (/= *romfs-open* 0)
    (host-file-close *romfs-open-h*)
    (setq *romfs-open* 0))
  nil)

(defun romfs-stage-game (extra)
  "the game folder's path staged, with room for EXTRA bytes more -> its address"
  (declare (type u32 extra))
  (let ((p (stage-alloc (+ *romfs-game-len* extra))))
    (dotimes (i *romfs-game-len*) (mem-write 8 (+ p i) (aref *romfs-game* i)))
    p))

(defun romfs-node-path (k)
  "the host path of node K staged (the game folder, /romfs, then its names) ->
   its address; its length in *ROMFS-PATH-LEN*"
  (declare (type u32 k))
  (let ((depth 0) (j k) (len (+ *romfs-game-len* 6)))
    (declare (type u32 depth j len))
    (loop while (and (/= j 0) (< depth romfs-depth)) do
      (setf (aref *rn-chain* depth) j)
      (setq len (+ len 1 (aref *rn-nlen* j)) depth (+ depth 1) j (aref *rn-parent* j)))
    (let ((p (romfs-stage-game (- len *romfs-game-len*))) (at (+ *romfs-game-len* 6)))
      (declare (type u32 at))
      (put-literal (+ p *romfs-game-len*) "/romfs")
      (loop while (> depth 0) do
        (setq depth (- depth 1))
        (let ((n (aref *rn-chain* depth)))
          (mem-write 8 (+ p at) 47)
          (dotimes (i (aref *rn-nlen* n)) (mem-write 8 (+ p at 1 i) (aref *rn-pool* (+ (aref *rn-name* n) i))))
          (setq at (+ at 1 (aref *rn-nlen* n)))))
      (setq *romfs-path-len* at)
      p)))

(defun copy-to-wide (src dst n)
  "N bytes of the flat space at SRC to the wide space at DST"
  (declare (type u32 src) (type u64 dst n))
  (dotimes (i n) (ww8 (+ dst i) (mem-read 8 (+ src i)))))

(defun zero-wide (dst n)
  (declare (type u64 dst n))
  (dotimes (i n) (ww8 (+ dst i) 0)))

(defun host-file-to-wide (h off dst n)
  "N bytes of host file H at OFF into the wide space at DST, through the
   staging area -> 0, or -1 when part of it could not be read (that part 0)"
  (declare (type u32 h) (type u64 off dst n))
  (let ((top *stage-top*) (buf (stage-alloc romfs-chunk)) (done 0) (r 0))
    (declare (type u64 done) (type (signed-byte 32) r))
    (loop while (< done n) do
      (let* ((k (min romfs-chunk (- n done)))
             (got (host-file-read h (+ off done) buf (wrap 32 k))))
        (declare (type u64 k) (type (signed-byte 64) got))
        (if (= got k)
            (copy-to-wide buf (+ dst done) k)
            (progn (when (> got 0) (copy-to-wide buf (+ dst done) (wrap 64 got)))
                   (zero-wide (+ dst done (max got 0)) (- k (wrap 64 (max got 0))))
                   (setq r -1)))
        (setq done (+ done k))))
    (setq *stage-top* top)
    r))

;;; ---- the folder listed --------------------------------------------------------------------

(defun romfs-add (parent name len dir)
  "a node in folder node PARENT, its name the LEN bytes staged at NAME ->
   its number, or ROMFS-NODES when a limit is reached"
  (declare (type u32 parent name len dir))
  (let ((k *romfs-n*))
    (declare (type u32 k))
    (if (or (>= k romfs-nodes) (> (+ *romfs-names-used* len) romfs-names))
        romfs-nodes
        (progn
          (dotimes (i len) (setf (aref *rn-pool* (+ *romfs-names-used* i)) (mem-read 8 (+ name i))))
          (setf (aref *rn-parent* k) parent (aref *rn-name* k) *romfs-names-used* (aref *rn-nlen* k) len
                (aref *rn-dir* k) dir (aref *rn-first* k) 0 (aref *rn-count* k) 0 (aref *rn-size* k) 0)
          (setq *romfs-names-used* (+ *romfs-names-used* len) *romfs-n* (+ k 1))
          k))))

(defun romfs-depth-of (k)
  (declare (type u32 k))
  (let ((d 0) (j k))
    (declare (type u32 d j))
    (loop while (/= j 0) do (setq d (+ d 1) j (aref *rn-parent* j)))
    d))

(defun romfs-list ()
  "romfs/ listed breadth first into the nodes -> 0, or 1 when a limit stopped it"
  (setq *romfs-n* 0 *romfs-names-used* 0)
  (romfs-add 0 0 0 1)
  (let ((k 0) (over 0))
    (declare (type u32 k over))
    (loop while (and (< k *romfs-n*) (= over 0)) do
      (when (= (aref *rn-dir* k) 1)
        (if (>= (romfs-depth-of k) romfs-depth)
            (setq over 1)
            (let* ((top *stage-top*) (p (romfs-node-path k)) (plen *romfs-path-len*) (name (stage-alloc path-max))
                   (i 0) (e 0))
              (declare (type u32 i) (type (signed-byte 32) e))
              (setf (aref *rn-first* k) *romfs-n*)
              (loop
                (setq e (host-file-dirent p plen i name #x300))
                (when (< e 0) (return))
                (let ((c (romfs-add k name (wrap 32 (logand e #xFFFF)) (if (/= (logand e #x10000) 0) 1 0))))
                  (declare (type u32 c))
                  (if (= c romfs-nodes)
                      (progn (setq over 1) (return))
                      (when (= (aref *rn-dir* c) 0)
                        (let* ((t2 *stage-top*) (f (romfs-node-path c)) (h (host-file-open f *romfs-path-len*)))
                          (declare (type (signed-byte 32) h))
                          (when (>= h 0)
                            (setf (aref *rn-size* c) (wrap 64 (max 0 (host-file-size h))))
                            (host-file-close h))
                          (setq *stage-top* t2)))))
                (setq i (+ i 1)))
              (setf (aref *rn-count* k) (- *romfs-n* (aref *rn-first* k)))
              (setq *stage-top* top))))
      (setq k (+ k 1)))
    over))

;;; ---- the image's header and tables ----------------------------------------------------------

(defun m32 (off v)
  (declare (type u64 off) (type u32 v))
  (dotimes (i 4) (setf (aref *romfs-meta* (+ off i)) (ldb (byte 8 (* 8 i)) v))))

(defun m64 (off v)
  (declare (type u64 off v))
  (dotimes (i 8) (setf (aref *romfs-meta* (+ off i)) (ldb (byte 8 (* 8 i)) v))))

(defun m32-get (off)
  (declare (type u64 off))
  (logior (aref *romfs-meta* off) (ash (aref *romfs-meta* (+ off 1)) 8) (ash (aref *romfs-meta* (+ off 2)) 16)
          (ash (aref *romfs-meta* (+ off 3)) 24)))

(defun romfs-hash (parent k)
  "the hash of node K's name in the folder at table offset PARENT"
  (declare (type u32 parent k))
  (let ((h (logxor parent 123456789)))
    (declare (type u32 h))
    (dotimes (i (aref *rn-nlen* k))
      (setq h (logxor (rotr 32 h 5) (aref *rn-pool* (+ (aref *rn-name* k) i)))))
    h))

(defun romfs-buckets (n)
  "the buckets of a hash table of N entries"
  (declare (type u32 n))
  (cond ((< n 3) 3)
        ((< n 19) (logior n 1))
        (t (let ((c n))
             (declare (type u32 c))
             (loop while (or (= (mod c 2) 0) (= (mod c 3) 0) (= (mod c 5) 0) (= (mod c 7) 0) (= (mod c 11) 0)
                             (= (mod c 13) 0) (= (mod c 17) 0))
                   do (setq c (+ c 1)))
             c))))

(defun entry-size (fixed k)
  (declare (type u32 fixed k))
  (+ fixed (logand (+ (aref *rn-nlen* k) 3) (lognot 3))))

(defun romfs-entry-name (at k)
  (declare (type u64 at) (type u32 k))
  (dotimes (i (aref *rn-nlen* k)) (setf (aref *romfs-meta* (+ at i)) (aref *rn-pool* (+ (aref *rn-name* k) i)))))

(defun romfs-first-of (k dir)
  "the table offset of folder node K's first child that is a folder (DIR 1)
   or a file (DIR 0), or ROM-NONE"
  (declare (type u32 k dir))
  (let ((r rom-none) (end (+ (aref *rn-first* k) (aref *rn-count* k))))
    (declare (type u32 r end))
    (loop for c from (aref *rn-first* k) below end
          do (when (and (= r rom-none) (= (aref *rn-dir* c) dir)) (setq r (aref *rn-toff* c))))
    r))

(defun romfs-layout ()
  "the header and tables of the listed nodes -> 0, or 1 when they pass ROMFS-META-MAX"
  (let ((ndirs 0) (nfiles 0) (dbytes 0) (fbytes 0))
    (declare (type u32 ndirs nfiles dbytes fbytes))
    (dotimes (k *romfs-n*)
      (if (= (aref *rn-dir* k) 1)
          (setq ndirs (+ ndirs 1) dbytes (+ dbytes (entry-size rom-dir-entry k)))
          (setq nfiles (+ nfiles 1) fbytes (+ fbytes (entry-size rom-file-entry k)))))
    (let* ((dbuckets (romfs-buckets ndirs)) (fbuckets (romfs-buckets nfiles))
           (dhash #x50) (dtab (+ dhash (* 4 dbuckets))) (fhash (+ dtab dbytes)) (ftab (+ fhash (* 4 fbuckets)))
           (end (+ ftab fbytes)))
      (declare (type u32 dbuckets fbuckets dhash dtab fhash ftab end))
      (if (> end romfs-meta-max)
          1
          (let ((off 0) (data 0) (nf 0))
            (declare (type u32 off nf) (type u64 data))
            (dotimes (i end) (setf (aref *romfs-meta* i) 0))
            (loop for i from dhash below dtab do (setf (aref *romfs-meta* i) #xFF))
            (loop for i from fhash below ftab do (setf (aref *romfs-meta* i) #xFF))
            ;; the folders' table offsets, breadth first
            (dotimes (k *romfs-n*)
              (when (= (aref *rn-dir* k) 1)
                (setf (aref *rn-toff* k) off)
                (setq off (+ off (entry-size rom-dir-entry k)))))
            ;; the files, folder by folder, with their data's offsets
            (setq off 0)
            (dotimes (d *romfs-n*)
              (when (= (aref *rn-dir* d) 1)
                (let ((prev rom-none) (end2 (+ (aref *rn-first* d) (aref *rn-count* d))))
                  (declare (type u32 prev end2))
                  (loop for c from (aref *rn-first* d) below end2
                        do (when (= (aref *rn-dir* c) 0)
                             (let ((e (+ ftab off)) (b (mod (romfs-hash (aref *rn-toff* d) c) fbuckets)))
                               (declare (type u32 e b))
                               (when (/= prev rom-none) (m32 (+ ftab prev 4) off))   ; the one before: its sibling
                               (setq data (logand (+ data 15) (lognot 15)))
                               (m32 e (aref *rn-toff* d))
                               (m32 (+ e 4) rom-none)
                               (m64 (+ e 8) data)
                               (m64 (+ e 16) (aref *rn-size* c))
                               (m32 (+ e 24) (m32-get (+ fhash (* 4 b))))
                               (m32 (+ fhash (* 4 b)) off)
                               (m32 (+ e 28) (aref *rn-nlen* c))
                               (romfs-entry-name (+ e rom-file-entry) c)
                               (setf (aref *rn-toff* c) off (aref *rn-data* c) data (aref *rn-file* nf) c)
                               (setq nf (+ nf 1) prev off data (+ data (aref *rn-size* c))
                                     off (+ off (entry-size rom-file-entry c)))))))))
            ;; the folders' entries, now that their first files are known
            (dotimes (k *romfs-n*)
              (when (= (aref *rn-dir* k) 1)
                (let* ((e (+ dtab (aref *rn-toff* k))) (parent (aref *rn-toff* (aref *rn-parent* k)))
                       (next (+ k 1)) (sib rom-none) (b (mod (romfs-hash parent k) dbuckets)))
                  (declare (type u32 e parent next sib b))
                  (loop while (and (< next *romfs-n*) (= (aref *rn-dir* next) 0)) do (setq next (+ next 1)))
                  (when (and (/= k 0) (< next *romfs-n*) (= (aref *rn-parent* next) (aref *rn-parent* k)))
                    (setq sib (aref *rn-toff* next)))
                  (m32 e parent)
                  (m32 (+ e 4) sib)
                  (m32 (+ e 8) (romfs-first-of k 1))
                  (m32 (+ e 12) (romfs-first-of k 0))
                  (m32 (+ e 16) (m32-get (+ dhash (* 4 b))))
                  (m32 (+ dhash (* 4 b)) (aref *rn-toff* k))
                  (m32 (+ e 20) (aref *rn-nlen* k))
                  (romfs-entry-name (+ e rom-dir-entry) k))))
            (setq *romfs-meta-size* end
                  *romfs-data-off* (logand (+ end #x1FF) (lognot #x1FF))
                  *romfs-size* (+ *romfs-data-off* data)
                  *romfs-dirs* ndirs *romfs-files* nf)
            (dotimes (i nf)
              (let ((c (aref *rn-file* i)))
                (setf (aref *rn-data* c) (+ (aref *rn-data* c) *romfs-data-off*))))
            (m64 0 #x50)
            (m64 8 dhash)
            (m64 16 (* 4 dbuckets))
            (m64 24 dtab)
            (m64 32 dbytes)
            (m64 40 fhash)
            (m64 48 (* 4 fbuckets))
            (m64 56 ftab)
            (m64 64 fbytes)
            (m64 72 *romfs-data-off*)
            0)))))

;;; ---- the RomFS --------------------------------------------------------------------------

(defun romfs-init (dir len)
  "the RomFS of the game folder named by the LEN bytes at flat DIR (see the header)"
  (declare (type u32 dir len))
  (romfs-close-open)
  (when (/= *romfs-h* 0) (host-file-close (- *romfs-h* 1)))
  (setq *romfs-kind* +romfs-none+ *romfs-size* 0 *romfs-h* 0 *romfs-n* 0 *romfs-dirs* 0 *romfs-files* 0
        *romfs-meta-size* 0 *romfs-data-off* 0 *romfs-game-len* (min len romfs-game-max))
  (dotimes (i *romfs-game-len*) (setf (aref *romfs-game* i) (mem-read 8 (+ dir i))))
  (let* ((top *stage-top*) (p (romfs-stage-game 10)) (h 0))
    (declare (type (signed-byte 32) h))
    (put-literal (+ p *romfs-game-len*) "/romfs.bin")
    (setq h (host-file-open p (+ *romfs-game-len* 10)))
    (if (>= h 0)
        (setq *romfs-kind* +romfs-image+ *romfs-h* (+ h 1) *romfs-size* (wrap 64 (max 0 (host-file-size h))))
        (let ((over (romfs-list)))
          (declare (type u32 over))
          (cond ((/= over 0)
                 (say 0 "fs: the game's romfs/ passes the kit's limits (" (udec romfs-nodes) " folders and files, "
                      (udec romfs-names) " bytes of names, " (udec romfs-depth) " folders deep): no RomFS"))
                ((= *romfs-n* 1) nil)
                ((/= (romfs-layout) 0)
                 (say 0 "fs: the tables of the game's romfs/ pass the kit's " (udec romfs-meta-max) " bytes: no RomFS"))
                (t (setq *romfs-kind* +romfs-built+)))))
    (setq *stage-top* top))
  (case *romfs-kind*
    (1 (say 1 "fs: the RomFS: romfs.bin, " (udec *romfs-size*) " bytes"))
    (2 (say 1 "fs: the RomFS: made from romfs/, " (udec *romfs-dirs*) " folders, " (udec *romfs-files*) " files, "
            (udec *romfs-size*) " bytes"))
    (t (setq *romfs-n* 0) (say 1 "fs: the game has no RomFS (no romfs.bin, nothing in romfs/)")))
  nil)

(defun romfs-file-read (c rel dst n)
  "N bytes of file node C at REL into the wide space at DST -> 0, or -1"
  (declare (type u32 c) (type u64 rel dst n))
  (when (/= *romfs-open* (+ c 1))
    (romfs-close-open)
    (let* ((top *stage-top*) (p (romfs-node-path c)) (h (host-file-open p *romfs-path-len*)))
      (declare (type (signed-byte 32) h))
      (when (>= h 0) (setq *romfs-open* (+ c 1) *romfs-open-h* (wrap 32 h)))
      (setq *stage-top* top)))
  (if (/= *romfs-open* (+ c 1))
      (progn (zero-wide dst n) -1)
      (host-file-to-wide *romfs-open-h* rel dst n)))

(defun romfs-read (off dst size)
  "SIZE bytes of the image at OFF into the wide space at DST (the caller
   checked the range) -> 0, or -1 when a part could not be read from the
   host (that part 0)"
  (declare (type u64 off dst size))
  (let ((r 0) (o off) (d dst) (left size))
    (declare (type (signed-byte 32) r) (type u64 o d left))
    (if (= *romfs-kind* +romfs-image+)
        (setq r (host-file-to-wide (- *romfs-h* 1) off dst size))
        (loop while (> left 0) do
          (let ((n 0))
            (declare (type u64 n))
            (if (< o *romfs-meta-size*)
                (progn (setq n (min left (- *romfs-meta-size* o)))
                       (dotimes (i n) (ww8 (+ d i) (aref *romfs-meta* (+ o i)))))
                ;; the last file that starts at or before O
                (let ((lo 0) (hi *romfs-files*))
                  (declare (type u32 lo hi))
                  (loop while (< lo hi) do
                    (let ((mid (+ lo (ash (- hi lo) -1))))
                      (declare (type u32 mid))
                      (if (<= (aref *rn-data* (aref *rn-file* mid)) o) (setq lo (+ mid 1)) (setq hi mid))))
                  (let ((c (if (> lo 0) (aref *rn-file* (- lo 1)) 0)))
                    (declare (type u32 c))
                    (if (and (> lo 0) (< (- o (aref *rn-data* c)) (aref *rn-size* c)))
                        (progn (setq n (min left (- (+ (aref *rn-data* c) (aref *rn-size* c)) o)))
                               (when (/= (romfs-file-read c (- o (aref *rn-data* c)) d n) 0) (setq r -1)))
                        ;; padding: up to the next file, or past the last
                        (progn (setq n (if (< lo *romfs-files*)
                                           (min left (- (aref *rn-data* (aref *rn-file* lo)) o))
                                           left))
                               (zero-wide d n))))))
            (setq o (+ o n) d (+ d n) left (- left n)))))
    r))
