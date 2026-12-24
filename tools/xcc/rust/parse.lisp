;;;; parse.lisp - the Rust front end's entry: a source to its tree, or why not
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The caller puts the source in *SRC* and its length in *NSRC*, then calls RS-PARSE.

(in-package :xcc.rust)

(defconstant +rs-ok+ 0)
(defconstant +rs-refused+ 1 "*WHY* says why, at byte *WHY-POS*")
(defconstant +rs-syntax+ 2 "no rule takes token *FAIL-POS*: the expected set *FAIL-ID*")

(declaim (type (unsigned-byte 32) *root*))
(defvar *root* 0 "the file's node after RS-PARSE gave +RS-OK+")

(defun tree-reset ()
  (setq *pos* *ntk-base* *failed* 0 *fail-pos* 0 *fail-id* 0 *refused* 0 *refused-tok* 0 *nnodes* *nnodes-base* *nlst* *nlst-base* *sp* 0
        *nmk* 0 *ncx* 0 *cx* 0 *stmt-start* +no-stmt+ *stmt-end* 0 *ictx* 0 *depth* 0 *root* 0)
  (setf (aref *nd-kind* 0) +n-none+ (aref *nd-n* 0) 0 (aref *nd-t0* 0) 0 (aref *nd-t1* 0) 0
        (aref *nd-flags* 0) 0))

(defun tok-start (i)
  "the byte where token I starts, the source's end past the last"
  (declare (type (unsigned-byte 32) i))
  (if (< i *ntk*) (aref *tk-start* i) *nsrc*))

(defun rs-parse ()
  "lex and parse the source -> +RS-OK+, +RS-REFUSED+ or +RS-SYNTAX+"
  (setq *why* 0 *why-pos* 0)
  (tree-reset)
  (if (> *nsrc* +src-cap+) (refuse-at +why-source-full+ 0) (lex))
  (if (/= *why* 0)
      +rs-refused+
      (let ((ok (g-file)))
        (declare (type (unsigned-byte 32) ok))
        (cond ((and (/= *refused* 0) (or (= *failed* 0) (<= *refused-tok* *fail-pos*)))
               (setq *why* *refused* *why-pos* (tok-start *refused-tok*))
               +rs-refused+)
              ((or (= ok 0) (/= *failed* 0)) +rs-syntax+)
              (t (setq *root* (top-node)) +rs-ok+)))))

;;; ---- the report ---------------------------------------------------------------------------------

(defun line-of (pos)
  (declare (type (unsigned-byte 32) pos))
  (let ((n 1))
    (declare (type (unsigned-byte 32) n))
    (dotimes (i (if (< pos *nsrc*) pos *nsrc*))
      (when (= (aref *src* i) 10) (setq n (+ n 1))))
    n))

(defun column-of (pos)
  (declare (type (unsigned-byte 32) pos))
  (let ((i (if (< pos *nsrc*) pos *nsrc*)) (n 1))
    (declare (type (unsigned-byte 32) i n))
    (loop while (and (> i 0) (/= (aref *src* (- i 1)) 10))
          do (setq i (- i 1) n (+ n 1)))
    n))

(defun text-write (start len)
  "the source's bytes, the ASCII ones as they are"
  (declare (type (unsigned-byte 32) start len))
  (dotimes (i len)
    (let ((c (aref *src* (+ start i))))
      (declare (type (unsigned-byte 32) c))
      (if (< c 128) (host-write-char c) (host-write-char 63)))))

(defmacro token-kind-names ()
  `(case k
     ,@(loop for c in *classes* collect `((,(symbol-value (kname c))) (host-write-string ,(string-upcase c))))
     ,@(loop for p in *punct* collect `((,(symbol-value (kname (first p)))) (host-write-string ,(second p))))
     ,@(loop for w in *keywords*
             collect `((,(symbol-value (kname (if (string= w "Self") "selfty" w)))) (host-write-string ,w)))
     (t (host-write-string "?"))))

(defun token-kind-write (k)
  (declare (type (unsigned-byte 32) k))
  (token-kind-names))

(defun rs-report (status)
  "one line: ok, or the line, the column and the reason"
  (declare (type (unsigned-byte 32) status))
  (cond ((= status +rs-ok+) (host-write-string "ok"))
        (t (let ((pos (if (= status +rs-refused+) *why-pos* (tok-start *fail-pos*))))
             (declare (type (unsigned-byte 32) pos))
             (host-write-dec (line-of pos))
             (host-write-string ":")
             (host-write-dec (column-of pos))
             (host-write-string ": "))
           (cond ((= status +rs-refused+) (why-write *why*))
                 ((>= *fail-pos* *ntk*) (host-write-string "the source ends too soon") (expected-write))
                 (t (if (= (tok-kind *fail-pos*) +k-reserved+)
                        (host-write-string "reserved keyword ")
                        (host-write-string "no rule takes "))
                    (text-write (aref *tk-start* *fail-pos*) (aref *tk-len* *fail-pos*))
                    (expected-write)))))
  (host-newline))

(defun expected-write ()
  (let ((n (g-expected-count *fail-id*)))
    (declare (type (unsigned-byte 32) n))
    (when (and (> n 0) (<= n 6))
      (host-write-string ", expected")
      (dotimes (i n)
        (host-write-string " ")
        (token-kind-write (g-expected-at *fail-id* i))))))

;;; ---- the tree as text ---------------------------------------------------------------------------

(defmacro flags-write (&rest names)
  `(progn ,@(loop for n in names
                  collect `(when (/= (logand f ,(intern (format nil "+FL-~A+" n) :xcc.rust)) 0)
                             (host-write-string ,(string-downcase (format nil " :~A" n)))))))

(defun dump-flags (f)
  (declare (type (unsigned-byte 32) f))
  (flags-write mut unsafe const async safe move ref comma global raw extern maybe incl noleft trait tuple
               call semi else repeat guard))

(defun dump-token (i)
  (declare (type (unsigned-byte 32) i))
  (text-write (aref *tk-start* i) (aref *tk-len* i)))

(defun dump-op (i end)
  "the operator at token I: the joined tokens, up to token END"
  (declare (type (unsigned-byte 32) i end))
  (let ((k i) (more 1))
    (declare (type (unsigned-byte 32) k more))
    (loop while (= more 1)
          do (dump-token k)
             (setq more (if (and (< (+ k 1) end) (/= (logand (aref *tk-flags* k) 1) 0)) 1 0)
                   k (+ k 1)))))

(defun rs-dump (i)
  "node I as (kind :flag... child...), a leaf with its token's text"
  (declare (type (unsigned-byte 32) i))
  (let ((kind (aref *nd-kind* i)) (n (aref *nd-n* i)))
    (declare (type (unsigned-byte 32) kind n))
    (cond ((or (= kind +n-ident+) (= kind +n-lifetime+) (= kind +n-lit+) (= kind +n-doc+)
               (= kind +n-inner-doc+))
           (dump-token (aref *nd-t0* i)))
          (t (host-write-string "(")
             (kind-write kind)
             (dump-flags (aref *nd-flags* i))
             (when (or (= kind +n-bin+) (= kind +n-assign+))
               (host-write-string " ")
               (dump-op (aref *nd-op* i) (aref *nd-t0* (child i 1))))
             (when (= kind +n-tt+)
               (loop for k from (aref *nd-t0* i) below (aref *nd-t1* i)
                     do (host-write-string " ")
                        (dump-token k)))
             (dotimes (k n)
               (host-write-string " ")
               (rs-dump (child i k)))
             (host-write-string ")")))))
