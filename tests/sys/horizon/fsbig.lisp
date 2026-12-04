;; A RomFS of more than 4096 files (src/sys/horizon/fs/romfs.lisp sizes its
;; tables when it reads the folder): a synthetic romfs/ of 42 folders of 100
;; files and one more file is made into an image, read whole, and checked by
;; a reader here that knows only the format: each folder found from the
;; root by its children and siblings, each file found again by its hash
;; chain, and each file's bytes.
(in-package :sys.horizon.fs)

(defconstant +img+ #x06400000)      ; the image in the wide space

(defun big-bytes (d f) (list d f (logand (+ d f) 255)))

(defparameter *expect* (make-hash-table :test 'equal))
(dotimes (d 42)
  (dotimes (f 100)
    (let ((name (format nil "d~2,'0D/f~3,'0D.bin" d f)))
      (setf (gethash name *expect*) (big-bytes d f))
      (ref-host-file-put (concatenate 'string "/big/romfs/" name) (big-bytes d f)))))
(setf (gethash "top.txt" *expect*) (map 'list #'char-code "top"))
(ref-host-file-put "/big/romfs/top.txt" (map 'list #'char-code "top"))

(stage-reset)
(let ((p (stage-alloc 4)))
  (put-literal p "/big")
  (romfs-init p 4))
(format t "kind ~D, ~D folders, ~D files, the tables 0x~X bytes, the data at 0x~X, 0x~X bytes in all~%"
        *romfs-kind* *romfs-dirs* *romfs-files* *romfs-meta-size* *romfs-data-off* *romfs-size*)
(format t "romfs-read of the whole image: ~D~%" (romfs-read 0 +img+ *romfs-size*))

(defun i32 (o) (logior (wr8 (+ +img+ o)) (ash (wr8 (+ +img+ o 1)) 8) (ash (wr8 (+ +img+ o 2)) 16)
                       (ash (wr8 (+ +img+ o 3)) 24)))
(defun i64 (o) (logior (i32 o) (ash (i32 (+ o 4)) 32)))
(defun iname (o n) (map 'string #'code-char (loop for i below n collect (wr8 (+ +img+ o i)))))
(defun name-hash (parent name)
  (let ((h (logxor parent 123456789)))
    (loop for c across name
          do (setq h (logxor (logior (ash h -5) (ldb (byte 32 0) (ash h 27))) (char-code c))))
    h))

(let* ((hdr (loop for i below 10 collect (i64 (* 8 i))))
       (dhash (nth 1 hdr)) (dbuckets (/ (nth 2 hdr) 4)) (dtab (nth 3 hdr))
       (fhash (nth 5 hdr)) (fbuckets (/ (nth 6 hdr) 4)) (ftab (nth 7 hdr)) (data (nth 9 hdr))
       (found 0) (right 0) (dirs 0) (chained 0))
  (format t "the header:~{ ~X~}~%" hdr)
  (format t "buckets: ~D for the folders, ~D for the files~%" dbuckets fbuckets)
  (labels ((walk (d path)
             (incf dirs)
             (let ((dname (iname (+ dtab d 24) (i32 (+ dtab d 20)))))
               ;; the folder found again by its hash chain, in its parent
               (unless (= d 0)
                 (loop with o = (i32 (+ dhash (* 4 (mod (name-hash (i32 (+ dtab d)) dname) dbuckets))))
                       until (= o #xFFFFFFFF)
                       do (when (= o d) (incf chained) (return))
                          (setq o (i32 (+ dtab o 16))))))
             (loop with f = (i32 (+ dtab d 12)) until (= f #xFFFFFFFF)
                   do (let* ((e (+ ftab f)) (name (iname (+ e 32) (i32 (+ e 28))))
                             (full (concatenate 'string path name))
                             (off (i64 (+ e 8))) (size (i64 (+ e 16))))
                        (when (= (mod (+ data off) 16) 0)
                          (loop with o = (i32 (+ fhash (* 4 (mod (name-hash d name) fbuckets))))
                                until (= o #xFFFFFFFF)
                                do (when (= o f) (incf found) (return))
                                   (setq o (i32 (+ ftab o 24)))))
                        (when (equal (gethash full *expect*)
                                     (loop for i below size collect (wr8 (+ +img+ data off i))))
                          (incf right))
                        (setq f (i32 (+ e 4)))))
             (loop with c = (i32 (+ dtab d 8)) until (= c #xFFFFFFFF)
                   do (walk c (concatenate 'string path (iname (+ dtab c 24) (i32 (+ dtab c 20))) "/"))
                      (setq c (i32 (+ dtab c 4))))))
    (walk 0 ""))
  (format t "folders walked: ~D, found again by their hash chains: ~D~%" dirs chained)
  (format t "files: ~D expected, ~D found again by their hash chains, ~D with the right bytes~%"
          (hash-table-count *expect*) found right))
