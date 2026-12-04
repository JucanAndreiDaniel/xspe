;;;; worker.lisp - a map over a list in worker processes, for a long search at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ctil's evaluator keeps its state in globals with no locks, so a search
;;;; runs on more cores in copies of ctil, not in threads
;;;; (tools/ctil/src/worker.c). WORKER-MAP forks the workers after the setup
;;;; that the search needs. Each worker takes the next item that no worker
;;;; took yet, so a worker that ends a short item early takes the next one.
;;;; A worker prints the result of each item when the item ends, and sends
;;;; the printed results to ctil at its end. The printer labels what a result
;;;; holds more than once (*PRINT-CIRCLE*), so the result that ctil reads
;;;; back has the same structure, sharing included. Each result is printed
;;;; alone: it shares nothing with the result of another item, whichever
;;;; worker took the two. A result must read back (*PRINT-READABLY*): one
;;;; that holds a hash table, a struct or a function is its item's error.
;;;; What the function writes to *STANDARD-OUTPUT* comes back with
;;;; each item, and ctil writes it in item order. The tables of counts in
;;;; *WORKER-COUNTS* come back too: each worker counts its own items, and
;;;; ctil adds the counts to its tables. A worker that fails stops the
;;;; others, and the error names the item and the worker's own error. A
;;;; function that leaves the map (a THROW or a RETURN-FROM to a place outside
;;;; it) is such an error: only ctil itself goes on past the map.
;;;;
;;;; The results are the same with any count of workers only when FN gives
;;;; the same result for an item whatever items it did before (the cover's
;;;; memo table keeps only such results: tile.lisp, *COVER-SCRATCH*).
;;;;
;;;; CTIL_WORKERS gives the count (docs/ctil.md). With 1 worker, and in ECL
;;;; and where ctil has no fork (MS-DOS), WORKER-MAP is MAPCAR. It is MAPCAR
;;;; in a worker too: a map inside a map runs in the worker that meets it.

(in-package :core)

(defvar *workers* nil
  "the most workers a WORKER-MAP starts, or nil: as many as CTIL_WORKERS
   gives. 1 makes WORKER-MAP a MAPCAR (a test's reference)")

(defvar *worker-counts* nil
  "the symbols of the hash tables of counts (key -> integer) that a search
   adds to, so that the counts of the workers come back to ctil")

(defun worker-count ()
  "the workers that a WORKER-MAP may start"
  (let ((n #+ctil (%worker-count) #-ctil 1))
    (if *workers* (min n *workers*) n)))

(defun worker-print (x)
  "X as a string that WORKER-READ gives back the same: every symbol with
   its package, and a label for what X holds more than once. An error when
   X holds an object that does not read back"
  (let ((*package* (find-package :keyword))
        (*print-circle* t)
        (*print-readably* t)
        (*print-pretty* nil))
    (prin1-to-string x)))

(defun worker-read (s)
  (let ((*package* (find-package :keyword)))
    (values (read-from-string s))))

#+ctil
(defun worker-run (fn items)
  "in a worker: (((i result . output) ...) counts) for each item I that the
   worker takes: its result as WORKER-PRINT gives it, what FN writes to
   *STANDARD-OUTPUT*, and the counts of *WORKER-COUNTS* (an alist each)
   that its items made. A result is printed while its item is under way, so
   one that does not read back is that item's error"
  (dolist (s *worker-counts*)
    (clrhash (symbol-value s)))
  (list (loop for i = (%worker-next)
              while i
              collect (let* ((result nil)
                             (output (with-output-to-string (*standard-output*)
                                       (setq result (funcall fn (nth i items))))))
                        (list* i (worker-print result) output)))
        (mapcar (lambda (s)
                  (let ((counts nil))
                    (maphash (lambda (k v) (push (cons k v) counts)) (symbol-value s))
                    counts))
                *worker-counts*)))

(defun worker-add-counts (counts)
  "add COUNTS (a worker's, as WORKER-RUN gives them) to the tables of
   *WORKER-COUNTS*"
  (loop for s in *worker-counts*
        for alist in counts
        do (loop for (k . v) in alist
                 do (incf (gethash k (symbol-value s) 0) v))))

(defun worker-failure (what names n status item text)
  "the error of a worker of N that failed: STATUS an exit status other than
   0 or minus a signal, ITEM the item it was on (or nil). Which worker took
   an item changes from run to run, so the error names the item"
  (error "~A: ~:[a worker of ~D~;~:*~(~A~), in one of ~D workers,~] failed: ~A"
         what (and item (nth item names)) n
         (cond ((minusp status) (format nil "signal ~D" (- status)))
               ((plusp (length text)) text)
               (t (format nil "exit status ~D" status)))))

(defun worker-map (fn items &key (what "worker-map") (name #'identity))
  "(MAPCAR FN ITEMS), with the items in WORKER-COUNT workers at once. A
   result comes back as a printed form, so it holds only what prints and
   reads back (a hash table, a struct or a function in it is an error), and
   it shares nothing with another item's result. WHAT names the work in an
   error, and NAME gives the name of an item there"
  (let ((n (min (worker-count) (length items))))
    (if (<= n 1)
        (mapcar fn items)
        #-ctil (mapcar fn items)
        #+ctil
        (progn
          (when (%worker-fork n (length items))
            ;; in a worker, which ends in %WORKER-DONE: a THROW or a RETURN-FROM
            ;; of FN to a place outside the map would run the rest of ctil's
            ;; program in the worker too
            (unwind-protect (%worker-done (worker-print (worker-run fn items)))
              (error "the function left the map with a throw or a return-from, which a worker cannot follow")))
          (let* ((results (%worker-results))
                 ;; (status item . text); status 0: done, nil: stopped by ctil
                 (bad (position-if (lambda (r) (and (first r) (not (eql (first r) 0)))) results)))
            (when bad
              (destructuring-bind (status item . text) (nth bad results)
                (worker-failure what (mapcar name items) n status item text)))
            (let ((done (make-array (length items) :initial-element nil)))
              (dolist (r results)
                (destructuring-bind (done-items counts) (worker-read (cddr r))
                  (worker-add-counts counts)
                  (dolist (d done-items)
                    (setf (aref done (car d)) (cdr d)))))
              (loop for i from 0 below (length items)
                    collect (let ((d (aref done i)))
                              (unless d
                                (error "~A: no worker gave item ~D (~(~A~))" what i (funcall name (nth i items))))
                              (write-string (cdr d))
                              (worker-read (car d))))))))))
