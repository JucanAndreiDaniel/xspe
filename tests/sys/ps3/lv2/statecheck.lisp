;; A save state records the HLE function list its trap indices mean (count
;; and hash, dispatch.lisp): one from this list loads; one from a list with a
;; function more, or one with no list, is refused with both lists said; a load
;; that failed puts the running machine's list back.
(in-package :sys.ps3.lv2)

(hle-reset)

(defun fake-load (n h)
  "the globals a state file would put in place: its list N functions, hash H"
  (setf (aref *hle-table* 0) n (aref *hle-table* 1) h))

(check "after a boot, the list is this build's" (list (aref *hle-table* 0) (aref *hle-table* 1))
       (list hle-function-count hle-table-hash))
(check "the hash is the list's" (hle-list-hash (hle-fn-list)) hle-table-hash)

;; a state from the same list
(hle-state-before-load)
(fake-load hle-function-count hle-table-hash)
(check "a state from this list loads" (hle-state-after-load 0) 0)

;; a state from a build with one function more: the list with a function added at its start, every index after it
;; one higher
(let* ((extra (make-hle-fn-info :module "cellExtra" :name "cellExtraFunction" :nid (compute-nid "cellExtraFunction")
                                :index 0))
       (longer (cons extra (hle-fn-list)))
       (h (hle-list-hash longer)))
  (check "one function more changes the hash" (= h hle-table-hash) nil)
  (hle-state-before-load)
  (fake-load (+ hle-function-count 1) h)
  (check "a state from a list with one function more is refused" (hle-state-after-load 0) -4))

;; a state saved before the list was recorded: none in the file
(hle-state-before-load)
(check "a state with no list is refused" (hle-state-after-load 0) -4)

;; a load that failed (no such file): the running machine's list again
(hle-reset)
(hle-state-before-load)
(check "a failed load gives its result back" (hle-state-after-load -2) -2)
(check "and the list is the running machine's again" (list (aref *hle-table* 0) (aref *hle-table* 1))
       (list hle-function-count hle-table-hash))
