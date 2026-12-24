;;;; hzgen.lisp - the C by which a kit on Horizon makes SVCs and sends IPC requests, from Horizon's declarations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The build of a kit for Horizon (cmake/horizonplat.cmake) runs it by tools/isagen/buildgen.cmake; the header goes
;;;; to standard output (<build>/gen/hzsys.h). The settings:
;;;;   callers   the resolute's C files; what they ask for, at the start of a line:
;;;;               HZ_SVC(SetHeapSize);
;;;;                 -> hz_svc_SetHeapSize(&address, size), from src/os/horizon/gen/svc.lisp
;;;;               HZ_IPC(sm_get_service, "nn::sm::detail::IUserInterface", "GetServiceHandle");
;;;;                 -> hz_sm_get_service(session, name, &handle), from the command's DEFIPC-COMMAND
;;;;               HZ_CONST(rc-fs-path-not-found);
;;;;                 -> #define HZ_RC_FS_PATH_NOT_FOUND, from the DEFCONSTANT of that name
;;;;               HZ_LAYOUT(nv-gbuf);
;;;;                 -> #define HZ_NV_GBUF_BYTES and HZ_NV_GBUF_<FIELD>_AT, from the DEFLAYOUT of that name
;;;;               HZ_PADMAP(nx-pad);
;;;;                 -> #define HZ_NX_PAD_MAP, from that DEFHID-PAD and *HID-CONTROLS*
;;;;               HZ_STRING(bq-interface);
;;;;                 -> #define HZ_BQ_INTERFACE "...", from the DEFCLIENT-STRING of that name
;;;;   decls     the files that have the commands and the constants (src/os/horizon/service/*.lisp, fs/*.lisp,
;;;;             kernel/boot.lisp): only a command's head is read, its interface, number, name and prototype, never its
;;;;             body, which is the kernel's, and a constant's one line
;;;;
;;;; A call that is not declared, or whose arguments this file cannot pass, stops the build and says why. No number,
;;;; register or place in a message is written by hand in the resolute.

(defpackage :os.horizon.gen
  (:use :cl)
  (:import-from :isagen #:need-setting #:split #:file-string)
  (:import-from :ostrap #:asked #:emit-trap))

(in-package :os.horizon.gen)

;;; ---- the SVCs ----------------------------------------------------------------------------------

(defun c-type (type)
  "the C type of an SVC's value of TYPE (defsvc-types), in a 64-bit program"
  (let ((s (assoc type os.horizon::*svc-types* :test #'string=)))
    (unless s (error "hzgen: no SVC type ~A" type))
    (cond ((string= type "void") "void")
          ((string= type "int32_t") "int32_t")
          ((string= type "int64_t") "int64_t")
          ((= (third s) 8) "uint64_t")
          ((<= (third s) 4) "uint32_t")
          (t (error "hzgen: a value of type ~A, ~D bytes, is not described yet" type (third s))))))

(defun c-name (symbol)
  (substitute #\_ #\- (string-downcase (symbol-name symbol))))

(defun reg (n) (format nil "x~D" n))

(defun lost-registers ()
  "what an SVC does not give back: x0 to x17, and v0 to v7 and v16 to v31, which the kernel clears when it switched the
   thread meanwhile [AMS]. A request to a service does switch it"
  (let ((lost nil))
    (dotimes (i 18) (push (reg i) lost))
    (dotimes (i 32) (unless (<= 8 i 15) (push (format nil "v~D" i) lost)))
    (reverse lost)))

(defun emit-svc (name)
  (let ((d (os.horizon::svc-decl-by-name name)))
    (unless d (error "hzgen: src/os/horizon declares no SVC ~A" name))
    (let* ((plist (fourth d)) (ret (c-type (getf plist :ret))) (params nil) (ins nil) (outs nil))
      (dolist (a (getf plist :args))
        (destructuring-bind (aname type dir regs64 regs32) a
          (declare (ignore regs32))
          (unless (= (length regs64) 1) (error "hzgen: ~A of ~A takes ~D registers" aname name (length regs64)))
          (let ((v (c-name aname)) (ct (c-type type)) (r (reg (first regs64))))
            (if (eq dir :out)
                (progn (setq params (append params (list (format nil "~A *~A" ct v))))
                       (setq outs (append outs (list (cons r (format nil "*~A" v))))))
                (progn (setq params (append params (list (format nil "~A ~A" ct v))))
                       (setq ins (append ins (list (cons r v)))))))))
      (when (getf plist :ret64)
        (setq outs (append outs (list (cons (reg (first (getf plist :ret64))) "return")))))
      (format t "~%#define HZ_SVCNO_~A ~D~%" name (first d))
      (emit-trap :name (format nil "hz_svc_~A" name) :ret ret :params params :ins ins :outs outs
                 :insn (format nil "svc #~D" (first d))
                 :clobbers (lost-registers)))))

;;; ---- the declarations of the commands -----------------------------------------------------------

(defun space-p (c) (member c '(#\Space #\Newline #\Tab #\Return)))

(defun skip (s i)
  "the first place at or after I that is not blank or a comment"
  (let ((n (length s)))
    (loop
      (cond ((>= i n) (return n))
            ((space-p (char s i)) (incf i))
            ((char= (char s i) #\;)
             (loop while (and (< i n) (char/= (char s i) #\Newline)) do (incf i)))
            (t (return i))))))

(defun element-end (s i)
  "the place after the element that begins at I: a list, a string or a token"
  (let ((n (length s)) (depth 0))
    (loop
      (unless (< i n) (error "hzgen: a declaration does not end"))
      (let ((c (char s i)))
        (cond ((char= c #\")
               (incf i)
               (loop while (char/= (char s i) #\") do (incf i (if (char= (char s i) #\\) 2 1)))
               (incf i)
               (when (= depth 0) (return i)))
              ((char= c #\() (incf depth) (incf i))
              ((char= c #\)) (decf depth) (incf i) (when (<= depth 0) (return i)))
              ((char= c #\;) (setq i (skip s i)))
              ((and (char= c #\#) (< (1+ i) n) (char= (char s (1+ i)) #\\)) (incf i 3))
              ((= depth 0)
               (loop while (and (< i n) (not (space-p (char s i))) (not (member (char s i) '(#\( #\) #\;))))
                     do (incf i))
               (return i))
              (t (incf i)))))))

(defun element (s i)
  "(values the element at or after I read, the place after it)"
  (let* ((a (skip s i)) (b (element-end s a)))
    (values (let ((*package* (find-package :os.horizon.ipc))) (read-from-string (subseq s a b))) b)))

(defun command-head (s i)
  "the head of the DEFIPC-COMMAND whose interface begins at I: (interface id name . plist)"
  (multiple-value-bind (iface i) (element s i)
    (multiple-value-bind (id i) (element s i)
      (multiple-value-bind (name i) (element s i)
        (let ((plist nil))
          (loop
            (let ((a (skip s i)))
              (unless (char= (char s a) #\:) (return))
              (multiple-value-bind (key j) (element s a)
                (multiple-value-bind (value k) (element s j)
                  (setq plist (append plist (list key value)) i k)))))
          (list* iface id name plist))))))

(defvar *heads* nil "((interface id name . plist) ...) of the declaring files")

(defun read-heads (path)
  (let* ((s (file-string path)) (open "(defipc-command ") (i 0))
    (loop
      (let ((at (search open s :start2 i)))
        (unless at (return))
        ;; at the start of a line: a form, not a word of a comment
        (when (or (= at 0) (char= (char s (1- at)) #\Newline))
          (push (command-head s (+ at (length open))) *heads*))
        (setq i (+ at (length open)))))))

;;; ---- the constants -----------------------------------------------------------------------------

(defun declared-value (name)
  "the DEFHIDLAY of NAME, at the start of a line of a declaring file -> its value, NIL none"
  (let ((open (format nil "(defhidlay ~A " (string-downcase name))))
    (dolist (path (split (need-setting "decls") ",") nil)
      (let* ((s (file-string path)) (at (search open s)))
        (when (and at (or (= at 0) (char= (char s (1- at)) #\Newline)))
          (multiple-value-bind (cname i) (element s (+ at (length open)))
            (declare (ignore cname))
            (return (element s i))))))))

(defun emit-const (name)
  "the DEFCONSTANT of NAME, at the start of a line of a declaring file, as a C macro"
  (let ((open (format nil "(defconstant ~A " (string-downcase name))))
    (let ((v (declared-value name)))
      (when v
        (format t "#define HZ_~A ~Du~%" (c-macro name) v)
        (return-from emit-const)))
    (dolist (path (split (need-setting "decls") ",") (error "hzgen: no DEFCONSTANT of ~A" name))
      (let* ((s (file-string path)) (at (search open s)))
        (loop while (and at (> at 0) (char/= (char s (1- at)) #\Newline))
              do (setq at (search open s :start2 (1+ at))))
        (when at
          (let ((v (element s (+ at (length open)))))
            (unless (integerp v) (error "hzgen: ~A is not a number" name))
            (format t "#define HZ_~A ~Du~%"
                    (substitute #\_ #\+ (substitute #\_ #\- (string-upcase (string-trim "+" name)))) v)
            (return)))))))

;;; ---- the layouts and the strings ----------------------------------------------------------------

(defun c-macro (name)
  (substitute #\_ #\+ (substitute #\_ #\- (string-upcase (string-trim "+" name)))))

(defun declared-form (open)
  "the elements after OPEN, which begins a line of a declaring file, up to the form's end"
  (dolist (path (split (need-setting "decls") ",") (error "hzgen: nothing declares ~A" open))
    (let* ((s (file-string path)) (at (search open s)))
      (loop while (and at (> at 0) (char/= (char s (1- at)) #\Newline))
            do (setq at (search open s :start2 (1+ at))))
      (when at
        (let ((i (+ at (length open))) (out nil))
          (loop
            (let ((a (skip s i)))
              (when (char= (char s a) #\)) (return-from declared-form (reverse out)))
              (multiple-value-bind (value j) (element s a)
                (push value out)
                (setq i j)))))))))

(defun emit-layout (name)
  (destructuring-bind (bytes &rest fields) (declared-form (format nil "(deflayout ~A " name))
    (let ((n (c-macro name)))
      (format t "#define HZ_~A_BYTES ~Du~%" n bytes)
      (dolist (f fields)
        (format t "#define HZ_~A_~A_AT ~Du~%" n (c-macro (symbol-name (first f))) (second f))))))

(defun emit-string (name)
  (destructuring-bind (string) (declared-form (format nil "(defclient-string ~A " name))
    (when (find-if (lambda (c) (or (char= c #\") (char= c #\\))) string)
      (error "hzgen: the string ~A holds a quote or a backslash" name))
    (format t "#define HZ_~A \"~A\"~%" (c-macro name) string)))

;;; ---- a pad's buttons ----------------------------------------------------------------------------

(defun abstract-controls ()
  "*HID-CONTROLS* (src/lib/hid.lisp): (name kind reads usage place [role]) each"
  (let ((open "(defparameter *hid-controls*"))
    (dolist (path (split (need-setting "decls") ",") (error "hzgen: no *HID-CONTROLS*"))
      (let* ((s (file-string path)) (at (search open s)))
        (when at
          (return (element s (1+ (position #\' s :start at)))))))))

(defun emit-padmap (name)
  "the buttons of the DEFHID-PAD NAME as HZ_<NAME>_MAP { its bit, the abstract bit }: a control is the abstract button
of its place (and of its role where a stick shares a place), as HID-SOLVE assigns a pad of the same places"
  (let ((abstract (abstract-controls)) (out nil))
    (dolist (c (declared-form (format nil "(defhid-pad ~A" name)))
      (destructuring-bind (cname kind &rest plist) c
        (when (string= (symbol-name kind) "BUTTON")
          (let* ((place (getf plist :place)) (role (getf plist :role))
                 (a (find-if (lambda (e)
                               (and (member (symbol-name (second e)) '("BUTTON" "TRIGGER") :test #'string=)
                                    (equal (fifth e) place)
                                    (or (not (eq role :press)) (eq (sixth e) :press))))
                             abstract)))
            (unless a (error "hzgen: ~A: no abstract button at ~A's place" name cname))
            (push (format nil "{ ~Du, ~Du }" (getf plist :bit)
                          (if (integerp (third a)) (third a) (car (third a))))
                  out)))))
    (format t "#define HZ_~A_MAP { ~{~A~^, ~} }~%" (c-macro name) (reverse out))))

;;; ---- the commands ------------------------------------------------------------------------------

(defun wire (name)
  (let ((f (os.horizon.ipc::wire-field name)))
    (list (second f) (third f))))

(defun emit-wire-fields ()
  "the fields of a message as C constants, for hzipc.h"
  (dolist (f os.horizon.ipc::*wire-fields*)
    (let ((n (string-upcase (c-name (first f)))))
      (format t "#define HZ_WIRE_~A_AT ~D~%#define HZ_WIRE_~A_BITS ~D~%" n (second f) n (third f))))
  (format t "#define HZ_MESSAGE_BYTES ~Du~%" os.horizon.ipc::+msg-size+)
  (format t "#define HZ_SFCI 0x~Xu~%#define HZ_SFCO 0x~Xu~%#define HZ_TYPE_CLOSE ~Du~%#define HZ_TYPE_REQUEST ~Du~%"
          os.horizon.ipc::+sfci+ os.horizon.ipc::+sfco+ os.horizon.ipc::+type-close+ os.horizon.ipc::+type-request+))

(defun at (name value) (ash value (first (wire name))))

(defun ceil (a b) (floor (+ a b -1) b))

(defun scalar-c (size signed)
  (format nil "~:[u~;~]int~D_t" (= signed 1) (* 8 size)))

(defun emit-command (alias iface command)
  (let ((head (find-if (lambda (h) (and (string= (first h) iface) (string= (third h) command))) *heads*)))
    (unless head (error "hzgen: no DEFIPC-COMMAND of ~A is ~A" iface command))
    (destructuring-bind (ignored id name . plist) head
      (declare (ignore ignored))
      (let* ((*package* (find-package :os.horizon.ipc))
             (entry (os.horizon.ipc::ipc-command-entry iface id name plist))
             (p (nthcdr 3 entry))
             (args (getf p :args))
             (in-size (getf p :in-size))
             (pid (getf p :pid))
             (ncopy (getf p :ncopy))
             (nx (getf p :nx)) (na (getf p :na)) (nb (getf p :nb))
             ;; the receive list: an auto-select buffer out has an empty entry there, and a size in the data
             (nc (count-if (lambda (a) (eq (getf (nthcdr 4 a) :list) :auto-out)) args))
             (params (list "uint32_t to"))
             (body nil) (after nil) (nobj 0) (nmove 0) (ncopyout 0)
             (special (if (or (> pid 0) (> ncopy 0)) 1 0))
             ;; the message: header, special header, descriptors, then the data from a multiple of 16
             (desc (+ 8 (if (= special 1) (+ 4 (* 8 pid) (* 4 ncopy)) 0)))
             (data (+ desc (* 8 nx) (* 12 (+ na nb))))
             (raw (* 16 (ceil data 16)))
             (sizes (+ 16 16 in-size (mod in-size 2)))
             (ndata (ceil (+ sizes (* 2 nc)) 4)))
        (when (or (> (getf p :in-objs) 0) (> (getf p :nosig 0) 0))
          (error "hzgen: ~A ~A: an object in or unknown arguments are not described yet" iface command))
        (when (> (+ data (* 4 ndata) (* 8 nc)) os.horizon.ipc::+msg-size+)
          (error "hzgen: ~A ~A: ~D bytes, and a message holds ~D" iface command (+ data (* 4 ndata) (* 8 nc))
                 os.horizon.ipc::+msg-size+))
        (flet ((param (fmt &rest a) (setq params (append params (list (apply #'format nil fmt a)))))
               (line (fmt &rest a) (push (apply #'format nil fmt a) body))
               (then (fmt &rest a) (push (apply #'format nil fmt a) after)))
          (line "uint32_t *m = hz_message();")
          (line "m[0] = 0x~Xu;" (+ (at :type os.horizon.ipc::+type-request+) (at :nx nx) (at :na na) (at :nb nb)))
          (line "m[1] = 0x~Xu;" (+ (at :ndata ndata) (at :special special) (at :cmode (if (> nc 0) (+ 2 nc) 0))))
          (when (= special 1)
            (line "m[2] = 0x~Xu;" (+ (at :pid pid) (at :ncopy ncopy))))
          (dolist (a args)
            (destructuring-bind (sym cname dir kind &rest k) a
              (declare (ignore sym))
              (let ((off (getf k :offset)) (size (getf k :size)))
                (cond
                  ((eq dir :in)
                   (ecase kind
                     ((:int :bool)
                      (param "~A ~A" (scalar-c size (getf k :signed)) cname)
                      (line "memcpy((uint8_t *)m + ~D, &~A, ~D);" (+ raw 16 off) cname size))
                     (:bytes
                      (param "const void *~A" cname)
                      (line "memcpy((uint8_t *)m + ~D, ~A, ~D);" (+ raw 16 off) cname size))
                     ;; the kernel writes the process's id into the special header
                     ((:pid :aruid))
                     (:handle
                      (param "uint32_t ~A" cname)
                      (line "m[~D] = ~A;" (+ 3 (* 2 pid) (getf k :index)) cname))
                     (:buffer
                      (let ((list (getf k :list)) (i (getf k :index)) (fixed (getf k :fixed-size))
                            (attr (getf k :attr)))
                        (unless (member list '(:x :a :b :auto-in :auto-out))
                          (error "hzgen: ~A ~A: a buffer of list ~A is not described yet" iface command list))
                        (param "~:[const ~;~]void *~A" (eq list :b) cname)
                        (if (> fixed 0)
                            (line "uint64_t ~A_bytes = ~Du;" cname fixed)
                            (param "uint64_t ~A_bytes" cname))
                        (if (eq list :x)
                            (line "hz_desc_x(m + ~D, ~Du, ~A, ~A_bytes);" (floor (+ desc (* 8 i)) 4) i cname cname)
                            (line "hz_desc_map(m + ~D, ~A, ~A_bytes, ~Du);"
                                  (floor (+ desc (* 8 nx) (* 12 (+ i (if (member list '(:b :auto-out)) na 0)))) 4)
                                  cname cname (os.horizon.ipc::ipc-buffer-map-flags attr)))
                        (when (eq list :auto-in)
                          (let ((x (getf k :index2)))
                            (line "hz_desc_x(m + ~D, ~Du, 0, 0);" (floor (+ desc (* 8 x)) 4) x)))
                        ;; (its receive entry stays the zeros that the message begins with, as its size does)
                        ))))
                  (t
                   (ecase kind
                     ((:int :bool :float)
                      (param "~A *~A" (scalar-c size (or (getf k :signed) 0)) cname)
                      (then "memcpy(~A, data + ~D, ~D);" cname off size))
                     (:bytes
                      (param "void *~A" cname)
                      (then "memcpy(~A, data + ~D, ~D);" cname off size))
                     ((:object :handle)
                      (param "uint32_t *~A" cname)
                      (cond ((eq kind :object)
                             (then "*~A = r.move[~D];" cname nobj)
                             (incf nobj))
                            ((= (getf k :move) 1)
                             ;; the objects' sessions come before the move handles
                             (then "*~A = r.move[~D];" cname (+ (length (getf plist :out-objects)) nmove))
                             (incf nmove))
                            (t (then "*~A = r.copy[~D];" cname ncopyout)
                               (incf ncopyout))))))))))
          (line "hz_cmif(m + ~D, ~Du);" (floor raw 4) id)
          (format t "~%/* ~A ~D ~A */~%static inline uint32_t hz_~A(~{~A~^, ~})~%{~%" iface id name alias params)
          (dolist (l (reverse body)) (format t "	~A~%" l))
          (format t "	struct hz_reply r;~%	uint32_t rc = hz_send(to, m, &r);~%")
          (when after
            (format t "	if (rc)~%		return rc;~%	const uint8_t *data = r.data;~%")
            (when (notany (lambda (l) (search "data + " l)) after)
              (format t "	(void)data;~%"))
            (dolist (l (reverse after)) (format t "	~A~%" l)))
          (format t "	return rc;~%}~%"))))))

(dolist (path (split (need-setting "decls") ","))
  (read-heads path))
(format t "/* hzsys.h - Horizon's SVCs and IPC requests, made by tools/horizon/hzgen.lisp: do not edit. */~%")
(format t "#ifndef CTIL_HZSYS_H~%#define CTIL_HZSYS_H~%~%#include <stdint.h>~%#include <string.h>~%~%")
(emit-wire-fields)
(dolist (a (asked "HZ_CONST" "callers"))
  (emit-const (first a)))
(dolist (a (asked "HZ_LAYOUT" "callers"))
  (emit-layout (first a)))
(dolist (a (asked "HZ_STRING" "callers"))
  (emit-string (first a)))
(dolist (a (asked "HZ_PADMAP" "callers"))
  (emit-padmap (first a)))
(format t "~%#include \"hzipc.h\"~%")
(dolist (a (asked "HZ_SVC" "callers"))
  (emit-svc (first a)))
(format t "~%#include \"hzsend.h\"~%")
(dolist (a (asked "HZ_IPC" "callers"))
  (emit-command (first a) (second a) (third a)))
(format t "~%#endif~%")
