;;;; search.lisp - directory search: find first and next, and the FCB's [MSDOS] v4.0/src/DOS/SEARCH.ASM, FINFO.ASM,
;;;; INC/FIND.INC, INC/DIRENT.INC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A search continues from 21 bytes that the program keeps (the DTA's start, or the FCB's): the drive (3), the
;;;; template, the attributes, the count of entries given, a slot and the slot's number. The slot keeps the directory
;;;; and the last name given. Entries come in the order of their 11 bytes, "." and ".." first, and each step takes
;;;; the least after the last: a program that deletes what it finds misses none.

(in-package :os.dos)

(defconstant +searches+ 64)
(defconstant +search-scratch+ #xA40)    ; an FCB search's 21 bytes

(declaim (type (simple-array u8 (5120)) *search-dir*)     ; 80 bytes each
         (type (simple-array u8 (704)) *search-last*)     ; 11 bytes each
         (type (simple-array u8 (11)) *best*)
         (type (simple-array u8 (64)) *search-rank*)      ; 0 nothing given, 1 ".", 2 "..", 3 a name
         (type (simple-array u32 (64)) *search-len* *search-number*)
         (type u32 *searched* *found-size*)
         (type u16 *found-time* *found-date*)
         (type u8 *found-attr* *long-name-said*))
(defparameter *search-dir* (make-array 5120 :element-type 'u8 :initial-element 0))
(defparameter *search-last* (make-array 704 :element-type 'u8 :initial-element 0))
(defparameter *search-rank* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *search-len* (make-array 64 :element-type 'u32 :initial-element 0))
(defparameter *search-number* (make-array 64 :element-type 'u32 :initial-element 0))
(defparameter *best* (make-array 11 :element-type 'u8 :initial-element 0))
(defparameter *searched* 0 "the searches started")
(defparameter *found-size* 0)
(defparameter *found-time* 0)
(defparameter *found-date* 0)
(defparameter *found-attr* 0)
(defparameter *long-name-said* 0)

(defun search-reset ()
  (setq *searched* 0 *long-name-said* 0)
  (dotimes (i +searches+) (setf (aref *search-number* i) 0))
  nil)

;; a new search of the directory at +PATH-SCRATCH+ (N bytes) by *TEMPLATE* and ATTR, its 21 bytes at STATE
(defun search-new (n attr state)
  (declare (type u32 n state) (type u8 attr))
  (let ((slot (mod *searched* +searches+)))
    (declare (type u32 slot))
    (setq *searched* (wrap 32 (+ *searched* 1)))
    (setf (aref *search-number* slot) *searched*
          (aref *search-len* slot) n
          (aref *search-rank* slot) 0)
    (dotimes (i n) (setf (aref *search-dir* (+ (* slot 80) i)) (dos-peek8 (+ +path-scratch+ i))))
    (dos-poke8 state 3)
    (dotimes (i 11) (dos-poke8 (+ state 1 i) (aref *template* i)))
    (dos-poke8 (+ state 12) attr)
    (dos-poke16 (+ state 13) 0)
    (dos-poke16 (+ state 15) slot)
    (dos-poke32 (+ state 17) *searched*)))

(defun template-matches (state)
  "the name in *COMP* against the template at STATE"
  (declare (type u32 state))
  (dotimes (i 11 t)
    (let ((c (dos-peek8 (+ state 1 i))))
      (unless (or (= c #x3F) (= c (aref *comp* i)))
        (return-from template-matches nil)))))

;; *COMP* against the 11 bytes of slot SLOT's last name (FROM-BEST 0) or of *BEST* (1) -> -1, 0 or 1
(defun comp-order (slot from-best)
  (declare (type u32 slot) (type u8 from-best))
  (dotimes (i 11 0)
    (let ((a (aref *comp* i))
          (b (if (= from-best 1) (aref *best* i) (aref *search-last* (+ (* slot 11) i)))))
      (declare (type u8 a b))
      (when (< a b) (return-from comp-order -1))
      (when (> a b) (return-from comp-order 1)))))

(defun search-dot (slot state dots)
  "the entry \".\" (DOTS 1) or \"..\" (2) as *COMP*, when the search takes it -> t"
  (declare (type u32 slot state) (type u8 dots))
  (dotimes (i 11) (setf (aref *comp* i) (if (< i dots) #x2E 32)))
  (setf (aref *search-rank* slot) dots)
  (if (and (/= (logand (dos-peek8 (+ state 12)) #x10) 0) (template-matches state))
      (progn (setq *found-attr* #x10 *found-time* 0 *found-date* 0 *found-size* 0) t)
      nil))

;; the next entry of the search whose 21 bytes are at STATE: its name to *COMP*, the rest to *FOUND-..* -> 0, or
;; minus DOS's error
(defun search-step (state)
  (declare (type u32 state))
  (let ((slot (dos-peek16 (+ state 15)))
        (attr (dos-peek8 (+ state 12))))
    (declare (type u32 slot) (type u8 attr))
    (when (or (>= slot +searches+) (/= (dos-peek32 (+ state 17)) (aref *search-number* slot)))
      (say 0 "dos: a search continued after " (udec +searches+) " newer ones is not served")
      (return-from search-step (- +err-no-more-files+)))
    ;; a volume label alone: the drive has none
    (when (= attr #x08) (return-from search-step (- +err-no-more-files+)))
    (let ((n (aref *search-len* slot)))
      (declare (type u32 n))
      (when (> n 3)
        (when (and (< (aref *search-rank* slot) 1) (search-dot slot state 1))
          (dos-poke16 (+ state 13) (+ (dos-peek16 (+ state 13)) 1))
          (return-from search-step 0))
        (when (and (< (aref *search-rank* slot) 2) (search-dot slot state 2))
          (dos-poke16 (+ state 13) (+ (dos-peek16 (+ state 13)) 1))
          (return-from search-step 0)))
      (dotimes (i n) (dos-poke8 (+ +path-scratch+ i) (aref *search-dir* (+ (* slot 80) i))))
      (dos-poke8 (+ +path-scratch+ n) 0)
      (let ((have 0) (index 0))
        (declare (type u8 have) (type u32 index))
        (loop
          (let ((r (dos-fs-entry +path-scratch+ n index +entry-scratch+ 13)))
            (declare (type s32 r))
            (when (= r -1) (return))
            (when (< r 0) (return-from search-step (- (dos-host-error r))))
            (setq index (+ index 1))
            (if (and (<= r 12) (= (parse-component (+ +entry-scratch+ 10) (wrap 32 r) 0 0) 1))
                (let ((a (dos-peek8 +entry-scratch+)))
                  (declare (type u8 a))
                  ;; hidden, system and directory entries are given where they are asked for
                  (when (and (= (logand a (logxor attr #xFF) #x16) 0)
                             (= (logand a #x08) 0)
                             (template-matches state)
                             (or (< (aref *search-rank* slot) 3) (> (comp-order slot 0) 0))
                             (or (= have 0) (< (comp-order slot 1) 0)))
                    (setq have 1)
                    (dotimes (i 11) (setf (aref *best* i) (aref *comp* i)))
                    (setq *found-attr* a
                          *found-time* (dos-peek16 (+ +entry-scratch+ 2))
                          *found-date* (dos-peek16 (+ +entry-scratch+ 4))
                          *found-size* (logior (dos-peek16 (+ +entry-scratch+ 6))
                                               (ash (dos-peek16 (+ +entry-scratch+ 8)) 16)))))
                (when (= *long-name-said* 0)
                  (setq *long-name-said* 1)
                  (say 0 "dos: a directory holds names that are not 8+3; a search leaves them out")))))
        (when (= have 0) (return-from search-step (- +err-no-more-files+)))
        (dotimes (i 11)
          (setf (aref *comp* i) (aref *best* i)
                (aref *search-last* (+ (* slot 11) i)) (aref *best* i)))
        (setf (aref *search-rank* slot) 3)
        (dos-poke16 (+ state 13) (+ (dos-peek16 (+ state 13)) 1))
        0))))

;;; ---- INT 21h: 4Eh, 4Fh ----------------------------------------------------------------------

;; the DTA's 43 bytes: the search's 21, attribute, time, date, size, "NAME.EXT"
(defun find-answer (state)
  (declare (type u32 state))
  (let ((r (search-step state)))
    (declare (type s32 r))
    (when (< r 0) (return-from find-answer (dos-fail (- r))))
    (dos-poke8 (+ state 21) *found-attr*)
    (dos-poke16 (+ state 22) *found-time*)
    (dos-poke16 (+ state 24) *found-date*)
    (dos-poke32 (+ state 26) *found-size*)
    (dos-fill (+ state 30) 13 0)
    (if (= (aref *comp* 0) #x2E)        ; "." and "..": no extension to set apart
        (dotimes (i 2)
          (when (= (aref *comp* i) #x2E) (dos-poke8 (+ state 30 i) #x2E)))
        (emit-component (+ state 30)))
    (dos-flag +cf+ 0)
    (dos-ok 0)))

(defun dos-find-first ()
  (let* ((in (dos-lin (dos-reg +ds+) (dos-reg +dx+)))
         (attr (logand (dos-reg +cx+) #xFF)))
    (declare (type u32 in) (type u8 attr))
    (when (/= (dos-device-of in (dos-asciz-length in)) +disk+)
      (say 0 "dos: a search for a device's name is not served")
      (return-from dos-find-first (dos-fail +err-file-not-found+)))
    (let ((n (dos-path in +path-scratch+ 1)))
      (declare (type s32 n))
      (when (< n 0) (return-from dos-find-first (dos-fail (- n))))
      (when (> n 3)
        (let ((r (dos-fs-entry +path-scratch+ (wrap 32 n) 0 +entry-scratch+ 13)))
          (declare (type s32 r))
          (when (< r -1) (return-from dos-find-first (dir-result r)))))
      (let ((state (dos-lin *dta-seg* *dta-off*)))
        (declare (type u32 state))
        (search-new (wrap 32 n) attr state)
        (find-answer state)))))

(defun dos-find-next () (find-answer (dos-lin *dta-seg* *dta-off*)))

;;; ---- INT 21h: 11h, 12h ----------------------------------------------------------------------

;; The DTA gets an unopened FCB of the entry: for an extended FCB FFh, 5 zeros and the attributes first; the drive;
;; the directory's 32 bytes. The search's 21 bytes go to the program's FCB: its bytes 1 to 20, and the drive at 21
(defun fcb-find-answer (f drive)
  (declare (type u32 f) (type u8 drive))
  (when (< (search-step +search-scratch+) 0) (return-from fcb-find-answer (fcb-answer #xFF)))
  (dos-copy (+ f 1) (+ +search-scratch+ 1) 20)
  (dos-poke8 (+ f 21) 3)
  (let ((to (dos-lin *dta-seg* *dta-off*))
        (at (dos-lin (dos-reg +ds+) (dos-reg +dx+))))
    (declare (type u32 to at))
    (when (/= f at)                     ; an extended FCB
      (dos-poke8 to #xFF)
      (dos-fill (+ to 1) 5 0)
      (dos-poke8 (+ to 6) *found-attr*)
      (setq to (+ to 7)))
    (dos-poke8 to drive)
    (dotimes (i 11) (dos-poke8 (+ to 1 i) (aref *comp* i)))
    (dos-poke8 (+ to 12) *found-attr*)
    (dos-fill (+ to 13) 10 0)
    (dos-poke16 (+ to 23) *found-time*)
    (dos-poke16 (+ to 25) *found-date*)
    (dos-poke16 (+ to 27) 0)            ; the first cluster: there is no FAT
    (dos-poke32 (+ to 29) *found-size*))
  (fcb-answer 0))

(defun dos-fcb-find-first ()
  (let* ((f (fcb-at))
         (d (dos-peek8 f))
         (attr (if (= f (dos-lin (dos-reg +ds+) (dos-reg +dx+))) 0 (dos-peek8 (- f 1)))))
    (declare (type u32 f) (type u8 d attr))
    (when (and (/= d 0) (/= d 3)) (return-from dos-fcb-find-first (fcb-answer #xFF)))
    (dotimes (i 11) (setf (aref *template* i) (dos-upcase (dos-peek8 (+ f 1 i)))))
    (dotimes (i *cwd-len*) (dos-poke8 (+ +path-scratch+ i) (aref *cwd* i)))
    (search-new *cwd-len* attr +search-scratch+)
    (fcb-find-answer f 3)))

(defun dos-fcb-find-next ()
  (let ((f (fcb-at)))
    (declare (type u32 f))
    (dos-poke8 +search-scratch+ (dos-peek8 (+ f 21)))
    (dos-copy (+ +search-scratch+ 1) (+ f 1) 20)
    (fcb-find-answer f 3)))
