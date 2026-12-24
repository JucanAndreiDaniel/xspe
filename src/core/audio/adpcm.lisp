;;;; adpcm.lisp - ADPCM: a kind is a row, and the decoder comes out of it, with a step of its own or a filter's prediction.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; With a step (IMA's, OKI's, Yamaha's): a code of 4 bits is a sign (bit 3) and a magnitude M (bits 0-2). The decoder keeps
;;;; two things: the sample and the step. A code moves the sample by a share of the step that M says, and then the step itself
;;;; by M alone.
;;;;
;;;;   (defadpcm NAME
;;;;     (:steps STEP ...)              the steps in order, each a number or a run (FIRST N D COUNT [MOST]): FIRST times
;;;;                                    (N/D)^i for i below COUNT, rounded down, and no more than MOST. The decoder keeps the
;;;;                                    step's index
;;;;     (:moves I0 ... I7)             by M, how far the index goes; it stops at the ends of the steps
;;;;     (:step LOW HIGH) (:times SHIFT T0 ... T7)     instead of those two: the decoder keeps the step itself, which goes
;;;;                                    times T / 2^SHIFT by M, rounded down, and stays within LOW to HIGH
;;;;     (:delta :whole | :parts)       the sample's way: (2 M + 1) steps / 8, rounded down once; or 1/8 of the step and, by
;;;;                                    M's bits 0, 1 and 2, its 1/4, its 1/2 and itself, each rounded down
;;;;     (:sample LOW HIGH) | (:wraps BITS))     it stops at LOW on the way down and at HIGH on the way up, or it wraps
;;;;
;;;;   (adpcm-decode NAME CODE SAMPLE STEP)     the code's 4 low bits go through the places SAMPLE and STEP (the step's index, or
;;;;                                    the step) and give the new sample. In a voice: (:sample PLACE (adpcm-decode ...))
;;;;   (adpcm-last NAME)                        the last step's index, for a chip that is given one
;;;;
;;;; With a filter (the SPU's and XA's, DSP-ADPCM, HE-ADPCM): the samples come in blocks, each with a range and a filter. A code
;;;; is a signed number, and a sample is the code by the block's range, plus the samples before it by the filter's weights.
;;;;
;;;;   (defadpcm NAME
;;;;     (:filters POINT (W1 W2 ...) ...)   the filters in order: the last sample's weight, that of the one before it and so
;;;;                                    on, over 2^POINT. A filter's number past the last means the last
;;;;     (:filters POINT TAPS)          instead: the filter is no number, each block brings its TAPS weights
;;;;     (:round N)                     what is added to the weighted sum before it is divided, rounded down (0 without it)
;;;;     (:range :up)                   the code times 2^RANGE
;;;;     (:range :down) | (:range :down MOST ELSE)     the code at the top of 16 bits, RANGE bits down, rounded down; and a
;;;;                                    range past MOST means ELSE
;;;;     (:range :down :fraction)       the same, but what is left below a whole sample counts in the sum
;;;;     (:sample LOW HIGH))            it stops at both ends
;;;;
;;;;   (with-adpcm (NAME RANGE FILTER) (LAST BEFORE ...) BODY ...)     a block, or a part of it. RANGE's 4 low bits, and FILTER a
;;;;                                    number, or (W1 W2 ...); the places LAST, BEFORE ... hold the samples before. In BODY
;;;;   (adpcm-next CODE [BITS])         is the next sample, by the BITS low bits of CODE (4, or as many as said); the places
;;;;                                    move on

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *adpcm-kinds* nil "((NAME CLAUSE ...) ...): DEFADPCM's rows")

  (defun adpcm-steps (steps)
    "STEPS as one list, their runs counted out"
    (loop for s in steps
          append (if (numberp s)
                     (list s)
                     (destructuring-bind (from n d count &optional most) s
                       (loop repeat count
                             for p = from then (* p n)
                             for q = 1 then (* q d)
                             collect (if most (min most (floor p q)) (floor p q)))))))

  (defun adpcm-filters-check (name clauses)
    (flet ((args (word) (rest (assoc word clauses)))
           (numbers (list) (and (consp list) (every #'integerp list))))
      (destructuring-bind (&optional point taps &rest more) (args :filters)
        (unless (and (integerp point) (<= 1 point 15)
                     (if (consp taps)
                         (every (lambda (f) (and (numbers f) (= (length f) (length taps)) (every (lambda (w) (<= -32768 w 32767)) f)))
                                (cons taps more))
                         (and (integerp taps) (<= 1 taps) (null more))))
          (error "DEFADPCM ~S: :filters has a point (1 to 15), then filters of as many weights of 16 bits each, or how ~
                  many each block brings; not ~S" name (args :filters))))
      (unless (or (null (args :round)) (and (numbers (args :round)) (= (length (args :round)) 1)))
        (error "DEFADPCM ~S: its :round is a number, not ~S" name (args :round)))
      (destructuring-bind (&optional way most else &rest more) (args :range)
        (unless (and (null more)
                     (case way
                       (:up (null most))
                       (:down (cond ((integerp most) (and (integerp else) (<= 0 else most 14)))
                                    ((eq most :fraction) (null else))
                                    (t (null most))))))
          (error "DEFADPCM ~S: its :range is :up, :down, :down MOST ELSE or :down :fraction, not ~S" name (args :range))))
      (unless (and (numbers (args :sample)) (= (length (args :sample)) 2) (< (first (args :sample)) (second (args :sample))))
        (error "DEFADPCM ~S: it needs :sample LOW HIGH" name))))

  (defun adpcm-check (name clauses)
    (let ((words (if (assoc :filters (remove-if-not #'consp clauses))
                     '(:filters :round :range :sample)
                     '(:steps :moves :step :times :delta :sample :wraps))))
      (dolist (c clauses)
        (unless (and (consp c) (member (first c) words)) (error "DEFADPCM ~S: ~S is no clause of it" name c))
        (when (/= 1 (count (first c) clauses :key #'first)) (error "DEFADPCM ~S: ~S is there twice" name (first c))))
      (if (eq (first words) :filters) (adpcm-filters-check name clauses) (adpcm-steps-check name clauses))))

  (defun adpcm-steps-check (name clauses)
    (flet ((args (word) (rest (assoc word clauses)))
           (numbers (list n) (and (= (length list) n) (every #'integerp list))))
      (dolist (s (args :steps))
        (unless (or (integerp s) (and (consp s) (or (numbers s 4) (numbers s 5))))
          (error "DEFADPCM ~S: ~S is no step and no run (FIRST N D COUNT [MOST])" name s)))
      (unless (or (and (args :steps) (numbers (args :moves) 8) (not (args :step)) (not (args :times)))
                  (and (numbers (args :step) 2) (numbers (args :times) 9) (not (args :steps)) (not (args :moves))))
        (error "DEFADPCM ~S: it has :steps with eight :moves, or a :step LOW HIGH with a shift and eight :times" name))
      (unless (member (args :delta) '((:whole) (:parts)) :test #'equal)
        (error "DEFADPCM ~S: its :delta is :whole or :parts, not ~S" name (args :delta)))
      (unless (if (args :wraps) (and (numbers (args :wraps) 1) (not (args :sample))) (numbers (args :sample) 2))
        (error "DEFADPCM ~S: it needs :sample LOW HIGH or :wraps BITS" name))
      (dolist (word '(:step :sample))
        (when (and (args word) (>= (first (args word)) (second (args word))))
          (error "DEFADPCM ~S: ~S goes from ~S to ~S" name word (first (args word)) (second (args word)))))))

  (defun adpcm-kind (name)
    (rest (or (find name *adpcm-kinds* :key #'first :test #'string=) (error "no kind of ADPCM ~S (DEFADPCM)" name))))

  (defun adpcm-clause (name word)
    "the words behind WORD in the row of the kind NAME, which must have it"
    (rest (or (assoc word (adpcm-kind name)) (error "the kind of ADPCM ~S has no ~S" name word))))

  (defun adpcm-table (name what)
    (intern (format nil "*ADPCM-~A-~A*" name what) :core)))

(defmacro defadpcm (name &rest clauses)
  (adpcm-check name clauses)
  (flet ((args (word) (rest (assoc word clauses)))
         (table (what values &optional (bits 32))
           `((declaim (type (simple-array (signed-byte ,bits) (,(length values))) ,(adpcm-table name what)))
             (defparameter ,(adpcm-table name what)
               (make-array ,(length values) :element-type '(signed-byte ,bits) :initial-contents ',values)))))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setq *adpcm-kinds* (append (remove ',name *adpcm-kinds* :key #'first) '((,name ,@clauses)))))
       ,@(when (args :steps) (table "STEPS" (adpcm-steps (args :steps))))
       ,@(when (args :moves) (table "MOVES" (args :moves)))
       ,@(when (args :times) (table "TIMES" (rest (args :times))))
       ,@(when (consp (second (args :filters))) (table "FILTERS" (apply #'append (rest (args :filters))) 16)))))

(defmacro adpcm-last (name) "the index of the last step of the kind NAME"
  (- (length (adpcm-steps (adpcm-clause name :steps))) 1))

;; A code's bits are as good as random, so nothing here is left to a branch on them: both ways are computed, then one taken.
(defmacro adpcm-decode (name code sample step)
  "the next sample of the kind NAME; the four low bits of CODE move the places SAMPLE and STEP"
  (let ((clauses (adpcm-kind name))
        (c (gensym "C")) (m (gensym "M")) (i (gensym "I")) (s (gensym "S")) (d (gensym "D")) (x (gensym "X"))
        (up (gensym "UP")) (down (gensym "DOWN")))
    (adpcm-clause name :delta)
    (labels ((args (word) (rest (assoc word clauses)))
             (part (bit shift) `(if (logbitp ,bit ,c) ,(if (= shift 0) s `(ash ,s ,shift)) 0))
             (held (how end form) (if (args :wraps) form `(,how ,end ,form))))
      (let ((steps (args :steps)))
        `(let* ((,c ,code)
                (,m (logand ,c 7))
                (,i ,step)
                (,s ,(if steps `(aref ,(adpcm-table name "STEPS") ,i) i))
                (,d ,(if (eq (first (args :delta)) :whole)
                         `(ash (* ,s (+ (* ,m 2) 1)) -3)
                         `(+ (ash ,s -3) ,(part 0 -2) ,(part 1 -1) ,(part 2 0))))
                (,x ,sample)
                (,up ,(held 'min (second (args :sample)) `(+ ,x ,d)))
                (,down ,(held 'max (first (args :sample)) `(- ,x ,d))))
           (declare (type u32 ,c ,m) (type s32 ,i ,s ,d ,x ,up ,down))
           (setq ,x (if (logbitp 3 ,c) ,down ,up))
           ,@(when (args :wraps) (let ((bits (first (args :wraps)))) `((setq ,x (sext ,bits (wrap ,bits ,x))))))
           (setf ,step ,(if steps
                            `(max 0 (min (adpcm-last ,name) (+ ,i (aref ,(adpcm-table name "MOVES") ,m))))
                            `(max ,(first (args :step))
                                  (min ,(second (args :step))
                                       (ash (* ,s (aref ,(adpcm-table name "TIMES") ,m)) ,(- (first (args :times)))))))
                 ,sample ,x)
           ,x)))))

;;; ---- the filters ------------------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun adpcm-next-form (name code bits range weights history)
    "ADPCM-NEXT: RANGE and WEIGHTS are the block's variables, HISTORY the places of the samples before, the last one first"
    (destructuring-bind (low high) (adpcm-clause name :sample)
      (let* ((clauses (adpcm-kind name)) (filters (adpcm-clause name :filters)) (point (first filters)) (x (gensym "X"))
             (fraction (eq (third (assoc :range clauses)) :fraction))
             (down (eq (second (assoc :range clauses)) :down))
             ;; the code times a power of two, and only where that could be less than 1 is there a shift down after it
             (most (or (find-if #'integerp (assoc :range clauses)) 15))
             (top (+ (- 16 bits) (if fraction point 0)))
             (under (if down (max 0 (- most top)) 0))
             (power (if down `(- ,(+ top under) ,range) range))
             (product `(* (sext ,bits (logand ,code ,(- (ash 1 bits) 1))) (ash 1 (logand ,power 31))))
             (residue (if (= under 0) product `(ash ,product ,(- under))))
             (round (second (assoc :round clauses)))
             (sum `(+ ,@(loop for w in weights for p in history collect `(* ,w ,p))
                      ,@(when fraction (list residue))
                      ,@(when round (list round))))
             ;; what the sum can come to says how wide it is computed
             (peak (+ (* (max (abs low) (abs high))
                         (loop for f in (if (consp (second filters)) (rest filters) (list (make-list (second filters)
                                                                                                     :initial-element 32768)))
                               maximize (reduce #'+ (mapcar #'abs f))))
                      (or round 0) (ash 1 (+ 15 (if fraction point 0)))))
             (type (if (< peak (ash 1 31)) 's32 's64)))
        `(let ((,x ,(if fraction `(ash ,sum ,(- point)) `(+ ,residue (ash ,sum ,(- point))))))
           (declare (type ,type ,x))
           (setq ,x (max ,low (min ,high ,x)))
           (setf ,@(loop for (p before) on (reverse history) while before append (list p before)) ,(first history) ,x)
           ,x)))))

(defmacro with-adpcm ((name range filter) history &body body)
  "BODY with (ADPCM-NEXT CODE [BITS]), a block's next sample of the kind NAME"
  (destructuring-bind (point first-filter &rest more) (adpcm-clause name :filters)
    (declare (ignore point))
    (let* ((taps (if (consp first-filter) (length first-filter) first-filter))
           (r (gensym "R")) (f (gensym "F")) (weights (loop repeat taps collect (gensym "W")))
           (past (nthcdr 2 (assoc :range (adpcm-kind name)))))
      (unless (and (= (length history) taps) (or (consp first-filter) (and (consp filter) (= (length filter) taps))))
        (error "WITH-ADPCM ~S: the kind has ~D weights a filter, here are ~S and the samples ~S" name taps filter history))
      `(let* ((,r (logand ,range 15))
              ,@(when (integerp (first past)) `((,r (if (> ,r ,(first past)) ,(second past) ,r))))
              ,@(if (consp first-filter)
                    `((,f (* ,taps (min ,(length more) ,filter)))
                      ,@(loop for w in weights for i from 0 collect `(,w (aref ,(adpcm-table name "FILTERS") (+ ,f ,i)))))
                    (loop for w in weights for form in filter collect `(,w ,form))))
         (declare (type u32 ,r ,@(when (consp first-filter) (list f))) (type s16 ,@weights))
         (macrolet ((adpcm-next (code &optional (bits 4)) (adpcm-next-form ',name code bits ',r ',weights ',history)))
           ,@body)))))

;;; ---- the kinds --------------------------------------------------------------------------------------

;; IMA's (the 3DS's CSND, the DS): sixteenths by tenths as OKI's, with smaller steps before them and up to 16 bits
(defadpcm ima
  (:steps 7 8 9 10 11 12 13 14 (16 11 10 81 32767))
  (:moves -1 -1 -1 -1 2 4 6 8)
  (:delta :parts)
  (:sample -32767 32767))

;; the CD-ROM XA's, and the PlayStation sound chips' [PSXSPX "SPU ADPCM Samples", "CDROM XA Audio ADPCM Compression"]: XA's
;; blocks have the first four filters, and 5 to 7 of a SPU's block are filter 4
(defadpcm xa
  (:filters 6 (0 0) (60 0) (115 -52) (98 -55) (122 -60))
  (:round 32)
  (:range :down 12 9)
  (:sample -32768 32767))

;; DSP-ADPCM, which every console since the GameCube's DSP has: a stream brings eight filters of two weights
(defadpcm dsp
  (:filters 11 2)
  (:round 1024)
  (:range :up)
  (:sample -32768 32767))
