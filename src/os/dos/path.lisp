;;;; path.lisp - a guest's name made a full path, and the current directory [MSDOS] v4.0/src/DOS/PATH.ASM,
;;;; DIRCALL.ASM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A full path is "C:\", then the components apart by "\", upper case, each a name of at most 8 bytes and, after a
;;;; ".", an extension of at most 3 (a longer one is cut short, as DOS does). "." and ".." are resolved by their
;;;; text. A component is held as DOS holds it: 11 bytes, the name and the extension padded with blanks.

(in-package :os.dos)

(defconstant +path-scratch+ #x900)      ; where a call's full path is made, below every program
(defconstant +path2-scratch+ #x980)     ; and a rename's second
(defconstant +entry-scratch+ #xA00)     ; where the board writes a directory's entry
(defconstant +path-max+ 79)             ; a full path's bytes, its NUL not counted
(defconstant +dir-max+ 66)              ; and the current directory's

(declaim (type (simple-array u8 (11)) *comp* *template*)
         (type (simple-array u8 (80)) *cwd*)
         (type u32 *cwd-len*))
(defparameter *comp* (make-array 11 :element-type 'u8 :initial-element 32))
(defparameter *template* (make-array 11 :element-type 'u8 :initial-element 32))
(defparameter *cwd* (make-array 80 :element-type 'u8 :initial-element 0))
(defparameter *cwd-len* 3)

(defun cwd-reset ()
  (setf (aref *cwd* 0) #x43 (aref *cwd* 1) #x3A (aref *cwd* 2) #x5C)
  (setq *cwd-len* 3)
  nil)

(defun path-separator (c)
  (declare (type u8 c))
  (or (= c #x5C) (= c #x2F)))

;; a byte that no name holds; "*" and "?" are dealt with apart
(defun name-byte-bad (c)
  (declare (type u8 c))
  (or (<= c 32) (= c #x22) (= c #x2B) (= c #x2C) (= c #x3A) (= c #x3B) (= c #x3C) (= c #x3D) (= c #x3E)
      (= c #x5B) (= c #x5D) (= c #x7C) (= c #x5C) (= c #x2F)))

;; the N bytes at AT as a component in *COMP* -> 1, or 0 when they are no name. WILD 1 allows "*" and "?"; CUT 1
;; cuts a long field short, else it is no name
(defun parse-component (at n wild cut)
  (declare (type u32 at n) (type u8 wild cut))
  (dotimes (i 11) (setf (aref *comp* i) 32))
  (let ((k 0) (end 8) (star 0))
    (declare (type u32 k end) (type u8 star))
    (dotimes (i n)
      (let ((c (dos-peek8 (+ at i))))
        (declare (type u8 c))
        (cond ((= c #x2E)
               (when (or (= i 0) (= end 11)) (return-from parse-component 0))
               (setq k 8 end 11 star 0))
              ((or (= c #x2A) (= c #x3F))
               (when (= wild 0) (return-from parse-component 0))
               (if (= c #x2A)
                   (progn (setq star 1)
                          (loop (when (>= k end) (return))
                                (setf (aref *comp* k) #x3F)
                                (setq k (+ k 1))))
                   (when (< k end)
                     (setf (aref *comp* k) #x3F)
                     (setq k (+ k 1)))))
              ((name-byte-bad c) (return-from parse-component 0))
              ((< k end)
               (when (= star 0)
                 (setf (aref *comp* k) (dos-upcase c))
                 (setq k (+ k 1))))
              (t (when (and (= cut 0) (= star 0)) (return-from parse-component 0))))))
    (if (= n 0) 0 1)))

;; *COMP* as "NAME.EXT" at AT -> its length
(defun emit-component (at)
  (declare (type u32 at))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (i 8)
      (when (/= (aref *comp* i) 32)
        (dos-poke8 (+ at n) (aref *comp* i))
        (setq n (+ n 1))))
    (when (/= (aref *comp* 8) 32)
      (dos-poke8 (+ at n) #x2E)
      (setq n (+ n 1))
      (dotimes (i 3)
        (when (/= (aref *comp* (+ 8 i)) 32)
          (dos-poke8 (+ at n) (aref *comp* (+ 8 i)))
          (setq n (+ n 1)))))
    n))

;; *TEMPLATE* from *COMP*
(defun template-from-comp ()
  (dotimes (i 11) (setf (aref *template* i) (aref *comp* i)))
  nil)

;; *TEMPLATE* as "." (DOTS 1) or ".." (2)
(defun template-dots (dots)
  (declare (type u8 dots))
  (dotimes (i 11) (setf (aref *template* i) 32))
  (dotimes (i dots) (setf (aref *template* i) #x2E))
  nil)

(defun path-pop (out len)
  "the length of the full path at OUT without its last component"
  (declare (type u32 out len))
  (let ((n len))
    (declare (type u32 n))
    (loop
      (setq n (- n 1))
      (when (= (dos-peek8 (+ out n)) #x5C) (return)))
    (if (< n 3) 3 n)))

;; The guest's name at IN as a full path at OUT -> its length, or minus DOS's error. SEARCH 1: the last component is
;; a search's template, with wildcards: it goes to *TEMPLATE* and OUT gets the directory
(defun dos-path (in out search)
  (declare (type u32 in out) (type u8 search))
  (let ((n (dos-asciz-length in))
        (i 0)
        (len 3)
        (bad (- +err-path-not-found+))
        (done 0))
    (declare (type u32 n i len) (type s32 bad) (type u8 done))
    (when (or (= n 0) (>= n 127)) (return-from dos-path bad))
    (when (and (>= n 2) (= (dos-peek8 (+ in 1)) #x3A))
      (when (/= (dos-upcase (dos-peek8 in)) #x43) (return-from dos-path bad))
      (setq i 2))
    (dotimes (k 3) (dos-poke8 (+ out k) (aref *cwd* k)))
    (if (and (< i n) (path-separator (dos-peek8 (+ in i))))
        (setq i (+ i 1))
        (progn (dotimes (k *cwd-len*) (dos-poke8 (+ out k) (aref *cwd* k)))
               (setq len *cwd-len*)))
    (loop
      (when (>= i n) (return))
      (let ((start i))
        (declare (type u32 start))
        (loop (when (or (>= i n) (path-separator (dos-peek8 (+ in i)))) (return))
              (setq i (+ i 1)))
        (let ((size (- i start))
              (last (if (>= i n) 1 0))
              (dots 0))
          (declare (type u32 size) (type u8 last dots))
          (when (and (= size 1) (= (dos-peek8 (+ in start)) #x2E)) (setq dots 1))
          (when (and (= size 2) (= (dos-peek8 (+ in start)) #x2E) (= (dos-peek8 (+ in start 1)) #x2E))
            (setq dots 2))
          (cond ((and (/= dots 0) (= search 1) (= last 1))
                 (template-dots dots)
                 (setq done 1))
                ((= dots 1))
                ((= dots 2)
                 (when (= len 3) (return-from dos-path bad))
                 (setq len (path-pop out len)))
                (t (when (= (parse-component (+ in start) size (if (and (= search 1) (= last 1)) 1 0) 1) 0)
                     (return-from dos-path bad))
                   (if (and (= search 1) (= last 1))
                       (progn (template-from-comp) (setq done 1))
                       (progn
                         (when (> (+ len 13) +path-max+) (return-from dos-path bad))
                         (when (> len 3)
                           (dos-poke8 (+ out len) #x5C)
                           (setq len (+ len 1)))
                         (setq len (+ len (emit-component (+ out len))))))))
          ;; past the separator, after which there is another component
          (when (= last 0)
            (setq i (+ i 1))
            (when (>= i n) (return-from dos-path bad))))))
    (when (and (= search 1) (= done 0)) (return-from dos-path bad))
    (dos-poke8 (+ out len) 0)
    len))

(defun dos-path-at (seg-reg off-reg out)
  "the full path of the name at SEG-REG:OFF-REG, at OUT -> DOS-PATH's answer"
  (declare (type u8 seg-reg off-reg) (type u32 out))
  (dos-path (dos-lin (dos-reg seg-reg) (dos-reg off-reg)) out 0))

(defun path-is-cwd (path len)
  (declare (type u32 path len))
  (when (/= len *cwd-len*) (return-from path-is-cwd nil))
  (dotimes (i len t)
    (unless (= (dos-peek8 (+ path i)) (aref *cwd* i))
      (return-from path-is-cwd nil))))

;;; ---- INT 21h: 39h, 3Ah, 3Bh, 47h ------------------------------------------------------------

;; a board's answer to a directory call: no such path is DOS's 3, a name already there or a directory not empty 5
(defun dir-result (r)
  (declare (type s32 r))
  (cond ((>= r 0) (dos-flag +cf+ 0) +dos-iret+)
        ((or (= r -1) (= r -8)) (dos-fail +err-path-not-found+))
        (t (dos-fail +err-access-denied+))))

(defun dos-mkdir ()
  (let ((n (dos-path-at +ds+ +dx+ +path-scratch+)))
    (declare (type s32 n))
    (cond ((< n 0) (dos-fail (- n)))
          ((= n 3) (dos-fail +err-access-denied+))
          (t (dir-result (dos-fs-mkdir +path-scratch+ (wrap 32 n)))))))

(defun dos-rmdir ()
  (let ((n (dos-path-at +ds+ +dx+ +path-scratch+)))
    (declare (type s32 n))
    (cond ((< n 0) (dos-fail (- n)))
          ((= n 3) (dos-fail +err-access-denied+))
          ((path-is-cwd +path-scratch+ (wrap 32 n)) (dos-fail +err-current-directory+))
          (t (dir-result (dos-fs-rmdir +path-scratch+ (wrap 32 n)))))))

(defun dos-chdir ()
  (let ((n (dos-path-at +ds+ +dx+ +path-scratch+)))
    (declare (type s32 n))
    (when (< n 0) (return-from dos-chdir (dos-fail (- n))))
    (when (> n +dir-max+) (return-from dos-chdir (dos-fail +err-path-not-found+)))
    (when (> n 3)
      ;; the directory is there when it has a first entry or none
      (let ((r (dos-fs-entry +path-scratch+ (wrap 32 n) 0 +entry-scratch+ 13)))
        (declare (type s32 r))
        (when (< r -1) (return-from dos-chdir (dir-result r)))))
    (dotimes (i n) (setf (aref *cwd* i) (dos-peek8 (+ +path-scratch+ i))))
    (setq *cwd-len* (wrap 32 n))
    (dos-flag +cf+ 0)
    +dos-iret+))

;; DS:SI gets the current directory, without its drive and its first "\"
(defun dos-get-dir ()
  (if (and (/= (dos-dl) 0) (/= (dos-dl) 3))
      (dos-fail +err-invalid-drive+)
      (let ((to (dos-lin (dos-reg +ds+) (dos-reg +si+)))
            (n (- *cwd-len* 3)))
        (declare (type u32 to n))
        (dotimes (i n) (dos-poke8 (+ to i) (aref *cwd* (+ 3 i))))
        (dos-poke8 (+ to n) 0)
        (dos-flag +cf+ 0)
        (dos-ok #x0100))))
