;;;; nvrmgrv.lisp - compile and dispatch shared grv compute shaders via SM86/SM89 on Linux NVRM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(present-nv-compile-grv present-nv-compile-grv-at present-nv-dispatch-grv
            present-nv-grv-bytes present-nv-grv-gprs present-nv-grv-why
            present-nv-upload-grv-bytes present-nv-dispatch-grv-bytes)))

(declaim (type (simple-array u8 (3072)) *nvrm-grv-code*)
         (type u32 *nvrm-grv-bytes* *nvrm-grv-gprs* *nvrm-grv-why*))
(defvar *nvrm-grv-code* (make-array 3072 :element-type 'u8 :initial-element 0))
(defparameter *nvrm-grv-bytes* 0)
(defparameter *nvrm-grv-gprs* 0)
(defparameter *nvrm-grv-why* 0)

(defun nvrm-grv-upload (dst-off bytes)
  "Upload BYTES from *NVRM-GRV-CODE* into mapped workspace at DST-OFF -> BYTES."
  (declare (type u32 dst-off bytes))
  (let ((m (present-nv-buf-map))
        (off 0))
    (declare (type u32 m off))
    (loop while (< off bytes) do
      (let* ((rem (wrap 32 (- bytes off)))
             (chunk (if (< rem 256) rem 256))
             (nw (ash (+ chunk 3) -2))
             (w 0))
        (declare (type u32 rem chunk nw w))
        (host-nvrm-arg-clear)
        (loop while (< w nw) do
          (let ((b0 (wrap 32 (+ off (* w 4))))
                (dw 0)
                (k 0))
            (declare (type u32 b0 dw k))
            (loop while (< k 4) do
              (when (< (+ b0 k) bytes)
                (setq dw (logior dw (ash (aref *nvrm-grv-code* (+ b0 k)) (* 8 k)))))
              (incf k))
            (host-nvrm-arg-set32 (* 4 w) dw))
          (incf w))
        (host-nvrm-map-write-arg m (+ (wrap 64 dst-off) (wrap 64 off)) 0 chunk)
        (setq off (wrap 32 (+ off chunk))))))
  bytes)

(defun present-nv-upload-grv-bytes (bytes gprs)
  "Upload pre-compiled GRV bytes from *NVRM-GRV-CODE* into the resident kernel slot -> byte length, or 0."
  (declare (type u32 bytes gprs))
  (if (and (= (present-nv-gpu) 1) (/= (present-nv-kern-off) 0) (> bytes 0) (<= bytes 3072))
      (progn
        (nvrm-grv-upload (present-nv-kern-off) bytes)
        (setq *nvrm-grv-bytes* bytes
              *nvrm-grv-gprs* gprs
              *nvrm-grv-why* 0)
        bytes)
      (progn
        (setq *nvrm-grv-bytes* 0
              *nvrm-grv-gprs* 0
              *nvrm-grv-why* 2)
        0)))

(defun present-nv-dispatch-grv-bytes (bytes gprs gx gy gz bx by bz cb0-bytes &optional (shared 0))
  "Upload pre-compiled GRV bytes from *NVRM-GRV-CODE* and dispatch on NVRM compute -> 1 or 0."
  (declare (type u32 bytes gprs gx gy gz bx by bz cb0-bytes shared))
  (let ((up (present-nv-upload-grv-bytes bytes gprs)))
    (declare (type u32 up))
    (if (= up 0)
        0
        (present-nv-compute gx gy gz bx by bz cb0-bytes gprs shared))))

(defmacro define-nvrm-grv-compiler ()
  (let* ((pkg (find-package :isel))
         (compile-fn (and pkg (find-symbol "GRVSM89-COMPILE-BYTES" pkg)))
         (gpr-fn (and pkg (find-symbol "GRVSM89-GPR-COUNT" pkg))))
    (when (and compile-fn gpr-fn)
      `(progn
         (defun present-nv-compile-grv-at (dst-off max-bytes)
           "Compile the active grv graph via grvsm89 and upload into workspace DST-OFF (<= MAX-BYTES) -> byte length, or 0."
           (declare (type u32 dst-off max-bytes))
           (let ((bytes (,compile-fn *nvrm-grv-code* 0)))
             (declare (type u32 bytes))
             (cond
               ((= bytes 0)
                (setq *nvrm-grv-bytes* 0
                      *nvrm-grv-gprs* 0
                      *nvrm-grv-why* 1)
                0)
               ((or (= (present-nv-gpu) 0) (= dst-off 0) (> bytes max-bytes))
                (setq *nvrm-grv-bytes* 0
                      *nvrm-grv-gprs* 0
                      *nvrm-grv-why* 2)
                0)
               (t
                (nvrm-grv-upload dst-off bytes)
                (setq *nvrm-grv-bytes* bytes
                      *nvrm-grv-gprs* (wrap 32 (,gpr-fn))
                      *nvrm-grv-why* 0)
                bytes))))

         (defun present-nv-compile-grv ()
           "Compile the active grv graph via grvsm89 and upload into the resident kernel slot -> byte length, or 0."
           (present-nv-compile-grv-at (present-nv-kern-off) 3072))

         (defun present-nv-dispatch-grv (gx gy gz bx by bz cb0-bytes &optional (shared 0))
           "Compile the active grv graph, upload it, and dispatch it on NVRM compute -> 1 or 0."
           (declare (type u32 gx gy gz bx by bz cb0-bytes shared))
           (let ((bytes (present-nv-compile-grv)))
             (declare (type u32 bytes))
             (if (= bytes 0)
                 0
                 (present-nv-compute gx gy gz bx by bz cb0-bytes *nvrm-grv-gprs* shared))))))))

(define-nvrm-grv-compiler)

(defun present-nv-grv-bytes ()
  "Return byte count of the last grvsm89 compilation."
  *nvrm-grv-bytes*)

(defun present-nv-grv-gprs ()
  "Return QMD GPR count of the last grvsm89 compilation."
  *nvrm-grv-gprs*)

(defun present-nv-grv-why ()
  "Return reason code of the last present-nv-compile-grv* call (0=ok, 1=isel refusal, 2=upload/size refusal)."
  *nvrm-grv-why*)
