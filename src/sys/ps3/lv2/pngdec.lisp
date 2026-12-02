;;;; pngdec.lisp - cellPngDec: PNG images decoded from a file or from memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Create, Open, ReadHeader, SetParameter, DecodeData, Close and Destroy
;;;; over src/lib/png.lisp, on the calling thread and at once: no SPU thread
;;;; is started, so a CELL_PNGDEC_STOP in commandPtr is seen only before the
;;;; decoding begins. The decoder's memory is the HLE's: the game's malloc
;;;; and free callbacks must be given but are never called, and
;;;; initSpaceAllocated and useMemorySpace say 0. A file source is read whole
;;;; at Open through sys_fs (an fd of its own, closed again), from fileOffset
;;;; and for fileSize bytes (0: to the end). The output is 8-bit RGBA or ARGB,
;;;; one pixel a 4-byte word; another output colour space, depth or packing
;;;; is CELL_PNGDEC_ERROR_ARG. Every error is printed with the value that
;;;; caused it.
;;;;
;;;; A handle is an address in a table in HLE memory, 16 bytes a slot:
;;;; decoders (main handles) first, then streams (sub handles).

(in-package :sys.ps3.lv2)

(defconstant cell_pngdec_error_header #x80611201)
(defconstant cell_pngdec_error_stream_format #x80611202)
(defconstant cell_pngdec_error_arg #x80611203)
(defconstant cell_pngdec_error_seq #x80611204)
(defconstant cell_pngdec_error_fatal #x80611206)
(defconstant cell_pngdec_error_open_file #x80611207)

(defconstant cell_pngdec_file 0)
(defconstant cell_pngdec_buffer 1)
(defconstant cell_pngdec_rgba 10)
(defconstant cell_pngdec_argb 20)
(defconstant cell_pngdec_1byte_per_1pixel 1)
(defconstant cell_pngdec_fix_alpha 1)
(defconstant cell_pngdec_bottom_to_top 1)
(defconstant cell_pngdec_stop 1)
(defconstant cell_pngdec_dec_status_finish 0)
(defconstant cell_pngdec_dec_status_stop 1)
(defconstant pngdec-codec-version #x00420000)

(define-guest-struct cell-png-dec-thread-in-param
  (spu-thread-enable s32) (ppu-thread-priority u32) (spu-thread-priority u32)
  (cb-ctrl-malloc-func u32) (cb-ctrl-malloc-arg u32) (cb-ctrl-free-func u32) (cb-ctrl-free-arg u32))

(define-guest-struct cell-png-dec-src
  (src-select s32) (file-name u32) (file-offset s64) (file-size u32)
  (stream-ptr u32) (stream-size u32) (spu-thread-enable s32))

(define-guest-struct cell-png-dec-info
  (image-width u32) (image-height u32) (num-components u32) (color-space s32) (bit-depth u32)
  (interlace-method s32) (chunk-information u32))

(define-guest-struct cell-png-dec-in-param
  (command-ptr u32) (output-mode s32) (output-color-space s32) (output-bit-depth u32)
  (output-pack-flag s32) (output-alpha-select s32) (output-color-alpha u32))

(define-guest-struct cell-png-dec-out-param
  (output-width-byte u64) (output-width u32) (output-height u32) (output-components u32)
  (output-bit-depth u32) (output-mode s32) (output-color-space s32) (use-memory-space u32))

(define-guest-struct cell-png-dec-data-out-info
  (chunk-information u32) (num-text u32) (num-unknown-chunk u32) (status s32))

;;; ---- state -----------------------------------------------------------------------

(defconstant pngdec-dec-max 8)
(defconstant pngdec-stream-max 16)

(declaim (type u32 *pngdec-base*)
         (type (simple-array (unsigned-byte 8) (8)) *pngdec-dec*)
         (type (simple-array (unsigned-byte 8) (16)) *pngdec-owner* *pngdec-stage* *pngdec-mode*
               *pngdec-fixed* *pngdec-alpha* *pngdec-argb*)
         (type (simple-array (unsigned-byte 32) (16)) *pngdec-src* *pngdec-size* *pngdec-copy*
               *pngdec-command*))
(defparameter *pngdec-base* 0)    ; the handle table, then 32 bytes for sys_fs's results
(defparameter *pngdec-dec* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0))
;; a stream: its decoder's slot + 1 (0: free), 1 once SetParameter took its parameters
(defparameter *pngdec-owner* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pngdec-stage* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
;; the PNG's bytes: the game's buffer, or a file's copy in HLE memory (COPY, else 0)
(defparameter *pngdec-src* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *pngdec-size* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *pngdec-copy* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
;; SetParameter's: bottom to top, ARGB, a fixed alpha and its value, commandPtr
(defparameter *pngdec-mode* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pngdec-argb* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pngdec-fixed* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pngdec-alpha* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *pngdec-command* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))

(defun pngdec-reset ()
  (setq *pngdec-base* 0)
  (dotimes (i pngdec-dec-max) (setf (aref *pngdec-dec* i) 0))
  (dotimes (i pngdec-stream-max)
    (setf (aref *pngdec-owner* i) 0 (aref *pngdec-stage* i) 0 (aref *pngdec-copy* i) 0)))

;; print "cellPngDec: FN: ITEMS...: CODE's name" and return CODE (ITEMS as LIB:SAY's)
(defmacro pngdec-fail (code fn &rest items)
  `(progn (lib:say 0 "cellPngDec: " ,fn ": " ,@items ": " ,(string-upcase (symbol-name code))) ,code))

(defun pngdec-words () (+ *pngdec-base* (* 16 (+ pngdec-dec-max pngdec-stream-max))))

(defun pngdec-dec-slot (h)
  "the decoder slot of main handle H, or 255 when H is none"
  (declare (type u32 h))
  (let ((off (- h *pngdec-base*)))
    (if (and (/= *pngdec-base* 0) (>= h *pngdec-base*) (< off (* 16 pngdec-dec-max))
             (= (logand off 15) 0) (/= (aref *pngdec-dec* (ash off -4)) 0))
        (ash off -4)
        255)))

(defun pngdec-stream-slot (main sub)
  "the stream slot of sub handle SUB, opened by main handle MAIN, or 255"
  (declare (type u32 main sub))
  (let ((d (pngdec-dec-slot main))
        (off (- sub (+ *pngdec-base* (* 16 pngdec-dec-max)))))
    (if (and (/= d 255) (>= sub (+ *pngdec-base* (* 16 pngdec-dec-max)))
             (< off (* 16 pngdec-stream-max)) (= (logand off 15) 0)
             (= (aref *pngdec-owner* (ash off -4)) (+ d 1)))
        (ash off -4)
        255)))

(defun pngdec-close-slot (j)
  (declare (type u8 j))
  (when (/= (aref *pngdec-copy* j) 0) (arena-free *sys-arena* (aref *pngdec-copy* j)))
  (setf (aref *pngdec-owner* j) 0 (aref *pngdec-stage* j) 0 (aref *pngdec-copy* j) 0))

;;; ---- a file source ------------------------------------------------------------------

(defun pngdec-read-file (cpu j name offset size)
  "read the file NAME from OFFSET, SIZE bytes (0: to the end), into a copy
   in HLE memory for stream J -> CELL_OK, or an error after printing it"
  (declare (type ppu cpu) (type u8 j) (type u32 name size) (type (signed-byte 64) offset))
  (let* ((w (pngdec-words)) (len (guest-strnlen name cell_fs_max_fs_path_length))
         (e (call-lv2 "sys_fs_open" cpu name cell_fs_o_rdonly w 0 0 0)))
    (when (/= e cell_ok)
      (return-from pngdec-read-file
        (pngdec-fail cell_pngdec_error_open_file "cellPngDecOpen" "sys_fs_open of " (text name len)
                     " answers " (hex e 8))))
    (let* ((fd (mem-read 32 w))
           (e2 (call-lv2 "sys_fs_lseek" cpu fd 0 cell_fs_seek_end (+ w 8)))
           (end (mem-read 64 (+ w 8)))
           (n (cond ((or (/= e2 cell_ok) (< offset 0) (> offset end)) 0)
                    ((and (/= size 0) (< size (- end offset))) size)
                    (t (min (- end offset) #xFFFFFFFF))))
           (copy (if (or (/= e2 cell_ok) (< offset 0) (> offset end)) 0 (hle-alloc (max n 16) 16)))
           (got 0))
      (declare (type u64 got))
      (cond ((/= e2 cell_ok)
             (call-lv2 "sys_fs_close" cpu fd)
             (pngdec-fail cell_pngdec_error_open_file "cellPngDecOpen" "sys_fs_lseek of " (text name len)
                          " answers " (hex e2 8)))
            ((or (< offset 0) (> offset end))
             (call-lv2 "sys_fs_close" cpu fd)
             (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "fileOffset " (dec offset) " is outside "
                          (text name len) "'s " (udec end) " bytes"))
            ((= copy 0)
             (call-lv2 "sys_fs_close" cpu fd)
             (pngdec-fail cell_pngdec_error_fatal "cellPngDecOpen" "no room in HLE memory for the "
                          (udec n) " bytes of " (text name len)))
            (t
             (call-lv2 "sys_fs_lseek" cpu fd offset cell_fs_seek_set (+ w 8))
             (loop
               (let ((r (call-lv2 "sys_fs_read" cpu fd (+ copy got) (- n got) (+ w 16))))
                 (when (or (/= r cell_ok) (= (mem-read 64 (+ w 16)) 0) (>= got n)) (return nil))
                 (setq got (+ got (mem-read 64 (+ w 16))))
                 (when (>= got n) (return nil))))
             (call-lv2 "sys_fs_close" cpu fd)
             (if (< got n)
                 (progn (arena-free *sys-arena* copy)
                        (pngdec-fail cell_pngdec_error_open_file "cellPngDecOpen" "read " (udec got) " of the "
                                     (udec n) " bytes of " (text name len)))
                 (progn (setf (aref *pngdec-src* j) copy (aref *pngdec-size* j) n
                              (aref *pngdec-copy* j) copy)
                        cell_ok)))))))

;;; ---- the library -----------------------------------------------------------------------

(defhle "cellPngDec" "cellPngDecCreate" ((main u32) (in u32) (out u32))
  (cond
    ((or (= main 0) (= in 0) (= out 0))
     (pngdec-fail cell_pngdec_error_arg "cellPngDecCreate" "mainHandle " (hex main 8) ", threadInParam "
                  (hex in 8) ", threadOutParam " (hex out 8) ": a null pointer"))
    ((or (< (guest-ref cell-png-dec-thread-in-param spu-thread-enable in) 0)
         (> (guest-ref cell-png-dec-thread-in-param spu-thread-enable in) 1))
     (pngdec-fail cell_pngdec_error_arg "cellPngDecCreate" "spuThreadEnable "
                  (dec (guest-ref cell-png-dec-thread-in-param spu-thread-enable in)) " is not 0 or 1"))
    ((or (= (guest-ref cell-png-dec-thread-in-param cb-ctrl-malloc-func in) 0)
         (= (guest-ref cell-png-dec-thread-in-param cb-ctrl-free-func in) 0))
     (pngdec-fail cell_pngdec_error_arg "cellPngDecCreate" "cbCtrlMallocFunc "
                  (hex (guest-ref cell-png-dec-thread-in-param cb-ctrl-malloc-func in) 8) ", cbCtrlFreeFunc "
                  (hex (guest-ref cell-png-dec-thread-in-param cb-ctrl-free-func in) 8) ": a null callback"))
    (t
     (when (= *pngdec-base* 0)
       (setq *pngdec-base* (hle-alloc (+ (* 16 (+ pngdec-dec-max pngdec-stream-max)) 32) 16)))
     (let ((slot pngdec-dec-max))
       (dotimes (i pngdec-dec-max)
         (when (and (= slot pngdec-dec-max) (= (aref *pngdec-dec* i) 0)) (setq slot i)))
       (cond ((= *pngdec-base* 0)
              (pngdec-fail cell_pngdec_error_fatal "cellPngDecCreate" "no room in HLE memory for the handles"))
             ((= slot pngdec-dec-max)
              (pngdec-fail cell_pngdec_error_fatal "cellPngDecCreate" "all " (udec pngdec-dec-max)
                           " decoders are in use"))
             (t (setf (aref *pngdec-dec* slot) 1)
                (mem-write 32 main (+ *pngdec-base* (* 16 slot)))
                (mem-write 32 out pngdec-codec-version)
                cell_ok))))))

(defhle "cellPngDec" "cellPngDecDestroy" ((main u32))
  (let ((d (pngdec-dec-slot main)) (left 0))
    (declare (type u32 left))
    (if (= d 255)
        (pngdec-fail cell_pngdec_error_arg "cellPngDecDestroy" "mainHandle " (hex main 8) " is no decoder")
        (progn
          (dotimes (j pngdec-stream-max)
            (when (= (aref *pngdec-owner* j) (+ d 1))
              (setq left (+ left 1))
              (pngdec-close-slot j)))
          (when (/= left 0)
            (lib:say 0 "cellPngDec: cellPngDecDestroy: closes the " (udec left) " streams left open"))
          (setf (aref *pngdec-dec* d) 0)
          cell_ok))))

(defhle "cellPngDec" "cellPngDecOpen" ((main u32) (sub u32) (src u32) (info u32))
  (let ((d (pngdec-dec-slot main)) (j pngdec-stream-max))
    (declare (type u8 j))
    (dotimes (i pngdec-stream-max)
      (when (and (= j pngdec-stream-max) (= (aref *pngdec-owner* i) 0)) (setq j i)))
    (cond
      ((= d 255) (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "mainHandle " (hex main 8) " is no decoder"))
      ((or (= sub 0) (= src 0) (= info 0))
       (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "subHandle " (hex sub 8) ", src " (hex src 8)
                    ", openInfo " (hex info 8) ": a null pointer"))
      ((= j pngdec-stream-max)
       (pngdec-fail cell_pngdec_error_fatal "cellPngDecOpen" "all " (udec pngdec-stream-max) " streams are open"))
      (t
       (let ((sel (guest-ref cell-png-dec-src src-select src)) (e cell_ok))
         (declare (type u32 e))
         (setf (aref *pngdec-copy* j) 0)
         (cond
           ((= sel cell_pngdec_buffer)
            (if (= (guest-ref cell-png-dec-src stream-ptr src) 0)
                (setq e (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "streamPtr is null"))
                (setf (aref *pngdec-src* j) (guest-ref cell-png-dec-src stream-ptr src)
                      (aref *pngdec-size* j) (guest-ref cell-png-dec-src stream-size src))))
           ((= sel cell_pngdec_file)
            (setq e (if (= (guest-ref cell-png-dec-src file-name src) 0)
                        (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "fileName is null")
                        (pngdec-read-file cpu j (guest-ref cell-png-dec-src file-name src)
                                          (guest-ref cell-png-dec-src file-offset src)
                                          (guest-ref cell-png-dec-src file-size src)))))
           (t (setq e (pngdec-fail cell_pngdec_error_arg "cellPngDecOpen" "srcSelect " (dec sel)
                                   " is not 0 (a file) or 1 (a buffer)"))))
         (cond
           ((/= e cell_ok) e)
           ((/= (lib:png-parse (aref *pngdec-src* j) (aref *pngdec-size* j) 1) lib:fmt-ok)
            (pngdec-close-slot j)
            (if (= sel cell_pngdec_file)
                (let ((name (guest-ref cell-png-dec-src file-name src)))
                  (pngdec-fail cell_pngdec_error_header "cellPngDecOpen" "the "
                               (udec (aref *pngdec-size* j)) " bytes read from "
                               (text name (guest-strnlen name cell_fs_max_fs_path_length))
                               " have no good PNG header"))
                (pngdec-fail cell_pngdec_error_header "cellPngDecOpen" "the PNG at "
                             (hex (aref *pngdec-src* j) 8) " (" (udec (aref *pngdec-size* j))
                             " bytes) has no good header")))
           (t (setf (aref *pngdec-owner* j) (+ d 1) (aref *pngdec-stage* j) 0)
              (mem-write 32 sub (+ *pngdec-base* (* 16 (+ pngdec-dec-max j))))
              (mem-write 32 info 0)
              cell_ok)))))))

(defhle "cellPngDec" "cellPngDecClose" ((main u32) (sub u32))
  (let ((j (pngdec-stream-slot main sub)))
    (if (= j 255)
        (pngdec-fail cell_pngdec_error_arg "cellPngDecClose" "mainHandle " (hex main 8) ", subHandle "
                     (hex sub 8) ": no stream of that decoder")
        (progn (pngdec-close-slot j) cell_ok))))

(defun pngdec-color-space (ctype)
  (declare (type u8 ctype))
  (case ctype (0 1) (2 2) (3 4) (4 9) (t 10)))

(defhle "cellPngDec" "cellPngDecReadHeader" ((main u32) (sub u32) (info u32))
  (let ((j (pngdec-stream-slot main sub)))
    (cond
      ((= j 255)
       (pngdec-fail cell_pngdec_error_arg "cellPngDecReadHeader" "mainHandle " (hex main 8) ", subHandle "
                    (hex sub 8) ": no stream of that decoder"))
      ((= info 0) (pngdec-fail cell_pngdec_error_arg "cellPngDecReadHeader" "info is null"))
      ((/= (lib:png-parse (aref *pngdec-src* j) (aref *pngdec-size* j) 1) lib:fmt-ok)
       (pngdec-fail cell_pngdec_error_header "cellPngDecReadHeader" "the PNG at " (hex (aref *pngdec-src* j) 8)
                    " changed since Open"))
      (t
       (guest-set cell-png-dec-info image-width info lib:*png-width*)
       (guest-set cell-png-dec-info image-height info lib:*png-height*)
       (guest-set cell-png-dec-info num-components info (case lib:*png-ctype* (2 3) (4 2) (6 4) (t 1)))
       (guest-set cell-png-dec-info color-space info (pngdec-color-space lib:*png-ctype*))
       (guest-set cell-png-dec-info bit-depth info lib:*png-depth*)
       (guest-set cell-png-dec-info interlace-method info lib:*png-interlace*)
       (guest-set cell-png-dec-info chunk-information info lib:*png-chunks-head*)
       cell_ok))))

(defhle "cellPngDec" "cellPngDecSetParameter" ((main u32) (sub u32) (in u32) (out u32))
  (let ((j (pngdec-stream-slot main sub)))
    (if (= j 255)
        (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "mainHandle " (hex main 8) ", subHandle "
                     (hex sub 8) ": no stream of that decoder")
        (if (or (= in 0) (= out 0))
            (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "inParam " (hex in 8) ", outParam "
                         (hex out 8) ": a null pointer")
            (let ((space (guest-ref cell-png-dec-in-param output-color-space in))
                  (depth (guest-ref cell-png-dec-in-param output-bit-depth in))
                  (pack (guest-ref cell-png-dec-in-param output-pack-flag in))
                  (mode (guest-ref cell-png-dec-in-param output-mode in))
                  (sel (guest-ref cell-png-dec-in-param output-alpha-select in))
                  (alpha (guest-ref cell-png-dec-in-param output-color-alpha in)))
              (cond
                ((and (/= space cell_pngdec_rgba) (/= space cell_pngdec_argb))
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputColorSpace " (dec space)
                              " is not one decoded here (RGBA 10, ARGB 20)"))
                ((/= depth 8)
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputBitDepth " (udec depth)
                              " is not one decoded here (8)"))
                ((/= pack cell_pngdec_1byte_per_1pixel)
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputPackFlag " (dec pack)
                              " is not one decoded here (1, a byte a component)"))
                ((or (< mode 0) (> mode 1))
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputMode " (dec mode)
                              " is not 0 (top to bottom) or 1 (bottom to top)"))
                ((or (< sel 0) (> sel 1))
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputAlphaSelect " (dec sel)
                              " is not 0 (the stream's) or 1 (fixed)"))
                ((> alpha 255)
                 (pngdec-fail cell_pngdec_error_arg "cellPngDecSetParameter" "outputColorAlpha " (udec alpha)
                              " is not from 0 to 255"))
                ((/= (lib:png-parse (aref *pngdec-src* j) (aref *pngdec-size* j) 1) lib:fmt-ok)
                 (pngdec-fail cell_pngdec_error_header "cellPngDecSetParameter" "the PNG at "
                              (hex (aref *pngdec-src* j) 8) " changed since Open"))
                (t
                 (setf (aref *pngdec-stage* j) 1
                       (aref *pngdec-mode* j) (logand mode 1)
                       (aref *pngdec-argb* j) (if (= space cell_pngdec_argb) 1 0)
                       (aref *pngdec-fixed* j) (logand sel 1)
                       (aref *pngdec-alpha* j) (logand alpha #xFF)
                       (aref *pngdec-command* j) (guest-ref cell-png-dec-in-param command-ptr in))
                 (guest-set cell-png-dec-out-param output-width-byte out (* 4 lib:*png-width*))
                 (guest-set cell-png-dec-out-param output-width out lib:*png-width*)
                 (guest-set cell-png-dec-out-param output-height out lib:*png-height*)
                 (guest-set cell-png-dec-out-param output-components out 4)
                 (guest-set cell-png-dec-out-param output-bit-depth out 8)
                 (guest-set cell-png-dec-out-param output-mode out mode)
                 (guest-set cell-png-dec-out-param output-color-space out space)
                 (guest-set cell-png-dec-out-param use-memory-space out 0)
                 cell_ok)))))))

(defhle "cellPngDec" "cellPngDecDecodeData" ((main u32) (sub u32) (data u32) (ctrl u32) (info u32))
  (let ((j (pngdec-stream-slot main sub)))
    (when (/= info 0) (guest-set cell-png-dec-data-out-info status info cell_pngdec_dec_status_stop))
    (cond
      ((= j 255)
       (pngdec-fail cell_pngdec_error_arg "cellPngDecDecodeData" "mainHandle " (hex main 8) ", subHandle "
                    (hex sub 8) ": no stream of that decoder"))
      ((or (= data 0) (= ctrl 0) (= info 0))
       (pngdec-fail cell_pngdec_error_arg "cellPngDecDecodeData" "data " (hex data 8) ", dataCtrlParam "
                    (hex ctrl 8) ", dataOutInfo " (hex info 8) ": a null pointer"))
      ((= (aref *pngdec-stage* j) 0)
       (pngdec-fail cell_pngdec_error_seq "cellPngDecDecodeData" "no cellPngDecSetParameter on this stream yet"))
      ((/= (lib:png-parse (aref *pngdec-src* j) (aref *pngdec-size* j) 0) lib:fmt-ok)
       (pngdec-fail cell_pngdec_error_stream_format "cellPngDecDecodeData" "the PNG at "
                    (hex (aref *pngdec-src* j) 8) " (" (udec (aref *pngdec-size* j)) " bytes) is not whole"))
      ((< (mem-read 64 ctrl) (* 4 lib:*png-width*))
       (pngdec-fail cell_pngdec_error_arg "cellPngDecDecodeData" "outputBytesPerLine " (udec (mem-read 64 ctrl))
                    " is below a row's " (udec (* 4 lib:*png-width*)) " bytes"))
      ((> (mem-read 64 ctrl) #xFFFFFFFF)
       (pngdec-fail cell_pngdec_error_arg "cellPngDecDecodeData" "outputBytesPerLine " (udec (mem-read 64 ctrl))
                    " is past the 4 GiB of guest memory"))
      ((and (/= (aref *pngdec-command* j) 0) (= (mem-read 32 (aref *pngdec-command* j)) cell_pngdec_stop))
       (lib:say 0 "cellPngDec: cellPngDecDecodeData: commandPtr " (hex (aref *pngdec-command* j) 8)
                " says CELL_PNGDEC_STOP: nothing decoded")
       cell_ok)
      (t
       (let* ((need (lib:png-raw-size)) (isize lib:*png-idat-size*)
              (idat (if (> (+ need isize) #xFFFFFFF) 0 (hle-alloc (max isize 16) 16)))
              (raw (if (= idat 0) 0 (hle-alloc (ldb (byte 32 0) need) 16))))
         (cond
           ((> need #xFFFFFFFF)
            (pngdec-fail cell_pngdec_error_fatal "cellPngDecDecodeData" "a " (udec lib:*png-width*) "x"
                         (udec lib:*png-height*) " PNG is past what guest memory holds"))
           ((= raw 0)
            (when (/= idat 0) (arena-free *sys-arena* idat))
            (pngdec-fail cell_pngdec_error_fatal "cellPngDecDecodeData" "no room in HLE memory to decode a "
                         (udec lib:*png-width*) "x" (udec lib:*png-height*) " PNG: " (udec isize)
                         " bytes of image data and " (udec need) " of scanlines"))
           (t
            (let ((r (lib:png-decode (aref *pngdec-src* j) (aref *pngdec-size* j) idat raw data
                                     (ldb (byte 32 0) (mem-read 64 ctrl)) (aref *pngdec-argb* j)
                                     (aref *pngdec-fixed* j) (aref *pngdec-alpha* j) (aref *pngdec-mode* j))))
              (arena-free *sys-arena* raw)
              (arena-free *sys-arena* idat)
              (if (/= r lib:fmt-ok)
                  (pngdec-fail cell_pngdec_error_stream_format "cellPngDecDecodeData" "the PNG at "
                               (hex (aref *pngdec-src* j) 8) " does not decode")
                  (progn
                    (guest-set cell-png-dec-data-out-info chunk-information info lib:*png-chunks*)
                    (guest-set cell-png-dec-data-out-info num-text info lib:*png-text*)
                    (guest-set cell-png-dec-data-out-info num-unknown-chunk info lib:*png-unknown*)
                    (guest-set cell-png-dec-data-out-info status info cell_pngdec_dec_status_finish)
                    cell_ok))))))))))

(defhle-todo "cellPngDec"
  "cellPngDecExtCreate" "cellPngDecExtOpen" "cellPngDecExtReadHeader" "cellPngDecExtSetParameter"
  "cellPngDecExtDecodeData" "cellPngDecGetUnknownChunks" "cellPngDecGetpCAL" "cellPngDecGetcHRM"
  "cellPngDecGetsCAL" "cellPngDecGetpHYs" "cellPngDecGetoFFs" "cellPngDecGetsPLT" "cellPngDecGetbKGD"
  "cellPngDecGettIME" "cellPngDecGethIST" "cellPngDecGettRNS" "cellPngDecGetsBIT" "cellPngDecGetiCCP"
  "cellPngDecGetsRGB" "cellPngDecGetgAMA" "cellPngDecGetPLTE" "cellPngDecGetTextChunk")
