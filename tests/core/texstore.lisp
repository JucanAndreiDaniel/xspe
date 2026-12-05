;; A texel's canonical value written and read through a format (src/core/texfmt.lisp: TEXFMT-STORE-FORM,
;; TEXFMT-LOAD-FORM, TEXFMT-F32-UF; src/core/float.lisp's :f11 and :f10). Each check is against the decode that the
;; meaning already has, or a value worked out by hand in the comment:
;;   * every 11-bit and 10-bit unsigned small float but the NaNs comes back from its single float (TEXFMT-F32-UF is
;;     the inverse of TEXFMT-UF-F32-BITS); 1 + 2^-7 lies half way between 1 and 1 + 2^-6, to even: 1.0 (#x3C0);
;;     a negative value 0; 2^16 past the largest: the infinity #x7C0; a NaN a NaN
;;   * every 8-bit unorm and snorm value through a format of one field: stored back as it was, but snorm -128,
;;     which reads as -1.0 as -127 does, and is stored as -127 (#x81)
;;   * a 16-bit word of four fields A1 R5 G5 B5 from (1.0 0.5 0.25 1.0): R 31, G 0.5 * 31 = 15.5 to even 16, B 0.25
;;     * 31 = 7.75 -> 8, A 1: #x8000 | 31 << 10 | 16 << 5 | 8 = #xFE08; then read back: R 1.0, G 16/31, B 8/31, A 1.0

(in-package :core)

(deftexfmt test-u8 (:code #x1FF00 :usage (:texture) :props (:endian :little)) (8 (r 8 unorm)))
(deftexfmt test-s8 (:code #x1FF01 :usage (:texture) :props (:endian :little)) (8 (r 8 snorm)))
(deftexfmt test-a1r5g5b5 (:code #x1FF02 :usage (:texture) :props (:endian :little))
  (16 (a 1 unorm) (r 5 unorm) (g 5 unorm) (b 5 unorm)))

(defvar *buf* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *px* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defun buf-read (bits off)
  (let ((v 0)) (dotimes (k (floor bits 8) v) (setq v (logior v (ash (aref *buf* (+ off k)) (* 8 k)))))))
(defun buf-write (bits off v)
  (dotimes (k (floor bits 8)) (setf (aref *buf* (+ off k)) (ldb (byte 8 (* 8 k)) v))))

(defmacro define-io (load store name)
  (let ((f (texfmt-find name)))
    `(progn
       (defun ,load ()
         ,(texfmt-load-form f (lambda (bits off) `(buf-read ,bits ,off)) (lambda (k v) `(setf (aref *px* ,k) ,v))))
       (defun ,store ()
         ,(texfmt-store-form f (lambda (k) `(aref *px* ,k)) (lambda (bits off v) `(buf-write ,bits ,off ,v)))))))
(define-io load-u8 store-u8 test-u8)
(define-io load-s8 store-s8 test-s8)
(define-io load-5551 store-5551 test-a1r5g5b5)

(dolist (mb '(6 5))
  (let ((bad 0) (n 0))
    (dotimes (v (ash 1 (+ 5 mb)))
      (unless (and (= (ldb (byte 5 mb) v) 31) (/= (ldb (byte mb 0) v) 0))
        (incf n)
        (unless (= (texfmt-f32-uf (texfmt-uf-f32-bits v mb) mb) v) (incf bad))))
    (format t "uf~D: ~D values, ~D not back~%" (+ 5 mb) n bad)))
(format t "uf11 1+2^-7 ~X, -2.0 ~X, 65536.0 ~X, NaN ~X~%" (texfmt-f32-uf #x3F810000 6) (texfmt-f32-uf #xC0000000 6)
        (texfmt-f32-uf #x47800000 6) (texfmt-f32-uf #x7FC00000 6))

(let ((bad nil))
  (dotimes (v 256)
    (setf (aref *buf* 0) v) (load-u8) (setf (aref *buf* 0) 0) (store-u8)
    (unless (= (aref *buf* 0) v) (push v bad)))
  (format t "unorm8: not back ~S~%" bad))
(let ((bad nil))
  (dotimes (v 256)
    (setf (aref *buf* 0) v) (load-s8) (setf (aref *buf* 0) 0) (store-s8)
    (unless (= (aref *buf* 0) v) (push (list v (aref *buf* 0)) bad)))
  (format t "snorm8: not back ~S~%" bad))

(setf (aref *px* 0) (f32-bits 1.0) (aref *px* 1) (f32-bits 0.5) (aref *px* 2) (f32-bits 0.25) (aref *px* 3) (f32-bits 1.0))
(store-5551)
(format t "a1r5g5b5 word ~4,'0X~%" (buf-read 16 0))
(load-5551)
(format t "read back ~X ~X ~X ~X (16/31 ~X, 8/31 ~X)~%" (aref *px* 0) (aref *px* 1) (aref *px* 2) (aref *px* 3)
        (f32-bits (/ 16.0 31.0)) (f32-bits (/ 8.0 31.0)))
