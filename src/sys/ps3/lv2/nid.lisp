;;;; nid.lisp - NIDs and the compile-time tables of HLE functions and syscalls.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A PRX library exports and imports functions by NID: the first four bytes
;;;; of SHA-1(name ++ suffix), read little-endian, with the fixed 16-byte
;;;; suffix below. (nid "sys_initialize_tls") => #x744680A2 at compile time.
;;;;
;;;; Every DEFHLE / DEFHLE-TODO (abi.lisp) registers its function here, in a
;;;; module (a PRX library name such as "sysPrxForUser" or "sys_fs"); every
;;;; DEFLV2 / DEFLV2-TODO registers a syscall number. dispatch.lisp turns the
;;;; finished tables into the runtime dispatchers. Indices are given in
;;;; definition order and kept when a definition is repeated.

(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *nid-suffix*
    '(#x67 #x59 #x65 #x99 #x04 #x25 #x04 #x90 #x56 #x64 #x27 #x49 #x94 #x89 #x74 #x1A)
    "The 16 octets appended to a symbol name before hashing it into a NID.")

  (defun compute-nid (name)
    "The NID of the function or variable called NAME (a string)."
    (let ((d (sha1-bytes (append (string-octets name) *nid-suffix*))))
      (logior (first d) (ash (second d) 8) (ash (third d) 16) (ash (fourth d) 24))))

  (defstruct (hle-module-info (:conc-name hmod-))
    name index (fns nil))

  (defstruct (hle-fn-info (:conc-name hfn-))
    module name nid index sym todo (weak nil))

  (defstruct (lv2-info (:conc-name lv2-))
    number name sym todo)

  (defvar *hle-modules* nil "hle-module-info, newest first")
  (defvar *hle-fns* nil "hle-fn-info, newest first")
  (defvar *lv2-syscalls* nil "lv2-info, newest first")

  (defun hle-list-hash (fns)
    "FNV-1a (32 bits) of the HLE functions FNS in index order, each its module's name, its name and its NID: what
     a state's trap indices mean (dispatch.lisp, hle-state-check)"
    (let ((h #x811C9DC5))
      (flet ((byte-in (b) (setq h (logand (* (logxor h b) #x01000193) #xFFFFFFFF))))
        (dolist (f fns h)
          (map nil (lambda (c) (byte-in (char-code c))) (hfn-module f))
          (byte-in 0)
          (map nil (lambda (c) (byte-in (char-code c))) (hfn-name f))
          (byte-in 0)
          (dotimes (k 4) (byte-in (ldb (byte 8 (* 8 k)) (hfn-nid f))))))))

  (defun hle-module-list () (reverse *hle-modules*))
  (defun hle-fn-list () (reverse *hle-fns*))
  (defun lv2-list () (sort (copy-list *lv2-syscalls*) #'< :key #'lv2-number))

  (defun find-hle-module (name &optional create)
    (or (find name *hle-modules* :key #'hmod-name :test #'string=)
        (if create
            (let ((m (make-hle-module-info :name name :index (length *hle-modules*))))
              (push m *hle-modules*)
              m)
            (error "unknown HLE module ~S" name))))

  (defun hle-module-index (name) (hmod-index (find-hle-module name)))

  (defun hle-symbol (prefix &rest parts)
    "the name of an HLE function's Lisp definition, in the HLE's package
     (so that call-hle and call-lv2 work from any package)"
    (intern (format nil "~A~{/~A~}" prefix (mapcar #'string-upcase parts)) :sys.ps3.lv2))

  (defun find-hle-fn (module name)
    (or (find-if (lambda (f) (and (string= (hfn-module f) module) (string= (hfn-name f) name)))
                 *hle-fns*)
        (error "unknown HLE function ~A::~A" module name)))

  (defun register-hle (module name nid todo)
    "Enter MODULE::NAME (NID) in the tables; TODO marks a known function
     without a body. Returns its hle-fn-info."
    (let* ((m (find-hle-module module t))
           (sym (hle-symbol "HLE" module name))
           (old (find-if (lambda (f) (and (string= (hfn-module f) module) (string= (hfn-name f) name)))
                         *hle-fns*))
           (clash (find-if (lambda (f) (and (not (eq f old)) (eq (hfn-sym f) sym))) *hle-fns*))
           (dup (find-if (lambda (f) (and (not (eq f old)) (string= (hfn-module f) module)
                                          (= (hfn-nid f) nid)))
                         *hle-fns*)))
      (when clash (error "HLE names ~A and ~A collide" name (hfn-name clash)))
      (when dup (error "~A::~A has the NID of ~A" module name (hfn-name dup)))
      (if old
          (progn (setf (hfn-nid old) nid (hfn-todo old) todo) old)
          (let ((f (make-hle-fn-info :module module :name name :nid nid :sym sym :todo todo
                                     :index (length *hle-fns*))))
            (push f *hle-fns*)
            (push f (hmod-fns m))
            f))))

  (defun hle-lock-option (who opts)
    "the :lock option of a definition's OPTS -> T for :weak (the function has
     a path that runs without the machine lock), NIL for :strong or none"
    (let ((lock (getf opts :lock :strong)))
      (unless (member lock '(:weak :strong))
        (error "~A: (:lock ~S) is neither :weak nor :strong" who lock))
      (eq lock :weak)))

  (defun register-lv2 (number name todo)
    (let ((old (find number *lv2-syscalls* :key #'lv2-number))
          (new (make-lv2-info :number number :name name :sym (hle-symbol "LV2" name) :todo todo)))
      (if old
          (setf *lv2-syscalls* (substitute new old *lv2-syscalls*))
          (push new *lv2-syscalls*))
      new)))

;; (nid "name"): the NID, as a constant
(defmacro nid (name) (compute-nid name))

;; (hle-module "sys_fs"): the module's index, as a constant
(defmacro hle-module (name) (hle-module-index name))

;; (hle-index "sys_fs" "cellFsOpen"): the function's index, as a constant
(defmacro hle-index (module name) (hfn-index (find-hle-fn module name)))
