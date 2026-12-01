;;;; present.lisp - the PS3's RSX events to the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The RSX (src/isa/rsx/state.lisp) calls (rsx-event rsx kind) after each
;;;; clear, draw and flip; on the PS3 the presenter (src/present, with the
;;;; RSX's lowering src/isel/rsxvk*.lisp) is its consumer, so this defines
;;;; that function again over their entry points, and dumps the programs
;;;; draws use (--dump-programs).

(in-package :rsxvk)

(defun rsx-event (rsx kind)
  "the RSX's events while the presenter is open: clears and draws are
   recorded into the frame, a flip shows it"
  (declare (type rsx rsx) (type u8 kind))
  (when (= kind +rsx-event-draw+)
    (dump-programs rsx))
  (let ((p *present*) (skipped (pr-skipped *present*)))
    (declare (type u32 skipped))
    (when (= (pr-open p) 1)
      (cond ((= kind +rsx-event-clear+) (present-clear p (rsx-gfx rsx)))
            ((= kind +rsx-event-draw+) (present-draw p rsx))
            ((= kind +rsx-event-flip+) (present-flip p rsx))))
    (when (and (= kind +rsx-event-draw+) (< (rsx-flips rsx) *trace-until*))
      (trace-draw rsx (if (= skipped (pr-skipped p)) 0 1))))
  nil)

;;; ---- tracing draws (the control mode's trace N) -------------------------------------------------
;;; One line per draw of the frames before *TRACE-UNTIL*: the frame, the
;;; draw's serial, its programs, primitive and counts, and the state that
;;; decides whether and where it lands:
;;;   draw F S vp ID fp ADDR prim T n COUNT idx KIND first N voff N
;;;     cull C ff F z TEST WRITE CMP st TEST blend EN mask M at EN CMP
;;;     sc X Y W H view X Y W H color ADDR zeta ADDR t0 ADDR FMT a0 FMT STRIDE ADDR
;;;     attrs MASK vpn LENGTH HASH pos X Y Z W col R G B A [skipped]

(declaim (type u32 *trace-until*))
(defparameter *trace-until* 0)

(defun trace-dec (x)
  (declare (type s64 x))
  (host-write-string " ") (host-write-dec x))
(defun trace-hex (x)
  (declare (type u64 x))
  (host-write-string " ") (host-write-hex x 1))
(defun trace-f (x)
  "X rounded down to an integer"
  (declare (type single-float x))
  (trace-dec (if (and (< x 1.0e9) (> x -1.0e9)) (floor x) -999999999)))

;; The draw's first vertex through the vertex program's interpreter
;; (src/isa/rsx/vp.lisp): " pos X Y Z W", the clip position, X Y Z divided
;; by W, and " col R G B A", o[1], all in thousandths. Attributes of the
;; types F, UB, UB256, S1, S32K and SF are read; the others are 0.

(declaim (type shade *trace-shade*))
(defvar *trace-shade* (make-shade))

(defun trace-attribute (rsx sh i v)
  "attribute I of vertex V into input I of SH (missing components 0, 0, 0, 1)"
  (declare (type rsx rsx) (type shade sh) (type u8 i) (type u32 v))
  (let* ((gfx (rsx-gfx rsx)) (code (gs vertex-attribute i format))
         (type (ldb (byte 4 4) code)) (size (ldb (byte 4 0) code))
         (stride (gs vertex-binding i stride))
         (at (wrap 32 (+ (gs vertex-buffer i address) (if (= stride 0) 0 (* stride v))))))
    (dotimes (k 4)
      (setf (aref (sh-in sh) (+ (* 4 i) k))
            (if (>= k size)
                (if (= k 3) #x3F800000 0)
                (case type
                  (2 (mem-read 32 (+ at (* 4 k))))
                  (3 (bits16-f32 (mem-read 16 (+ at (* 2 k)))))
                  (4 (f32-bits (/ (float (mem-read 8 (+ at k)) 1.0) 255.0)))
                  (7 (f32-bits (float (mem-read 8 (+ at k)) 1.0)))
                  (1 (let ((x (mem-read 16 (+ at (* 2 k)))))
                       (f32-bits (/ (float (if (>= x #x8000) (- x #x10000) x) 1.0) 32767.0))))
                  (5 (let ((x (mem-read 16 (+ at (* 2 k)))))
                       (f32-bits (float (if (>= x #x8000) (- x #x10000) x) 1.0))))
                  (otherwise 0)))))
    nil))

(defun trace-position (rsx)
  (declare (type rsx rsx))
  (let* ((gfx (rsx-gfx rsx)) (sh *trace-shade*)
         (index (if (= (gs draw kind) (gfx-code draw-kind indexed))
                    (let ((a (wrap 32 (+ (gs index address)
                                         (* (gs draw first) (if (= (gs index type) (gfx-code index-type uint16)) 2 4))))))
                      (if (= (gs index type) (gfx-code index-type uint16)) (mem-read 16 a) (mem-read 32 a)))
                    (gs draw first)))
         (v (wrap 32 (+ index (gs draw vertex-offset)))))
    (shade-reset sh)
    (dotimes (i 16)
      (if (= (gs vertex-attribute i enable) 1)
          (trace-attribute rsx sh i v)
          (dotimes (k 4) (setf (aref (sh-in sh) (+ (* 4 i) k)) (aref (rsx-regs rsx) (+ (ash #x1C00 -2) (* 4 i) k))))))
    (dotimes (k 1872) (setf (aref (sh-const sh) k) (aref (rsx-constants rsx) k)))
    (setf (sh-branch-bits sh) (mreg NV4097_SET_TRANSFORM_BRANCH_BITS))
    (vp-run sh (rsx-program rsx) (ldb (byte 16 0) (gs program vertex)) 1000)
    (let ((w (bits-f32 (aref (sh-out sh) 3))))
      (host-write-string " pos")
      (dotimes (k 3)
        (trace-f (if (= w 0.0) 0.0 (* 1000.0 (/ (bits-f32 (aref (sh-out sh) k)) w)))))
      (trace-f (* 1000.0 w))
      (host-write-string " col")
      (dotimes (k 4) (trace-f (* 1000.0 (bits-f32 (aref (sh-out sh) (+ 4 k)))))))))

(defun trace-draw (rsx skipped)
  (declare (type rsx rsx) (type u8 skipped))
  (let ((gfx (rsx-gfx rsx)))
    (host-write-string "draw") (trace-dec (rsx-flips rsx)) (trace-dec (gs draw serial))
    (host-write-string " vp") (trace-hex (gs program vertex)) (host-write-string " fp") (trace-hex (gs program fragment))
    (host-write-string " prim") (trace-dec (gs primitive topology)) (host-write-string " n") (trace-dec (gs draw count))
    (host-write-string " idx") (trace-dec (gs draw kind)) (host-write-string " first") (trace-dec (gs draw first))
    (host-write-string " voff") (trace-dec (gs draw vertex-offset))
    (host-write-string " cull") (trace-dec (gs raster cull-mode)) (host-write-string " ff") (trace-dec (gs raster front-face))
    (host-write-string " z") (trace-dec (gs depth test)) (trace-dec (gs depth write)) (trace-dec (gs depth compare))
    (host-write-string " st") (trace-dec (gs stencil test))
    (host-write-string " blend") (trace-dec (gs blend 0 enable)) (host-write-string " mask") (trace-dec (gs blend 0 write-mask))
    (host-write-string " at") (trace-dec (gs alpha-test enable)) (trace-dec (gs alpha-test compare))
    (host-write-string " sc") (trace-dec (gs scissor 0 x)) (trace-dec (gs scissor 0 y))
    (trace-dec (gs scissor 0 width)) (trace-dec (gs scissor 0 height))
    (host-write-string " view") (trace-f (gs viewport 0 x)) (trace-f (gs viewport 0 y))
    (trace-f (gs viewport 0 width)) (trace-f (gs viewport 0 height))
    (host-write-string " color") (trace-hex (gs attachment 0 address))
    (host-write-string " zeta") (trace-hex (gs depth-attachment address))
    (host-write-string " t0") (trace-hex (gs texture 0 address)) (trace-hex (gs texture 0 format))
    (host-write-string " a0") (trace-hex (gs vertex-attribute 0 format)) (trace-dec (gs vertex-binding 0 stride))
    (trace-hex (gs vertex-buffer 0 address))
    (let ((m 0))
      (declare (type u32 m))
      (dotimes (i 16)
        (when (= (gs vertex-attribute i enable) 1) (setq m (logior m (ash 1 i)))))
      (host-write-string " attrs") (trace-hex m))
    (let* ((p (rsx-program rsx)) (start (ldb (byte 16 0) (gs program vertex)))
           (end (vertex-program-end rsx start)) (h #xCBF29CE484222325))
      (declare (type u64 h))
      (loop for i from (* 4 start) below (* 4 end) do
        (setq h (wrap 64 (* (logxor h (aref p i)) #x100000001B3))))
      (host-write-string " vpn") (trace-dec (- end start)) (trace-hex (ldb (byte 32 0) h)))
    (trace-position rsx)
    (when (= skipped 1) (host-write-string " skipped"))
    (host-newline)))

;;; ---- dumping the RSX programs a game uses -------------------------------------------------------
;;; With the platform setting RSX_DUMP (kit --dump-programs DIR), each
;;; vertex and fragment program is written once, when a draw first uses
;;; it, through host-rsx-dump-* (unix: DIR/vp-NNNN.txt, DIR/fp-NNNN.txt):
;;; a header line, then the words in hex, four (one instruction) a line.
;;;   vertex    "vp id <identity> start <slot> uploads <n>": the transform
;;;             program memory from the start slot to the first
;;;             instruction with the end bit (word 3, bit 0), at most 544
;;;   fragment  "fp address <guest address>": the words as they are in
;;;             memory (big-endian, 16-bit halves swapped), to the slot
;;;             with the end bit (bit 0 of the first word once its halves
;;;             are swapped back) and the constant slot after an
;;;             instruction that reads one (a source of type 2), at most 512
;;;   texture   "tx unit <u> address <guest address>" (DIR/tx-NNNN.txt): the
;;;             unit's OFFSET FORMAT ADDRESS CONTROL0 CONTROL1 FILTER
;;;             IMAGE_RECT BORDER_COLOR CONTROL3 registers, once per
;;;             address, format and size, for each enabled fragment unit
;;;             of a draw

;; KIND 0: begin vertex program ID, 1: fragment program ID (its address),
;; 2: only say whether dumping is on, 3: texture (ID: unit << 32 | address)
;; -> 0, or -1 when it is off
(defhost host-rsx-dump-open ((kind u32) (id u64)) s32
  -1)
(defhost host-rsx-dump-word ((w u32)) nil nil)
(defhost host-rsx-dump-close () nil nil)

(declaim (type (simple-array (unsigned-byte 64) (512)) *dump-seen*) (type u32 *dump-count*))
(defparameter *dump-seen* (make-array 512 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *dump-count* 0)

(defun dump-seen-p (key)
  "T when KEY was dumped already; else remember it"
  (declare (type u64 key))
  (dotimes (i *dump-count* nil)
    (when (= (aref *dump-seen* i) key) (return-from dump-seen-p t)))
  (when (< *dump-count* 512)
    (setf (aref *dump-seen* *dump-count*) key)
    (setq *dump-count* (+ *dump-count* 1)))
  nil)

(defun vertex-program-end (rsx start)
  "the slot after the last instruction of the vertex program from START"
  (declare (type rsx rsx) (type u32 start))
  (let ((p (rsx-program rsx)) (slot start))
    (declare (type u32 slot))
    (loop
      (when (>= slot 544) (return 544))
      (setq slot (+ slot 1))
      (when (logtest (aref p (- (* 4 slot) 1)) 1) (return slot)))))

(defun dump-vertex-program (rsx id)
  "dump the vertex program ID once per contents (a game uploads the same
   program again and again: the identity changes, the words do not)"
  (declare (type rsx rsx) (type u64 id))
  (let* ((p (rsx-program rsx)) (start (ldb (byte 16 0) id)) (end (vertex-program-end rsx start))
         (h #xCBF29CE484222325))
    (declare (type u64 h))
    (loop for i from (* 4 start) below (* 4 end) do
      (setq h (wrap 64 (* (logxor h (aref p i)) #x100000001B3))))
    (unless (or (dump-seen-p (logior h 1)) (< (host-rsx-dump-open 0 id) 0))
      (loop for i from (* 4 start) below (* 4 end) do (host-rsx-dump-word (aref p i)))
      (host-rsx-dump-close))))

(defun dump-fragment-program (address)
  (declare (type u64 address))
  (unless (or (= address 0) (dump-seen-p (logand address #xFFFFFFFE)) (< (host-rsx-dump-open 1 address) 0))
    (let ((slot 0) (a (wrap 32 address)))
      (declare (type u32 slot a))
      (loop
        (when (>= slot 512) (return))
        (let* ((at (wrap 32 (+ a (* 16 slot))))
               (w0 (mem-read 32 at)) (w1 (mem-read 32 (+ at 4)))
               (w2 (mem-read 32 (+ at 8))) (w3 (mem-read 32 (+ at 12)))
               (end (logbitp 16 w0))
               (op (logior (ldb (byte 6 8) w0) (ash (ldb (byte 1 15) w2) 6)))   ; halves swapped back
               (flow (or (= op #x3D) (= op #x3E) (and (>= op #x40) (<= op #x45))))
               (constant (and (not flow)
                              (or (= (ldb (byte 2 16) w1) 2) (= (ldb (byte 2 16) w2) 2)
                                  (= (ldb (byte 2 16) w3) 2)))))
          (host-rsx-dump-word w0) (host-rsx-dump-word w1) (host-rsx-dump-word w2) (host-rsx-dump-word w3)
          (setq slot (+ slot 1))
          (when constant
            (dotimes (k 4) (host-rsx-dump-word (mem-read 32 (+ a (* 16 slot) (* 4 k)))))
            (setq slot (+ slot 1)))
          (when end (return))))
      (host-rsx-dump-close))))

(defun dump-textures (rsx)
  "each enabled fragment unit's registers, once per address, format and size"
  (declare (type rsx rsx))
  (dotimes (u 16)
    (let ((format (mreg NV4097_SET_TEXTURE_FORMAT u)) (rect (mreg NV4097_SET_TEXTURE_IMAGE_RECT u))
          (offset (mreg NV4097_SET_TEXTURE_OFFSET u)))
      (when (and (logbitp 31 (mreg NV4097_SET_TEXTURE_CONTROL0 u))
                 (not (dump-seen-p (wrap 64 (logxor (ash (logxor offset (ash rect 7)) 2) (ash format 32) 2))))
                 (>= (host-rsx-dump-open 3 (logior (ash u 32) (gfx-ref (rsx-gfx rsx) texture u address))) 0))
        (host-rsx-dump-word offset) (host-rsx-dump-word format)
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_ADDRESS u))
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_CONTROL0 u))
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_CONTROL1 u))
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_FILTER u)) (host-rsx-dump-word rect)
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_BORDER_COLOR u))
        (host-rsx-dump-word (mreg NV4097_SET_TEXTURE_CONTROL3 u))
        (host-rsx-dump-close)))))

(declaim (type u8 *dump-on*))
(defparameter *dump-on* 0)            ; 0 not asked yet, 1 on, 2 off

(defun dump-programs (rsx)
  (declare (type rsx rsx))
  (when (= *dump-on* 0)
    (setq *dump-on* (if (= (host-rsx-dump-open 2 0) 0) 1 2)))
  (when (= *dump-on* 1)
   (let ((gfx (rsx-gfx rsx)))
    (dump-vertex-program rsx (gs program vertex))
    (dump-fragment-program (gs program fragment))
    (dump-textures rsx))))
