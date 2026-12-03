;; lowering: a decoder whose encoding bits all lie in one run of at most 12 bits dispatches once over that run
;; (decode-flat, src/core/isa.lisp); against the tree the same instructions gave before, built here with
;; *decode-flat* nil. A 16-bit ISA with overlapping encodings (the most specific wins, the first defined among
;; equals) over every word, and the SPU over every opcode with four patterns below it
(in-package :core)

(defstruct (flatcpu (:conc-name flatcpu-)) (x 0 :type (unsigned-byte 16)))
(defisa flat :width 16 :endian :big :state flatcpu)
(definsn flat wide     "0100 a:12" nil)
(definsn flat narrow   "01001010 a:8" nil)
(definsn flat narrower "0100101011 a:6" nil)
(definsn flat top      "1 a:15" nil)
(definsn flat topsub   "11110000 a:8" nil)
(definsn flat dupa     "0110 a:12" nil)
(definsn flat dupb     "0110 a:12" nil)
(definsn flat low      "0000000001 a:6" nil)
(definsn flat anyb     "0010 ............" nil)

(defmacro define-tree-decoder (name isa)
  "NAME decodes ISA through the tree, as every decoder did before the flat dispatch"
  (let ((*decode-flat* nil))
    (macroexpand-1 (list 'define-decoder name isa))))

(defmacro dispatch-width (isa flat)
  "-> the width of the first dispatch ISA's decoder makes, flat or as a tree"
  (let* ((*decode-flat* flat) (form (decode-tree (isa-insn-list isa) 0 #'insn-index -1)))
    (second (second (second form)))))            ; (case (ldb (byte W P) insn) ...)

(define-decoder flat-decode flat)
(define-tree-decoder flat-decode-tree flat)
(define-decoder spu-decode-flat isa.spu:spu)
(define-tree-decoder spu-decode-tree isa.spu:spu)

(defun say-count (label equal different)
  (declare (type (unsigned-byte 32) equal different))
  (host-write-string label) (host-write-string ": equal ") (host-write-udec equal)
  (host-write-string ", different ") (host-write-udec different) (host-newline))

(define-entry main "main" ()
  (host-write-string "first dispatch, flat and tree: test ISA ") (host-write-udec (dispatch-width flat t))
  (host-write-string " and ") (host-write-udec (dispatch-width flat nil))
  (host-write-string " bits, SPU ") (host-write-udec (dispatch-width isa.spu:spu t))
  (host-write-string " and ") (host-write-udec (dispatch-width isa.spu:spu nil)) (host-write-string " bits")
  (host-newline)
  (let ((eq 0) (ne 0))
    (declare (type (unsigned-byte 32) eq ne))
    (dotimes (w 65536)
      (if (= (flat-decode w) (flat-decode-tree w)) (setq eq (+ eq 1)) (setq ne (+ ne 1))))
    (say-count "test ISA, every word" eq ne))
  (macrolet ((show (&rest words)
               `(progn ,@(mapcar (lambda (w) `(progn (host-write-hex ,w 4) (host-write-string " ")
                                                      (host-write-dec (flat-decode ,w)) (host-newline)))
                                 words))))
    (show #x4000 #x4A00 #x4AC0 #x8000 #xF000 #x6000 #x0040 #x2FFF #x0000))
  (let ((eq 0) (ne 0) (known 0))
    (declare (type (unsigned-byte 32) eq ne known))
    (dotimes (op 2048)
      (dotimes (j 4)
        (let ((w (logior (ash op 21) (case j (0 0) (1 #x1FFFFF) (2 #x0A5A5A) (t #x155555)))))
          (if (= (spu-decode-flat w) (spu-decode-tree w)) (setq eq (+ eq 1)) (setq ne (+ ne 1)))
          (when (>= (spu-decode-flat w) 0) (setq known (+ known 1))))))
    (say-count "SPU, every opcode" eq ne)
    (host-write-string "SPU words that decode: ") (host-write-udec known) (host-newline))
  nil)
