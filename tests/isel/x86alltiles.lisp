;; X86-ALL-TILES is one list while X86-TILES and X86-SEARCH-TILES are the same (the tile indices are kept for
;; the list they last saw), with the tiles of both in order, and a new list when either is made again;
;; X86-TILE-OF-OP finds the tile a search of that list finds, for an operation equal to a tile's but not the
;; same object (one read from a file), and the first of two tiles with one operation.
(in-package :isel)
(defun search-of (op tiles) (find op tiles :key (lambda (x) (getf x :op)) :test #'equal))
(let ((a (x86-all-tiles)))
  (format t "the same list twice: ~:[no~;yes~]~%" (eq a (x86-all-tiles)))
  (format t "~D tiles, those of both lists in order: ~:[no~;yes~]~%" (length a)
          (equal a (append (x86-tiles) (x86-search-tiles))))
  (let ((ops (mapcar (lambda (tl) (getf tl :op)) a)))
    (format t "~D operations, ~D of them more than one tile's; found, as copies, as a search finds them: ~D~%"
            (length (remove-duplicates ops :test #'equal))
            (count-if (lambda (op) (> (count op ops :test #'equal) 1)) (remove-duplicates ops :test #'equal))
            (count-if (lambda (op) (eq (x86-tile-of-op (copy-tree op)) (search-of op a))) ops)))
  (format t "an operation no tile has: ~S~%" (x86-tile-of-op '(:out no-such-form)))
  (let ((*x86-search-tiles* (copy-list (x86-search-tiles))))
    (let ((b (x86-all-tiles)))
      (format t "the search tiles made again: ~:[the old list~;a new list~], the same tiles: ~:[no~;yes~]~%"
              (not (eq b a)) (equal b a))))
  (format t "back to both lists: the same tiles: ~:[no~;yes~]~%" (equal (x86-all-tiles) a))
  (let ((*x86-tiles* (cdr (x86-tiles))))
    (let ((b (x86-all-tiles)))
      (format t "the tiles made again, one fewer: ~D tiles; their first operation found as a search of them finds it: ~:[no~;yes~]~%"
              (length b) (let ((op (getf (first a) :op))) (eq (x86-tile-of-op op) (search-of op b))))))
  (let* ((op (getf (first a) :op))
         (*x86-search-tiles* (append (x86-search-tiles) (list (list :op op :body 'second-of-its-operation)))))
    (format t "a second tile with the first one's operation: the first found: ~:[no~;yes~]~%"
            (eq (x86-tile-of-op op) (first a)))))
