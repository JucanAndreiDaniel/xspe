;; cellPngDec over PNGs this test makes: every colour type and depth, the
;; five filters, Adam7 with full and empty passes, tRNS, ancillary and
;; unknown chunks; stored and fixed-Huffman zlib streams split over several
;; IDATs. Each is decoded from memory and from a file, into RGBA and ARGB,
;; and compared pixel by pixel with the samples it was made from. Then each
;; refused input and its error code.

(in-package :sys.ps3.lv2)

(hle-reset)
(ref-fs-reset)
(defparameter *m* #x00600000)      ; parameters, handles, names
(defparameter *png* #x00800000)    ; the PNG file
(defparameter *out* #x00A00000)    ; the decoded image

;;; ---- bytes ----------------------------------------------------------------------------

(defun crc32-of (bytes)
  (let ((c #xFFFFFFFF))
    (dolist (b bytes)
      (setq c (logxor c b))
      (dotimes (k 8) (setq c (if (logbitp 0 c) (logxor (ash c -1) #xEDB88320) (ash c -1)))))
    (logxor c #xFFFFFFFF)))

(defun adler32-of (bytes)
  (let ((a 1) (b 0))
    (dolist (x bytes) (setq a (mod (+ a x) 65521) b (mod (+ b a) 65521)))
    (logior (ash b 16) a)))

(defun be32 (v) (list (ldb (byte 8 24) v) (ldb (byte 8 16) v) (ldb (byte 8 8) v) (ldb (byte 8 0) v)))
(defun be16 (v) (list (ldb (byte 8 8) v) (ldb (byte 8 0) v)))
(defun octets (s) (map 'list #'char-code s))

(defun chunk (type data &key bad-crc)
  "a chunk TYPE (4 letters) holding the bytes DATA"
  (let ((td (append (octets type) data)))
    (append (be32 (length data)) td (be32 (logxor (crc32-of td) (if bad-crc 1 0))))))

;;; ---- zlib streams ---------------------------------------------------------------------

(defun zlib-stored (bytes &optional (block 23))
  "BYTES in stored blocks of at most BLOCK bytes"
  (let ((out (list #x78 #x01)) (rest bytes))
    (loop
      (let* ((n (min block (length rest))) (last (= n (length rest))))
        (setq out (append out (list (if last 1 0)) (list (ldb (byte 8 0) n) (ldb (byte 8 8) n))
                          (list (ldb (byte 8 0) (logxor n #xFFFF)) (ldb (byte 8 8) (logxor n #xFFFF)))
                          (subseq rest 0 n))
              rest (nthcdr n rest))
        (when last (return))))
    (append out (be32 (adler32-of bytes)))))

(defun zlib-fixed (bytes)
  "BYTES in one fixed-Huffman block: literals, and runs of 3 to 10 copies of
   the byte before as matches at distance 1"
  (let ((out nil) (acc 0) (nacc 0))
    (labels ((bits (v n)                ; N bits of V, the lowest first
               (setq acc (logior acc (ash v nacc)) nacc (+ nacc n))
               (loop while (>= nacc 8) do
                 (push (ldb (byte 8 0) acc) out)
                 (setq acc (ash acc -8) nacc (- nacc 8))))
             (code (c n)                ; a Huffman code, its first bit the highest
               (dotimes (i n) (bits (ldb (byte 1 (- n 1 i)) c) 1)))
             (lit (b) (if (< b 144) (code (+ #x30 b) 8) (code (+ #x190 (- b 144)) 9))))
      (bits 1 1) (bits 1 2)             ; the last block, fixed codes
      (let ((v (coerce bytes 'vector)) (i 0))
        (loop while (< i (length v)) do
          (let ((run 0))
            (when (> i 0)
              (loop while (and (< run 10) (< (+ i run) (length v))
                               (= (aref v (+ i run)) (aref v (- i 1))))
                    do (incf run)))
            (if (>= run 3)
                (progn (code (- (+ 257 (- run 3)) 256) 7) (code 0 5) (incf i run))
                (progn (lit (aref v i)) (incf i))))))
      (code 0 7)                        ; end of block
      (when (> nacc 0) (bits 0 (- 8 nacc))))
    (append (list #x78 #x01) (nreverse out) (be32 (adler32-of bytes)))))

;;; ---- images ---------------------------------------------------------------------------

(defvar *seed* 12345)
(defun rnd (n) (setq *seed* (ldb (byte 31 0) (+ (* *seed* 1103515245) 12345))) (mod (ash *seed* -8) n))

(defun channels (ctype) (case ctype (0 1) (2 3) (3 1) (4 2) (6 4)))

;; an image: its header, its samples (a vector of per-pixel lists), PLTE and tRNS
(defstruct img w h ctype depth lace samples plte trns)

(defun make-test-image (w h ctype depth &key (lace 0) (plte-n 0) trns-n trns-at)
  "an image of random samples; PLTE-N palette entries; tRNS: TRNS-N palette
   alphas, or for grey and RGB the sample of the pixel at TRNS-AT (x y)"
  (let* ((ch (channels ctype)) (top (if (= ctype 3) plte-n (ash 1 depth)))
         (s (make-array (* w h))))
    (dotimes (i (* w h))
      (setf (aref s i) (loop repeat ch collect (rnd top))))
    (let ((im (make-img :w w :h h :ctype ctype :depth depth :lace lace :samples s)))
      (when (= ctype 3)
        (setf (img-plte im) (loop repeat plte-n collect (list (rnd 256) (rnd 256) (rnd 256)))))
      (cond (trns-n (setf (img-trns im) (loop repeat trns-n collect (rnd 256))))
            (trns-at
             (let ((v (aref s (+ (first trns-at) (* w (second trns-at))))))
               ;; a second pixel with that colour
               (setf (aref s (- (* w h) 1)) v)
               (setf (img-trns im) v))))
      im)))

(defun sample (im x y) (aref (img-samples im) (+ x (* y (img-w im)))))

(defun row-bytes (im xs y)
  "the bytes of row Y's pixels at columns XS, packed at the image's depth"
  (let ((d (img-depth im)) (out nil) (acc 0) (nacc 0))
    (dolist (x xs)
      (dolist (v (sample im x y))
        (cond ((= d 16) (setq out (append (reverse (be16 v)) out)))
              ((= d 8) (push v out))
              (t (setq acc (logior (ash acc d) v) nacc (+ nacc d))
                 (when (= nacc 8) (push acc out) (setq acc 0 nacc 0))))))
    (when (> nacc 0) (push (ash acc (- 8 nacc)) out))
    (nreverse out)))

(defun paeth (a b c)
  (let* ((p (- (+ a b) c)) (pa (abs (- p a))) (pb (abs (- p b))) (pc (abs (- p c))))
    (cond ((and (<= pa pb) (<= pa pc)) a) ((<= pb pc) b) (t c))))

(defun filter-row (f cur prev fb)
  "row CUR filtered with type F against the row before, PREV (NIL: none)"
  (let ((cv (coerce cur 'vector)) (pv (and prev (coerce prev 'vector))))
    (loop for i below (length cv)
          collect (let ((x (aref cv i)) (a (if (>= i fb) (aref cv (- i fb)) 0))
                        (b (if pv (aref pv i) 0)) (c (if (and pv (>= i fb)) (aref pv (- i fb)) 0)))
                    (ldb (byte 8 0) (- x (case f (0 0) (1 a) (2 b) (3 (floor (+ a b) 2)) (4 (paeth a b c)))))))))

(defparameter *passes*                  ; Adam7: x0 y0 dx dy
  '((0 0 8 8) (4 0 8 8) (0 4 4 8) (2 0 4 4) (0 2 2 4) (1 0 2 2) (0 1 1 2)))

(defun scanlines (im salt &optional bad-filter)
  "the filtered scanlines, the filter of each row (row + SALT) mod 5; BAD-FILTER
   puts that type on the last row"
  (let ((fb (max 1 (floor (* (channels (img-ctype im)) (img-depth im)) 8))) (out nil) (rows 0))
    (dolist (p (if (= (img-lace im) 1) *passes* '((0 0 1 1))))
      (destructuring-bind (x0 y0 dx dy) p
        (let ((xs (loop for x from x0 below (img-w im) by dx collect x)) (prev nil))
          (when xs
            (loop for y from y0 below (img-h im) by dy do
              (let* ((cur (row-bytes im xs y)) (f (mod (+ rows salt) 5)))
                (incf rows)
                (setq out (append out (list f) (filter-row f cur prev fb)) prev cur)))))))
    (when bad-filter
      ;; the last row's filter byte
      (let* ((xs (loop for x from 0 below (img-w im) collect x))
             (n (1+ (length (row-bytes im xs 0)))))
        (setf (nth (- (length out) n) out) bad-filter)))
    out))

(defun png-bytes (im &key (salt 0) (z :stored) (idat 13) extra-head extra-tail bad-filter no-iend)
  "the PNG file of IM: its zlib stream (Z :stored or :fixed) cut into IDATs
   of IDAT bytes; EXTRA-HEAD chunks right after IHDR, EXTRA-TAIL after the IDATs"
  (let* ((raw (scanlines im salt bad-filter))
         (zs (if (eq z :fixed) (zlib-fixed raw) (zlib-stored raw)))
         (idats (loop while zs
                      collect (let ((n (min idat (length zs))))
                                (prog1 (chunk "IDAT" (subseq zs 0 n)) (setq zs (nthcdr n zs))))))
         (ct (img-ctype im)) (tr (img-trns im)))
    (append '(#x89 #x50 #x4E #x47 #x0D #x0A #x1A #x0A)
            (chunk "IHDR" (append (be32 (img-w im)) (be32 (img-h im))
                                  (list (img-depth im) ct 0 0 (img-lace im))))
            (apply #'append extra-head)
            (when (img-plte im) (chunk "PLTE" (apply #'append (img-plte im))))
            (when tr (chunk "tRNS" (cond ((= ct 3) tr) ((= ct 0) (be16 (first tr)))
                                         (t (mapcan #'be16 tr)))))
            (apply #'append idats)
            (apply #'append extra-tail)
            (unless no-iend (chunk "IEND" nil)))))

(defun level (v d) (case d (16 (ash v -8)) (8 v) (4 (* v 17)) (2 (* v 85)) (1 (* v 255))))

(defun expected (im x y argb fixed)
  "pixel (X, Y) as the decoder must write it: a 32-bit word"
  (let* ((s (sample im x y)) (d (img-depth im)) (tr (img-trns im))
         (rgba (case (img-ctype im)
                 (0 (list (level (first s) d) (level (first s) d) (level (first s) d)
                          (if (and tr (equal s tr)) 0 255)))
                 (2 (list (level (first s) d) (level (second s) d) (level (third s) d)
                          (if (and tr (equal s tr)) 0 255)))
                 (3 (append (nth (first s) (img-plte im))
                            (list (if (< (first s) (length tr)) (nth (first s) tr) 255))))
                 (4 (list (level (first s) d) (level (first s) d) (level (first s) d) (level (second s) d)))
                 (6 (mapcar (lambda (v) (level v d)) s)))))
    (when fixed (setf (fourth rgba) fixed))
    (destructuring-bind (r g b a) rgba
      (if argb
          (logior (ash a 24) (ash r 16) (ash g 8) b)
          (logior (ash r 24) (ash g 16) (ash b 8) a)))))

;;; ---- the library's calls ----------------------------------------------------------

(defparameter *lib* (hle-module "cellPngDec"))
(defparameter *main-p* *m*)               ; CellPngDecMainHandle
(defparameter *sub-p* (+ *m* 4))          ; CellPngDecSubHandle
(defparameter *tin* (+ *m* #x10))         ; CellPngDecThreadInParam
(defparameter *tout* (+ *m* #x30))
(defparameter *src* (+ *m* #x40))         ; CellPngDecSrc
(defparameter *oinfo* (+ *m* #x60))
(defparameter *info* (+ *m* #x70))        ; CellPngDecInfo
(defparameter *inp* (+ *m* #x90))         ; CellPngDecInParam
(defparameter *outp* (+ *m* #xB0))        ; CellPngDecOutParam
(defparameter *ctrl* (+ *m* #xE0))        ; CellPngDecDataCtrlParam
(defparameter *dout* (+ *m* #xF0))        ; CellPngDecDataOutInfo
(defparameter *cmd* (+ *m* #x100))        ; the command word
(defparameter *name* (+ *m* #x200))       ; a file name

(defun pd (cpu name &rest args)
  (apply #'call cpu *lib* (compute-nid name) args)
  (r3 cpu))

(defun main-h () (mem-read 32 *main-p*))
(defun sub-h () (mem-read 32 *sub-p*))

(defun poke-bytes (ea bytes) (loop for b in bytes for i from 0 do (mem-write 8 (+ ea i) b)) (length bytes))

(defun set-src-buffer (n)
  (mem-write 32 *src* 1) (mem-write 32 (+ *src* 20) *png*) (mem-write 32 (+ *src* 24) n))

(defun set-src-file (path &optional (offset 0) (size 0))
  (poke-string *name* path)
  (mem-write 32 *src* 0) (mem-write 32 (+ *src* 4) *name*)
  (mem-write 64 (+ *src* 8) (ldb (byte 64 0) offset)) (mem-write 32 (+ *src* 16) size))

(defun set-in (&key (space 10) (depth 8) (pack 1) (mode 0) (sel 0) (alpha 255) (cmd 0))
  (mem-write 32 *inp* cmd) (mem-write 32 (+ *inp* 4) mode) (mem-write 32 (+ *inp* 8) space)
  (mem-write 32 (+ *inp* 12) depth) (mem-write 32 (+ *inp* 16) pack) (mem-write 32 (+ *inp* 20) sel)
  (mem-write 32 (+ *inp* 24) alpha))

(defun info-list ()
  (loop for k below 7 collect (mem-read 32 (+ *info* (* 4 k)))))

(defun mismatches (im pitch argb fixed flip)
  "the pixels of *OUT* that differ from IM's (and the first one), and the
   padding bytes between rows that were written"
  (let ((bad 0) (first nil) (pad 0))
    (dotimes (y (img-h im))
      (let ((row (+ *out* (* pitch (if flip (- (img-h im) 1 y) y)))))
        (dotimes (x (img-w im))
          (let ((got (mem-read 32 (+ row (* 4 x)))) (want (expected im x y argb fixed)))
            (unless (= got want)
              (incf bad)
              (unless first (setq first (list x y (hexs got) (hexs want)))))))
        (loop for i from (* 4 (img-w im)) below pitch
              do (unless (= (mem-read 8 (+ row i)) #xCD) (incf pad)))))
    (list bad first pad)))

(defun decode (cpu im bytes &key file argb fixed flip (pitch (* 4 (img-w im))))
  "IM's PNG BYTES decoded (from memory, or FILE): the results of Open,
   ReadHeader, SetParameter and DecodeData, then the comparison"
  (let ((n (poke-bytes *png* bytes)))
    (if file
        (progn (ref-fs-put file (map 'string #'code-char bytes)) (set-src-file file))
        (set-src-buffer n))
    (guest-fill *out* (* pitch (img-h im)) #xCD)
    (let* ((o (pd cpu "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*))
           (h (pd cpu "cellPngDecReadHeader" (main-h) (sub-h) *info*))
           (hdr (info-list)))
      (set-in :space (if argb 20 10) :mode (if flip 1 0) :sel (if fixed 1 0) :alpha (or fixed 255))
      (let ((s (pd cpu "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*)))
        (mem-write 64 *ctrl* pitch)
        (let ((d (pd cpu "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*))
              (st (mem-read 32 (+ *dout* 12))))
          (pd cpu "cellPngDecClose" (main-h) (sub-h))
          (list (list o h s d st)
                (list (img-w im) (img-h im) (channels (img-ctype im))
                      (case (img-ctype im) (0 1) (2 2) (3 4) (4 9) (6 10))
                      (img-depth im) (img-lace im))
                (subseq hdr 0 6)
                (mismatches im pitch argb fixed flip)))))))

(defun check-decode (label cpu im bytes &rest keys)
  (destructuring-bind (codes want-hdr hdr result) (apply #'decode cpu im bytes keys)
    (check label (list codes hdr result) (list (list 0 0 0 0 0) want-hdr (list 0 nil 0)))))

;;; ---- the decoder ------------------------------------------------------------------------

(defparameter *cpu* (make-cpu))
(guest-fill *tin* 28 0)
(mem-write 32 (+ *tin* 12) #x7000)        ; cbCtrlMallocFunc
(mem-write 32 (+ *tin* 20) #x7008)        ; cbCtrlFreeFunc
(check "create" (list (pd *cpu* "cellPngDecCreate" *main-p* *tin* *tout*) (hexs (mem-read 32 *tout*))
                      (/= (main-h) 0))
       (list cell_ok "00420000" t))

;;; ---- every colour type and depth, the five filters, memory and a file ---------------------

(dolist (c '((0 1) (0 2) (0 4) (0 8) (0 16) (2 8) (2 16) (3 1) (3 2) (3 4) (3 8) (4 8) (4 16) (6 8) (6 16)))
  (destructuring-bind (ct d) c
    (let* ((im (make-test-image 7 6 ct d :plte-n (if (= ct 3) (min 5 (ash 1 d)) 0)))
           (bytes (png-bytes im :salt d)))
      (check-decode (format nil "type ~D depth ~D, memory, RGBA" ct d) *cpu* im bytes)
      (check-decode (format nil "type ~D depth ~D, file, ARGB" ct d) *cpu* im bytes
                    :file "/dev_hdd0/game/TEST00000/USRDIR/i.png" :argb t))))

;; what the HLE holds once a file was read and the decoder made: it must not grow
(defparameter *sys-used* (arena-used-bytes *sys-arena*))

;;; ---- tRNS ----------------------------------------------------------------------------

(let ((g2 (make-test-image 7 6 0 2 :trns-at '(0 0)))
      (g8 (make-test-image 7 6 0 8 :trns-at '(3 2)))
      (g16 (make-test-image 7 6 0 16 :trns-at '(1 1)))
      (c8 (make-test-image 7 6 2 8 :trns-at '(2 0)))
      (c16 (make-test-image 7 6 2 16 :trns-at '(4 5)))
      (p4 (make-test-image 7 6 3 4 :plte-n 12 :trns-n 5)))
  (check-decode "tRNS grey 2-bit" *cpu* g2 (png-bytes g2))
  (check-decode "tRNS grey 8-bit" *cpu* g8 (png-bytes g8 :salt 1) :argb t)
  (check-decode "tRNS grey 16-bit" *cpu* g16 (png-bytes g16 :salt 2))
  (check-decode "tRNS RGB 8-bit" *cpu* c8 (png-bytes c8 :salt 3))
  (check-decode "tRNS RGB 16-bit" *cpu* c16 (png-bytes c16 :salt 4) :argb t)
  (check-decode "tRNS palette, 5 of 12 alphas" *cpu* p4 (png-bytes p4 :salt 0))
  (check-decode "tRNS palette, fixed alpha" *cpu* p4 (png-bytes p4) :fixed #x40 :argb t))

;;; ---- Adam7, fixed Huffman, flipped, a wider pitch, alpha replaced ----------------------------

(let ((a9 (make-test-image 9 9 6 8 :lace 1))
      (a3 (make-test-image 3 2 0 1 :lace 1))
      (a13 (make-test-image 13 11 3 4 :lace 1 :plte-n 16 :trns-n 16))
      (runs (make-test-image 11 7 2 8)))
  ;; long runs of one colour: matches at distance 1
  (dotimes (i 30) (setf (aref (img-samples runs) (+ 20 i)) '(9 9 9)))
  (check-decode "Adam7 9x9 RGBA 8-bit" *cpu* a9 (png-bytes a9))
  (check-decode "Adam7 3x2 grey 1-bit (empty passes)" *cpu* a3 (png-bytes a3 :salt 2) :argb t)
  (check-decode "Adam7 13x11 palette 4-bit, file" *cpu* a13 (png-bytes a13 :salt 1 :idat 7)
                :file "/dev_hdd0/a13.png")
  (check-decode "fixed Huffman with runs" *cpu* runs (png-bytes runs :z :fixed))
  (check-decode "fixed Huffman Adam7" *cpu* a9 (png-bytes a9 :z :fixed :salt 3) :argb t)
  (check-decode "bottom to top" *cpu* a9 (png-bytes a9) :flip t)
  (check-decode "pitch past the row" *cpu* runs (png-bytes runs) :pitch (+ 44 12) :argb t)
  (check-decode "alpha fixed over an alpha channel" *cpu* a9 (png-bytes a9) :fixed 0))

;; Paeth with b and c as near as each other (2a + b = 3c, b /= c): b wins;
;; a tie of a with b is impossible (it makes c exact)
(let ((pt (make-test-image 2 2 0 8)))
  (setf (aref (img-samples pt) 0) '(40) (aref (img-samples pt) 1) '(10)
        (aref (img-samples pt) 2) '(55) (aref (img-samples pt) 3) '(200))
  (check-decode "Paeth tie, b over c" *cpu* pt (png-bytes pt :salt 3)))

;;; ---- chunks: what ReadHeader and DecodeData report -----------------------------------------

(let* ((im (make-test-image 5 5 3 8 :plte-n 9 :trns-n 2))
       (bytes (png-bytes im :extra-head (list (chunk "gAMA" (be32 45455)) (chunk "tEXt" (octets "A b"))
                                             (chunk "prVt" '(1 2 3)) (chunk "pHYs" '(0 0 0 1 0 0 0 1 1)
                                                                             :bad-crc t))
                            :extra-tail (list (chunk "tIME" '(7 234 12 2 10 0 0))
                                              (chunk "zTXt" (append (octets "k") '(0 0)))))))
  (check-decode "chunks: decodes" *cpu* im bytes)
  (poke-bytes *png* bytes)
  (set-src-buffer (length bytes))
  (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*)
  (pd *cpu* "cellPngDecReadHeader" (main-h) (sub-h) *info*)
  ;; gAMA PLTE tRNS IDAT; the pHYs with a bad CRC is not counted
  (check "chunks before IDAT" (hexs (mem-read 32 (+ *info* 24))) (hexs (logior 1 8 16 #x8000)))
  (set-in)
  (pd *cpu* "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*)
  (check "out param" (list (mem-read 64 *outp*) (loop for k from 8 below 36 by 4 collect (mem-read 32 (+ *outp* k))))
         (list 20 (list 5 5 4 8 0 10 0)))
  (mem-write 64 *ctrl* 20)
  (pd *cpu* "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*)
  ;; and tIME after it; two texts; one unknown chunk
  (check "chunks, texts, unknown" (list (hexs (mem-read 32 *dout*)) (mem-read 32 (+ *dout* 4))
                                        (mem-read 32 (+ *dout* 8)) (mem-read 32 (+ *dout* 12)))
         (list (hexs (logior 1 8 16 #x200 #x8000)) 2 1 cell_pngdec_dec_status_finish))
  (pd *cpu* "cellPngDecClose" (main-h) (sub-h)))

;;; ---- refused ---------------------------------------------------------------------------

(defparameter *good* (make-test-image 4 3 6 8))
(defparameter *good-png* (png-bytes *good*))

(defun open-bytes (bytes)
  (set-src-buffer (poke-bytes *png* bytes))
  (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*))

(defun to-set (bytes)
  "open BYTES and set RGBA parameters -> SetParameter's result"
  (open-bytes bytes) (set-in)
  (pd *cpu* "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*))

(defun decode-result (bytes)
  "open, set and decode BYTES -> DecodeData's result and status; closes"
  (to-set bytes)
  (mem-write 64 *ctrl* 16)
  (prog1 (list (pd *cpu* "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*)
               (mem-read 32 (+ *dout* 12)))
    (pd *cpu* "cellPngDecClose" (main-h) (sub-h))))

(defun with-byte (bytes i v) (let ((c (copy-list bytes))) (setf (nth i c) v) c))

;; Create
(check "create, null handle" (pd *cpu* "cellPngDecCreate" 0 *tin* *tout*) cell_pngdec_error_arg)
(mem-write 32 *tin* 2)
(check "create, spuThreadEnable 2" (pd *cpu* "cellPngDecCreate" (+ *m* #x400) *tin* *tout*) cell_pngdec_error_arg)
(mem-write 32 *tin* 0)
(mem-write 32 (+ *tin* 20) 0)
(check "create, no free callback" (pd *cpu* "cellPngDecCreate" (+ *m* #x400) *tin* *tout*) cell_pngdec_error_arg)
(mem-write 32 (+ *tin* 20) #x7008)

;; Open
(check "open, no decoder" (progn (set-src-buffer 8) (pd *cpu* "cellPngDecOpen" #x1234 *sub-p* *src* *oinfo*))
       cell_pngdec_error_arg)
(mem-write 32 *src* 7)
(check "open, srcSelect 7" (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*) cell_pngdec_error_arg)
(set-src-file "/dev_hdd0/none.png")
(check "open, no such file" (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*) cell_pngdec_error_open_file)
(ref-fs-put "/dev_hdd0/two.png" (map 'string #'code-char (append '(1 2 3 4 5 6 7) *good-png*)))
(set-src-file "/dev_hdd0/two.png" 7 (length *good-png*))
(check "open, a file from an offset" (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*) cell_ok)
(pd *cpu* "cellPngDecClose" (main-h) (sub-h))
(set-src-file "/dev_hdd0/two.png" 3)
(check "open, an offset with no PNG" (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*)
       cell_pngdec_error_header)
(check "open, no signature" (open-bytes (with-byte *good-png* 1 0)) cell_pngdec_error_header)
(check "open, 5 bytes" (progn (set-src-buffer 5) (pd *cpu* "cellPngDecOpen" (main-h) *sub-p* *src* *oinfo*))
       cell_pngdec_error_header)
(check "open, IHDR CRC" (open-bytes (with-byte *good-png* 29 0)) cell_pngdec_error_header)
;; colour type 2 at depth 4, its CRC right
(check "open, RGB at depth 4"
       (open-bytes (append (subseq *good-png* 0 8)
                           (chunk "IHDR" (append (be32 4) (be32 3) (list 4 2 0 0 0)))
                           (nthcdr 33 *good-png*)))
       cell_pngdec_error_header)
(check "open, interlace 2"
       (open-bytes (append (subseq *good-png* 0 8)
                           (chunk "IHDR" (append (be32 4) (be32 3) (list 8 6 0 0 2)))
                           (nthcdr 33 *good-png*)))
       cell_pngdec_error_header)
(check "open, unknown critical chunk"
       (open-bytes (append (subseq *good-png* 0 33) (chunk "XYZW" '(1)) (nthcdr 33 *good-png*)))
       cell_pngdec_error_header)

;; SetParameter
(defun set-with (&rest keys)
  (open-bytes *good-png*)
  (apply #'set-in keys)
  (prog1 (pd *cpu* "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*)
    (pd *cpu* "cellPngDecClose" (main-h) (sub-h))))
(check "set, RGB output" (set-with :space 2) cell_pngdec_error_arg)
(check "set, grey output" (set-with :space 1) cell_pngdec_error_arg)
(check "set, 16-bit output" (set-with :depth 16) cell_pngdec_error_arg)
(check "set, packed pixels" (set-with :pack 0) cell_pngdec_error_arg)
(check "set, mode 2" (set-with :mode 2) cell_pngdec_error_arg)
(check "set, alpha 256" (set-with :sel 1 :alpha 256) cell_pngdec_error_arg)

;; DecodeData
(open-bytes *good-png*)
(mem-write 64 *ctrl* 16)
(check "decode before SetParameter" (list (pd *cpu* "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*)
                                          (mem-read 32 (+ *dout* 12)))
       (list cell_pngdec_error_seq cell_pngdec_dec_status_stop))
(set-in)
(pd *cpu* "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*)
(mem-write 64 *ctrl* 15)
(check "decode, pitch 15 for 16 bytes" (pd *cpu* "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*)
       cell_pngdec_error_arg)
(mem-write 32 *cmd* 1)
(set-in :cmd *cmd*)
(pd *cpu* "cellPngDecSetParameter" (main-h) (sub-h) *inp* *outp*)
(mem-write 64 *ctrl* 16)
(check "decode, commandPtr STOP" (list (pd *cpu* "cellPngDecDecodeData" (main-h) (sub-h) *out* *ctrl* *dout*)
                                       (mem-read 32 (+ *dout* 12)))
       (list cell_ok cell_pngdec_dec_status_stop))
(pd *cpu* "cellPngDecClose" (main-h) (sub-h))
(check "decode, no IEND" (decode-result (png-bytes *good* :no-iend t))
       (list cell_pngdec_error_stream_format cell_pngdec_dec_status_stop))
(check "decode, filter type 9" (decode-result (png-bytes *good* :bad-filter 9))
       (list cell_pngdec_error_stream_format cell_pngdec_dec_status_stop))
(let* ((z (zlib-stored (scanlines *good* 0)))
       (bad (with-byte z (- (length z) 1) (logxor 1 (car (last z))))))
  (check "decode, Adler-32" (decode-result (append (subseq *good-png* 0 33) (chunk "IDAT" bad) (chunk "IEND" nil)))
         (list cell_pngdec_error_stream_format cell_pngdec_dec_status_stop))
  (check "decode, scanlines cut short"
         (decode-result (append (subseq *good-png* 0 33) (chunk "IDAT" (zlib-stored (butlast (scanlines *good* 0) 4)))
                                (chunk "IEND" nil)))
         (list cell_pngdec_error_stream_format cell_pngdec_dec_status_stop)))
(let ((p (make-test-image 4 3 3 4 :plte-n 16)))
  (setf (img-plte p) (subseq (img-plte p) 0 3))
  (check "decode, index past PLTE" (decode-result (png-bytes p))
         (list cell_pngdec_error_stream_format cell_pngdec_dec_status_stop)))

;; Close, Destroy
(check "close, no stream" (pd *cpu* "cellPngDecClose" (main-h) (+ (main-h) 4)) cell_pngdec_error_arg)
(open-bytes *good-png*)
(open-bytes *good-png*)
(check "destroy with 2 streams open" (pd *cpu* "cellPngDecDestroy" (main-h)) cell_ok)
(check "destroyed" (pd *cpu* "cellPngDecDestroy" (main-h)) cell_pngdec_error_arg)
(check "stream of a destroyed decoder" (pd *cpu* "cellPngDecClose" (main-h) (sub-h)) cell_pngdec_error_arg)
(check "HLE memory given back" (arena-used-bytes *sys-arena*) *sys-used*)
