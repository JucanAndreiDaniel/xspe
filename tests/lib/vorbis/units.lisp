;;;; units.lisp - the parts of the Vorbis decoder and of the Ogg demultiplexer, each by itself, and each refusal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The expected values are [VORBIS1]'s: the codeword example of 3.2.1, the
;;;; equations of 9.2, the transform's definition (the direct sum, against
;;;; VB-IMDCT), and the conditions of 3 and 4 under which a stream cannot be
;;;; decoded. The header packets and the Ogg pages are written here.

(in-package :lib.vorbis)

(defconstant +w+ #x10000000)           ; the packet being written, wide
(defconstant +o+ #x20000000)           ; samples

(declaim (type u32 *bits*))
(defparameter *bits* 0)
(declaim (type vorbis-dec *vd*))
(defparameter *vd* (make-vorbis-dec))

;;; ---- writers -------------------------------------------------------------------

(defun put (v n)
  "append the N low bits of V to the packet, the first one the lowest (2.1)"
  (declare (type u64 v) (type u32 n))
  (dotimes (i n)
    (let ((byte (+ +w+ (ash *bits* -3))) (bit (logand *bits* 7)))
      (declare (type u64 byte) (type u32 bit))
      (when (= bit 0) (wmem-write 8 byte 0))
      (wmem-write 8 byte (logior (wmem-read 8 byte) (ash (logand (ash v (- i)) 1) bit)))
      (incf *bits*))))

(defun start () (setq *bits* 0))
(defun size () (ash (+ *bits* 7) -3))

(defun head (type)
  (declare (type u32 type))
  (start)
  (put type 8) (put #x62726F76 32) (put #x7369 16))   ; "vorbis"

(defun say-code (what r)
  (declare (type s32 r))
  (host-write-string what)
  (if (< r 0)
      (progn (host-write-string " -") (host-write-udec (- r)))
      (progn (host-write-string " ") (host-write-udec r)))
  (host-newline))

(defun say-ok (what good)
  (declare (type u32 good))
  (host-write-string what)
  (host-write-string (if (= good 1) " ok" " WRONG"))
  (host-newline))

;;; ---- the transform and the window ----------------------------------------------

(defun check-imdct (n)
  (declare (type u32 n))
  (let* ((im (vd-imdct *vd*))
         (x (vd-x *vd*))
         (m (ash n -1))
         (worst 0d0)
         (scale 0d0)
         (seed 12345))
    (declare (type u32 m seed) (type double-float worst scale))
    (vb-imdct-setup im 0 n)
    (dotimes (k m)
      (setq seed (wrap 32 (+ (* seed 1103515245) 12345)))
      (setf (aref x k) (- (/ (float (ash seed -16) 1.0) 32768.0) 1.0)))
    (vb-imdct im 0 x 0)
    (dotimes (i n)
      (let ((sum 0d0))
        (declare (type double-float sum))
        ;; the angle is pi/(2M) * (2i + 1 + M) (2k + 1) / 2, reduced modulo 8M in integers
        (dotimes (k m)
          (let ((turn (mod (* (+ (* 2 i) 1 m) (+ (* 2 k) 1)) (* 8 m))))
            (declare (type u32 turn))
            (incf sum (* (float (aref x k) 1d0) (cos (/ (* pi (float turn 1d0)) (float (* 4 m) 1d0)))))))
        (setq worst (max worst (abs (- sum (float (aref (im-out im) i) 1d0)))))
        (setq scale (max scale (abs sum)))))
    (host-write-string "imdct ") (host-write-udec n)
    (say-ok " against the direct sum, within 1e-6 of its largest value" (if (< worst (* 1d-6 scale)) 1 0))
    ;; the slopes of the two halves of a lap add to 1 in power (Princen and Bradley)
    (let ((bad 0))
      (declare (type u32 bad))
      (dotimes (i m)
        (let ((a (aref (im-slope im) i)) (b (aref (im-slope im) (- m 1 i))))
          (declare (type single-float a b))
          (when (> (abs (- (+ (* a a) (* b b)) 1.0)) 1.0e-6) (incf bad))))
      (host-write-string "slope ") (host-write-udec n) (say-ok " squares add to 1" (if (= bad 0) 1 0)))))

;;; ---- codebooks and helpers -----------------------------------------------------

(declaim (type (simple-array (unsigned-byte 8) (8)) *example*))
(defvar *example* (make-array 8 :element-type '(unsigned-byte 8) :initial-contents '(2 4 4 4 4 2 3 3)))

(defun codewords (n)
  "assign the codewords of the N lengths already in the lengths array -> the used entries, or -1"
  (declare (type u32 n))
  (vb-codewords (vd-books *vd*) n 0))

(defun lengths (n a b c d)
  "the first N of A B C D as the lengths"
  (declare (type u32 n a b c d))
  (let ((v (bk-lengths (vd-books *vd*))))
    (setf (aref v 0) a (aref v 1) b (aref v 2) c (aref v 3) d))
  (codewords n))

(defun check-codebooks ()
  (let ((bk (vd-books *vd*)))
    (dotimes (i 8) (setf (aref (bk-lengths bk) i) (aref *example* i)))
    (say-code "codewords of the example of 3.2.1:" (codewords 8))
    (dotimes (i 8)
      (host-write-string "  entry ") (host-write-udec i) (host-write-string " ")
      (dotimes (b (aref (bk-len bk) i))
        (host-write-udec (ldb (byte 1 (- 31 b)) (aref (bk-code bk) i))))
      (host-newline)))
  (say-code "overpopulated tree:" (lengths 3 1 1 1 0))
  (say-code "underpopulated tree:" (lengths 3 1 2 0 0))
  (say-code "single entry of length 1:" (lengths 3 0 1 0 0))
  (say-code "single entry of length 2:" (lengths 3 0 2 0 0))
  (say-ok "float32: -3 * 2^-2" (if (= (vb-float32 (logior #x80000000 (ash (- 788 2) 21) 3)) -0.75) 1 0))
  (say-ok "float32: 5 * 2^4" (if (= (vb-float32 (logior (ash (+ 788 4) 21) 5)) 80.0) 1 0))
  (say-code "lookup1_values 81 4:" (vb-lookup1-values 81 4))
  (say-code "lookup1_values 80 4:" (vb-lookup1-values 80 4))
  (say-code "lookup1_values 16777215 1:" (vb-lookup1-values 16777215 1))
  (say-code "lookup1_values 7 24:" (vb-lookup1-values 7 24)))

(defun book (lookup seqp)
  "write a book of 4 entries of 2 bits each with dimension 2, lookup type LOOKUP: multiplicands 1 2 (type 1) or
1 to 8 (type 2), minimum -1, delta 0.5"
  (declare (type u32 lookup seqp))
  (put #x564342 24) (put 2 16) (put 4 24)
  (put 0 1) (put 0 1)
  (dotimes (i 4) (put 1 5))
  (put lookup 4)
  (put (logior #x80000000 (ash 788 21) 1) 32)   ; -1
  (put (logior (ash 787 21) 1) 32)              ; 0.5
  (put 3 4) (put seqp 1)
  (dotimes (i (if (= lookup 1) 2 8)) (put (+ i 1) 4)))

(defun check-vq (lookup seqp)
  (declare (type u32 lookup seqp))
  (let ((br (vd-br *vd*))
        (bk (vd-books *vd*)))
    (start) (book lookup seqp)
    (br-start br +w+ (size))
    (setf (bk-count bk) 1 (bk-used-total bk) 0 (bk-mults-total bk) 0)
    (host-write-string "lookup ") (host-write-udec lookup) (host-write-string " sequence ") (host-write-udec seqp)
    (say-code " setup:" (vb-book-setup br bk 0))
    ;; each vector, its values in quarters
    (dotimes (e 4)
      (vb-unpack bk 0 e)
      (host-write-string "  entry ") (host-write-udec e) (host-write-string " is")
      (dotimes (i 2)
        (let ((q (floor (* 4.0 (aref (bk-vec bk) i)))))
          (declare (type s32 q))
          (host-write-string (if (< q 0) " -" " ")) (host-write-udec (abs q)) (host-write-string "/4")))
      (host-newline))))

(defun check-floor-lines ()
  (say-ok "render_point rising" (if (= (vb-render-point 0 10 16 42 5) 20) 1 0))
  (say-ok "render_point falling" (if (= (vb-render-point 0 42 16 10 5) 32) 1 0))
  (let ((x (vd-x *vd*)))
    (dotimes (i 8) (setf (aref x i) 1.0))
    (vb-render-line x 0 8 0 100 7 110)
    ;; dy 10 over 7: 100 101 102 104 105 107 108, and X is left at 7
    (let ((good 1))
      (declare (type u32 good))
      (dotimes (i 8)
        (let ((y (case i (0 100) (1 101) (2 102) (3 104) (4 105) (5 107) (6 108) (otherwise -1))))
          (declare (type s32 y))
          (unless (= (aref x i) (if (< y 0) 1.0 (aref *vb-inverse-db* y))) (setq good 0))))
      (say-ok "render_line" good))))

;;; ---- the headers ---------------------------------------------------------------

(defun ident (version channels rate e0 e1 framing)
  (declare (type u32 version channels rate e0 e1 framing))
  (head 1)
  (put version 32) (put channels 8) (put rate 32) (put 0 32) (put 0 32) (put 0 32)
  (put e0 4) (put e1 4) (put framing 1))

(defun comment ()
  (head 3) (put 0 32) (put 0 32) (put 1 1))

(defun setup-packet (fault)
  "a setup header: one codebook (lookup 1) and one of each configuration, mono. FAULT 1 to 12 puts one wrong value"
  (declare (type u32 fault))
  (head 5)
  (put 0 8)                              ; one codebook
  (if (= fault 1) (put #x564343 24) (put #x564342 24))
  (put 2 16) (put 4 24) (put 0 1) (put 0 1)
  (dotimes (i 4) (put (if (= fault 2) 0 1) 5))
  (put (if (= fault 3) 3 1) 4)
  (put 0 32) (put (logior (ash 787 21) 1) 32) (put 3 4) (put 0 1) (put 0 4) (put 1 4)
  (put 0 6) (put (if (= fault 4) 1 0) 16)
  (put 0 6)                              ; one floor, type 1
  (put (if (= fault 5) 2 1) 16)
  (put 1 5) (put 0 4)                    ; one partition of class 0
  (put 1 3) (put 0 2)                    ; of dimension 2, no subclasses
  (put (if (= fault 6) 9 1) 8)           ; its book 0
  (put 0 2) (put 5 4)                    ; multiplier 1, 5 range bits
  (put 8 5) (put (if (= fault 7) 8 16) 5)
  (put 0 6) (put (if (= fault 8) 3 1) 16)       ; one residue, type 1
  (put 0 24) (put 32 24) (put 15 24) (put 0 6)  ; 0 to 32, partitions of 16, one class
  (put (if (= fault 9) 5 0) 8)
  (put 1 3) (put 0 1) (put 0 8)                 ; pass 0 with book 0
  (put 0 6) (put (if (= fault 10) 1 0) 16)      ; one mapping
  (put 0 1) (put 0 1) (put 0 2)
  (put 0 8) (put 0 8) (put 0 8)
  (put 0 6)                              ; one mode
  (put 0 1) (put (if (= fault 11) 1 0) 16) (put 0 16) (put 0 8)
  (put (if (= fault 12) 0 1) 1))

;; a setup header of its own for each condition of the floors, residues, mappings and modes that SETUP-PACKET's
;; floor 1 and mono mapping cannot break. Without the condition the packet is a good one

(defun put-book (lookup)
  "a codebook of 4 entries of 2 bits with dimension 2; LOOKUP 1: with a value mapping"
  (declare (type u32 lookup))
  (put #x564342 24) (put 2 16) (put 4 24) (put 0 1) (put 0 1)
  (dotimes (i 4) (put 1 5))
  (put lookup 4)
  (when (= lookup 1)
    (put 0 32) (put (logior (ash 787 21) 1) 32) (put 3 4) (put 0 1) (put 0 4) (put 1 4)))

(defun put-floor0 (fault book)
  (declare (type u32 fault book))
  (put 0 16)
  (put (if (= fault 1) 0 2) 8) (put (if (= fault 2) 0 8000) 16) (put (if (= fault 3) 0 64) 16)
  (put (if (= fault 4) 33 8) 6) (put 20 8)
  (put 0 4) (put book 8))

(defun put-floor1 (fault)
  "fault 7: a master book that is not there; 8: 66 posts, all different"
  (declare (type u32 fault))
  (put 1 16)
  (let ((parts (if (= fault 8) 8 1)) (dim (if (= fault 8) 8 2)))
    (declare (type u32 parts dim))
    (put parts 5) (dotimes (i parts) (put 0 4))
    (put (- dim 1) 3) (put (if (= fault 7) 1 0) 2)
    (when (= fault 7) (put 9 8) (put 1 8))
    (put 1 8)
    (put 0 2) (put 7 4)
    (dotimes (i (* parts dim)) (put (+ i 1) 7))))

(defun put-residue (fault book)
  "fault 9: 3 classes need 9 entries of the class book of dimension 2, which has 4; 12: a partition of 15"
  (declare (type u32 fault book))
  (let ((classes (if (= fault 9) 3 1)))
    (declare (type u32 classes))
    (put 1 16)
    (put 0 24) (put 30 24) (put (if (= fault 12) 14 15) 24) (put (- classes 1) 6) (put 0 8)
    (dotimes (i classes) (put 1 3) (put 0 1))
    (dotimes (i classes) (put book 8))))

(defun put-mapping (fault)
  "three channels in two submaps, the first coupled to the second"
  (declare (type u32 fault))
  (put 0 16)
  (put 1 1) (put 1 4)
  (put 1 1) (put 0 8)
  (put (case fault (13 1) (14 3) (otherwise 0)) 2) (put (if (= fault 15) 3 1) 2)
  (put 0 2)
  (dotimes (i 3) (put (if (and (= fault 16) (= i 2)) 2 1) 4))
  (put 0 8) (put 0 8) (put 0 8)
  (put 0 8) (put (if (= fault 17) 1 0) 8) (put (if (= fault 18) 1 0) 8))

(defun parts-packet (fault books lookup floor0 book)
  "a setup header of BOOKS codebooks, the first with a value mapping and the others with one when LOOKUP is 1; a
floor of type 0 (FLOOR0 1) or 1 and a residue, whose book is BOOK; a mapping and a mode. FAULT 0 is a good one"
  (declare (type u32 fault books lookup floor0 book))
  (head 5)
  (put (- books 1) 8)
  (dotimes (i books) (put-book (if (= i 0) 1 lookup)))
  (put 0 6) (put 0 16)
  (put 0 6) (if (= floor0 1) (put-floor0 fault book) (put-floor1 fault))
  (put 0 6) (put-residue fault (if (= floor0 1) 0 book))
  (put 0 6) (put-mapping fault)
  (put 0 6) (put 0 1) (put 0 16) (put 0 16) (put (if (= fault 19) 1 0) 8)
  (put 1 1))

(defun feed ()
  (vorbis-header *vd* +w+ (size)))

(defun parts (what fault books lookup floor0 book)
  "say what the decoder makes of that header, for three channels"
  (declare (type u32 fault books lookup floor0 book))
  (vorbis-init *vd*)
  (ident 0 3 8000 6 7 1) (feed)
  (comment) (feed)
  (parts-packet fault books lookup floor0 book)
  (say-code what (feed)))

(defun check-parts ()
  ;; two books with a value mapping: the faults below that name a second book find it in the tables, though it is
  ;; of the header before, and only its number can refuse it
  (parts "floor 0, two books:" 0 2 1 1 1)
  (parts "  order 0:" 1 1 1 1 0)
  (parts "  rate 0:" 2 1 1 1 0)
  (parts "  bark map of 0:" 3 1 1 1 0)
  (parts "  amplitude of 33 bits:" 4 1 1 1 0)
  (parts "  a book that is not there:" 5 1 1 1 1)
  (parts "  a book without values:" 6 2 0 1 1)
  (parts "floor 1, two books:" 0 2 1 0 1)
  (parts "  a master book that is not there:" 7 1 1 0 0)
  (parts "  66 posts:" 8 1 1 0 0)
  (parts "residue, more classes than its class book tells apart:" 9 1 1 0 0)
  (parts "  a good one with two books again:" 0 2 1 0 1)
  (parts "  a book that is not there:" 10 1 1 0 1)
  (parts "  a book without values:" 11 2 0 0 1)
  (parts "  a partition that is not a whole number of vectors:" 12 1 1 0 0)
  (parts "mapping, a channel coupled to itself:" 13 1 1 0 0)
  (parts "  a magnitude channel that is not there:" 14 1 1 0 0)
  (parts "  an angle channel that is not there:" 15 1 1 0 0)
  (parts "  a submap that is not there:" 16 1 1 0 0)
  (parts "  a floor that is not there:" 17 1 1 0 0)
  (parts "  a residue that is not there:" 18 1 1 0 0)
  (parts "mode, a mapping that is not there:" 19 1 1 0 0))

(defun headers ()
  "the three good headers, mono with blocks of 64 and 128"
  (vorbis-init *vd*)
  (ident 0 1 8000 6 7 1) (feed)
  (comment) (feed)
  (setup-packet 0) (feed))

(defun refuse-ident (what version channels rate e0 e1 framing)
  (declare (type u32 version channels rate e0 e1 framing))
  (vorbis-init *vd*)
  (ident version channels rate e0 e1 framing)
  (say-code what (feed)))

(defun check-headers ()
  (refuse-ident "identification:" 0 1 8000 6 7 1)
  (refuse-ident "version 1:" 1 1 8000 6 7 1)
  (refuse-ident "no channels:" 0 0 8000 6 7 1)
  (refuse-ident "nine channels:" 0 9 8000 6 7 1)
  (refuse-ident "no rate:" 0 1 0 6 7 1)
  (refuse-ident "block of 32:" 0 1 8000 5 7 1)
  (refuse-ident "block of 16384:" 0 1 8000 6 14 1)
  (refuse-ident "short block above long:" 0 1 8000 8 7 1)
  (refuse-ident "no framing bit:" 0 1 8000 6 7 0)
  (vorbis-init *vd*)
  (comment)
  (say-code "comments first:" (feed))
  (vorbis-init *vd*)
  (ident 0 1 8000 6 7 1)
  (say-code "identification cut short:" (vorbis-header *vd* +w+ 20))
  (let ((top *stage-top*))
    (declare (type u32 top))
    (say-code "three headers:" (headers))
    (say-ok "  they take no staging memory" (if (= *stage-top* top) 1 0)))
  (say-code "a fourth:" (feed))
  (dotimes (f 12)
    (vorbis-init *vd*)
    (ident 0 1 8000 6 7 1) (feed)
    (comment) (feed)
    (setup-packet (+ f 1))
    (host-write-string "setup fault ") (host-write-udec (+ f 1))
    (say-code ":" (feed)))
  (check-parts)
  ;; the setup header cut at every byte before its end
  (let ((refused 0) (cuts 0))
    (declare (type u32 refused cuts))
    (setup-packet 0)
    (setq cuts (size))
    (dotimes (n cuts)
      (vorbis-init *vd*)
      (ident 0 1 8000 6 7 1) (feed)
      (comment) (feed)
      (setup-packet 0)
      (when (< (vorbis-header *vd* +w+ n) 0) (incf refused)))
    (say-ok "the setup header cut at any byte is refused" (if (= refused cuts) 1 0))))

(defun audio (max)
  (declare (type u32 max))
  (vorbis-decode *vd* +w+ (size) -1 0 +o+ max +vorbis-s16+))

(defun check-audio ()
  (vorbis-init *vd*)
  (start) (put 0 8)
  (say-code "audio before the headers:" (audio 8192))
  (headers)
  (start)
  (say-code "an empty packet:" (audio 8192))
  (start) (put 1 8)
  (say-code "a header packet:" (audio 8192))
  (start) (put 0 8)
  (say-code "the first packet gives no samples:" (audio 0))
  (say-code "the second packet, no room:" (audio 31))
  (say-code "the second packet:" (audio 32))
  ;; a floor that is on but cut short is unused (4.3.2)
  (start) (put 0 1) (put 1 1) (put 100 4)
  (say-code "a packet cut inside its floor:" (audio 32)))

(defun at (granule eos)
  "an audio packet of the headers above (32 samples after the first) with its page's position"
  (declare (type s64 granule) (type u32 eos))
  (start) (put 0 8)
  (vorbis-decode *vd* +w+ (size) granule eos +o+ 8192 +vorbis-s16+))

(defun check-position ()
  "Appendix A.2: the positions cut the start of a stream or its end"
  (headers)
  (at -1 0)
  (say-code "position 20 after 32 samples cuts the start, leaving:" (at 20 0))
  (say-code "  the next:" (at -1 0))
  (say-code "  the last, ending at 60:" (at 60 1))
  (headers)
  (at -1 0)
  (say-code "position 100 after 32 samples is a later start:" (at 100 0))
  (say-code "  the last, ending at 101:" (at 101 1))
  (headers)
  (at -1 0)
  (say-code "one page that is first and last, at 5, cuts the end:" (at 5 1))
  (headers)
  (at -1 0)
  (say-code "after a lost packet, none:" (progn (vorbis-restart *vd*) (at -1 0)))
  (say-code "  then:" (at 1000 0))
  ;; positions that no stream has, as a changed page can hold: taken as none
  (headers)
  (at -1 0)
  (say-code "position -2^63 cuts nothing:" (at (- (ash 1 63)) 0))
  (say-code "  nor at the end of the stream:" (at (- (ash 1 63)) 1))
  (headers)
  (at -1 0)
  (say-code "position 2^63 - 1:" (at (- (ash 1 63) 1) 0))
  (say-code "  the next:" (at -1 0))
  (say-code "  the last, ending at 70:" (at 70 1)))

;;; ---- Ogg -----------------------------------------------------------------------

(declaim (type u32 *page* *file*))
(defparameter *file* 0)
(defparameter *page* 0)

(defun page (flags serial seq granule segments len byte)
  "append a page of SEGMENTS segments that hold LEN bytes of BYTE; 255-byte segments but the last"
  (declare (type u32 flags serial seq granule segments len byte))
  (let ((at *page*))
    (declare (type u32 at))
    (mem-write 32 at #x5367674F :le) (mem-write 8 (+ at 4) 0) (mem-write 8 (+ at 5) flags)
    (mem-write 64 (+ at 6) granule :le) (mem-write 32 (+ at 14) serial :le) (mem-write 32 (+ at 18) seq :le)
    (mem-write 8 (+ at 26) segments)
    (dotimes (i segments)
      (mem-write 8 (+ at 27 i) (if (< (+ i 1) segments) 255 (- len (* 255 i)))))
    (dotimes (i len) (mem-write 8 (+ at 27 segments i) byte))
    (mem-write 32 (+ at 22) (ogg-page-crc at (+ 27 segments len)) :le)
    (setq *page* (+ at 27 segments len))))

(declaim (type ogg *og*))
(defparameter *og* (make-ogg))

(defun packets (cap)
  "print every result of OGG-PACKET to the end"
  (declare (type u32 cap))
  (dotimes (i 20)
    (let ((r (ogg-packet *og* +w+ cap)))
      (declare (type s32 r))
      (cond ((< r 0)
             (say-code "  result" r)
             (when (or (= r +ogg-end+) (= r +ogg-e-truncated+)) (return)))
            (t (host-write-string "  packet of ") (host-write-udec r)
               (host-write-string " bytes of ") (host-write-udec (wmem-read 8 +w+))
               (host-write-string " bos ") (host-write-udec (og-pkt-bos *og*))
               (host-write-string " eos ") (host-write-udec (og-pkt-eos *og*))
               (if (< (og-pkt-granule *og*) 0)
                   (host-write-string " no granule")
                   (progn (host-write-string " granule ") (host-write-udec (og-pkt-granule *og*))))
               (host-newline))))))

(defun begin () (setq *page* *file*))
(defun opened () (ogg-open *og* *file* (- *page* *file*)))

(defun check-ogg ()
  (setq *file* (stage-alloc #x10000))
  ;; the CRC of RFC 3533's polynomial: "123456789" with no inversion is 89A1897F
  (dotimes (i 9) (mem-write 8 (+ *file* i) (+ 49 i)))
  (say-ok "crc" (if (= (lib::ogg-crc-bytes *file* 9 0) #x89A1897F) 1 0))
  (host-write-string "one stream, a packet across two pages, the last page:") (host-newline)
  (begin)
  (page 2 7 0 0 1 30 1)
  (page 0 7 1 0 2 510 2)                 ; ends in a 255-byte segment: the packet goes on
  (page 5 7 2 500 1 10 2)
  (opened) (packets 4096)
  (host-write-string "a packet longer than the buffer:") (host-newline)
  (opened) (packets 100)
  (host-write-string "a changed byte:") (host-newline)
  (mem-write 8 (+ *file* 100) 99)
  (opened) (packets 4096)
  (host-write-string "a page that is missing:") (host-newline)
  (begin)
  (page 2 7 0 0 1 30 1)
  (page 0 7 2 64 1 20 3)
  (page 4 7 3 128 1 20 4)
  (opened) (packets 4096)
  (host-write-string "cut inside the last page:") (host-newline)
  (ogg-open *og* *file* (- *page* *file* 3)) (packets 4096)
  (host-write-string "two streams multiplexed, then one chained:") (host-newline)
  (begin)
  (page 2 7 0 0 1 30 1)
  (page 2 8 0 0 1 31 8)
  (page 4 7 1 64 1 20 3)
  (page 4 8 1 99 1 21 9)
  (page 2 9 0 0 1 22 5)
  (page 4 9 1 77 1 23 6)
  (opened) (packets 4096)
  (host-write-string "the first stream refused:") (host-newline)
  (opened)
  (say-code "  its first packet" (ogg-packet *og* +w+ 4096))
  (ogg-reject *og*)
  (packets 4096)
  (host-write-string "a stream that lost its last page, then another:") (host-newline)
  (begin)
  (page 2 7 0 0 1 30 1)
  (page 0 7 1 64 1 20 3)
  (page 2 9 0 0 1 22 5)
  (page 4 9 1 77 1 23 6)
  (opened) (packets 4096))

(defun run ()
  (let ((n 64))
    (declare (type u32 n))
    (dotimes (i 8) (check-imdct n) (setq n (* 2 n))))
  (check-codebooks)
  (check-vq 1 0)
  (check-vq 2 0)
  (check-vq 2 1)
  (check-floor-lines)
  (check-headers)
  (check-audio)
  (check-position)
  (check-ogg))

(define-entry main "main" ()
  (host-wmem-reserve 39)
  (run))

#-ctil (main)
