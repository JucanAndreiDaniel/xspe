;;;; sys.lisp - UNIVAC I Supervisory Control console switches, keyboard/printer, and 10 Uniservo tape channels.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [U1-M54] PDF p9 (rI/rO 60-word buffers), p14-18 (Supervisory Control
;;;; console switches: Breakpoint 0..9 & comma, Conditional Transfer, Overflow
;;;; Stop, One-Operation), p55 (7-bit odd parity check bit), p68-73 (Uniservo
;;;; tape units 1..9 and '-': 1n read forward, 2n read backward, 3nm rI->m +
;;;; read forward, 4nm rI->m + read backward, 5nm write high density, 6n
;;;; rewind, 7nm write low density, 8n rewind with interlock).

(in-package :isa.univac1)

;;; ---- Uniservo Tape Backing Store (10 units x 64 blocks x 720 chars) --------
;;; Note: *u1-tape-store* (460 KiB) is a single global tape backing array shared
;;; across UNIVAC I instances rather than embedded per-CPU struct.

(defconstant +u1-tape-units+ 10)
(defconstant +u1-tape-max-blocks+ 64)
(defconstant +u1-block-chars+ 720)       ; 60 words x 12 characters

(declaim (type (simple-array u8 (460800)) *u1-tape-store*))
(defparameter *u1-tape-store*
  (make-array 460800 :element-type 'u8 :initial-element 0))

(declaim (notinline u1-tape-get-char u1-tape-put-char))

(defun u1-tape-get-char (unit blk idx)
  "Read 6-bit character IDX (0..719) of block BLK (0..63) on Uniservo UNIT (0..9)."
  (declare (type (unsigned-byte 8) unit) (type (unsigned-byte 16) blk idx))
  (let ((off (+ (* (+ (* (the (unsigned-byte 32) unit) +u1-tape-max-blocks+) blk) +u1-block-chars+) idx)))
    (declare (type (unsigned-byte 32) off))
    (aref *u1-tape-store* off)))

(defun u1-tape-put-char (unit blk idx c)
  "Write 6-bit character C at IDX (0..719) of block BLK (0..63) on Uniservo UNIT (0..9)."
  (declare (type (unsigned-byte 8) unit c) (type (unsigned-byte 16) blk idx))
  (let ((off (+ (* (+ (* (the (unsigned-byte 32) unit) +u1-tape-max-blocks+) blk) +u1-block-chars+) idx)))
    (declare (type (unsigned-byte 32) off))
    (setf (aref *u1-tape-store* off) (logand c 63)))
  nil)

;;; ---- Uniservo Unit Decoding & Mounting -------------------------------------

(defun u1-tape-unit (n)
  "Decode instruction character N to Uniservo index 0..9 ('1'..'9' -> 0..8, '-' -> 9), or -1."
  (declare (type (unsigned-byte 8) n))
  (cond ((and (>= n 4) (<= n 12)) (- n 4))  ; excess-3 '1'(4)..'9'(12) -> 0..8
        ((= n +cminus+) 9)                  ; '-' -> unit 10 (index 9)
        (t -1)))

(defun u1-tape-mount (cpu unit blocks)
  "Mount tape on Uniservo UNIT (0..9) with BLOCKS valid 60-word blocks, positioned at block 0."
  (declare (type univac cpu) (type (unsigned-byte 8) unit) (type (unsigned-byte 16) blocks))
  (when (< unit +u1-tape-units+)
    (setf (aref (univac-tape-mounted cpu) unit) 1
          (aref (univac-tape-interlock cpu) unit) 0
          (aref (univac-tape-pos cpu) unit) 0
          (aref (univac-tape-len cpu) unit) (min blocks +u1-tape-max-blocks+)
          (aref (univac-tape-density cpu) unit) 0
          (aref (univac-tape-dir cpu) unit) 0))
  nil)

(defun u1-tape-unmount (cpu unit)
  "Unmount Uniservo UNIT (0..9)."
  (declare (type univac cpu) (type (unsigned-byte 8) unit))
  (when (< unit +u1-tape-units+)
    (setf (aref (univac-tape-mounted cpu) unit) 0
          (aref (univac-tape-interlock cpu) unit) 0
          (aref (univac-tape-pos cpu) unit) 0))
  nil)

(defun u1-tape-clear-interlock (cpu unit)
  "Operator clears rewind-interlock on Uniservo UNIT (0..9)."
  (declare (type univac cpu) (type (unsigned-byte 8) unit))
  (when (< unit +u1-tape-units+)
    (setf (aref (univac-tape-interlock cpu) unit) 0))
  nil)

;;; ---- Uniservo Channel Operations (1n, 2n, 3nm, 4nm, 5nm, 6n, 7nm, 8n) ------

(defun u1-tape-ready-p (cpu unit insn)
  "Verify UNIT is valid (0..9), mounted, and not interlocked; raises :tape-error and returns 0 if not."
  (declare (type univac cpu) (type (signed-byte 8) unit) (type (unsigned-byte 64) insn))
  (if (or (< unit 0) (>= unit +u1-tape-units+)
          (= (aref (univac-tape-mounted cpu) unit) 0)
          (/= (aref (univac-tape-interlock cpu) unit) 0))
      (progn (with-isa (univac1) (raise :tape-error :address insn)) 0)
      1))

(defun u1-tape-read-fwd (cpu n insn)
  "1n / 3nm tail: Read 60-word block forward from Uniservo N into rI and advance position."
  (declare (type univac cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 64) insn))
  (let ((u (u1-tape-unit n)))
    (declare (type (signed-byte 8) u))
    (when (= (u1-tape-ready-p cpu u insn) 0)
      (return-from u1-tape-read-fwd nil))
    (let ((pos (aref (univac-tape-pos cpu) u))
          (len (aref (univac-tape-len cpu) u)))
      (declare (type (unsigned-byte 16) pos len))
      (when (>= pos len)
        (with-isa (univac1) (raise :tape-error :address insn))
        (return-from u1-tape-read-fwd nil))
      (dotimes (i +u1-block-chars+)
        (setf (aref (univac-ri cpu) i) (u1-tape-get-char u pos i)))
      (setf (aref (univac-tape-pos cpu) u) (+ pos 1)
            (aref (univac-tape-dir cpu) u) 0)))
  nil)

(defun u1-tape-read-bwd (cpu n insn)
  "2n / 4nm tail: Read 60-word block backward from Uniservo N into rI (reversed char order, [U1-M54] p71)."
  (declare (type univac cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 64) insn))
  (let ((u (u1-tape-unit n)))
    (declare (type (signed-byte 8) u))
    (when (= (u1-tape-ready-p cpu u insn) 0)
      (return-from u1-tape-read-bwd nil))
    (let ((pos (aref (univac-tape-pos cpu) u)))
      (declare (type (unsigned-byte 16) pos))
      (when (= pos 0)
        (with-isa (univac1) (raise :tape-error :address insn))
        (return-from u1-tape-read-bwd nil))
      (let ((blk (- pos 1)))
        (declare (type (unsigned-byte 16) blk))
        (dotimes (i +u1-block-chars+)
          (setf (aref (univac-ri cpu) i) (u1-tape-get-char u blk (- (- +u1-block-chars+ 1) i))))
        (setf (aref (univac-tape-pos cpu) u) blk
              (aref (univac-tape-dir cpu) u) 1))))
  nil)

(defun u1-tape-write (cpu n addr density insn)
  "5nm (DENSITY=0 high) / 7nm (DENSITY=1 low): copy 60 words at ADDR..ADDR+59 -> rO -> Uniservo N."
  (declare (type univac cpu) (type (unsigned-byte 8) n density)
           (type (signed-byte 32) addr) (type (unsigned-byte 64) insn))
  (let ((u (u1-tape-unit n)))
    (declare (type (signed-byte 8) u))
    (when (= (u1-tape-ready-p cpu u insn) 0)
      (return-from u1-tape-write nil))
    (let ((pos (aref (univac-tape-pos cpu) u)))
      (declare (type (unsigned-byte 16) pos))
      (when (>= pos +u1-tape-max-blocks+)
        (with-isa (univac1) (raise :tape-error :address insn))
        (return-from u1-tape-write nil))
      ;; Stage 60 words into rO then commit to tape
      (dotimes (w 60)
        (let ((mw (mod (+ addr w) 1000)))
          (declare (type (unsigned-byte 16) mw))
          (dotimes (i 12)
            (let ((c (u1-get cpu mw i))
                  (idx (+ (* w 12) i)))
              (declare (type (unsigned-byte 8) c) (type (unsigned-byte 16) idx))
              (setf (aref (univac-ro cpu) idx) c)
              (u1-tape-put-char u pos idx c)))))
      (let ((npos (+ pos 1)))
        (declare (type (unsigned-byte 16) npos))
        (setf (aref (univac-tape-pos cpu) u) npos
              (aref (univac-tape-density cpu) u) density
              (aref (univac-tape-dir cpu) u) 0)
        (when (> npos (aref (univac-tape-len cpu) u))
          (setf (aref (univac-tape-len cpu) u) npos)))))
  nil)

(defun u1-tape-rewind (cpu n interlock insn)
  "6n (INTERLOCK=0) / 8n (INTERLOCK=1): rewind Uniservo N to block 0, optionally setting interlock."
  (declare (type univac cpu) (type (unsigned-byte 8) n interlock) (type (unsigned-byte 64) insn))
  (let ((u (u1-tape-unit n)))
    (declare (type (signed-byte 8) u))
    (if (or (< u 0) (>= u +u1-tape-units+) (= (aref (univac-tape-mounted cpu) u) 0))
        (with-isa (univac1) (raise :tape-error :address insn))
        (progn
          (setf (aref (univac-tape-pos cpu) u) 0
                (aref (univac-tape-dir cpu) u) 0)
          (when (/= interlock 0)
            (setf (aref (univac-tape-interlock cpu) u) 1)))))
  nil)

;;; ---- Supervisory Control Console: Keyboard (10m), Printer, Breakpoints -----

(defun u1-set-console (cpu bp-mask bp-comma q-mode t-mode ovf-stop check-stop one-op)
  "Configure Supervisory Control console switches ([U1-M54] PDF p14-18)."
  (declare (type univac cpu) (type (unsigned-byte 16) bp-mask)
           (type (unsigned-byte 8) bp-comma q-mode t-mode ovf-stop check-stop one-op))
  (setf (univac-bp-mask cpu) (logand bp-mask #x3FF)
        (univac-bp-comma cpu) (wrap 1 bp-comma)
        (univac-sw-q-mode cpu) q-mode
        (univac-sw-t-mode cpu) t-mode
        (univac-sw-ovf-stop cpu) (wrap 1 ovf-stop)
        (univac-sw-check-stop cpu) (wrap 1 check-stop)
        (univac-sw-one-op cpu) (wrap 1 one-op))
  nil)

(defun u1-kbd-feed (cpu w)
  "Push a 12-character word W (u1word) into the Supervisory Control keyboard queue (16-word ring).
Returns 1 if queued, 0 if full."
  (declare (type univac cpu) (type u1word w))
  (let ((hd (univac-kbd-hd cpu))
        (tl (univac-kbd-tl cpu)))
    (declare (type (unsigned-byte 32) hd tl))
    (if (>= (- tl hd) 16)
        0
        (let ((slot (* (logand tl 15) 12)))
          (declare (type (unsigned-byte 32) slot))
          (dotimes (i 12)
            (setf (aref (univac-kbd-buf cpu) (+ slot i)) (logand (aref w i) 63)))
          (setf (univac-kbd-tl cpu) (wrap 32 (+ tl 1)))
          1))))

(defun u1-sys-type-in (cpu addr insn)
  "10m: pop 12-character word from Supervisory Control keyboard queue into memory word ADDR."
  (declare (type univac cpu) (type (signed-byte 32) addr) (type (unsigned-byte 64) insn))
  (let ((hd (univac-kbd-hd cpu))
        (tl (univac-kbd-tl cpu)))
    (declare (type (unsigned-byte 32) hd tl))
    (if (= hd tl)
        (with-isa (univac1) (raise :console :address insn))
        (let ((slot (* (logand hd 15) 12)))
          (declare (type (unsigned-byte 32) slot))
          (dotimes (i 12)
            (u1-put cpu addr i (aref (univac-kbd-buf cpu) (+ slot i))))
          (setf (univac-kbd-hd cpu) (wrap 32 (+ hd 1))))))
  nil)

(defun u1-sys-print-char (cpu c)
  "Record character C in Supervisory Control printer ring buffer and emit via u1-print-char."
  (declare (type univac cpu) (type (unsigned-byte 8) c))
  (let ((idx (logand (univac-prt-len cpu) 255)))
    (declare (type (unsigned-byte 32) idx))
    (setf (aref (univac-prt-buf cpu) idx) (logand c 63)
          (univac-prt-len cpu) (wrap 32 (+ (univac-prt-len cpu) 1))))
  (u1-print-char cpu c)
  nil)

(defun u1-bp-hit-p (cpu n)
  "Non-zero when sys-mode != 0 and Supervisory Control breakpoint switch for digit N (0..9) is ON.
Consumes UNIVAC-BP-RESUME on resume from a breakpoint stop so the suspended Qnm/Tnm evaluates."
  (declare (type univac cpu) (type (unsigned-byte 8) n))
  (when (/= (univac-bp-resume cpu) 0)
    (setf (univac-bp-resume cpu) 0)
    (return-from u1-bp-hit-p 0))
  (if (= (univac-sys-mode cpu) 0)
      0
      (let ((d (u1-digit n)))
        (declare (type (signed-byte 8) d))
        (if (and (>= d 0) (<= d 9) (/= (logand (univac-bp-mask cpu) (ash 1 d)) 0))
            1
            0))))

(defun u1-check-word-parity (cpu w insn)
  "Verify 7-bit odd parity encoding on all 12 characters of word W (checks 6-bit range when sw-check-stop=1).
Returns 1 if valid, 0 if invalid (raises :check)."
  (declare (type univac cpu) (type u1word w) (type (unsigned-byte 64) insn))
  (when (and (/= (univac-sys-mode cpu) 0) (/= (univac-sw-check-stop cpu) 0))
    (dotimes (i 12)
      (let* ((c (aref w i))
             (chk (u1-check-bit c))
             (ones (+ (logcount (logand c 63)) chk)))
        (declare (type (unsigned-byte 8) c chk ones))
        (when (or (>= c 64) (= (logand ones 1) 0))
          (with-isa (univac1) (raise :check :address insn))
          (return-from u1-check-word-parity 0)))))
  1)

(defun univac1-continue (cpu)
  "Operator presses START after a breakpoint/stop/one-op halt:
- On +exc-breakpoint+, clears EXC and arms BP-RESUME without advancing HALF so the next step
  evaluates the suspended Qnm/Tnm conditional transfer (or ,m skip).
- On +exc-stop+ / +exc-one-op+, clears EXC and advances past the completed half."
  (declare (type univac cpu))
  (let ((e (univac-exc cpu)))
    (declare (type (unsigned-byte 8) e))
    (cond
      ((= e +exc-breakpoint+)
       (setf (univac-exc cpu) +exc-none+
             (univac-bp-resume cpu) 1))
      ((or (= e +exc-stop+) (= e +exc-one-op+))
       (setf (univac-exc cpu) +exc-none+)
       (if (= (univac-half cpu) 1)
           (setf (univac-half cpu) 2)
           (when (= (univac-half cpu) 2)
             (setf (univac-half cpu) 0)
             (when (= (univac-ovf cpu) 1)
               (setf (univac-ovf cpu) 0 (univac-ovfetch cpu) 1)))))))
  nil)

(defun univac1-reset-sys (cpu)
  "Reset UNIVAC I into full Supervisory Control & Uniservo system mode (CC = 0)."
  (declare (type univac cpu))
  (setf (univac-cc cpu) 0
        (univac-half cpu) 0
        (univac-ovf cpu) 0
        (univac-ovfetch cpu) 0
        (univac-exc cpu) +exc-none+
        (univac-bad cpu) 0
        (univac-sys-mode cpu) 1
        (univac-bp-mask cpu) 0
        (univac-bp-comma cpu) 0
        (univac-bp-resume cpu) 0
        (univac-sw-q-mode cpu) 0
        (univac-sw-t-mode cpu) 0
        (univac-sw-ovf-stop cpu) 0
        (univac-sw-check-stop cpu) 0
        (univac-sw-one-op cpu) 0
        (univac-kbd-hd cpu) 0
        (univac-kbd-tl cpu) 0
        (univac-prt-len cpu) 0)
  (dotimes (i 720)
    (setf (aref (univac-ri cpu) i) 0
          (aref (univac-ro cpu) i) 0))
  (dotimes (u +u1-tape-units+)
    (setf (aref (univac-tape-mounted cpu) u) 0
          (aref (univac-tape-interlock cpu) u) 0
          (aref (univac-tape-pos cpu) u) 0
          (aref (univac-tape-len cpu) u) 0
          (aref (univac-tape-density cpu) u) 0
          (aref (univac-tape-dir cpu) u) 0))
  nil)
