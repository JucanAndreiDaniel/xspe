;; Code memory's two views are the range's own pages (svcControlCodeMemory), in a build that shows a page twice
;; (aliasbld.lisp): what is written through the owner the slave shows at once, and the range has it at the end.
;; (vmem.lisp has the checks and their refusals, in a build whose views are copies.)
(in-package :os.horizon.kernel)

(defvar *fails* 0)
(defconstant +info+ #x07FFF000)      ; QueryMemory's MemoryInfo: in the main stack
;; the end of the space: the console's 39 bits, fewer in horizon_vmem_space (space37.lisp), and a place in it that no
;; region has, for the views of code memory
(defconstant +t-end+ (ash 1 (build-value :guest-space-bits 39)))
(defconstant +t-free+ (if (= +t-end+ #x8000000000) #x4000000000 #x1400000000))
(defun cpu0 () (aref *k-cpu* 0))
(defun x (i) (aref (a64-x (cpu0)) i))
(defun call (fn &rest args)
  "run the SVC FN with ARGS in X0.. -> X0, the result"
  (loop for a in args for i from 0 do (setf (aref (a64-x (cpu0)) i) a))
  (funcall fn (cpu0))
  (x 0))
(defun hexes (v) (if (listp v) (format nil "~{~X~^ ~}" v) (format nil "~X" v)))
(defun check (what got want)
  (format t "~A: ~A~:[  WRONG, want ~A~;~]~%" what (hexes got) (equal got want) (hexes want))
  (unless (equal got want) (incf *fails*)))
(defun query (a)
  "QueryMemory of A -> (result base size type attr perm)"
  (let ((r (call #'svc-query-memory +info+ 0 a)))
    (list r (wr64 +info+) (wr64 (+ +info+ 8)) (wr32 (+ +info+ 16)) (wr32 (+ +info+ 20)) (wr32 (+ +info+ 24)))))

(kernel-reset)
(setq *thr-current* 0)
(npdm-default)
(setq *npdm-sysres* #x1000000)
(setq *mod-count* 1)
(setf (aref *mod-base* 0) +code-base+ (aref *mod-size* 0) #x8000
      (aref *mod-text* 0) 0 (aref *mod-text-size* 0) #x3000 (aref *mod-ro* 0) #x3000
      (aref *mod-ro-size* 0) #x2000 (aref *mod-data* 0) #x5000 (aref *mod-data-size* 0) #x2000)
(vm-boot +code-base+)

(defun heap (size)
  "SetHeapSize SIZE -> (result address)"
  (setf (aref (a64-x (cpu0)) 1) 0)
  (list (call #'svc-set-heap-size 0 size) (x 1)))

;; the objects' blocks: from the end of the nn hooks' allocator's window to below the hooks' own pages
(check "the blocks begin where the allocator's window ends, and end below the hooks"
       (list (- (codemem-backing 0) +alloc-hi+) (if (<= (codemem-backing codemem-max) +hook-base+) 1 0)) '(0 1))
(defconstant +h+ #x1100000000)
(defconstant +t-owner+ +t-free+)
(defconstant +t-slave+ (+ +t-free+ #x100000))
(check "4 MiB of heap" (heap #x400000) '(0 #x1100000000))
(ww32 (+ +h+ #x1FFC) #x44444444)
(check "CreateCodeMemory of 2 heap pages" (call #'svc-create-code-memory 0 +h+ #x2000) 0)
(let ((h (x 1)))
  (flet ((ctl (op a perm) (call #'svc-control-code-memory h op a #x2000 perm)))
    (check "MapOwner" (ctl code-map-owner +t-owner+ perm-rw) 0)
    (check "  the range's last word at the owner's" (wr32 (+ +t-owner+ #x1FFC)) #x44444444)
    (check "MapSlave RX" (ctl code-map-slave +t-slave+ perm-rx) 0)
    (ww32 (+ +t-owner+ #x1FFC) #x66666666)
    (check "  written through the owner after the slave's map" (wr32 (+ +t-slave+ #x1FFC)) #x66666666)
    (check "UnmapOwner" (ctl code-unmap-owner +t-owner+ perm-none) 0)
    (check "  the owner's place free and empty" (list (subseq (query +t-owner+) 3) (wr32 (+ +t-owner+ #x1FFC)))
           '((0 0 0) 0))
    (check "  the slave shows it still" (wr32 (+ +t-slave+ #x1FFC)) #x66666666)
    (check "MapOwner again" (ctl code-map-owner +t-owner+ perm-rw) 0)
    (ww32 +t-owner+ #x55555555)
    (check "  written through the second owner" (wr32 +t-slave+) #x55555555)
    (check "the handle closed: both views go" (handle-close h) 0)
    (check "  the slave's place free" (subseq (query +t-slave+) 3) (list 0 0 0))
    (check "  the range's first and last words, written through the owners"
           (list (wr32 +h+) (wr32 (+ +h+ #x1FFC))) '(#x55555555 #x66666666))
    (check "  the heap one block again" (query +h+) (list 0 +h+ #x400000 5 0 3))))
(format t "~D wrong~%" *fails*)
