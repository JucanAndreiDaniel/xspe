;;;; io.lisp - CDC Cyber 205 station processor channel/console I/O and monitor EXJ dispatcher.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cy205)

(defconstant +ram-bytes+     #x00040000) ; 256 KiB active physical RAM (32,768 x 64-bit words)
(defconstant +ram-words+     32768)
(defconstant +page-size+     4096)
(defconstant +max-vpages+    256)
(defconstant +io-vpage+      240)        ; Virtual page 240: byte 0xF0000..0xF0FFF (bit 0x780000..0x787FFF)
(defconstant +io-byte-base+  #x000F0000)
(defconstant +con-cap+       4096)

(declaim (type cy200 *cpu*)
         (type u64 *insns* *insn-limit*)
         (type u32 *slices* *slice-limit* *loaded* *con-out-len* *con-in-len* *con-in-pos*)
         (type u8 *cy205-stop* *slice-done* *con-host-echo*)
         (type (simple-array u8 (4096)) *con-out*)
         (type (simple-array u8 (1024)) *con-in*))

(defvar *cpu* (make-cy200))
(defparameter *insns* 0)
(defparameter *slices* 0)
(defparameter *insn-limit* 0)
(defparameter *slice-limit* 0)
(defparameter *cy205-stop* 0)
(defparameter *slice-done* 0)
(defparameter *loaded* 0)

(defvar *con-out* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *con-out-len* 0)
(defparameter *con-host-echo* 0)

(defvar *con-in* (make-array 1024 :element-type 'u8 :initial-element 0))
(defparameter *con-in-len* 0)
(defparameter *con-in-pos* 0)

(defun cy205-con-reset ()
  "Clear station console output capture buffer."
  (setq *con-out-len* 0)
  nil)

(defun cy205-io-reset ()
  "Reset station processor channel output and input buffers."
  (setq *con-out-len* 0
        *con-in-len* 0
        *con-in-pos* 0)
  nil)

(defun cy205-con-load-bytes (buf size)
  "Load up to 1024 station console input bytes from staging memory BUF."
  (declare (type u32 buf size))
  (let ((n (min size 1024)))
    (declare (type u32 n))
    (dotimes (i n)
      (setf (aref *con-in* i) (mem-read 8 (+ buf i))))
    (setq *con-in-len* n
          *con-in-pos* 0))
  nil)

(defun cy205-con-emit (ch)
  "Emit one ASCII byte CH to the station console buffer and optionally host stdout."
  (declare (type u8 ch))
  (when (< *con-out-len* +con-cap+)
    (setf (aref *con-out* *con-out-len*) ch)
    (setq *con-out-len* (+ *con-out-len* 1)))
  (when (/= *con-host-echo* 0)
    (host-write-char ch))
  nil)

(defun cy205-con-getc ()
  "Read next station channel input byte, or -1 if empty."
  (if (< *con-in-pos* *con-in-len*)
      (let ((c (aref *con-in* *con-in-pos*)))
        (declare (type u8 c))
        (setq *con-in-pos* (+ *con-in-pos* 1))
        c)
      -1))

;;; ---- Station Processor Channel MMIO (virtual byte 0xF0000..0xF0FFF) -------

;; 32-bit registers at multiples of 4: an offset between them reads 0 and writes nothing (CY205-IO-READ)
(defdevice cy205-con :size #x100 :state (cy200 cpu :declared t))
(defdevreg cy205-con data-in #x00 :access :ro :read-acts t
  :read (let ((c (cy205-con-getc))) (if (< c 0) 0 (wrap 32 c))))
(defdevreg cy205-con data-out #x00 :access :wo :keep 0 :write ((cy205-con-emit (wrap 8 v))))
;; bit 0: TX ready; bit 1: RX ready
(defdevreg cy205-con status #x04 :access :ro :read (logior 1 (if (< *con-in-pos* *con-in-len*) 2 0)))
(defdevreg cy205-con ident #x08 :access :ro :read #x02050018) ; station channel ID
(define-device-access cy205-con)

(defun cy205-io-read (cpu off)
  "Read 32-bit console channel register at byte offset OFF."
  (declare (type cy200 cpu) (type u32 off))
  (if (logtest off 3) 0 (cy205-con-read cpu off)))

(defun cy205-io-write (cpu off val)
  "Write 32-bit console channel register at byte offset OFF."
  (declare (type cy200 cpu) (type u32 off val))
  (unless (logtest off 3) (cy205-con-write cpu off val))
  nil)

;;; ---- Monitor Exchange Jump (EXJ) Dispatcher (codes 1..4) ------------------

(defun cy205-handle-exchange (cpu)
  "Handle built-in Cyber 205 monitor calls (EXJ 1=putc, 2=puts, 3=getc, 4=exit) -> 1 if handled, 0 if unhandled."
  (declare (type cy200 cpu))
  (let ((code (cy200-exc-code cpu))
        (next-p (cy200-np cpu)))
    (declare (type u16 code) (type u64 next-p))
    (case code
      (1 ; putc(R1)
       (cy205-con-emit (wrap 8 (aref (cy200-r cpu) 1)))
       (setf (cy200-exc cpu) +exc-none+
             (cy200-p cpu) next-p
             (cy200-np cpu) next-p)
       1)
      (2 ; puts(bit_addr = R1, NUL-terminated, max 256 bytes)
       (let ((bit-base (wrap 48 (aref (cy200-r cpu) 1))))
         (declare (type u64 bit-base))
         (setf (cy200-exc cpu) +exc-none+)
         (dotimes (i 256)
           (let ((b (cy200-read-byte cpu (wrap 48 (+ bit-base (* i 8))))))
             (declare (type u8 b))
             (when (or (/= (cy200-exc cpu) +exc-none+) (= b 0))
               (return))
             (cy205-con-emit b)))
         (when (= (cy200-exc cpu) +exc-none+)
           (setf (cy200-p cpu) next-p
                 (cy200-np cpu) next-p)))
       1)
      (3 ; getc() -> R1 (-1 on EOF)
       (let ((c (cy205-con-getc)))
         (setf (aref (cy200-r cpu) 1) (if (< c 0) #xFFFFFFFFFFFFFFFF (wrap 64 c))
               (cy200-exc cpu) +exc-none+
               (cy200-p cpu) next-p
               (cy200-np cpu) next-p))
       1)
      (4 ; clean job exit
       (setf (cy200-exc cpu) +exc-halt+)
       (setq *cy205-stop* 2)
       1)
      (t 0))))
