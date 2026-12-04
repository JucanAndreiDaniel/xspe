;;;; fsp.lisp - fsp-srv: the game's RomFS as an IStorage, its saves and the SD card as IFileSystems.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/filesystem/fs.c ([SCARLETNX]: the
;;;; nn_fssrv_sf_* handlers, at the commit before its fsp-srv went, 3e55ae45).
;;;;
;;;; The interfaces are fs.swipc's (src/sys/horizon/service/fs.swipc, a copy
;;;; of ScarletNX's; src/sys/horizon/ipc/gen/ifaces.lisp). The storage is
;;;; src/sys/horizon/fs: an IFileSystem, an IFile and an IDirectory each
;;;; keep their slot of its tables in *OBJ-DATA*, and give it back when
;;;; their last reference goes (FSP-OBJ-FREED, hooks.lisp).
;;;;
;;;;   * OpenSaveDataFileSystem (51), its forms by system save id (52) and
;;;;     read-only (53): the save of the attribute's type (the
;;;;     SaveDataAttribute at 8: the program id at 0, the user id at 8, the
;;;;     system save id at 0x18, the type at 0x20). OpenSdCardFileSystem
;;;;     (18): the SD card. IsSdCardAccessible (631): yes.
;;;;   * OpenDataStorageByCurrentProcess (200), by the program id when it is
;;;;     the game's (201), with program index 0 (205): the RomFS. A game with
;;;;     no RomFS gets a storage of size 0 (said once). Another program or
;;;;     index: TargetNotFound.
;;;;   * The file systems and storages of other partitions (0, 2, 7, 8, 9,
;;;;     11, 12, 17, 19, 30, 31, 36, 100, 110, 203, 204, 206, 1008):
;;;;     PartitionNotFound, as on a console with no such content (204 with
;;;;     an index past 0: TargetNotFound).
;;;;   * GetProgramIndexForAccessLog (1011): program 0 of 1.
;;;;   * A transfer (IStorage and IFile Read and Write): a negative offset is
;;;;     InvalidOffset, a negative size or one past the buffer InvalidSize.
;;;;     The RomFS is read-only (Write and SetSize: UnsupportedOperation); a
;;;;     read past its end is OutOfRange.
;;;;   * IFileSystem, IFile and IDirectory: src/sys/horizon/fs/files.lisp.
;;;;
;;;; Not ported yet: the save data info readers (60, 61, 62) and their extra
;;;; data (71), the device operator (400), the event notifiers (500, 501,
;;;; 510), the multi-commit manager (1200), the transfer prohibiter (83), a
;;;; storage by data id (202): answered as stubs, counted and said once.

(in-package :sys.horizon.service)

(defparameter *fsp-said* 0)   ; bit 0: no RomFS said

(defun fsp-reset ()
  (fs-files-reset)
  (setq *fsp-said* 0)
  nil)

;; the last reference to object O went: its slot of the storage's tables back
(defun fsp-obj-freed (o)
  (declare (type u32 o))
  (let ((i (aref *obj-iface* o)) (d (aref *obj-data* o)))
    (cond ((= i (iface-of "nn::fssrv::sf::IFileSystem")) (fss-close d))
          ((= i (iface-of "nn::fssrv::sf::IFile")) (file-close d))
          ((= i (iface-of "nn::fssrv::sf::IDirectory")) (dir-close d))))
  nil)

;; an object of IFACE that keeps the storage's slot SLOT (FS-NONE: none was
;; free), into the output VAR -> the result; the slot closed with CLOSE when
;; no object is free
(defmacro fsp-give (var iface slot close)
  (let ((s (gensym "SLOT")) (o (gensym "OBJ")))
    `(let ((,s ,slot))
       (declare (type u32 ,s))
       (if (= ,s fs-none)
           rc-out-of-handles
           (let ((,o (obj-new (iface-of ,iface) 0)))
             (declare (type u32 ,o))
             (if (= ,o obj-max)
                 (progn (,close ,s) rc-out-of-handles)
                 (progn (setf (aref *obj-data* ,o) ,s) (setq ,var (+ ,o 1)) rc-ok)))))))

(defun fsp-storage ()
  "the RomFS's storage -> an object's index + 1, or 0"
  (when (and (= *romfs-kind* +romfs-none+) (= (logand *fsp-said* 1) 0))
    (setq *fsp-said* (logior *fsp-said* 1))
    (ipc-say 1 "fsp-srv: the game has no RomFS: its storage is empty"))
  (let ((o (obj-new (iface-of "nn::fssrv::sf::IStorage") 0)))
    (declare (type u32 o))
    (if (= o obj-max) 0 (+ o 1))))

(defmacro fsp-give-storage (var)
  (let ((s (gensym "S")))
    `(let ((,s (fsp-storage)))
       (if (= ,s 0) rc-out-of-handles (progn (setq ,var ,s) rc-ok)))))

(defun fsp-check-transfer (offset size buffer-size)
  "a transfer of SIZE bytes at OFFSET (signed) through a buffer of
   BUFFER-SIZE bytes -> 0, or the result that refuses it"
  (declare (type (signed-byte 64) offset size) (type u64 buffer-size))
  (cond ((< offset 0) rc-fs-invalid-offset)
        ((< size 0) rc-fs-invalid-size)
        ((> size buffer-size) rc-fs-invalid-size)
        (t rc-ok)))

(defservice fsp "nn::fssrv::sf::IFileSystemProxy"
  (open-file-system rc-fs-partition-not-found)
  (open-data-file-system-by-current-process rc-fs-partition-not-found)
  (open-file-system-with-patch rc-fs-partition-not-found)
  (open-file-system-with-id rc-fs-partition-not-found)
  (open-data-file-system-by-program-id rc-fs-partition-not-found)
  (open-bis-file-system rc-fs-partition-not-found)
  (open-bis-storage rc-fs-partition-not-found)
  (open-host-file-system rc-fs-partition-not-found)
  (open-sd-card-file-system
   (fsp-give filesystem "nn::fssrv::sf::IFileSystem" (fss-open-sd) fss-close))
  (format-sd-card-file-system rc-fs-partition-not-found)
  (open-game-card-storage rc-fs-partition-not-found)
  (open-game-card-file-system rc-fs-partition-not-found)
  (open-host-file-system-with-option rc-fs-partition-not-found)
  (open-save-data-file-system
   (fsp-give filesystem "nn::fssrv::sf::IFileSystem" (fss-open-save (wr8 (+ attribute #x20)) attribute) fss-close))
  (open-save-data-file-system-by-system-save-data-id
   (fsp-give filesystem "nn::fssrv::sf::IFileSystem" (fss-open-save (wr8 (+ attribute #x20)) attribute) fss-close))
  (open-read-only-save-data-file-system
   (fsp-give filesystem "nn::fssrv::sf::IFileSystem" (fss-open-save (wr8 (+ attribute #x20)) attribute) fss-close))
  (open-image-directory-file-system rc-fs-partition-not-found)
  (open-content-storage-file-system rc-fs-partition-not-found)
  (open-data-storage-by-current-process (fsp-give-storage storage))
  (open-data-storage-by-program-id
   (if (/= program-id *npdm-title*) rc-fs-target-not-found (fsp-give-storage storage)))
  (open-patch-data-storage-by-current-process rc-fs-partition-not-found)
  (open-data-file-system-with-program-index
   (if (/= program-index 0) rc-fs-target-not-found rc-fs-partition-not-found))
  (open-data-storage-with-program-index
   (if (/= program-index 0) rc-fs-target-not-found (fsp-give-storage storage)))
  (open-data-storage-by-path rc-fs-partition-not-found)
  (is-sd-card-accessible (setq accessible 1) rc-ok)
  (open-registered-update-partition rc-fs-partition-not-found)
  (get-program-index-for-access-log (setq program-index 0 program-count 1) rc-ok))

;;; ---- IStorage: the RomFS ----------------------------------------------------------------

(defservice storage "nn::fssrv::sf::IStorage"
  (read
   (let ((r (fsp-check-transfer offset size buffer-size)))
     (cond ((/= r rc-ok) r)
           ((= size 0) rc-ok)
           ((> (+ offset size) *romfs-size*) rc-fs-out-of-range)
           ((/= (romfs-read offset buffer size) 0) rc-fs-out-of-range)
           (t rc-ok))))
  (write
   (let ((r (fsp-check-transfer offset size buffer-size)))
     (if (/= r rc-ok) r rc-fs-unsupported-operation)))
  (flush rc-ok)
  (set-size (if (< size 0) rc-fs-invalid-size rc-fs-unsupported-operation))
  (get-size (setq size *romfs-size*) rc-ok)
  (operate-range rc-ok))

;;; ---- IFileSystem, IFile, IDirectory: the folders --------------------------------------------

;; the path in the buffer PATH read into path slot SLOT, then BODY -> the
;; path's result, or BODY's
(defmacro with-fs-path ((slot path) &body body)
  (let ((r (gensym "R")))
    `(let ((,r (fs-path-read ,slot ,path ,(intern (concatenate 'string (symbol-name path) "-SIZE") (symbol-package path)))))
       (if (/= ,r rc-ok) ,r (progn ,@body)))))

(defservice fsys "nn::fssrv::sf::IFileSystem"
  (create-file
   (if (< size 0) rc-fs-invalid-size (with-fs-path (0 path) (fs-create (aref *obj-data* self) 0 size))))
  (delete-file (with-fs-path (0 path) (fs-remove (aref *obj-data* self) 0)))
  (create-directory (with-fs-path (0 path) (fs-create (aref *obj-data* self) 1 0)))
  (delete-directory (with-fs-path (0 path) (fs-remove (aref *obj-data* self) 1)))
  (delete-directory-recursively (with-fs-path (0 path) (fs-remove (aref *obj-data* self) 2)))
  (clean-directory-recursively (with-fs-path (0 path) (fs-remove (aref *obj-data* self) 3)))
  (rename-file
   (with-fs-path (0 old-path) (with-fs-path (1 new-path) (fs-rename (aref *obj-data* self) 0))))
  (rename-directory
   (with-fs-path (0 old-path) (with-fs-path (1 new-path) (fs-rename (aref *obj-data* self) 1))))
  (get-entry-type
   (with-fs-path (0 path)
     (let ((r (fs-entry-type (aref *obj-data* self))))
       (setq type *fs-out*)
       r)))
  (open-file
   (with-fs-path (0 path)
     (let ((r (fs-file-open (aref *obj-data* self) mode)))
       (if (/= r rc-ok) r (fsp-give file "nn::fssrv::sf::IFile" (wrap 32 *fs-out*) file-close)))))
  (open-directory
   (with-fs-path (0 path)
     (let ((r (fs-dir-open (aref *obj-data* self) mode)))
       (if (/= r rc-ok) r (fsp-give directory "nn::fssrv::sf::IDirectory" (wrap 32 *fs-out*) dir-close)))))
  (commit rc-ok)
  (get-free-space-size (with-fs-path (0 path) (setq size fs-free-space) rc-ok))
  (get-total-space-size (with-fs-path (0 path) (setq size fs-total-space) rc-ok))
  (get-file-time-stamp-raw
   ;; nn::fs::FileTimeStampRaw: created, accessed, modified (the host's one
   ;; time each), then whether they are local times
   (with-fs-path (0 path)
     (let ((r (fs-time-stamp (aref *obj-data* self))))
       (when (= r rc-ok)
         (out-put timestamp 8 *fs-out*)
         (out-put (+ timestamp 8) 8 *fs-out*)
         (out-put (+ timestamp 16) 8 *fs-out*)
         (out-put (+ timestamp 24) 1 1))
       r))))

(defservice ifile "nn::fssrv::sf::IFile"
  (read
   (let ((r (fsp-check-transfer offset size buffer-size)))
     (if (/= r rc-ok)
         r
         (let ((r2 (file-read (aref *obj-data* self) offset buffer size)))
           (setq bytes-read *fs-out*)
           r2))))
  (write
   (let ((r (fsp-check-transfer offset size buffer-size)))
     (if (/= r rc-ok) r (file-write (aref *obj-data* self) offset buffer size))))
  (flush (file-flush (aref *obj-data* self)))
  (set-size (if (< size 0) rc-fs-invalid-size (file-set-size (aref *obj-data* self) size)))
  (get-size (setq size (file-size (aref *obj-data* self))) rc-ok)
  (operate-range rc-ok))

(defservice idir "nn::fssrv::sf::IDirectory"
  (read
   (setq count (dir-read (aref *obj-data* self) entries (floor entries-size #x310)))
   rc-ok)
  (get-entry-count
   (setq count (dir-count (aref *obj-data* self)))
   rc-ok))
