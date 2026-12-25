;;;; savedata.lisp - save data (libSceSaveData) and its dialog (libSceSaveDataDialog).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game's save data is a set of directories it names (a dirName of at
;;;; most 32 bytes), each mounted at "/savedataN" while the game reads and
;;;; writes its files there with the kernel's file calls. Here a save data
;;;; directory is the host directory ps4/savedata/1/<TITLE_ID>/<dirName> of
;;;; the platform's file system root (--fs-root, default ./kit-fs; the
;;;; title id from the game's sce_sys/param.sfo, or the game directory's
;;;; name when it has none), made when the game mounts
;;;; it with a create mode; kernel.lisp's "/savedataN" descriptors read and
;;;; write it in place. Its sce_sys directory keeps what the library keeps:
;;;; param.bin (the SceSaveDataParam the game sets) and blocks.bin (the
;;;; blocks it was made with, a u64; a directory without one counts the
;;;; most, 16384). Free space is not counted (a mount never runs out of
;;;; room: its free blocks are its blocks), no icon is kept, nothing is ever
;;;; corrupted, and a backup is only its completion event. Another title's
;;;; save data (a transferring mount) is ps4/savedata/1/<its title id>. Save data
;;;; memory (the PS5's sceSaveData*SaveDataMemory2) is files in a directory
;;;; there too (below).
;;;;
;;;; The dialog has no picture: it is answered at once. A list, message or
;;;; error dialog finishes at its first status update after it opens, with
;;;; its first button (OK or YES) pressed and the first save data listed
;;;; chosen; a progress bar runs until the game closes it.
;;;;
;;;; Mount3, transferring mounts, deletion, parameters, mount information,
;;;; transactions (prepare, commit), backups and the event queue (at most 20
;;;; events, the oldest dropped) as [KYTYPS5] src/libs/libSaveData.cpp has them.
;;;;
;;;; Structures, mount modes, statuses, results and error codes as shadPS4's
;;;; src/core/libraries/save_data (savedata.cpp, savedata.h,
;;;; savedata_error.h, dialog/savedatadialog.cpp, dialog/savedatadialog_ui.h)
;;;; and src/core/libraries/system/commondialog.h declare them [SHADPS4];
;;;; param.sfo's layout (PSF: a key table and a data table) as the PS3's
;;;; (src/sys/ps3/loader/psf.lisp).

(in-package :os.orbis)

(defconstant +sd-error-parameter+ #x809F0000)
(defconstant +sd-error-busy+ #x809F0003)
(defconstant +sd-error-not-mounted+ #x809F0004)
(defconstant +sd-error-exists+ #x809F0007)
(defconstant +sd-error-not-found+ #x809F0008)
(defconstant +sd-error-internal+ #x809F000B)
(defconstant +sd-error-mount-full+ #x809F000C)
(defconstant +sd-error-broken+ #x809F000F)
(defconstant +sd-error-invalid-login-user+ #x809F0011)
(defconstant +sd-blocks-min+ 48)
(defconstant +sd-blocks-max+ 16384)
(defconstant +sd-param-size+ 1328)
(defconstant +sd-mode-create+ 4)
(defconstant +sd-mode-create2+ #x20)

;;; ---- the title id ------------------------------------------------------------------------------

(declaim (type (simple-array u8 (16)) *title-id*) (type u32 *title-id-len*))
(defparameter *title-id* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *title-id-len* 0)

(defun title-id-load ()
  "*TITLE-ID* from /app0/sce_sys/param.sfo's TITLE_ID, once; without one, the game directory's name"
  (when (= *title-id-len* 0)
    (let* ((top *stage-top*) (name (stage-alloc 64)) (buf (stage-alloc #x10000)))
      (mem-write 8 (+ name (put-literal name "/app0/sce_sys/param.sfo")) 0)
      (let ((fd (file-open name 0)))
        (when (>= fd 0)
          (let ((n (file-read fd buf #x10000 0)))
            (fd-close fd)
            (when (and (>= n 20) (= (mem-read 32 buf :le) #x46535000))
              (let ((keys (+ buf (mem-read 32 (+ buf 8) :le))) (data (+ buf (mem-read 32 (+ buf 12) :le)))
                    (count (min 256 (mem-read 32 (+ buf 16) :le))))
                (dotimes (i count)
                  (let ((e (+ buf 20 (* 16 i))))
                    (when (bytes= (+ keys (mem-read 16 e :le)) "TITLE_ID")
                      (let ((v (+ data (mem-read 32 (+ e 12) :le))))
                        (setq *title-id-len* (min 16 (cstr-len (wrap 32 v) 16)))
                        (dotimes (k *title-id-len*) (setf (aref *title-id* k) (mem-read 8 (+ v k)))))))))))))
      ;; without one, the game directory's name (its first 16 bytes)
      (when (= *title-id-len* 0)
        (let ((s 0))
          (declare (type u32 s))
          (dotimes (i *game-dir-len*) (when (= (mem-read 8 (+ *game-dir* i)) 47) (setq s (+ i 1))))
          (setq *title-id-len* (min 16 (- *game-dir-len* s)))
          (dotimes (k *title-id-len*) (setf (aref *title-id* k) (mem-read 8 (+ *game-dir* s k))))))
      (setq *stage-top* top)))
  nil)

(defun title-running-p (title)
  "is the NUL-ended title id at TITLE (at most 9 characters) the running title's"
  (declare (type u64 title))
  (title-id-load)
  (let ((n (min 9 *title-id-len*)))
    (and (= (cstr-len (wrap 32 title) 10) n)
         (dotimes (k n t) (unless (= (mem-read 8 (+ title k)) (aref *title-id* k)) (return nil))))))

(defun sd-root (buf) (declare (type u64 buf)) (sd-root-of buf 0))

(defun sd-root-of (buf title)
  "\"/ps4/savedata/1/<title id>\" at BUF, each directory made -> its length; the title id the
   SceSaveDataTitleId at guest TITLE (at most 9 bytes), the game's own when TITLE is 0"
  (declare (type u64 buf title))
  (title-id-load)
  (let ((n (put-literal buf "/ps4")))
    (host-fs-mkdir (wrap 32 buf) n)
    (setq n (+ n (put-literal (+ buf n) "/savedata")))
    (host-fs-mkdir (wrap 32 buf) n)
    (setq n (+ n (put-literal (+ buf n) "/1/")))
    (host-fs-mkdir (wrap 32 buf) (- n 1))
    (if (= title 0)
        (progn (dotimes (k *title-id-len*) (mem-write 8 (+ buf n k) (aref *title-id* k)))
               (setq n (+ n *title-id-len*)))
        (let ((k (cstr-len (wrap 32 title) 9)))
          (guest-move (wrap 32 (+ buf n)) (wrap 32 title) k)
          (setq n (+ n k))))
    (host-fs-mkdir (wrap 32 buf) n)
    n))

(defun sd-dir-path (buf dirname) (declare (type u64 buf dirname)) (sd-dir-path-of buf 0 dirname))

(defun sd-dir-path-of (buf title dirname)
  "the host-fs path of save data DIRNAME (a guest SceSaveDataDirName) of TITLE (0: the game's) at BUF
   -> its length"
  (declare (type u64 buf title dirname))
  (let* ((n (sd-root-of buf title)) (k (cstr-len (wrap 32 dirname) 32)))
    (mem-write 8 (+ buf n) 47)
    (guest-move (+ buf n 1) (wrap 32 dirname) k)
    (+ n 1 k)))

;;; ---- mounts ---------------------------------------------------------------------------------------

(defun sd-mount-name (out n)
  "\"/savedataN\" (SceSaveDataMountPoint, 16 bytes) at OUT"
  (declare (type u64 out) (type u32 n))
  (guest-zero (wrap 32 out) 16)
  (let ((k (put-literal out "/savedata")))
    (if (>= n 10)
        (progn (mem-write 8 (+ out k) (+ 48 (floor n 10))) (mem-write 8 (+ out k 1) (+ 48 (mod n 10))))
        (mem-write 8 (+ out k) (+ 48 n))))
  nil)

;;; A save data directory's own files: "sce_sys/param.bin", "sce_sys/blocks.bin"

(defun sd-file-read (path len ea n)
  "up to N bytes of the host-fs file named by the LEN bytes at PATH, at EA -> its size; -1 when there
   is none, -2 when it is not read"
  (declare (type u64 path len ea n))
  (let ((h (host-fs-open (wrap 32 path) (wrap 32 len) 0)) (r -1))
    (declare (type (signed-byte 64) r))
    (when (>= h 0)
      (setq r (host-fs-size (wrap 32 h)))
      (when (and (> r 0) (< (host-fs-read (wrap 32 h) (wrap 32 ea) (min n r)) (min n r))) (setq r -2))
      (host-fs-close (wrap 32 h)))
    r))

(defun sd-file-write (path len ea n)
  "the N bytes at EA as the host-fs file named by the LEN bytes at PATH -> 0 or INTERNAL"
  (declare (type u64 path len ea n))
  (if (= (file-write-whole (wrap 32 path) (wrap 32 len) (wrap 32 ea) n) 1) 0 +sd-error-internal+))

(defun sd-sys-path (buf len file)
  "after the directory path at BUF (LEN bytes): \"/sce_sys\" (made), then FILE's name (0 param.bin, 1
   blocks.bin) -> the length"
  (declare (type u64 buf len file))
  (let ((n (+ len (put-literal (+ buf len) "/sce_sys"))))
    (host-fs-mkdir (wrap 32 buf) n)
    (+ n (if (= file 0) (put-literal (+ buf n) "/param.bin") (put-literal (+ buf n) "/blocks.bin")))))

(defun sd-param-load (buf len dst)
  "the parameters of the directory at BUF (LEN bytes) at DST (all 0 when it has none) -> 0 or BROKEN"
  (declare (type u64 buf len dst))
  (guest-zero (wrap 32 dst) +sd-param-size+)
  (let ((r (sd-file-read buf (sd-sys-path buf len 0) dst +sd-param-size+)))
    (if (or (= r -1) (= r +sd-param-size+)) 0 (progn (guest-zero (wrap 32 dst) +sd-param-size+) +sd-error-broken+))))

(defun sd-param-store (buf len src)
  "the parameters at SRC as the directory's at BUF (LEN bytes) -> 0 or INTERNAL"
  (declare (type u64 buf len src))
  (sd-file-write buf (sd-sys-path buf len 0) src +sd-param-size+))

(defun sd-blocks (buf len)
  "the blocks the directory at BUF (LEN bytes) was made with (the most when it does not say)"
  (declare (type u64 buf len))
  (let* ((top *stage-top*) (b (stage-alloc 8)) (r (sd-file-read buf (sd-sys-path buf len 1) b 8))
         (v (mem-read 64 b :le)))
    (setq *stage-top* top)
    (if (and (= r 8) (>= v +sd-blocks-min+) (<= v +sd-blocks-max+)) v +sd-blocks-max+)))

(defun sd-mount-dir (mp buf)
  "the host-fs directory of mount point MP (a SceSaveDataMountPoint) at BUF -> its length, 0 when MP
   is no save data mount"
  (declare (type u64 mp buf))
  (let ((n (if (or (= mp 0) (/= (mem-read 8 mp) 47)) -1 (mount-of mp))))
    (declare (type (signed-byte 32) n))
    (if (or (< n 0) (>= n +max-mounts+) (= (aref *mount-len* n) 0))
        0
        (let ((len (aref *mount-len* n)))
          (dotimes (k len) (mem-write 8 (+ buf k) (aref *mount-path* (+ (* 256 n) k))))
          len))))

(defun sd-mounted-p (buf len)
  "is the directory at BUF (LEN bytes) mounted?"
  (declare (type u64 buf len))
  (let ((busy 0))
    (declare (type u32 busy))
    (dotimes (i +max-mounts+)
      (when (and (= (aref *mount-len* i) len)
                 (let ((same 1))
                   (declare (type u32 same))
                   (dotimes (k len)
                     (when (/= (aref *mount-path* (+ (* 256 i) k)) (mem-read 8 (+ buf k))) (setq same 0)))
                   (= same 1)))
        (setq busy 1)))
    (= busy 1)))

;;; ---- mounts ----------------------------------------------------------------------------------------

;; SceSaveDataMountResult: mountPoint[16] at 0, requiredBlocks (u64) at 16, mountStatus (u32: 1
;; created) at 28. Mount modes: 1 read, 2 read/write, 4 create (refused when it exists), #x20 create
;; when missing; a directory made needs 48 to 16384 blocks
(defun sd-mount (buf len mode blocks result)
  "mount the save data directory at BUF (LEN bytes) with MODE (made with BLOCKS) -> 0 or an error"
  (declare (type u64 buf len mode blocks result))
  (let ((exists (= (host-fs-stat (wrap 32 buf) (wrap 32 len)) +host-fs-isdir+)) (slot -1)
        (create (logand mode (logior +sd-mode-create+ +sd-mode-create2+))))
    (declare (type (signed-byte 32) slot))
    (dotimes (i +max-mounts+) (when (and (< slot 0) (= (aref *mount-len* i) 0)) (setq slot i)))
    (cond ((sd-mounted-p buf len) +sd-error-busy+)
          ((< slot 0) +sd-error-mount-full+)
          ((and exists (logbitp 2 mode)) +sd-error-exists+)
          ((and (not exists) (= create 0)) +sd-error-not-found+)
          ((and (not exists) (or (< blocks +sd-blocks-min+) (> blocks +sd-blocks-max+))) +sd-error-parameter+)
          (t
           (unless exists
             (host-fs-mkdir (wrap 32 buf) (wrap 32 len))
             (let* ((top *stage-top*) (p (stage-alloc +sd-param-size+)))
               (guest-zero (wrap 32 p) +sd-param-size+)
               (mem-write 64 p blocks :le)
               (sd-file-write buf (sd-sys-path buf len 1) p 8)
               (mem-write 64 p 0 :le)
               (sd-param-store buf len p)
               (setq *stage-top* top)))
           (mount-set (wrap 32 slot) buf len)
           (guest-zero (wrap 32 result) 64)
           (sd-mount-name result (wrap 32 slot))
           (when (not exists) (mem-write 32 (+ result 28) 1 :le))
           (say 2 "savedata: mount " (text (wrap 32 buf) len) " at /savedata" (udec slot))
           0))))

;; SceSaveDataMount2: userId (s32) at 0, dirName* at 8, blocks (u64) at 16, mountMode (u32) at 24
(defhle "libSceSaveData" "sceSaveDataMount2" :ret :i32 :args ((mount :addr) (result :addr))
  (let ((dirname (if (= mount 0) 0 (mem-read 64 (+ mount 8) :le))))
    (if (or (= dirname 0) (= result 0))
        +sd-error-parameter+
        (let* ((top *stage-top*) (buf (stage-alloc 512))
               (r (sd-mount buf (sd-dir-path buf dirname) (mem-read 32 (+ mount 24) :le)
                            (mem-read 64 (+ mount 16) :le) result)))
          (setq *stage-top* top)
          r))))
;; SceSaveDataMount3: userId at 0, dirName* at 8, blocks at 16, systemBlocks at 24, mountMode (u32) at
;; 32, resource (s32: a transaction's) at 40
(defhle "libSceSaveData" "sceSaveDataMount3" :ret :i32 :args ((mount :addr) (result :addr))
  (let ((dirname (if (= mount 0) 0 (mem-read 64 (+ mount 8) :le))))
    (cond ((or (= dirname 0) (= result 0) (= (mem-read 8 dirname) 0)) +sd-error-parameter+)
          ((logbitp 31 (mem-read 32 mount :le)) +sd-error-invalid-login-user+)
          (t (let* ((top *stage-top*) (buf (stage-alloc 512))
                    (r (sd-mount buf (sd-dir-path buf dirname) (mem-read 32 (+ mount 32) :le)
                                 (mem-read 64 (+ mount 16) :le) result)))
               (setq *stage-top* top)
               r)))))
;; SceSaveDataTransferringMount: userId at 0, titleId* at 8, dirName* at 16, fingerprint* at 24:
;; another title's save data, which must exist, mounted to be read
(defun sd-transferring-mount (mount result)
  (declare (type u64 mount result))
  (let ((title (if (= mount 0) 0 (mem-read 64 (+ mount 8) :le)))
        (dirname (if (= mount 0) 0 (mem-read 64 (+ mount 16) :le))))
    (cond ((or (= title 0) (= dirname 0) (= result 0) (= (mem-read 8 title) 0) (= (mem-read 8 dirname) 0))
           +sd-error-parameter+)
          ((logbitp 31 (mem-read 32 mount :le)) +sd-error-invalid-login-user+)
          (t (guest-zero (wrap 32 result) 64)
             (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-dir-path-of buf title dirname))
                    (r (if (= (host-fs-stat (wrap 32 buf) (wrap 32 len)) +host-fs-isdir+)
                           (sd-mount buf len 1 0 result)
                           +sd-error-not-found+)))
               (setq *stage-top* top)
               r)))))

(defhle "libSceSaveData" "sceSaveDataTransferringMountPs4" :ret :i32 :args ((mount :addr) (result :addr)) (sd-transferring-mount mount result))
(defhle "libSceSaveData" "sceSaveDataTransferringMount" :ret :i32 :args ((mount :addr) (result :addr)) (sd-transferring-mount mount result))

;;; ---- events ---------------------------------------------------------------------------------------
;;; What an asynchronous request reports when done. SceSaveDataEvent (104 bytes): type (u32: 1 unmount
;;; backup end, 2 backup end, 3 memory sync end, 4 commit backup end) at 0, errorCode at 4, userId at
;;; 8, titleId (16 bytes) at 16, dirName (32) at 32

(defconstant +sd-events+ 20)
(declaim (type (simple-array u32 (20)) *sd-ev-type* *sd-ev-error* *sd-ev-user*)
         (type (simple-array u8 (320)) *sd-ev-title*) (type (simple-array u8 (640)) *sd-ev-dir*)
         (type u32 *sd-ev-first* *sd-ev-count*))
(defparameter *sd-ev-type* (make-array 20 :element-type 'u32 :initial-element 0))
(defparameter *sd-ev-error* (make-array 20 :element-type 'u32 :initial-element 0))
(defparameter *sd-ev-user* (make-array 20 :element-type 'u32 :initial-element 0))
(defparameter *sd-ev-title* (make-array 320 :element-type 'u8 :initial-element 0))
(defparameter *sd-ev-dir* (make-array 640 :element-type 'u8 :initial-element 0))
(defparameter *sd-ev-first* 0)
(defparameter *sd-ev-count* 0)

(defun sd-event (type user title dir error)
  "queue an event of TYPE for USER, of the title id at guest TITLE (0 none, 1 the game's own) and the
   directory name at guest DIR (0 none), with ERROR; the oldest dropped when the queue is full"
  (declare (type u64 type user title dir error))
  (when (= *sd-ev-count* +sd-events+)
    (setq *sd-ev-first* (mod (+ *sd-ev-first* 1) +sd-events+) *sd-ev-count* (- *sd-ev-count* 1)))
  (let ((i (mod (+ *sd-ev-first* *sd-ev-count*) +sd-events+)))
    (setf (aref *sd-ev-type* i) (wrap 32 type) (aref *sd-ev-error* i) (wrap 32 error)
          (aref *sd-ev-user* i) (wrap 32 user))
    (dotimes (k 16)
      (setf (aref *sd-ev-title* (+ (* 16 i) k))
            (cond ((= title 0) 0)
                  ((= title 1) (if (< k (min 9 *title-id-len*)) (aref *title-id* k) 0))
                  ((< k 10) (mem-read 8 (+ title k)))
                  (t 0))))
    (dotimes (k 32) (setf (aref *sd-ev-dir* (+ (* 32 i) k)) (if (= dir 0) 0 (mem-read 8 (+ dir k)))))
    (setq *sd-ev-count* (+ *sd-ev-count* 1)))
  nil)

;; (event_param event): the oldest event, NOT_FOUND when there is none
(defhle "libSceSaveData" "sceSaveDataGetEventResult" :ret :i32 :args ((param :addr) (event :addr))
  (cond ((= event 0) +sd-error-parameter+)
        ((= *sd-ev-count* 0) +sd-error-not-found+)
        (t (let ((i *sd-ev-first*))
             (guest-zero (wrap 32 event) 104)
             (mem-write 32 event (aref *sd-ev-type* i) :le)
             (mem-write 32 (+ event 4) (aref *sd-ev-error* i) :le)
             (mem-write 32 (+ event 8) (aref *sd-ev-user* i) :le)
             (dotimes (k 16) (mem-write 8 (+ event 16 k) (aref *sd-ev-title* (+ (* 16 i) k))))
             (dotimes (k 32) (mem-write 8 (+ event 32 k) (aref *sd-ev-dir* (+ (* 32 i) k))))
             (setq *sd-ev-first* (mod (+ i 1) +sd-events+) *sd-ev-count* (- *sd-ev-count* 1))
             0))))

;;; ---- transactions, backups, deletion -----------------------------------------------------------------

(declaim (type u32 *sd-next-resource*))
(defparameter *sd-next-resource* 1)
;; (size): a transaction's resource, a number from 1
(defhle "libSceSaveData" "sceSaveDataCreateTransactionResource" :ret :i32 :args ((size :u32))
  (let ((r *sd-next-resource*)) (setq *sd-next-resource* (+ r 1)) r))
(defhle "libSceSaveData" "sceSaveDataDeleteTransactionResource" :ret :i32 :args ((resource :i32)) 0)
;; (mp param): SceSaveDataPrepareParam {resource, prepareMode}: writes are made in place, so a
;; transaction has nothing to prepare
(defhle "libSceSaveData" "sceSaveDataPrepare" :ret :i32 :args ((mp :addr) (param :addr))
  (if (or (= mp 0) (= param 0)) +sd-error-parameter+ 0))
;; SceSaveDataCommitParam {resource (s32) at 0, commitMode (u32: bit 0 a backup after) at 4}
(defhle "libSceSaveData" "sceSaveDataCommit" :ret :i32 :args ((param :addr))
  (cond ((= param 0) +sd-error-parameter+)
        (t (when (logbitp 0 (mem-read 32 (+ param 4) :le)) (sd-event 4 0 0 0 0))
           0)))
;; a backup's progress (sceSaveDataGetProgress): 0.0 until one is made, then 1.0 (each is made at once)
(declaim (type u8 *sd-backup-done*))
(defparameter *sd-backup-done* 0)
;; SceSaveDataBackup {userId at 0, titleId* at 8, dirName* at 16, fingerprint* at 24}: no backup is
;; kept; its completion event is queued
(defhle "libSceSaveData" "sceSaveDataBackup" :ret :i32 :args ((backup :addr))
  (let ((dirname (if (= backup 0) 0 (mem-read 64 (+ backup 16) :le))))
    (if (= dirname 0)
        +sd-error-parameter+
        (progn (sd-event 2 (mem-read 32 backup :le) (mem-read 64 (+ backup 8) :le) dirname 0)
               (setq *sd-backup-done* 1)
               0))))

(defun sd-remove-tree (buf len)
  "remove the host-fs directory at BUF (LEN bytes) and all it holds -> 0 or INTERNAL"
  (declare (type u64 buf len))
  (let ((r 0) (i 0) (done 0))
    (declare (type u64 r i done))
    (loop while (= done 0)
          do (let ((e (host-fs-dirent (wrap 32 buf) (wrap 32 len) (wrap 32 i) (wrap 32 (+ buf len 1)) 255)))
               (if (< e 0)
                   (setq done 1)
                   (let* ((k (logand e #xFFFF)) (sub (+ len 1 k)))
                     (mem-write 8 (+ buf len) 47)
                     (let ((x (if (/= (logand e +host-fs-dirent-dir+) 0)
                                  (sd-remove-tree buf sub)
                                  (if (< (host-fs-unlink (wrap 32 buf) (wrap 32 sub)) 0) +sd-error-internal+ 0))))
                       ;; an entry not removed is passed over
                       (when (/= x 0) (setq r x i (+ i 1))))))))
    (when (< (host-fs-rmdir (wrap 32 buf) (wrap 32 len)) 0) (setq r +sd-error-internal+))
    r))

;; SceSaveDataDelete {userId at 0, titleId* at 8 (0: the game's), dirName* at 16}
(defhle "libSceSaveData" "sceSaveDataDelete" :ret :i32 :args ((del :addr))
  (let ((dirname (if (= del 0) 0 (mem-read 64 (+ del 16) :le))))
    (cond ((or (= dirname 0) (= (mem-read 8 dirname) 0)) +sd-error-parameter+)
          ((logbitp 31 (mem-read 32 del :le)) +sd-error-invalid-login-user+)
          (t (let* ((top *stage-top*) (buf (stage-alloc 1024))
                    (len (sd-dir-path-of buf (mem-read 64 (+ del 8) :le) dirname))
                    (r (cond ((sd-mounted-p buf len) +sd-error-busy+)
                             ((/= (host-fs-stat (wrap 32 buf) (wrap 32 len)) +host-fs-isdir+) +sd-error-not-found+)
                             (t (sd-remove-tree buf len)))))
               (say 2 "savedata: delete " (text (wrap 32 buf) len) " -> " (hex r 1))
               (setq *stage-top* top)
               r)))))

(defun sd-umount (mp)
  "unmount the mount point named at MP (a SceSaveDataMountPoint) -> 0 or an error"
  (declare (type u64 mp))
  (let ((n (if (= mp 0) -1 (mount-of mp))))
    (if (or (< n 0) (>= n +max-mounts+))
        (if (= mp 0) +sd-error-parameter+ +sd-error-not-mounted+)
        (progn (setf (aref *mount-len* n) 0) 0))))
(defhle "libSceSaveData" "sceSaveDataUmount" :ret :i32 :args ((mp :addr)) (sd-umount mp))
;; (mode mp): mode bit 16, a backup made as it unmounts: its completion event queued
(defhle "libSceSaveData" "sceSaveDataUmount2" :ret :i32 :args ((mode :u32) (mp :addr))
  (let ((r (sd-umount mp)))
    (when (and (= r 0) (logbitp 16 mode)) (sd-event 1 0 0 0 0))
    r))
(defhle "libSceSaveData" "sceSaveDataUmountWithBackup" :ret :i32 :args ((mp :addr)) (sd-umount mp))

;; initialized: by any Initialize, until Terminate (the calls that need it say NOT_INITIALIZED, as
;; [ANYPS5]; the others answer either way)
(defconstant +sd-error-not-initialized+ #x809F0001)
(declaim (type u8 *sd-init*))
(defparameter *sd-init* 0)
(defhle "libSceSaveData" "sceSaveDataInitialize" :ret :i32 :args ((param :addr)) (setq *sd-init* 1) 0)
(defhle "libSceSaveData" "sceSaveDataInitialize2" :ret :i32 :args ((param :addr)) (setq *sd-init* 1) 0)
(defhle "libSceSaveData" "sceSaveDataInitialize3" :ret :i32 :args ((param :addr)) (setq *sd-init* 1) 0)
(defhle "libSceSaveData" "sceSaveDataTerminate" :ret :i32 :args () (setq *sd-init* 0) 0)
;;; ---- parameters, icon, mount information -----------------------------------------------------------
;;; SceSaveDataParam (1328 bytes): title[128] at 0, subTitle[128] at 128, detail[1024] at 256, userParam
;;; (u32) at 1280, mtime (s64: the guest clock's seconds when last set) at 1288. A parameter type: 0
;;; all, 1 title, 2 subtitle, 3 detail, 4 userParam, 5 mtime (read only)

(defun sd-param-field (type)
  "the offset of parameter TYPE's field"
  (declare (type u64 type))
  (case type (1 0) (2 128) (3 256) (4 1280) (5 1288) (otherwise 0)))
(defun sd-param-width (type)
  "the bytes of parameter TYPE's field"
  (declare (type u64 type))
  (case type (1 128) (2 128) (3 1024) (4 4) (5 8) (otherwise +sd-param-size+)))

;; (mp type buf size)
(defhle "libSceSaveData" "sceSaveDataSetParam" :ret :i32 :args ((mp :addr) (type :u32) (src :addr) (size :usize))
  (if (or (= src 0) (> type 4) (and (= type 0) (< size +sd-param-size+)) (and (= type 4) (< size 4))
          (and (>= type 1) (<= type 3) (= size 0)))
      +sd-error-parameter+
      (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-mount-dir mp buf)) (p (stage-alloc +sd-param-size+))
             (r (cond ((= len 0) +sd-error-not-mounted+)
                      (t (sd-param-load buf len p)))))
        (when (= r 0)
          (if (= type 0)
              (guest-move (wrap 32 p) (wrap 32 src) +sd-param-size+)
              (let ((at (+ p (sd-param-field type))) (w (sd-param-width type)))
                (guest-zero (wrap 32 at) w)
                ;; a text cut to its field, its NUL kept
                (guest-move (wrap 32 at) (wrap 32 src) (if (= type 4) 4 (min size (- w 1))))))
          (mem-write 64 (+ p 1288) (floor (guest-usec) 1000000) :le)
          (setq r (sd-param-store buf len p)))
        (setq *stage-top* top)
        r)))

;; (mp type buf size *got): a text's bytes up to the size less one, then its NUL
(defhle "libSceSaveData" "sceSaveDataGetParam" :ret :i32 :args ((mp :addr) (type :u32) (dst :addr) (size :usize) (got :addr))
  (if (or (= dst 0) (> type 5))
      +sd-error-parameter+
      (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-mount-dir mp buf)) (p (stage-alloc +sd-param-size+))
             (r (if (= len 0) +sd-error-not-mounted+ (sd-param-load buf len p))) (n 0))
        (declare (type u64 n))
        (when (= r 0)
          (let ((at (+ p (sd-param-field type))) (w (sd-param-width type)))
            (cond ((or (= type 0) (= type 4) (= type 5))
                   (if (< size w) (setq r +sd-error-parameter+) (progn (guest-move (wrap 32 dst) (wrap 32 at) w) (setq n w))))
                  ((= size 0) (setq r +sd-error-parameter+))
                  (t (setq n (min (cstr-len (wrap 32 at) w) (- size 1)))
                     (guest-move (wrap 32 dst) (wrap 32 at) n)
                     (mem-write 8 (+ dst n) 0)
                     (setq n (+ n 1))))))
        (when (and (= r 0) (/= got 0)) (mem-write 64 got n :le))
        (setq *stage-top* top)
        r)))

;; SceSaveDataIcon {buf* at 0, bufSize at 8, dataSize at 16}: no icon is kept, so none is loaded
(defhle "libSceSaveData" "sceSaveDataSaveIcon" :ret :i32 :args ((mp :addr) (icon :addr)) (if (or (= mp 0) (= icon 0)) +sd-error-parameter+ 0))
(defhle "libSceSaveData" "sceSaveDataLoadIcon" :ret :i32 :args ((mp :addr) (icon :addr))
  (if (or (= mp 0) (= icon 0)) +sd-error-parameter+ (progn (mem-write 64 (+ icon 16) 0 :le) 0)))

;; SceSaveDataMountInfo (48 bytes): blocks at 0, freeBlocks at 8 (all of them: nothing is counted)
(defhle "libSceSaveData" "sceSaveDataGetMountInfo" :ret :i32 :args ((mp :addr) (info :addr))
  (if (or (= mp 0) (= info 0))
      +sd-error-parameter+
      (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-mount-dir mp buf))
             (r (if (= len 0)
                    +sd-error-not-mounted+
                    (let ((b (sd-blocks buf len)))
                      (guest-zero (wrap 32 info) 48)
                      (mem-write 64 info b :le) (mem-write 64 (+ info 8) b :le)
                      0))))
        (setq *stage-top* top)
        r)))


;;; ---- save data memory -----------------------------------------------------------------------------
;;; A slot (0-3) of save data the library keeps for the game: memory of a size the game sets up, read
;;; and written in pieces, with its parameters. Here a slot is the host directory sce_sdmemory (slot 0)
;;; or sce_sdmemoryN below the title's save data, holding memory.dat (the memory) and param.bin (the
;;; parameters, a SceSaveDataParam); the memory lives in the kernel's range while the game runs and is
;;; written out whole at each set and sync. SceSaveDataParam (1328 bytes): title[128], subTitle[128],
;;; detail[1024], userParam (u32) at 1280, mtime (s64, the guest clock's seconds) at 1288.
;;; SceSaveDataMemoryData (64 bytes): buf* at 0, bufSize at 8, offset (s64) at 16.
;;; SceSaveDataMemorySetup2: option (u32: 1 parameters kept, 2 double buffered) at 0, userId at 4,
;;; memorySize at 8, iconMemorySize at 16, initParam* at 24, initIcon* at 32, slotId at 40;
;;; SceSaveDataMemorySetupResult: existedMemorySize at 0. SceSaveDataMemoryGet2: userId at 0, data* at
;;; 8, param* at 16, icon* at 24 (SceSaveDataIcon: its dataSize at 16, 0: no icon kept), slotId at 32.
;;; SceSaveDataMemorySet2: as Get2, then dataNum (u32, at most 5 pieces) at 32, slotId at 36.
;;; SceSaveDataMemorySync: userId at 0, slotId at 4, option at 8. Four slots of at most 32 MiB in all (a
;;; double-buffered one counted twice). Only user 1 is logged in. Layouts, checks, limits and error
;;; codes as [KYTYPS5] src/libs/libSaveData.cpp (SaveDataSetupSaveDataMemory2 and the next three); a
;;; sync with option 0 queues its completion event (type 3, the slot's directory named)

(defconstant +sd-error-memory-not-ready+ #x809F0012)
(defconstant +sd-error-limitation-over+ #x809F0017)
(defconstant +sdm-max+ #x2000000)                 ; 32 MiB
(defconstant +sdm-param-size+ 1328)

;; per slot: the memory (0: not set up; its parameters right after it), its size, its option
(declaim (type (simple-array u64 (4)) *sdm-mem* *sdm-size*) (type (simple-array u32 (4)) *sdm-option*))
(defparameter *sdm-mem* (make-array 4 :element-type 'u64 :initial-element 0))
(defparameter *sdm-size* (make-array 4 :element-type 'u64 :initial-element 0))
(defparameter *sdm-option* (make-array 4 :element-type 'u32 :initial-element 0))

(defun sdm-path (buf slot file)
  "the host-fs path of SLOT's directory (made) at BUF, then FILE's name (0 memory.dat, 1 param.bin) ->
   its length"
  (declare (type u64 buf slot file))
  (let ((n (sd-root buf)))
    (setq n (+ n (put-literal (+ buf n) "/sce_sdmemory")))
    (when (> slot 0) (mem-write 8 (+ buf n) (+ 48 slot)) (setq n (+ n 1)))
    (host-fs-mkdir (wrap 32 buf) n)
    (+ n (if (= file 0) (put-literal (+ buf n) "/memory.dat") (put-literal (+ buf n) "/param.bin")))))

(defun sdm-load (slot ea n file)
  "up to N bytes of SLOT's FILE at EA -> the file's size, 0 when there is none, -1 when it is not read"
  (declare (type u64 slot ea n file))
  (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sdm-path buf slot file))
         (r (sd-file-read buf len ea n)))
    (declare (type (signed-byte 64) r))
    (setq *stage-top* top)
    (if (= r -1) 0 (if (= r -2) -1 r))))

(defun sdm-store (slot ea n file)
  "the N bytes at EA as SLOT's FILE -> 0 or INTERNAL"
  (declare (type u64 slot ea n file))
  (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sdm-path buf slot file))
         (r (sd-file-write buf len ea n)))
    (setq *stage-top* top)
    r))

(defun sdm-save (slot)
  "SLOT's memory and parameters written out -> 0 or INTERNAL"
  (declare (type u64 slot))
  (let ((r (sdm-store slot (aref *sdm-mem* slot) (aref *sdm-size* slot) 0)))
    (if (/= r 0)
        r
        (sdm-store slot (+ (aref *sdm-mem* slot) (aref *sdm-size* slot)) +sdm-param-size+ 1))))

(defun sdm-check (user slot)
  "a request's user and slot -> 0 or an error"
  (declare (type u64 user slot))
  (cond ((>= slot 4) +sd-error-parameter+)
        ((/= (wrap 32 user) +user-id+) +sd-error-invalid-login-user+)
        ((= (aref *sdm-mem* slot) 0) +sd-error-memory-not-ready+)
        (t 0)))

(defun sdm-range-p (d size)
  "is SceSaveDataMemoryData D's piece (buf, bufSize, offset) inside memory of SIZE?"
  (declare (type u64 d size))
  (let ((n (mem-read 64 (+ d 8) :le)) (off (mem-read 64 (+ d 16) :le)))
    (and (/= (mem-read 64 d :le) 0) (<= off size) (<= n (- size off)))))

(defun sdm-setup (setup result)
  (declare (type u64 setup result))
  (let* ((option (if (= setup 0) 0 (mem-read 32 setup :le)))
         (user (if (= setup 0) 0 (mem-read 32 (+ setup 4) :le)))
         (size (if (= setup 0) 0 (mem-read 64 (+ setup 8) :le)))
         (slot (if (= setup 0) 0 (mem-read 32 (+ setup 40) :le)))
         (init (if (= setup 0) 0 (mem-read 64 (+ setup 24) :le)))
         (total (* size (if (logbitp 1 option) 2 1))) (used 0))
    (declare (type u64 used))
    (dotimes (i 4) (unless (= (aref *sdm-mem* i) 0) (setq used (+ used 1)
                                                         total (+ total (* (aref *sdm-size* i)
                                                                           (if (logbitp 1 (aref *sdm-option* i)) 2 1))))))
    (cond ((or (= setup 0) (>= slot 4) (= size 0) (> size +sdm-max+) (/= (logand option (lognot 3)) 0))
           +sd-error-parameter+)
          ((logbitp 31 user) +sd-error-invalid-login-user+)
          ((/= user +user-id+) +sd-error-invalid-login-user+)
          ((/= (aref *sdm-mem* slot) 0) +sd-error-busy+)
          ((or (>= used 4) (> total +sdm-max+)) +sd-error-limitation-over+)
          (t (let ((m (kmem-alloc (+ size +sdm-param-size+) #x1000)))
               (if (= m 0)
                   +sd-error-internal+
                   (let ((p (+ m size)))
                     (guest-zero (wrap 32 m) (+ size +sdm-param-size+))
                     (put-literal p "Saved Data")
                     (let ((existed (sdm-load slot m size 0)))
                       (cond ((or (< existed 0) (> existed +sdm-max+)) (kmem-free m (+ size +sdm-param-size+) 0)
                              +sd-error-broken+)
                             (t (when (> existed 0) (sdm-load slot p +sdm-param-size+ 1))
                                (when (and (= existed 0) (/= init 0) (logbitp 0 option))
                                  (guest-move (wrap 32 p) (wrap 32 init) +sdm-param-size+)
                                  (mem-write 64 (+ p 1288) 0 :le))
                                (setf (aref *sdm-mem* slot) m (aref *sdm-size* slot) size
                                      (aref *sdm-option* slot) option)
                                (when (/= result 0)
                                  (guest-zero (wrap 32 result) 24)
                                  (mem-write 64 result existed :le))
                                (say 2 "savedata: memory slot " (udec slot) ", " (udec size) " bytes, "
                                     (udec existed) " existed")
                                0))))))))))

(defun sdm-get (get)
  (declare (type u64 get))
  (let* ((slot (if (= get 0) 4 (mem-read 32 (+ get 32) :le)))
         (r (if (= get 0) +sd-error-parameter+ (sdm-check (mem-read 32 get :le) slot))))
    (if (/= r 0)
        r
        (let ((d (mem-read 64 (+ get 8) :le)) (param (mem-read 64 (+ get 16) :le))
              (icon (mem-read 64 (+ get 24) :le)) (m (aref *sdm-mem* slot)) (size (aref *sdm-size* slot)))
          (cond ((and (/= param 0) (not (logbitp 0 (aref *sdm-option* slot)))) +sd-error-parameter+)
                ((and (/= d 0) (not (sdm-range-p d size))) +sd-error-parameter+)
                (t (when (/= d 0)
                     (guest-move (wrap 32 (mem-read 64 d :le)) (wrap 32 (+ m (mem-read 64 (+ d 16) :le)))
                                 (mem-read 64 (+ d 8) :le)))
                   (when (/= param 0) (guest-move (wrap 32 param) (wrap 32 (+ m size)) +sdm-param-size+))
                   (when (/= icon 0) (mem-write 64 (+ icon 16) 0 :le))
                   0))))))

(defun sdm-set (set)
  (declare (type u64 set))
  (let* ((slot (if (= set 0) 4 (mem-read 32 (+ set 36) :le)))
         (d (if (= set 0) 0 (mem-read 64 (+ set 8) :le)))
         (num (if (= set 0) 0 (mem-read 32 (+ set 32) :le)))
         (r (cond ((or (= set 0) (> num 5) (and (= d 0) (/= num 0))) +sd-error-parameter+)
                  (t (sdm-check (mem-read 32 set :le) slot)))))
    (if (/= r 0)
        r
        (let ((param (mem-read 64 (+ set 16) :le)) (m (aref *sdm-mem* slot)) (size (aref *sdm-size* slot))
              (n (if (and (/= d 0) (= num 0)) 1 num)) (bad 0))
          (declare (type u32 bad))
          (dotimes (i n) (unless (sdm-range-p (+ d (* 64 i)) size) (setq bad 1)))
          (cond ((and (/= param 0) (not (logbitp 0 (aref *sdm-option* slot)))) +sd-error-parameter+)
                ((= bad 1) +sd-error-parameter+)
                ((and (= n 0) (= param 0)) 0)
                (t (dotimes (i n)
                     (let ((e (+ d (* 64 i))))
                       (guest-move (wrap 32 (+ m (mem-read 64 (+ e 16) :le))) (wrap 32 (mem-read 64 e :le))
                                   (mem-read 64 (+ e 8) :le))))
                   (when (/= param 0) (guest-move (wrap 32 (+ m size)) (wrap 32 param) +sdm-param-size+))
                   (mem-write 64 (+ m size 1288) (floor (guest-usec) 1000000) :le)
                   (sdm-save slot)))))))

(defhle "libSceSaveData" "sceSaveDataSetupSaveDataMemory2" :ret :i32 :args ((setup :addr) (result :addr)) (sdm-setup setup result))
(defhle "libSceSaveData" "sceSaveDataGetSaveDataMemory2" :ret :i32 :args ((get :addr)) (sdm-get get))
(defhle "libSceSaveData" "sceSaveDataSetSaveDataMemory2" :ret :i32 :args ((set :addr)) (sdm-set set))

;; The first interface (libSceSaveData.native): slot 0, its parameters kept (option 1; *unverified*:
;; [ANYPS5] sets them up with option 0 and then sets the parameters), one piece (buf, size, offset).
;; (user size param*): set up, then PARAM (when given) set
(defhle "libSceSaveData.native" "sceSaveDataSetupSaveDataMemory" :ret :i32 :args ((user :i32) (size :usize) (param :addr))
  (let* ((top *stage-top*) (st (stage-alloc 48)) (set (stage-alloc 48)))
    (guest-zero (wrap 32 st) 48)
    (mem-write 32 st 1 :le) (mem-write 32 (+ st 4) user :le) (mem-write 64 (+ st 8) size :le)
    (let ((r (sdm-setup st 0)))
      (when (and (= r 0) (/= param 0))
        (guest-zero (wrap 32 set) 48)
        (mem-write 32 set user :le) (mem-write 64 (+ set 16) param :le)
        (setq r (sdm-set set)))
      (setq *stage-top* top)
      r)))
;; (user buf size offset): one piece of slot 0's memory
(defun sdm-piece (user buf size offset set)
  "slot 0's piece (BUF SIZE OFFSET) read, or written when SET is 1 -> 0 or an error"
  (declare (type u64 user buf size offset set))
  (let* ((top *stage-top*) (d (stage-alloc 64)) (q (stage-alloc 48)))
    (guest-zero (wrap 32 d) 64) (guest-zero (wrap 32 q) 48)
    (mem-write 64 d buf :le) (mem-write 64 (+ d 8) size :le) (mem-write 64 (+ d 16) offset :le)
    (mem-write 32 q user :le) (mem-write 64 (+ q 8) d :le)
    (when (= set 1) (mem-write 32 (+ q 32) 1 :le))
    (let ((r (if (= set 1) (sdm-set q) (sdm-get q))))
      (setq *stage-top* top)
      r)))
(defhle "libSceSaveData.native" "sceSaveDataGetSaveDataMemory" :ret :i32 :args ((user :i32) (buf :addr) (size :usize) (offset :i64)) (sdm-piece user buf size offset 0))
(defhle "libSceSaveData.native" "sceSaveDataSetSaveDataMemory" :ret :i32 :args ((user :i32) (buf :addr) (size :usize) (offset :i64)) (sdm-piece user buf size offset 1))

(defhle "libSceSaveData" "sceSaveDataSyncSaveDataMemory" :ret :i32 :args ((sync :addr))
  (let ((r (if (= sync 0) +sd-error-parameter+ (sdm-check (mem-read 32 sync :le) (mem-read 32 (+ sync 4) :le)))))
    (cond ((/= r 0) r)
          ((> (mem-read 32 (+ sync 8) :le) 1) +sd-error-parameter+)
          (t (let ((slot (mem-read 32 (+ sync 4) :le)))
               (let ((e (sdm-save slot)))
                 (if (= (mem-read 32 (+ sync 8) :le) 1)
                     e
                     (let* ((top *stage-top*) (name (stage-alloc 32)))
                       (guest-zero (wrap 32 name) 32)
                       (let ((k (put-literal name "sce_sdmemory")))
                         (when (> slot 0) (mem-write 8 (+ name k) (+ 48 slot))))
                       (sd-event 3 +user-id+ 1 name e)
                       (setq *stage-top* top)
                       0))))))))

;;; ---- searching ------------------------------------------------------------------------------------
;;; The names (at most 64) of the title's save data directories, matched against the condition's
;;; pattern ('%' any characters, '_' one; no case), sorted by name, ascending or descending.

(declaim (type (simple-array u8 (2048)) *sd-names*) (type (simple-array u32 (64)) *sd-name-len*))
(defparameter *sd-names* (make-array 2048 :element-type 'u8 :initial-element 0))
(defparameter *sd-name-len* (make-array 64 :element-type 'u32 :initial-element 0))

(defun lower (c) (declare (type u32 c)) (if (and (>= c 65) (<= c 90)) (+ c 32) c))

(defun sd-match (i pat plen)
  "whether name I of *SD-NAMES* matches the PLEN-byte pattern at guest PAT (a glob with a star's
   backtracking)"
  (declare (type u32 i plen) (type u64 pat))
  (let ((s 0) (p 0) (star -1) (mark 0) (n (aref *sd-name-len* i)) (ok 1) (done 0))
    (declare (type u32 s p mark n ok done) (type (signed-byte 32) star))
    (loop while (and (= done 0) (< s n))
          do (let ((pc (if (< p plen) (lower (mem-read 8 (+ pat p))) 0))
                   (sc (lower (aref *sd-names* (+ (* 32 i) s)))))
               (cond ((and (< p plen) (= pc 37)) (setq star p mark s p (+ p 1)))
                     ((and (< p plen) (or (= pc 95) (= pc sc))) (setq s (+ s 1) p (+ p 1)))
                     ((>= star 0) (setq p (+ star 1) mark (+ mark 1) s mark))
                     (t (setq ok 0 done 1)))))
    (loop while (and (= ok 1) (< p plen) (= (mem-read 8 (+ pat p)) 37)) do (setq p (+ p 1)))
    (and (= ok 1) (= p plen))))

(defun sd-name-less (a b)
  (declare (type u32 a b))
  (let ((r 0) (done 0) (la (aref *sd-name-len* a)) (lb (aref *sd-name-len* b)))
    (declare (type u32 r done la lb))
    (dotimes (k (min la lb))
      (when (= done 0)
        (let ((x (aref *sd-names* (+ (* 32 a) k))) (y (aref *sd-names* (+ (* 32 b) k))))
          (when (/= x y) (setq done 1 r (if (< x y) 1 0))))))
    (if (= done 1) (= r 1) (< la lb))))

(defun sd-swap (a b)
  (declare (type u32 a b))
  (dotimes (k 32)
    (let ((x (aref *sd-names* (+ (* 32 a) k))))
      (setf (aref *sd-names* (+ (* 32 a) k)) (aref *sd-names* (+ (* 32 b) k))
            (aref *sd-names* (+ (* 32 b) k)) x)))
  (let ((l (aref *sd-name-len* a)))
    (setf (aref *sd-name-len* a) (aref *sd-name-len* b) (aref *sd-name-len* b) l))
  nil)

;; SceSaveDataDirNameSearchCond: userId at 0, titleId* at 8, dirName* (the pattern) at 16, key (u32)
;; at 24, order (u32: 0 ascending) at 28. SceSaveDataDirNameSearchResult: hitNum (u32) at 0,
;; dirNames* at 8, dirNamesNum (u32) at 16, setNum (u32) at 20, params* at 24 (1328 bytes each),
;; infos* at 32 (48 bytes each)
;; (the PS5's ...Ps4 the same). The library's own directories (sce_...) are not listed
(defun sd-dirname-search (cnd result)
  (declare (type u64 cnd result))
  (if (or (= cnd 0) (= result 0))
      +sd-error-parameter+
      (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-root-of buf (mem-read 64 (+ cnd 8) :le)))
             (name (stage-alloc 64))
             (pat (mem-read 64 (+ cnd 16) :le)) (plen (if (= pat 0) 0 (cstr-len (wrap 32 pat) 32)))
             (count 0) (stop 0))
        (declare (type u32 count stop plen))
        (loop for i from 0 below 1024
              while (and (= stop 0) (< count 64))
              do (let ((e (host-fs-dirent (wrap 32 buf) len i (wrap 32 name) 32)))
                   (if (< e 0)
                       (setq stop 1)
                       (when (and (/= (logand e +host-fs-dirent-dir+) 0) (not (bytes= name "sce_")))
                         (let ((k (logand e #xFFFF)))
                           (dotimes (j k) (setf (aref *sd-names* (+ (* 32 count) j)) (mem-read 8 (+ name j))))
                           (setf (aref *sd-name-len* count) k)
                           (when (or (= plen 0) (sd-match count pat plen)) (setq count (+ count 1))))))))
        ;; sorted by name (insertion), then reversed for a descending order
        (loop for i from 1 below count
              do (let ((j i))
                   (declare (type u32 j))
                   (loop while (and (> j 0) (sd-name-less j (- j 1)))
                         do (sd-swap j (- j 1)) (setq j (- j 1)))))
        (when (= (mem-read 32 (+ cnd 28) :le) 1)
          (dotimes (i (floor count 2)) (sd-swap i (- count 1 i))))
        (let* ((names (mem-read 64 (+ result 8) :le)) (room (mem-read 32 (+ result 16) :le))
               (params (mem-read 64 (+ result 24) :le)) (infos (mem-read 64 (+ result 32) :le))
               (nset (if (= names 0) 0 (min count room))))
          (mem-write 32 result count :le)
          (mem-write 32 (+ result 20) nset :le)
          (dotimes (i nset)
            (guest-zero (wrap 32 (+ names (* 32 i))) 32)
            (dotimes (j (min 31 (aref *sd-name-len* i)))
              (mem-write 8 (+ names (* 32 i) j) (aref *sd-names* (+ (* 32 i) j))))
            (let ((dl (+ len 1 (min 31 (aref *sd-name-len* i)))))
              (mem-write 8 (+ buf len) 47)
              (dotimes (j (min 31 (aref *sd-name-len* i))) (mem-write 8 (+ buf len 1 j) (aref *sd-names* (+ (* 32 i) j))))
              (when (/= params 0) (sd-param-load buf dl (+ params (* 1328 i))))
              (when (/= infos 0)
                (let ((b (sd-blocks buf dl)) (at (+ infos (* 48 i))))
                  (guest-zero (wrap 32 at) 48)
                  (mem-write 64 at b :le)
                  (mem-write 64 (+ at 8) b :le))))))
        (setq *stage-top* top)
        0)))
(defhle "libSceSaveData" "sceSaveDataDirNameSearch" :ret :i32 :args ((cnd :addr) (result :addr)) (sd-dirname-search cnd result))
(defhle "libSceSaveData" "sceSaveDataDirNameSearchPs4" :ret :i32 :args ((cnd :addr) (result :addr)) (sd-dirname-search cnd result))
(defhle "libSceSaveData.native" "sceSaveDataDirNameSearch2" :ret :i32 :args ((cnd :addr) (result :addr)) (sd-dirname-search cnd result))

;;; ---- counts, sizes, backups, conversion, the rest ----------------------------------------------------
;;; As [ANYPS5] core/libs/prx/libSceSaveData.native/Export.cpp and libSceSaveData/InventoryExports.cpp,
;;; and [KYTYPS5] src/libs/libSaveData.cpp (the conversion). No backup is kept (sceSaveDataBackup only
;;; queues its event), so checking or restoring one finds none

(defconstant +sd-error-no-need-convert+ #x809F001E)
(defconstant +sd-error-blocks-fewer-than-src+ #x809F0020)
(defconstant +sd-error-required-blocks-null+ #x809F8004)

(defun sd-tree-bytes (buf len)
  "the bytes of the files below the host-fs directory at BUF (LEN bytes)"
  (declare (type u64 buf len))
  (let ((total 0) (i 0) (done 0))
    (declare (type u64 total i done))
    (loop while (= done 0)
          do (let ((e (host-fs-dirent (wrap 32 buf) (wrap 32 len) (wrap 32 i) (wrap 32 (+ buf len 1)) 255)))
               (if (< e 0)
                   (setq done 1)
                   (let ((sub (+ len 1 (logand e #xFFFF))))
                     (mem-write 8 (+ buf len) 47)
                     (if (/= (logand e +host-fs-dirent-dir+) 0)
                         (setq total (+ total (sd-tree-bytes buf sub)))
                         (let ((n (host-fs-stat (wrap 32 buf) (wrap 32 sub)))) (when (> n 0) (setq total (+ total n)))))
                     (setq i (+ i 1))))))
    total))
;; the title's save data directories (not the library's own, sce_...) -> (their count, or with BYTES 1
;; the KiB of their files, rounded up)
(defun sd-all (bytes)
  (declare (type u64 bytes))
  (let* ((top *stage-top*) (buf (stage-alloc 1024)) (len (sd-root buf)) (count 0) (total 0) (stop 0))
    (declare (type u64 count total stop))
    (loop for i from 0 below 1024
          while (= stop 0)
          do (let ((e (host-fs-dirent (wrap 32 buf) len i (wrap 32 (+ buf len 1)) 255)))
               (if (< e 0)
                   (setq stop 1)
                   (when (and (/= (logand e +host-fs-dirent-dir+) 0) (not (bytes= (+ buf len 1) "sce_")))
                     (mem-write 8 (+ buf len) 47)
                     (setq count (+ count 1))
                     (when (= bytes 1) (setq total (+ total (sd-tree-bytes buf (+ len 1 (logand e #xFFFF))))))))))
    (setq *stage-top* top)
    (if (= bytes 1) (floor (+ total 1023) 1024) count)))
;; (reserved u64*): the KiB of all the title's save data
(defhle "libSceSaveData" "sceSaveDataGetAllSize" :ret :i32 :args ((reserved :i32) (out :addr))
  (cond ((= *sd-init* 0) +sd-error-not-initialized+)
        ((= out 0) +sd-error-parameter+)
        (t (mem-write 64 out (sd-all 1) :le) 0)))
;; (reserved u32*): how many save data directories the title has
(defhle "libSceSaveData" "sceSaveDataGetSaveDataCount" :ret :i32 :args ((reserved :i32) (out :addr))
  (cond ((= *sd-init* 0) +sd-error-not-initialized+)
        ((= out 0) +sd-error-parameter+)
        (t (mem-write 32 out (sd-all 0) :le) 0)))
;; (float*): the last backup's progress
(defhle "libSceSaveData" "sceSaveDataGetProgress" :ret :i32 :args ((out :addr))
  (cond ((= *sd-init* 0) +sd-error-not-initialized+)
        ((= out 0) +sd-error-parameter+)
        (t (mem-write 32 out (if (= *sd-backup-done* 1) #x3F800000 0) :le) 0)))
;; (u64*): the blocks the common dialog asks for: 0
(defhle "libSceSaveData" "sceSaveDataGetRequiredBlocksForCdlg" :ret :i32 :args ((out :addr))
  (if (= out 0) +sd-error-required-blocks-null+ (progn (mem-write 64 out 0 :le) 0)))
(defhle "libSceSaveData" "sceSaveDataUnregisterEventCallback" :ret :i32 :args () 0)
;; SceSaveDataCheckBackupData {userId, titleId* at 8, dirName* at 16, param* at 24, icon* at 32} and
;; SceSaveDataRestoreBackupData {userId, titleId* at 8, dirName* at 16, fingerprint* at 24}: another
;; title's is not found; the directory mounted is BUSY; otherwise no backup is found
(defun sd-backup-find (req)
  (declare (type u64 req))
  (let ((title (if (= req 0) 0 (mem-read 64 (+ req 8) :le))) (dirname (if (= req 0) 0 (mem-read 64 (+ req 16) :le))))
    (cond ((= *sd-init* 0) +sd-error-not-initialized+)
          ((or (= dirname 0) (= (mem-read 8 dirname) 0)) +sd-error-parameter+)
          ((and (/= title 0) (not (title-running-p title))) +sd-error-not-found+)
          (t (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-dir-path buf dirname))
                    (r (if (sd-mounted-p buf len) +sd-error-busy+ +sd-error-not-found+)))
               (setq *stage-top* top)
               r)))))
(defhle "libSceSaveData" "sceSaveDataCheckBackupData" :ret :i32 :args ((check :addr)) (sd-backup-find check))
(defhle "libSceSaveData" "sceSaveDataRestoreBackupData" :ret :i32 :args ((restore :addr)) (sd-backup-find restore))
(defhle "libSceSaveData.native" "sceSaveDataCancel" :ret :i32 :args ((arg :u32))
  (if (= *sd-init* 0) +sd-error-not-initialized+ 0))
;; SceSaveDataConvert ([KYTYPS5]): userId at 0, srcDirName* at 8, dstDirName* (0: the same) at 16,
;; dstBlocks (u64, 48 to 16384) at 24: the directory's blocks raised (blocks.bin), then renamed; its
;; completion event (type 5) queued with the result
(declaim (type u8 *sd-converted*))
(defparameter *sd-converted* 0)
(defhle "libSceSaveData.native" "sceSaveDataConvert" :ret :i32 :args ((conv :addr))
  (let ((src (if (= conv 0) 0 (mem-read 64 (+ conv 8) :le))) (dst (if (= conv 0) 0 (mem-read 64 (+ conv 16) :le)))
        (blocks (if (= conv 0) 0 (mem-read 64 (+ conv 24) :le))))
    (cond ((or (= src 0) (= (mem-read 8 src) 0) (and (/= dst 0) (= (mem-read 8 dst) 0))
               (< blocks +sd-blocks-min+) (> blocks +sd-blocks-max+))
           +sd-error-parameter+)
          ((logbitp 31 (mem-read 32 conv :le)) +sd-error-invalid-login-user+)
          (t (let* ((top *stage-top*) (buf (stage-alloc 512)) (len (sd-dir-path buf src))
                    (to (stage-alloc 512)) (tlen (if (= dst 0) 0 (sd-dir-path to dst)))
                    (r (cond ((/= (host-fs-stat (wrap 32 buf) (wrap 32 len)) +host-fs-isdir+) +sd-error-not-found+)
                             ((sd-mounted-p buf len) +sd-error-busy+)
                             ((and (/= dst 0) (= (host-fs-stat (wrap 32 to) (wrap 32 tlen)) +host-fs-isdir+))
                              +sd-error-exists+)
                             (t 0))))
               (when (= r 0)
                 (let ((have (sd-blocks buf len)))
                   (cond ((= blocks have) (setq r +sd-error-no-need-convert+))
                         ((< blocks have) (setq r +sd-error-blocks-fewer-than-src+))
                         (t (let ((b (stage-alloc 8)))
                              (mem-write 64 b blocks :le)
                              (sd-file-write buf (sd-sys-path buf len 1) b 8)
                              (when (and (/= dst 0)
                                         (< (host-fs-rename (wrap 32 buf) (wrap 32 len) (wrap 32 to) (wrap 32 tlen)) 0))
                                (setq r +sd-error-internal+))
                              (sd-event 5 (mem-read 32 conv :le) 1 (if (and (/= dst 0) (= r 0)) dst src) r)
                              (setq *sd-converted* 1 r 0))))))
               (setq *stage-top* top)
               r)))))
;; (float*): 1.0 once a conversion was made
(defhle "libSceSaveData.native" "sceSaveDataGetConvertProgress" :ret :i32 :args ((out :addr))
  (cond ((= out 0) +sd-error-parameter+)
        ((= *sd-init* 0) +sd-error-not-initialized+)
        (t (mem-write 32 out (if (= *sd-converted* 1) #x3F800000 0) :le) 0)))
;; (mount-point path): an icon from a file; no icon is kept ([KYTYPS5])
(defhle "libSceSaveData.native" "sceSaveDataSaveIconByPath" :ret :i32 :args ((mp :addr) (path :addr))
  (if (or (= mp 0) (= path 0)) +sd-error-parameter+ 0))
;; the library's debugging calls: nothing to do
(defmacro define-sd-nothing (&rest names)
  `(progn ,@(mapcar (lambda (n) `(defhle "libSceSaveData.native" ,n () 0)) names)))
(define-sd-nothing "sceSaveDataCheckIpmiIfSize" "sceSaveDataDebug" "sceSaveDataDebugCheckBackupData"
  "sceSaveDataDebugCleanMount" "sceSaveDataDebugCompiledSdkVersion" "sceSaveDataDebugCreateSaveDataRoot"
  "sceSaveDataDebugProspero" "sceSaveDataDebugRemoveSaveDataRoot" "sceSaveDataDebugTarget")

;;; ---- the dialog -----------------------------------------------------------------------------------
;;; Statuses (CommonDialog's): 0 none, 1 initialized, 2 running, 3 finished. Modes: 1 list, 2 user
;;; message, 3 system message, 4 error code, 5 progress bar. SceSaveDataDialogParam: the common base
;;; (48 bytes), size (s32) at 48, mode at 52, dispType at 56, items* at 72 (SceSaveDataDialogItems:
;;; userId at 0, titleId* at 8, dirName* at 16 (an array), dirNameNum (u32) at 24), userData* at 112.
;;; SceSaveDataDialogResult: mode at 0, result (s32: 0 OK) at 4, buttonId (u32: 1 OK/YES) at 8,
;;; dirName* at 16, param* at 24, userData* at 32

(defconstant +cdlg-error-not-initialized+ #x80B80003)
(defconstant +cdlg-error-already-initialized+ #x80B80004)
(defconstant +cdlg-error-not-finished+ #x80B80005)
(defconstant +cdlg-error-invalid-state+ #x80B80006)
(defconstant +cdlg-error-not-running+ #x80B8000B)
(defconstant +cdlg-error-arg-null+ #x80B8000D)

(declaim (type u32 *sdd-status* *sdd-mode*) (type u64 *sdd-dirname* *sdd-userdata*))
(defparameter *sdd-status* 0)
(defparameter *sdd-mode* 0)
(defparameter *sdd-dirname* 0)                 ; the dirName chosen (the guest's), 0 for none
(defparameter *sdd-userdata* 0)

(defhle "libSceSaveDataDialog" "sceSaveDataDialogInitialize" :ret :i32 :args ()
  (if (/= *sdd-status* 0) +cdlg-error-already-initialized+ (progn (setq *sdd-status* 1) 0)))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogTerminate" :ret :i32 :args ()
  (if (= *sdd-status* 0) +cdlg-error-not-initialized+ (progn (setq *sdd-status* 0) 0)))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogOpen" :ret :i32 :args ((param :addr))
  (cond ((and (/= *sdd-status* 1) (/= *sdd-status* 3)) +cdlg-error-invalid-state+)
        ((= param 0) +cdlg-error-arg-null+)
        (t (let ((items (mem-read 64 (+ param 72) :le)))
             (setq *sdd-mode* (mem-read 32 (+ param 52) :le)
                   *sdd-userdata* (mem-read 64 (+ param 112) :le)
                   *sdd-dirname* (if (and (/= items 0) (/= (mem-read 32 (+ items 24) :le) 0))
                                     (mem-read 64 (+ items 16) :le)
                                     0)
                   *sdd-status* 2)
             (say 2 "savedata: dialog mode " (udec *sdd-mode*) " type " (udec (mem-read 32 (+ param 56) :le)))
             0))))
;; a running dialog other than a progress bar is answered here: it finishes
(defun sdd-update ()
  (when (and (= *sdd-status* 2) (/= *sdd-mode* 5)) (setq *sdd-status* 3))
  *sdd-status*)
(defhle "libSceSaveDataDialog" "sceSaveDataDialogUpdateStatus" :ret :i32 :args () (sdd-update))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogGetStatus" :ret :i32 :args () *sdd-status*)
(defhle "libSceSaveDataDialog" "sceSaveDataDialogIsReadyToDisplay" :ret :i32 :args () 1)
(defhle "libSceSaveDataDialog" "sceSaveDataDialogClose" :ret :i32 :args ((close-param :addr))
  (if (/= *sdd-status* 2) +cdlg-error-not-running+ (progn (setq *sdd-status* 3) 0)))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogGetResult" :ret :i32 :args ((out :addr))
  (cond ((/= *sdd-status* 3) +cdlg-error-not-finished+)
        ((= out 0) +cdlg-error-arg-null+)
        (t (mem-write 32 out *sdd-mode* :le)
           (mem-write 32 (+ out 4) 0 :le)
           (mem-write 32 (+ out 8) 1 :le)
           (let ((dn (mem-read 64 (+ out 16) :le)))
             (when (and (/= dn 0) (/= *sdd-dirname* 0)) (guest-move (wrap 32 dn) (wrap 32 *sdd-dirname*) 32)))
           (mem-write 64 (+ out 32) *sdd-userdata* :le)
           0)))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogProgressBarInc" :ret :i32 :args ((target :i32) (delta :u32))
  (if (/= *sdd-status* 2) +cdlg-error-not-running+ 0))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogProgressBarSetValue" :ret :i32 :args ((target :i32) (rate :u32))
  (if (/= *sdd-status* 2) +cdlg-error-not-running+ 0))
(defhle "libSceSaveDataDialog" "sceSaveDataDialogProgressBarSetMsg" :ret :i32 :args ((target :i32) (msg :addr))
  (cond ((/= *sdd-status* 2) +cdlg-error-not-running+)
        ((= msg 0) +cdlg-error-arg-null+)
        (t 0)))

;;; ---- Mount v1, progress, mounted count, cloud/system/internal calls -------------------------------

;; SceSaveDataMount (v1): userId at 0, titleId* at 8, dirName* at 16, fingerprint* at 24,
;; blocks (u64) at 32, mountMode (u32) at 40
(defhle "libSceSaveData" "sceSaveDataMount" :ret :i32 :args ((mount :addr) (result :addr))
  (let ((dirname (if (= mount 0) 0 (mem-read 64 (+ mount 16) :le))))
    (if (or (= dirname 0) (= result 0))
        +sd-error-parameter+
        (let* ((top *stage-top*) (buf (stage-alloc 512))
               (r (sd-mount buf (sd-dir-path-of buf (mem-read 64 (+ mount 8) :le) dirname)
                            (mem-read 32 (+ mount 40) :le)
                            (mem-read 64 (+ mount 32) :le) result)))
          (setq *stage-top* top)
          r))))

(defhle "libSceSaveData" "sceSaveDataClearProgress" :ret :i32 :args ()
  (if (= *sd-init* 0) +sd-error-not-initialized+ (progn (setq *sd-backup-done* 0) 0)))

(defhle "libSceSaveData" "sceSaveDataGetMountedSaveDataCount" :ret :i32 :args ((reserved :i32) (count :addr))
  (cond ((= *sd-init* 0) +sd-error-not-initialized+)
        ((= count 0) +sd-error-parameter+)
        (t (let ((n 0))
             (declare (type u32 n))
             (dotimes (i +max-mounts+) (when (/= (aref *mount-len* i) 0) (setq n (+ n 1))))
             (mem-write 32 count n :le)
             0))))

(defhle "libSceSaveData" "sceSaveDataRegisterEventCallback" :ret :i32 :args ((callback :addr) (userdata :addr))
  (if (= *sd-init* 0) +sd-error-not-initialized+ 0))

(defhle "libSceSaveData" "sceSaveDataSyncCloudList" :ret :i32 :args ()
  (if (= *sd-init* 0) +sd-error-not-initialized+ 0))

(defhle "libSceSaveData.native" "sceSaveDataPrepareForTransferring" :ret :i32 :args ((param :addr))
  (if (= param 0) +sd-error-parameter+ 0))
(defhle "libSceSaveData.native" "DeliverEvents" :ret :void :args () 0)

(defhle "libSceSaveData" "sceSaveDataAbort" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataBindPsnAccount" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataBindPsnAccountForSystemBackup" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataChangeDatabase" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataChangeInternal" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckBackupDataForCdlg" :ret :i32 :args () +sd-error-not-found+)
(defhle "libSceSaveData" "sceSaveDataCheckBackupDataInternal" :ret :i32 :args () +sd-error-not-found+)
(defhle "libSceSaveData" "sceSaveDataCheckBackupDataLight" :ret :i32 :args () +sd-error-not-found+)
(defhle "libSceSaveData" "sceSaveDataCheckCloudData" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckPremiumMember" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckSaveDataBroken" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckSaveDataVersion" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckSaveDataVersionLatest" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCheckSyncStatus" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataCreateUploadData" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDebugGetThreadId" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteAllUser" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteBackupData" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteCloudData" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteProspero" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteTitle" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDeleteUser" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDirNameSearchInternal" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataDownload" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetAllSizeProspero" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetAppLaunchedUser" :ret :i32 :args () +user-id+)
(defhle "libSceSaveData" "sceSaveDataGetAutoSyncInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetAutoUploadConditions" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetAutoUploadRequestInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetAutoUploadSetting" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetBoundPsnAccountCount" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetClientThreadPriority" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetCloudInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetCloudQuotaInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetEventInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetSaveDataRootDir" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetSaveDataRootPath" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetSaveDataRootUsbPath" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetSavePoint" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetUpdatedDataCount" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataGetUpdatedDataCountProspero" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataInitializeForCdlg" :ret :i32 :args () (setq *sd-init* 1) 0)
(defhle "libSceSaveData" "sceSaveDataIsDeletingUsbDb" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataIsMounted" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataManualDelete" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataManualDownload" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataManualUpload" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataMount5" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataMount5Prospero" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataMountInternal" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataMountSys" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataMountSysProspero2" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataNotifySaveDataDownload" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataRebuildDatabase" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataRestoreBackupDataForCdlg" :ret :i32 :args () +sd-error-not-found+)
(defhle "libSceSaveData" "sceSaveDataRestoreLoadSaveDataMemory" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataSetAutoSyncSettings" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataSetAutoUploadSetting" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataSetEventInfo" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataSetSaveDataLibraryUser" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataShutdownStart" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataSupportedFakeBrokenStatus" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataUmountSys" :ret :i32 :args () 0)
(defhle "libSceSaveData" "sceSaveDataUpload" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#0TAVrO-LgPI" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#35cI-Z0nz68" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#AuTE0gFxZCI" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#IE+HJN8+Jdg" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#IGpkv-UOup0" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#KOSXhQAd7Co" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#VM8qEhWh-A4" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#VSIY1inHm0U" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#apvJPjG+6-Q" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#cbD93i6sy9E" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#dBdQn-whUig" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#g1roz3Ux+3I" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#ohfDGZ8EKis" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#q8KxzjSpPVw" :ret :i32 :args () 0)
(defhle "libSceSaveData" "#yBM2vzabhEA" :ret :i32 :args () 0)
