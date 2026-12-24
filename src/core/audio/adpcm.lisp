;;;; adpcm.lisp - ADPCM with a step of its own (IMA's, OKI's, Yamaha's): a kind is a row, and the decoder comes out of it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A code of 4 bits is a sign (bit 3) and a magnitude M (bits 0-2). The decoder keeps two things: the sample and the step.
;;;; A code moves the sample by a share of the step that M says, and then the step itself by M alone.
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
;;;; A decoder that predicts from the last samples by a filter (the SPU's and XA, DSP-ADPCM) is in audio.lisp.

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

  (defun adpcm-check (name clauses)
    (flet ((args (word) (rest (assoc word clauses)))
           (numbers (list n) (and (= (length list) n) (every #'integerp list))))
      (dolist (c clauses)
        (unless (and (consp c) (member (first c) '(:steps :moves :step :times :delta :sample :wraps)))
          (error "DEFADPCM ~S: ~S is no clause of it" name c))
        (when (/= 1 (count (first c) clauses :key #'first)) (error "DEFADPCM ~S: ~S is there twice" name (first c))))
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

  (defun adpcm-table (name what)
    (intern (format nil "*ADPCM-~A-~A*" name what) :core)))

(defmacro defadpcm (name &rest clauses)
  (adpcm-check name clauses)
  (flet ((args (word) (rest (assoc word clauses)))
         (table (what values)
           `((declaim (type (simple-array (signed-byte 32) (,(length values))) ,(adpcm-table name what)))
             (defparameter ,(adpcm-table name what)
               (make-array ,(length values) :element-type '(signed-byte 32) :initial-contents ',values)))))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setq *adpcm-kinds* (append (remove ',name *adpcm-kinds* :key #'first) '((,name ,@clauses)))))
       ,@(when (args :steps) (table "STEPS" (adpcm-steps (args :steps))))
       ,@(when (args :moves) (table "MOVES" (args :moves)))
       ,@(when (args :times) (table "TIMES" (rest (args :times)))))))

(defmacro adpcm-last (name) "the index of the last step of the kind NAME"
  (- (length (adpcm-steps (rest (assoc :steps (adpcm-kind name))))) 1))

;; A code's bits are as good as random, so nothing here is left to a branch on them: both ways are computed, then one taken.
(defmacro adpcm-decode (name code sample step)
  "the next sample of the kind NAME; the four low bits of CODE move the places SAMPLE and STEP"
  (let ((clauses (adpcm-kind name))
        (c (gensym "C")) (m (gensym "M")) (i (gensym "I")) (s (gensym "S")) (d (gensym "D")) (x (gensym "X"))
        (up (gensym "UP")) (down (gensym "DOWN")))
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

;;; ---- the kinds --------------------------------------------------------------------------------------

;; IMA's (the 3DS's CSND, the DS): sixteenths by tenths as OKI's, with smaller steps before them and up to 16 bits
(defadpcm ima
  (:steps 7 8 9 10 11 12 13 14 (16 11 10 81 32767))
  (:moves -1 -1 -1 -1 2 4 6 8)
  (:delta :parts)
  (:sample -32767 32767))
