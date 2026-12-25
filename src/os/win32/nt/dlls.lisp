;;;; dlls.lisp - the DLL manager: the virtual DLLs' functions as thunks, the API-set map, overrides, forwards.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The last file of the virtual DLLs' tables: (define-win32-dispatch) makes, from every
;;;; defwin32-* form read (win32.lisp), what the shared loader (src/sys/x64/pe.lisp) asks the
;;;; HLE for:
;;;;
;;;; - every function of a virtual DLL gets an index, its thunk +THUNK-BASE+ + 16 * index: the
;;;;   functions with a body first, then the stubs. A forwarded export (:forward "NTDLL.RtlX") is
;;;;   the index of the function it names, followed at transpile time; one whose target no
;;;;   virtual DLL has is a stub of its own.
;;;; - the keys (pe.lisp: FNV-1a of the DLL's name and the function's name or ordinal) of every
;;;;   function, sorted: HLE-RESOLVE is a binary search. A data export (defwin32-extern,
;;;;   -variable, -equate) has no key yet: an import of one binds to an unknown thunk and is
;;;;   said by name (README.md, "What is missing").
;;;; - HLE-CALL: a body runs with its arguments where the Windows x64 ABI passes them
;;;;   ([MSX64ABI]: the first four in RCX, RDX, R8, R9 or XMM0-XMM3, then the stack above the
;;;;   home space), as src/sys/xsx/hle's defxhle binds them; a stub says its DLL and name at its
;;;;   first call (the names the import that bound it gave: HLE-BOUND) and returns 0 in RAX.
;;;;
;;;; The API-set map (dll/apisetschema.lisp): an import of an API set (a name that starts with
;;;; "api-" or "ext-") is an import of its first host DLL. The name is compared without its
;;;; ".dll" and without its last "-N", the version, as the loader does *(unverified: the rule as
;;;; [MSAPISET] gives it)*; DLL-HASH (pe.lisp's hook) gives the host's key, and DLL-FILE-NAME
;;;; the host's file name for the overrides.
;;;;
;;;; Overrides: a DLL in a directory of --dll-dir (a list split by ":") whose name --dll-override
;;;; selects ("all", the default, or names split by ","; "-NAME" keeps one virtual), is loaded as a module (mapped,
;;;; relocated, its own imports loaded and bound, its DllMain run): it takes the place of the
;;;; virtual DLL of its name for every import, GetProcAddress and forward (a loaded module is
;;;; found first, pe.lisp's BIND-IMPORT). Then the virtual DLLs, then the program's directory.

(in-package :os.win32)

;;; ---- transpile time: the functions, their indices and keys ---------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun w32-dll-file (name)
    "the DLL file name of a forward's or an API set's DLL part: lower case, \".dll\" added when it has no dot"
    (let ((low (string-downcase name)))
      (if (find #\. low) low (concatenate 'string low ".dll"))))

  (defun w32-apiset-strip (name)
    "an API set's name as the map compares it: lower case, no \".dll\", no last \"-N\""
    (let* ((low (string-downcase name))
           (low (if (and (> (length low) 4) (string= ".dll" low :start2 (- (length low) 4)))
                    (subseq low 0 (- (length low) 4)) low))
           (dash (position #\- low :from-end t)))
      (if dash (subseq low 0 dash) low)))

  (defun w32-apiset-table ()
    "hash table mapping each stripped API-set name to its first host DLL"
    (let ((tab (make-hash-table :test #'equal)))
      (maphash (lambda (k hosts)
                 (when hosts
                   (let ((s (w32-apiset-strip k)))
                     (unless (gethash s tab) (setf (gethash s tab) (first hosts))))))
               *win32-apisets*)
      tab))

  (defun w32-apiset-of (name &optional apiset-tab)
    "the host DLL of the API set NAME (with or without \".dll\"), NIL when it is not one"
    (let ((key (w32-apiset-strip name)))
      (if apiset-tab
          (gethash key apiset-tab)
          (let ((r nil))
            (maphash (lambda (k hosts) (when (and hosts (null r) (string= (w32-apiset-strip k) key)) (setq r (first hosts))))
                     *win32-apisets*)
            r))))

  (defun w32-forward-target (entry depth &optional apiset-tab ord-tab)
    "the function ENTRY's forward chain ends at (an entry with no :forward), NIL when a link is missing"
    (let ((fwd (getf entry :forward)))
      (cond ((null fwd) entry)
            ((> depth 16) nil)
            (t (let* ((dot (position #\. fwd :from-end t))
                      (dll (w32-dll-file (subseq fwd 0 dot)))
                      (dll (or (w32-apiset-of dll apiset-tab) dll))
                      (what (subseq fwd (1+ dot)))
                      (next (if (and (> (length what) 1) (char= (char what 0) #\#))
                                (let ((n (parse-integer what :start 1)))
                                  (if ord-tab
                                      (gethash (cons (string-downcase dll) n) ord-tab)
                                      (find-if (lambda (e) (eql (getf e :ordinal) n)) (win32-dll-exports dll))))
                                (win32-find-export dll what))))
                 (and next (eq (getf next :kind) :function) (w32-forward-target next (1+ depth) apiset-tab ord-tab)))))))

  (defun w32-names-p (sym form)
    (cond ((eq form sym) t) ((consp form) (or (w32-names-p sym (car form)) (w32-names-p sym (cdr form)))) (t nil)))

  (defun w32-arg-at (type place)
    "the form that reads an argument of TYPE at PLACE (HOOK-LAYOUT :win64) as a u64"
    (ecase (first place)
      (:gpr (hook-u64-arg type `(gpr ,(x64-reg-of-place place))))
      (:xmm `(wrap ,(if (eq type :f32) 32 64) (xmm ,(second place))))
      (:stack (let ((x `(mem-read 64 (+ (gpr 4) ,(+ 8 (* 8 (second place)))) :le)))
                (if (hook-float-p type) `(wrap ,(if (eq type :f32) 32 64) ,x) (hook-u64-arg type x))))))

  (defun w32-body-defun (sym entry)
    "the DEFUN of the function ENTRY's body: its arguments bound, its result in RAX or XMM0"
    (let* ((proto (getf entry :proto)) (args (getf proto :args)) (ret (getf proto :ret)) (body (getf entry :body))
           (bound (loop for a in args for place in (hook-layout :win64 args)
                        unless (and (eq (first place) :stack) (not (w32-names-p (first a) body)))
                          collect (list (first a) (w32-arg-at (second a) place))))
           (vars (mapcar #'first bound)))
      `(defun ,sym ()
         (let ,bound
           (declare (type u64 ,@vars) (ignorable ,@vars))
           ,(cond ((eq ret :f32) `(setf (xmm 0) (wrap 32 (progn ,@body))))
                  ((eq ret :f64) `(setf (xmm 0) (wrap 64 (progn ,@body))))
                  ((eq ret :void) `(progn ,@body nil))
                  (t `(let ((v (wrap 64 (progn ,@body))))
                        (when (= *cpu-rip-set* 0) (setf (gpr 0) v)))))
           nil))))

  (defun w32-fnv-string (s) (fnv-of +fnv-basis+ (map 'list #'char-code (string-downcase s)))))

;;; ---- the HLE's state ------------------------------------------------------------------------------

(declaim (type (simple-array u64 (#.+hle-max+)) *w32-fn-dll* *w32-fn-name*)
         (type (simple-array u32 (#.+hle-max+)) *w32-fn-ordinal*)
         (type (simple-array u64 (#.+hle-max+)) *w32-fn-calls*)
         (type u8 *w32-log*))
(defparameter *w32-fn-dll* (make-array +hle-max+ :element-type 'u64 :initial-element 0))   ; the DLL's name, 0: none yet
(defparameter *w32-fn-name* (make-array +hle-max+ :element-type 'u64 :initial-element 0))  ; the name, 0: by ordinal
(defparameter *w32-fn-ordinal* (make-array +hle-max+ :element-type 'u32 :initial-element 0))
(defparameter *w32-fn-calls* (make-array +hle-max+ :element-type 'u64 :initial-element 0))
(defparameter *w32-log* 0)       ; 1: every call of a virtual DLL's function

(defun hle-bound (index dll name ordinal)
  "the names the first import bound to INDEX gave, kept for its messages"
  (declare (type u32 index ordinal) (type u64 dll name))
  (when (= (aref *w32-fn-dll* index) 0)
    (setf (aref *w32-fn-dll* index) dll (aref *w32-fn-name* index) name (aref *w32-fn-ordinal* index) ordinal))
  nil)

(defun hle-name (index)
  (declare (type u32 index))
  (let ((dll (aref *w32-fn-dll* index)) (name (aref *w32-fn-name* index)))
    (cond ((= dll 0) (say-on 0 "#" (udec index)))
          ((= name 0) (say-on 0 (text dll (cstr-len dll 256)) "!#" (udec (aref *w32-fn-ordinal* index))))
          (t (say-on 0 (text dll (cstr-len dll 256)) "!" (text name (cstr-len name 256))))))
  nil)

(defmacro w32-say-call (what index)
  "a line: WHAT (a literal), the function INDEX's name, its four register arguments and its return address"
  `(progn
     (host-write-string ,what) (hle-name ,index)
     (say 0 " (" (hex (gpr 1) 1) ", " (hex (gpr 2) 1) ", " (hex (gpr 8) 1) ", " (hex (gpr 9) 1) ") from "
          (hex (mem-read 64 (gpr 4) :le) 1))))

;;; ---- the dispatch ---------------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *w32-order-cache-order* nil "cached *WIN32-EXPORT-ORDER* head for W32-FUNCTION-ORDER")
  (defvar *w32-order-cache-key* nil "cached table counts for W32-FUNCTION-ORDER")
  (defvar *w32-order-cache-val* nil "memoized (FUNCS TARGETS ORDERED INDEX) for W32-FUNCTION-ORDER")

  (defun w32-function-order ()
    "the virtual DLLs' functions -> (values FUNCS TARGETS ORDERED INDEX): every function export in the order
     read, the entry each one's forward chain ends at, the targets that get a thunk (the ones with a body
     first) and a table from a target to its thunk's index. The dispatch and the DLL images (vdll.lisp) share it"
    (let ((ckey (list (hash-table-count *win32-exports*) (hash-table-count *win32-apisets*))))
      (when (and (eq *win32-export-order* *w32-order-cache-order*)
                 (equal ckey *w32-order-cache-key*))
        (return-from w32-function-order (values-list *w32-order-cache-val*)))
      (let* ((entries (mapcar (lambda (k) (gethash k *win32-exports*)) (reverse *win32-export-order*)))
             (apiset-tab (w32-apiset-table))
             (ord-tab (let ((tab (make-hash-table :test #'equal)))
                        (dolist (e entries tab)
                          (let ((o (getf e :ordinal)))
                            (when o
                              (let ((k (cons (string-downcase (getf e :dll)) o)))
                                (unless (gethash k tab) (setf (gethash k tab) e))))))))
             (funcs (remove-if-not (lambda (e) (eq (getf e :kind) :function)) entries))
             (targets (mapcar (lambda (e) (or (w32-forward-target e 0 apiset-tab ord-tab) e)) funcs))
             ;; O(N) eq-deduplication keeping the last occurrence, matching (remove-duplicates targets :test #'eq)
             (own (let ((seen (make-hash-table :test #'eq)) (out nil))
                    (dolist (e (reverse targets) out)
                      (unless (gethash e seen)
                        (setf (gethash e seen) t)
                        (push e out)))))
             (bodied (remove-if-not (lambda (e) (getf e :body)) own))
             (ordered (append bodied (remove-if (lambda (e) (getf e :body)) own)))
             (index (make-hash-table :test #'eq)))
        (when (> (length ordered) +hle-max+)
          (error "~D functions of the virtual DLLs: more than the ~D thunks (params.lisp's +hle-max+)"
                 (length ordered) +hle-max+))
        (loop for e in ordered for i from 0 do (setf (gethash e index) i))
        (setq *w32-order-cache-order* *win32-export-order*
              *w32-order-cache-key* ckey
              *w32-order-cache-val* (list funcs targets ordered index))
        (values funcs targets ordered index)))))

(defmacro define-win32-dispatch ()
  (multiple-value-bind (funcs targets ordered index) (w32-function-order)
  (let* ((bodied (remove-if-not (lambda (e) (getf e :body)) ordered))
         (keys nil) (dll-keys nil) (sets nil) (hosts nil))
    (loop for e in funcs for target in targets
          do (let ((i (gethash target index)) (dll (getf e :dll)))
               (unless (getf e :noname) (push (cons (import-key-of dll (getf e :name)) i) keys))
               (when (getf e :ordinal) (push (cons (ordinal-key-of dll (getf e :ordinal)) i) keys))))
    (setq keys (sort keys (lambda (a b) (or (< (car a) (car b)) (and (= (car a) (car b)) (< (cdr a) (cdr b)))))))
    (let ((uniq nil) (prev nil))
      (dolist (k keys)
        (unless (and prev (= (car k) (car prev)) (= (cdr k) (cdr prev)))
          (push k uniq)
          (setq prev k)))
      (setq keys (nreverse uniq)))
    (loop for (a b) on keys
          when (and b (= (car a) (car b))) do (error "win32: two functions have the key ~X" (car a)))
    (let ((seen-dll (make-hash-table)))
      (dolist (d *win32-dlls*)
        (let ((dk (dll-key-of (first d))))
          (unless (gethash dk seen-dll)
            (setf (gethash dk seen-dll) t)
            (push dk dll-keys)))))
    (setq dll-keys (sort dll-keys #'<))
    ;; the API-set map: the stripped name's key -> its host's file name (an index of HOSTS)
    (let ((host-idx (make-hash-table :test #'equal))
          (host-rev nil)
          (host-n 0)
          (seen-set (make-hash-table)))
      (maphash (lambda (k hs)
                 (when hs
                   (let* ((h (string-downcase (first hs)))
                          (hi (or (gethash h host-idx)
                                  (prog1 host-n
                                    (setf (gethash h host-idx) host-n)
                                    (push h host-rev)
                                    (incf host-n))))
                          (sk (w32-fnv-string (w32-apiset-strip k))))
                     (unless (gethash sk seen-set)
                       (setf (gethash sk seen-set) t)
                       (push (cons sk hi) sets)))))
               *win32-apisets*)
      (setq hosts (nreverse host-rev)))
    (setq sets (sort sets #'< :key #'car))
    (let* ((syms (loop for e in bodied
                       collect (intern (format nil "W32/~A!~A" (string-upcase (getf e :dll)) (string-upcase (getf e :name)))
                                       :os.win32)))
           (blob (loop for h in hosts append (append (map 'list #'char-code h) (list 0))))
           (offs (let ((o 0)) (loop for h in hosts collect (prog1 o (incf o (1+ (length h))))))))
      `(progn
         ,@(loop for e in bodied for s in syms collect (w32-body-defun s e))
         (defconstant w32-function-count ,(length ordered))
         (defconstant w32-body-count ,(length bodied))
         (defconstant w32-key-count ,(length keys))
         (declaim (type (simple-array u64 (,(length keys))) *w32-key-sorted*)
                  (type (simple-array u32 (,(length keys))) *w32-key-index*)
                  (type (simple-array u64 (,(length dll-keys))) *w32-dll-keys*)
                  (type (simple-array u64 (,(max 1 (length sets)))) *w32-set-keys*)
                  (type (simple-array u32 (,(max 1 (length sets)))) *w32-set-host*)
                  (type (simple-array u8 (,(max 1 (length blob)))) *w32-host-names*)
                  (type (simple-array u32 (,(max 1 (length offs)))) *w32-host-offset*))
         (defparameter *w32-key-sorted* (make-array ,(length keys) :element-type 'u64 :initial-contents ',(mapcar #'car keys)))
         (defparameter *w32-key-index* (make-array ,(length keys) :element-type 'u32 :initial-contents ',(mapcar #'cdr keys)))
         (defparameter *w32-dll-keys* (make-array ,(length dll-keys) :element-type 'u64 :initial-contents ',dll-keys))
         (defparameter *w32-set-keys* (make-array ,(max 1 (length sets)) :element-type 'u64
                                                  :initial-contents ',(or (mapcar #'car sets) '(0))))
         (defparameter *w32-set-host* (make-array ,(max 1 (length sets)) :element-type 'u32
                                                  :initial-contents ',(or (mapcar #'cdr sets) '(0))))
         (defparameter *w32-host-names* (make-array ,(max 1 (length blob)) :element-type 'u8 :initial-contents ',(or blob '(0))))
         (defparameter *w32-host-offset* (make-array ,(max 1 (length offs)) :element-type 'u32 :initial-contents ',(or offs '(0))))
         (defconstant w32-set-count ,(length sets))
         (defun hle-resolve (key)
           (declare (type u64 key))
           (let ((lo 0) (hi w32-key-count) (r -1))
             (declare (type u32 lo hi) (type (signed-byte 32) r))
             (loop while (< lo hi)
                   do (let* ((mid (floor (+ lo hi) 2)) (x (aref *w32-key-sorted* mid)))
                        (cond ((= x key) (setq r (aref *w32-key-index* mid) lo hi))
                              ((< x key) (setq lo (+ mid 1)))
                              (t (setq hi mid)))))
             r))
         (defun hle-dll-p (dllh)
           (declare (type u64 dllh))
           (let ((lo 0) (hi ,(length dll-keys)) (r 0))
             (declare (type u32 lo hi) (type u8 r))
             (loop while (< lo hi)
                   do (let* ((mid (floor (+ lo hi) 2)) (x (aref *w32-dll-keys* mid)))
                        (cond ((= x dllh) (setq r 1 lo hi))
                              ((< x dllh) (setq lo (+ mid 1)))
                              (t (setq hi mid)))))
             (= r 1)))
         (defun apiset-host (key)
           "the index of the API set's host whose stripped name has the key KEY, -1 when none"
           (declare (type u64 key))
           (let ((lo 0) (hi w32-set-count) (r -1))
             (declare (type u32 lo hi) (type (signed-byte 32) r))
             (loop while (< lo hi)
                   do (let* ((mid (floor (+ lo hi) 2)) (x (aref *w32-set-keys* mid)))
                        (cond ((= x key) (setq r (aref *w32-set-host* mid) lo hi))
                              ((< x key) (setq lo (+ mid 1)))
                              (t (setq hi mid)))))
             r))
         (defun hle-boot ()
           (dotimes (i +hle-max+)
             (setf (aref *w32-fn-dll* i) 0 (aref *w32-fn-name* i) 0 (aref *w32-fn-ordinal* i) 0 (aref *w32-fn-calls* i) 0))
           (w32-state-reset)
           nil)
         (defun hle-call (index)
           (declare (type u32 index))
           (setf (aref *w32-fn-calls* index) (wrap 64 (+ (aref *w32-fn-calls* index) 1)))
           (when (or (= *w32-log* 1) (>= *fmt-verbose* 3)) (w32-say-call "win32: " index))
           (if (>= index w32-body-count)
               (progn
                 (setq *hle-todo-calls* (+ *hle-todo-calls* 1))
                 (when (and (= (aref *w32-fn-calls* index) 1) (>= *fmt-verbose* 1)) (w32-say-call "win32: stub " index))
                 (setf (gpr 0) 0))
               (case index
                 ,@(loop for s in syms for i from 0 collect `(,i (,s)))
                 (otherwise nil)))
           nil))))))

;;; ---- the API-set map and the DLL names ---------------------------------------------------------------

(defun apiset-p (ea len)
  "the LEN bytes at EA name an API set: they begin with \"api-\" or \"ext-\""
  (declare (type u64 ea) (type u32 len))
  (or (lower-prefix-p ea len "api-") (lower-prefix-p ea len "ext-")))

(defun apiset-stripped-len (ea len)
  "the length of the API set's name at EA as the map compares it: no \".dll\", no last \"-N\""
  (declare (type u64 ea) (type u32 len))
  (let ((n len) (dash 0))
    (declare (type u32 n dash))
    (when (and (>= n 4) (= (mem-read 8 (+ ea n -4)) 46) (= (lower-byte (+ ea n -3)) 100)
               (= (lower-byte (+ ea n -2)) 108) (= (lower-byte (+ ea n -1)) 108))
      (setq n (- n 4)))
    (dotimes (i n) (when (= (mem-read 8 (+ ea i)) 45) (setq dash i)))
    (if (> dash 0) dash n)))

(defun apiset-host-of (ea len)
  "the index of the host of the API set named by the LEN bytes at EA, -1 when it is none the map has"
  (declare (type u64 ea) (type u32 len))
  (if (apiset-p ea len)
      (let ((h +fnv-basis+))
        (declare (type u64 h))
        (dotimes (i (apiset-stripped-len ea len)) (setq h (fnv-step h (lower-byte (+ ea i)))))
        (apiset-host h))
      -1))

(defun host-name-hash (k)
  (declare (type u32 k))
  (let ((h +fnv-basis+) (o (aref *w32-host-offset* k)))
    (declare (type u64 h) (type u32 o))
    (loop while (/= (aref *w32-host-names* o) 0)
          do (setq h (fnv-step h (aref *w32-host-names* o)) o (+ o 1)))
    h))

(defun dll-hash (ea len)
  "the key of the DLL name of LEN bytes at EA: its API set's host's, or its own name's in lower case"
  (declare (type u64 ea) (type u32 len))
  (let ((k (apiset-host-of ea len)))
    (if (>= k 0)
        (host-name-hash (wrap 32 k))
        (let ((h +fnv-basis+))
          (declare (type u64 h))
          (dotimes (i len) (setq h (fnv-step h (lower-byte (+ ea i)))))
          h))))

(defun dll-file-name (ea len dst)
  "the file name of the DLL named by the LEN bytes at EA (its API set's host, or itself; lower case) written
   at DST, NUL-ended -> its length"
  (declare (type u64 ea) (type u32 len dst))
  (let ((k (apiset-host-of ea len)) (n 0))
    (declare (type u32 n))
    (if (>= k 0)
        (let ((o (aref *w32-host-offset* k)))
          (declare (type u32 o))
          (loop while (/= (aref *w32-host-names* (+ o n)) 0)
                do (mem-write 8 (+ dst n) (aref *w32-host-names* (+ o n))) (setq n (+ n 1))))
        (progn (dotimes (i len) (mem-write 8 (+ dst i) (lower-byte (+ ea i))))
               (setq n len)))
    (mem-write 8 (+ dst n) 0)
    n))
