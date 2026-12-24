;;;; file.lisp - Varvara's two File devices: a file or a directory named in memory, read, written, stat'ed, deleted.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [VARVARA] "File", at #xa0 (file 0) and #xb0 (file 1), in [UXN11]'s terms
;;;; (file_read, file_write, file_stat, put_fdir):
;;;;
;;;;   +2 success  (DEI2) the last operation's result: bytes, or 1/0
;;;;   +4 stat     (DEO2) the stat of the named file into memory at the
;;;;               address: `length` characters, its size in hex, "-" for a
;;;;               directory, "!" when there is none, "?" when the size does
;;;;               not fit
;;;;   +6 delete   (DEO) the named file deleted: success 1, else 0
;;;;   +7 append   1: a write adds to the end, 0: it replaces the file
;;;;   +8 name     (DEO2) the address of a name, ended by a 0 byte. A new
;;;;               name closes the open file; success 0
;;;;   +a length   (DEO2) the bytes a read or a write moves, at most
;;;;   +c read     (DEO2) bytes read into memory at the address: from the
;;;;               file, or a directory's listing, a line an entry "ssss\tname\n"
;;;;               ("----\tname/\n" a directory), "." and ".." left out, in
;;;;               length - 1 bytes and a 0 byte: the entry that does not fit
;;;;               is cut, and the next read goes on after it ([UXN11]'s
;;;;               test "File/dir(partial)"). A read goes on from where the
;;;;               last one stopped; a read of 0 bytes closes the file
;;;;   +e write    (DEO2) bytes from memory at the address written, the
;;;;               folders of the name made first; a name ending in "/" is a
;;;;               directory, made, and a write there gives 1
;;;;
;;;; An operation stops at the end of the 64 KiB. The name is the host's path
;;;; as it is: [VARVARA] says the device "may not access files outside of
;;;; the working directory", and that is not checked (README.md).

(in-package :sys.varvara)

(defconstant +f-idle+ 0)
(defconstant +f-read+ 1)
(defconstant +f-write+ 2)
(defconstant +f-dir-read+ 3)
(defconstant +f-dir-write+ 4)
(defconstant +fs-enotdir+ -8)           ; tools/ctil/resolute: a path that is not a directory

(declaim (type (simple-array u8 (2)) *f-state* *f-named*)
         (type (simple-array (signed-byte 32) (2)) *f-handle*)
         (type (simple-array u64 (2)) *f-at*)
         (type (simple-array u32 (2)) *f-index* *f-name* *f-length*))
(defparameter *f-state* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *f-named* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *f-handle* (make-array 2 :element-type '(signed-byte 32) :initial-element -1))
(defparameter *f-at* (make-array 2 :element-type 'u64 :initial-element 0))
(defparameter *f-index* (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *f-name* (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *f-length* (make-array 2 :element-type 'u32 :initial-element 0))

(defun name-length (id)
  "the bytes of file ID's name before its 0 byte (the flat memory is bank 0's there)"
  (declare (type u8 id))
  (let ((a (aref *f-name* id)) (n 0))
    (declare (type u32 a n))
    (loop (when (or (>= (+ a n) #x10000) (= (uxn-ram8 (+ a n)) 0)) (return n))
          (setq n (+ n 1)))))

(defun file-reset (id)
  (declare (type u8 id))
  (when (>= (aref *f-handle* id) 0)
    (host-file-close (wrap 32 (aref *f-handle* id))))
  (setf (aref *f-handle* id) -1 (aref *f-state* id) +f-idle+ (aref *f-at* id) 0 (aref *f-index* id) 0)
  nil)

(defun path-kind (a n)
  "the path of N bytes at A: 0 none, 1 a file, 2 a directory"
  (declare (type u32 a n))
  (let ((h (host-file-open a n)))
    (if (< h 0)
        0
        (progn
          (host-file-close (wrap 32 h))
          (if (= (host-file-dirent a n 0 +stage+ 0) +fs-enotdir+) 1 2)))))

(defun file-open (id want-write)
  "file ID open for reading or for writing (WANT-WRITE 1) -> 1, or 0"
  (declare (type u8 id want-write))
  (let* ((a (aref *f-name* id)) (n (name-length id)) (st (aref *f-state* id)))
    (declare (type u32 a n))
    (cond
      ((and (= want-write 1) (or (= st +f-write+) (= st +f-dir-write+))) 1)
      ((and (= want-write 0) (or (= st +f-read+) (= st +f-dir-read+))) 1)
      (t
       (file-reset id)
       (if (= want-write 1)
           (progn
             ;; the folders of the name, each prefix that ends in "/" ([UXN11] file_write_dir)
             (dotimes (i n)
               (when (and (> i 0) (= (uxn-ram8 (+ a i)) 47))
                 (host-file-mkdir a i)))
             (if (and (> n 0) (= (uxn-ram8 (+ a n -1)) 47))
                 (when (= (path-kind a n) 2) (setf (aref *f-state* id) +f-dir-write+))
                 (let ((h (if (= (logand (uxn-dev8 (+ #xa7 (* id 16))) 1) 1) (host-file-open-rw a n) -1)))
                   (declare (type (signed-byte 32) h))
                   (if (>= h 0)
                       (setf (aref *f-at* id) (wrap 64 (host-file-size (wrap 32 h))))
                       (setq h (host-file-create a n)))
                   (when (>= h 0)
                     (setf (aref *f-handle* id) h (aref *f-state* id) +f-write+)))))
           (let ((k (path-kind a n)))
             (cond ((= k 2) (setf (aref *f-state* id) +f-dir-read+))
                   ((= k 1) (let ((h (host-file-open a n)))
                              (when (>= h 0)
                                (setf (aref *f-handle* id) h (aref *f-state* id) +f-read+)))))))
       (if (= (aref *f-state* id) +f-idle+) 0 1)))))

(defun put-hex (dst v digits)
  "V as DIGITS hex digits, lower case, at DST"
  (declare (type u32 dst v digits))
  (dotimes (i digits)
    (let ((d (logand (ash v (- (* 4 (- digits 1 i)))) 15)))
      (uxn-set-ram8 (+ dst i) (if (< d 10) (+ 48 d) (+ 87 d)))))
  nil)

(defun put-stat (dst len kind size)
  "[UXN11] put_stat: LEN characters at DST for a path of KIND (0 none, 1 file, 2 directory) and SIZE"
  (declare (type u32 dst len kind) (type u64 size))
  (cond ((= kind 2) (dotimes (i len) (uxn-set-ram8 (+ dst i) 45)))
        ((= kind 0) (dotimes (i len) (uxn-set-ram8 (+ dst i) 33)))
        ((< size (ash 1 (* 4 len))) (put-hex dst (wrap 32 size) len))
        (t (dotimes (i len) (uxn-set-ram8 (+ dst i) 63))))
  len)

(defun dir-put (dst at limit c)
  "byte C at DST + AT when AT is below LIMIT -> the next AT"
  (declare (type u32 dst at limit c))
  (if (< at limit) (progn (uxn-set-ram8 (+ dst at) c) (+ at 1)) at))

(defun dir-listing (id dst len)
  "entries of file ID's directory from its index as lines at DST, in LEN - 1 bytes and a 0 byte after
   them ([UXN11] put_fdir): the entry that does not fit is cut, and the next read goes on after it"
  (declare (type u8 id) (type u32 dst len))
  (let ((a (aref *f-name* id)) (n (name-length id)) (out 0) (limit (if (> len 0) (- len 1) 0)))
    (declare (type u32 a n out limit))
    (loop
      (when (>= out limit) (return))
      (let ((r (host-file-dirent a n (aref *f-index* id) +stage+ 255)))
        (declare (type (signed-byte 32) r))
        (when (< r 0) (return))
        (let* ((k (logand r #xffff)) (dir (/= (logand r #x10000) 0))
               (dot (or (and (= k 1) (= (mem-read 8 +stage+) 46))
                        (and (= k 2) (= (mem-read 8 +stage+) 46) (= (mem-read 8 (+ +stage+ 1)) 46)))))
          (declare (type u32 k))
          (unless dot
            (let ((size (if dir 0 (host-file-dirent-size a n (aref *f-index* id)))))
              ;; the 4 characters of the stat, through the scratch area past the name
              (put-stat (+ +stage+ 256) 4 (if dir 2 (if (< size 0) 0 1)) (if (< size 0) 0 (wrap 64 size))))
            (dotimes (i 4) (setq out (dir-put dst out limit (uxn-ram8 (+ +stage+ 256 i)))))
            (setq out (dir-put dst out limit 9))
            (dotimes (i k) (setq out (dir-put dst out limit (mem-read 8 (+ +stage+ i)))))
            (when dir (setq out (dir-put dst out limit 47)))
            (setq out (dir-put dst out limit 10)))
          (setf (aref *f-index* id) (+ (aref *f-index* id) 1)))))
    (when (> len 0) (uxn-set-ram8 (+ dst out) 0))
    out))

(defun file-read (id dst len)
  (declare (type u8 id) (type u32 dst len))
  (if (or (= (aref *f-named* id) 0) (= (file-open id 0) 0))
      0
      (let* ((length (min len (- #x10000 dst)))
             (n (if (= (aref *f-state* id) +f-read+)
                    (let ((r (host-file-read (wrap 32 (aref *f-handle* id)) (aref *f-at* id) dst length)))
                      (if (< r 0) 0 (wrap 32 r)))
                    (dir-listing id dst length))))
        (declare (type u32 length n))
        (setf (aref *f-at* id) (+ (aref *f-at* id) n))
        (when (and (> len 0) (= n 0)) (file-reset id))
        n)))

(defun file-write (id src len)
  (declare (type u8 id) (type u32 src len))
  (if (or (= (aref *f-named* id) 0) (= (file-open id 1) 0))
      0
      (if (= (aref *f-state* id) +f-write+)
          (let* ((length (min len (- #x10000 src)))
                 (r (host-file-write (wrap 32 (aref *f-handle* id)) (aref *f-at* id) src length)))
            (if (< r 0)
                0
                (progn (setf (aref *f-at* id) (+ (aref *f-at* id) (wrap 64 r))) (wrap 32 r))))
          1)))

(defun file-stat (id dst len)
  (declare (type u8 id) (type u32 dst len))
  (if (= (aref *f-named* id) 0)
      0
      (let* ((a (aref *f-name* id)) (n (name-length id)) (kind (path-kind a n))
             (size (if (= kind 1)
                       (let ((h (host-file-open a n)))
                         (if (< h 0) 0 (prog1 (wrap 64 (host-file-size (wrap 32 h))) (host-file-close (wrap 32 h)))))
                       0)))
        (put-stat dst (min len (- #x10000 dst)) kind size))))

(defun file-delete (id)
  (declare (type u8 id))
  (if (and (= (aref *f-named* id) 0)) 0 (if (= (host-file-remove (aref *f-name* id) (name-length id)) 0) 1 0)))

(defun file-done (id ok)
  "OK, the count of an operation of File device ID, to its success port; #xFFFF is stored nowhere"
  (declare (type u8 id) (type u32 ok))
  (unless (= ok #xffff) (uxn-set-dev16 (+ #xa2 (* id 16)) ok))
  nil)

;;; the two File devices, at #xA0 and #xB0: a DEO of the low byte of an operand starts the operation
(defdevice vv-file :size #x20 :width 8)
(defdevreg vv-file stat   (#x05 :count 2 :stride #x10) :access :wo :keep 0
  :write ((file-done i (file-stat i (uxn-dev16 (+ #xa4 (* i 16))) (aref *f-length* i)))))
(defdevreg vv-file delete (#x06 :count 2 :stride #x10) :access :wo :keep 0
  :write ((file-done i (file-delete i))))
(defdevreg vv-file name   (#x09 :count 2 :stride #x10) :access :wo :keep 0
  :write ((file-reset i)
          (setf (aref *f-name* i) (uxn-dev16 (+ #xa8 (* i 16))) (aref *f-named* i) 1)
          (file-done i 0)))
(defdevreg vv-file length (#x0B :count 2 :stride #x10) :access :wo :keep 0
  :write ((setf (aref *f-length* i) (uxn-dev16 (+ #xaa (* i 16))))))
(defdevreg vv-file read   (#x0D :count 2 :stride #x10) :access :wo :keep 0
  :write ((file-done i (file-read i (uxn-dev16 (+ #xac (* i 16))) (aref *f-length* i)))))
(defdevreg vv-file write  (#x0F :count 2 :stride #x10) :access :wo :keep 0
  :write ((file-done i (file-write i (uxn-dev16 (+ #xae (* i 16))) (aref *f-length* i)))))
(define-device-access vv-file)

(defun file-out (port)
  "a DEO of a File device's port"
  (declare (type u8 port))
  (when (<= #xa0 port #xbf) (vv-file-write (- port #xa0) 0))
  nil)
