;;;; iface.lisp - the forms of the interface table (DEFIPC-INTERFACE) and of a service's bodies (DEFSERVICE).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; tools/swipcgen writes gen/ifaces.lisp from ScarletNX's .swipc files
;;;; ([SCARLETNX]; the language is SwIPC's, docs/platforms/nx/ipc.md there),
;;;; one form for each interface, read here at transpile time:
;;;;
;;;;   (defipc-interface "nn::sm::detail::IUserInterface"
;;;;     :services (("sm:" NAME-WORD) ...) :fallback "stub_ok"
;;;;     :commands ((ID lisp-name "Name" :stub 0|1 :unsorted 0|1 :pid :na :nb :nx
;;;;                 :ncopy :in-objs :in-size :tipc-in-size :out-size
;;;;                 :args ((lisp-name "name" :in|:out KIND . PLIST) ...)) ...))
;;;;
;;;; An interface's number is its place in the table, from 1 (0 is the
;;;; stand-in for a service the kit does not have). The generator lays each
;;;; command out as the SDK's service framework does: the counts the request
;;;; must send, the raw sizes, and each argument's place.
;;;;
;;;;   (defservice prefix "Interface" (lisp-name body...) ...)
;;;;
;;;;   (defipc-alias "time:u" "Interface")   another service name of an interface
;;;;   (defipc-fallback "name" function)     a service's answer to the commands
;;;;                                         that an interface with @fallback(name)
;;;;                                         does not declare
;;;;
;;;; DEFSERVICE defines for each command named the function PREFIX-LISP-NAME of one
;;;; argument, SELF (the object), that unpacks the request, runs the body and
;;;; packs the reply. The body's value is the command's result (0, or a
;;;; Result). It sees, as variables of their names (in PREFIX's package):
;;;;
;;;;   * a scalar input (an integer, a b8, a float as its bits): its value;
;;;;     a signed one sign-extended;
;;;;   * pid: the client's process id (0 when it sent none); aruid: its value;
;;;;   * bytes, a struct or an array in: the guest address of its bytes in
;;;;     the request (they are all there: the counts are checked before);
;;;;   * a buffer: NAME, its address (0 when the client sent none), and
;;;;     NAME-SIZE, its size, a FixedSize one's at most the type's;
;;;;   * an object in: its index + 1 (0: none), a handle in: its value;
;;;;   * a scalar output: a variable at 0 that the body sets; bytes out: the
;;;;     offset of their place in the reply's data (*RP-OUT*, OUT-PUT); a
;;;;     handle out: a handle that the body sets; an object out: an object's
;;;;     index + 1, with a reference ((obj-new (iface-of "Interface") 0) makes
;;;;     one, its number a constant).
;;;;
;;;; Objects and handles out go into the reply whatever the result, and the
;;;; reply drops a failed request's (respond); the raw outputs only with
;;;; success. A command with no DEFSERVICE body is answered by
;;;; dispatch.lisp: a @stub with success and zeros, another with the same,
;;;; counted and said once (*IPC-TODO*).

(in-package :sys.horizon.ipc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *ipc-ifaces* nil "((\"Interface\" plist) ...), in the table's order")
  (defvar *ipc-bodies* nil "((\"Interface\" command-id . function) ...): the commands with a body")
  (defvar *ipc-aliases* nil "((\"name\" \"Interface\") ...): more services an interface serves")
  (defvar *ipc-fallbacks* nil "((\"fallback\" . function) ...): the fallbacks the services define")

  (defun iface-entry (name)
    (or (find name *ipc-ifaces* :key #'first :test #'string=)
        (error "DEFSERVICE: no interface ~A in the table" name)))

  (defun iface-number (name)
    "the interface's number, from 1"
    (+ 1 (position name *ipc-ifaces* :key #'first :test #'string=)))

  (defun iface-command (name cmd)
    "the command CMD (a symbol) of interface NAME"
    (or (find (symbol-name cmd) (getf (second (iface-entry name)) :commands)
              :key (lambda (c) (symbol-name (second c))) :test #'string=)
        (error "DEFSERVICE: no command ~A in ~A" cmd name)))

  (defun ipc-body (name id)
    (cdr (cdr (find-if (lambda (b) (and (string= (first b) name) (= (second b) id))) *ipc-bodies*))))

  (defun arg-name (arg) (first arg))
  (defun arg-out-p (arg) (eq (third arg) :out))
  (defun arg-kind (arg) (fourth arg))
  (defun arg-get (arg key) (getf (nthcdr 4 arg) key))

  (defun arg-var (arg pkg) (intern (symbol-name (arg-name arg)) pkg))
  (defun arg-size-var (arg pkg) (intern (format nil "~A-SIZE" (symbol-name (arg-name arg))) pkg))

  (defun raw-form (arg)
    "the read of a raw input from the request: its offset, TIPC's when that differs"
    (let ((off (arg-get arg :offset)) (toff (or (arg-get arg :tipc-offset) (arg-get arg :offset)))
          (n (arg-get arg :size)))
      (if (= off toff)
          `(raw-read ,off ,n)
          `(if (= *rq-tipc* 1) (raw-read ,toff ,n) (raw-read ,off ,n)))))

  (defun raw-address-form (arg)
    (let ((off (arg-get arg :offset)) (toff (or (arg-get arg :tipc-offset) (arg-get arg :offset))))
      (if (= off toff)
          `(+ *rq-raw* ,off)
          `(+ *rq-raw* (if (= *rq-tipc* 1) ,toff ,off)))))

  (defun list-const (key)
    (ecase key (:a 'buf-a) (:b 'buf-b) (:x 'buf-x) (:c 'buf-c)))

  (defun buffer-forms (arg)
    "(values address-form size-form) of a buffer input"
    (let* ((list (arg-get arg :list)) (i (arg-get arg :index)) (j (arg-get arg :index2))
           (fixed (arg-get arg :fixed-size)))
      (multiple-value-bind (addr size)
          (if (member list '(:auto-in :auto-out))
              (let ((map (if (eq list :auto-in) 'buf-a 'buf-b)) (ptr (if (eq list :auto-in) 'buf-x 'buf-c)))
                (values `(if (/= (rq-buf ,map ,i) 0) (rq-buf ,map ,i) (rq-buf ,ptr ,j))
                        `(if (/= (rq-buf ,map ,i) 0) (rq-buf-size ,map ,i) (rq-buf-size ,ptr ,j))))
              (values `(rq-buf ,(list-const list) ,i) `(rq-buf-size ,(list-const list) ,i)))
        (values addr (if (and fixed (/= fixed 0)) `(min ,fixed ,size) size)))))

  (defun scalar-type (arg)
    (let ((bits (* 8 (arg-get arg :size))))
      (if (and (eq (arg-kind arg) :int) (= (arg-get arg :signed) 1))
          `(signed-byte ,bits)
          `(unsigned-byte ,bits))))

  (defun in-bindings (arg pkg)
    "((var form type) ...) of an input"
    (let ((v (arg-var arg pkg)))
      (ecase (arg-kind arg)
        ((:int :bool :float)
         (let ((bits (* 8 (arg-get arg :size))))
           (list (list v (cond ((and (eq (arg-kind arg) :int) (= (arg-get arg :signed) 1))
                                `(sext ,bits (wrap ,bits ,(raw-form arg))))
                               ((= bits 64) (raw-form arg))
                               (t `(wrap ,bits ,(raw-form arg))))
                       (scalar-type arg)))))
        (:pid (list (list v '(if (= *rq-has-pid* 1) *rq-pid* 0) '(unsigned-byte 64))))
        (:aruid (list (list v (raw-form arg) '(unsigned-byte 64))))
        (:bytes (list (list v (raw-address-form arg) '(unsigned-byte 64))))
        (:buffer (multiple-value-bind (a s) (buffer-forms arg)
                   (list (list v a '(unsigned-byte 64)) (list (arg-size-var arg pkg) s '(unsigned-byte 64)))))
        (:object (list (list v `(ipc-in-obj ,(arg-get arg :index)) '(unsigned-byte 32))))
        (:handle (list (list v `(rq-copy-h ,(arg-get arg :index)) '(unsigned-byte 32)))))))

  (defun out-binding (arg pkg)
    "(var form type) of an output"
    (let ((v (arg-var arg pkg)))
      (ecase (arg-kind arg)
        ((:int :bool :float) (list v 0 (scalar-type arg)))
        (:bytes (list v (arg-get arg :offset) '(unsigned-byte 32)))
        ((:object :handle) (list v 0 '(unsigned-byte 32))))))

  (defun service-command-form (prefix entry body)
    "(values function form) of command ENTRY's body BODY"
    (let* ((pkg (symbol-package prefix))
           (cmd (second entry))
           (plist (nthcdr 3 entry))
           (args (getf plist :args))
           (fn (intern (format nil "~A-~A" (symbol-name prefix) (symbol-name cmd)) pkg))
           (self (intern "SELF" pkg))
           (ins (mapcan (lambda (a) (unless (arg-out-p a) (copy-list (in-bindings a pkg)))) args))
           (outs (mapcar (lambda (a) (out-binding a pkg)) (remove-if-not #'arg-out-p args)))
           (vars (append ins outs))
           (r (gensym "R")))
      (values
       fn
       `(defun ,fn (,self)
          (declare (type (unsigned-byte 32) ,self) (ignorable ,self))
          (let (,@(mapcar (lambda (b) (list (first b) (second b))) vars))
            (declare ,@(mapcar (lambda (b) `(type ,(third b) ,(first b))) vars)
                     (ignorable ,@(mapcar #'first vars)))
            (let ((,r (progn ,@body)))
              (declare (type (unsigned-byte 32) ,r))
              ;; objects in: the body took a reference of its own if it keeps one
              ,@(mapcan (lambda (a)
                          (when (and (not (arg-out-p a)) (eq (arg-kind a) :object))
                            (let ((v (arg-var a pkg))) `((when (> ,v 0) (obj-unref (- ,v 1)))))))
                        args)
              ;; objects and handles out, whatever the result
              ,@(mapcan (lambda (a)
                          (when (arg-out-p a)
                            (let ((v (arg-var a pkg)))
                              (case (arg-kind a)
                                (:object `((out-obj ,v)))
                                (:handle `((,(if (= (arg-get a :move) 1) 'out-move-h 'out-copy-h) ,v)))))))
                        args)
              ;; the raw outputs, with success
              (when (= ,r 0)
                ,@(mapcan (lambda (a)
                            (when (and (arg-out-p a) (member (arg-kind a) '(:int :bool :float)))
                              (let ((n (arg-get a :size)))
                                `((out-put ,(arg-get a :offset) ,n (ldb (byte ,(* 8 n) 0) ,(arg-var a pkg)))))))
                          args)
                (setq *rp-size* ,(getf plist :out-size)))
              ,r)))))))

(defmacro iface-of (name)
  "the number of the interface NAME (a string), a constant: what OBJ-NEW takes
   for an object of it"
  (iface-entry name)
  (iface-number name))

(defmacro defipc-interface (name &rest plist)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (unless (find ,name *ipc-ifaces* :key #'first :test #'string=)
       (setq *ipc-ifaces* (append *ipc-ifaces* (list (list ,name ',plist)))))
     nil))

(defmacro defipc-alias (service name)
  "the service SERVICE (a string, 8 characters at most) is served by the
   interface NAME too, as ScarletNX's services.c registers a name that its
   .swipc file does not give"
  (iface-entry name)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (unless (find ,service *ipc-aliases* :key #'first :test #'string=)
       (setq *ipc-aliases* (append *ipc-aliases* (list (list ,service ,name)))))
     nil))

(defmacro defipc-fallback (fallback fn)
  "the function FN of one argument, the object, answers a command that an
   interface with the @fallback FALLBACK (a string) does not declare"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *ipc-fallbacks* (cons (cons ,fallback ',fn) (remove ,fallback *ipc-fallbacks* :key #'car :test #'string=)))
     nil))

(defmacro defservice (prefix name &body commands)
  (let ((defs nil))
    (dolist (c commands)
      (let ((entry (iface-command name (first c))))
        (multiple-value-bind (fn form) (service-command-form prefix entry (rest c))
          (setq *ipc-bodies* (cons (list* name (first entry) fn)
                                   (remove-if (lambda (b) (and (string= (first b) name) (= (second b) (first entry))))
                                              *ipc-bodies*)))
          (push form defs))))
    `(progn ,@(nreverse defs) nil)))
