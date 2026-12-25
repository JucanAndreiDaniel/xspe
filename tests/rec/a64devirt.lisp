;; The guarded call (src/rec/guest.lisp, "the guarded call") on A64 recompiled onto x86-64: the fold of
;; tests/rec/a64devirtfold.lisp in the translator's first pass, over the classes of tests/rec/devirt.lisp (Base;
;; Derived : Base; Leaf : Derived; Other; Mix : Base, Other) laid out in the wide space. Three calls through a slot,
;; one of each decision: a constructor's vptr (proven), a known object's vptr seen when the block is translated
;; (guarded on the vptr), an object not known whose slot is the same function in every vtable that has it
;; (guarded on the slot). Each runs with the vtable the fold proved and, the block kept, with another vtable word
;; where one may be given: its first block alone (which of its two exits it left by: the direct one, through its
;; own cell, or the plain one, through the block's), then the rest; whole again, through the cells the first run
;; filled; one instruction at a time; each against the interpreter from the same state. Then the direct exit's cell
;; (guest.lisp, "the guarded call": pc-unique): the target's code gone and other code there (every block dropped, a
;; new block at the target, the exit's cell a new one), and a cell given out again while a direct exit lives (the
;; block that took it does not go in: every block dropped, cells from 0 again).
(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +vc-org+ #x100000
    "the image: code to #x101000, read-only data (type_infos, names, vtables) to #x103000, writable data to #x104000")
  (defparameter *vc-fns* '(:base-d0 :base-foo :base-bar :der-d0 :der-bar :leaf-d0 :leaf-bar :other-a :mix-d0
                           :mix-extra :mix-other-a))
  (defun vc-fn (f) (+ +vc-org+ (* 16 (1+ (position f *vc-fns*)))))
  (defun vc-word (name &rest fields) (apply #'isa-encode 'isa.a64::a64 name fields))

  (defun vc-image ()
    "the image's bytes (tests/rec/devirt.lisp's Itanium image with 8-byte pointers; each function a MOVZ X0 of its
     number + 1 and a RET; the three calls' code; the objects and a vtable in writable data) -> (values the bytes,
     the vtables' address points)"
    (let ((img (make-array 16384 :element-type '(unsigned-byte 8) :initial-element 0))
          (ro #x101000) (x1 #x103F00) (x2 #x103F40) (x3 #x103F80) (w 8)
          (names '(("4Base" . #x101800) ("7Derived" . #x101810) ("4Leaf" . #x101820) ("5Other" . #x101830)
                   ("3Mix" . #x101840)))
          (aps nil))
      (labels ((put (n a v) (dotimes (k n) (setf (aref img (+ (- a +vc-org+) k)) (ldb (byte 8 (* 8 k)) v))))
               (word (a v) (put w a v))
               (code (a words) (loop for x in words for k from 0 do (put 4 (+ a (* 4 k)) x)))
               (name (s) (cdr (assoc s names :test #'string=))))
        (dolist (n names) (loop for ch across (car n) for k from 0 do (put 1 (+ (cdr n) k) (char-code ch))))
        (let ((tb ro) (td (+ ro (* 2 w))) (tl (+ ro (* 5 w))) (to (+ ro (* 8 w))) (tm (+ ro (* 10 w)))
              (p (+ ro #x200)))
          ;; the type_infos: __class (x1), __si (x2), __vmi (x3) [ITANIUMCXX] 2.9.4
          (word tb x1) (word (+ tb w) (name "4Base"))
          (word td x2) (word (+ td w) (name "7Derived")) (word (+ td (* 2 w)) tb)
          (word tl x2) (word (+ tl w) (name "4Leaf")) (word (+ tl (* 2 w)) td)
          (word to x1) (word (+ to w) (name "5Other"))
          (word tm x3) (word (+ tm w) (name "3Mix"))
          (put 4 (+ tm (* 2 w)) 0) (put 4 (+ tm (* 2 w) 4) 2)
          (word (+ tm (* 2 w) 8) tb) (word (+ tm (* 3 w) 8) 2)
          (word (+ tm (* 4 w) 8) to) (word (+ tm (* 5 w) 8) (logior (ash w 8) 2))
          ;; the vtables, each [offset to top][type_info][slots], a 0 word after each group [ITANIUMCXX] 2.5.2
          (dolist (g (list (list tb 0 '(:base-d0 :base-foo :base-bar))
                           (list td 0 '(:der-d0 :base-foo :der-bar))
                           (list tl 0 '(:leaf-d0 :base-foo :leaf-bar))
                           (list to 0 '(:other-a))
                           (list tm 0 '(:mix-d0 :base-foo :base-bar :mix-extra))
                           (list tm (- w) '(:mix-other-a))
                           (list 0 0 '(:other-a :base-foo))))
            (word p (ldb (byte 64 0) (second g))) (word (+ p w) (first g))
            (push (+ p (* 2 w)) aps)
            (loop for f in (third g) for k from 0 do (word (+ p (* 2 w) (* k w)) (vc-fn f)))
            (setq p (+ p (* 2 w) (* w (length (third g))) w))))
        (setq aps (reverse aps))
        (loop for f in *vc-fns* for k from 1
              do (code (vc-fn f) (list (vc-word 'isa.a64::movz-64 :rd 0 :imm16 k :hw 0) (vc-word 'isa.a64::ret :rn 30))))
        (let ((der (nth 1 aps)) (obj2 #x103810))
          ;; a constructor's store of Derived's vptr in the object at x0, then the call through slot 1: proven
          (code #x100800 (list (vc-word 'isa.a64::movz-64 :rd 8 :imm16 (ldb (byte 16 0) der) :hw 0)
                               (vc-word 'isa.a64::movk-64 :rd 8 :imm16 (ldb (byte 16 16) der) :hw 1)
                               (vc-word 'isa.a64::str-64-uimm :rt 8 :rn 0 :imm12 0)
                               (vc-word 'isa.a64::ldr-64-uimm :rt 9 :rn 0 :imm12 0)
                               (vc-word 'isa.a64::ldr-64-uimm :rt 10 :rn 9 :imm12 1)
                               (vc-word 'isa.a64::blr :rn 10)
                               (vc-word 'isa.a64::brk :imm16 0)))
          ;; the object at a known address, its vptr seen when the block is translated, the call through slot 2
          (code #x100840 (list (vc-word 'isa.a64::movz-64 :rd 1 :imm16 (ldb (byte 16 0) obj2) :hw 0)
                               (vc-word 'isa.a64::movk-64 :rd 1 :imm16 (ldb (byte 16 16) obj2) :hw 1)
                               (vc-word 'isa.a64::ldr-64-uimm :rt 2 :rn 1 :imm12 0)
                               (vc-word 'isa.a64::ldr-64-uimm :rt 3 :rn 2 :imm12 2)
                               (vc-word 'isa.a64::blr :rn 3)
                               (vc-word 'isa.a64::brk :imm16 0)))
          ;; an object not known (x0), the call through slot 1, which every vtable that has it gives as Base's foo
          (code #x100880 (list (vc-word 'isa.a64::ldr-64-uimm :rt 4 :rn 0 :imm12 0)
                               (vc-word 'isa.a64::ldr-64-uimm :rt 5 :rn 4 :imm12 1)
                               (vc-word 'isa.a64::blr :rn 5)
                               (vc-word 'isa.a64::brk :imm16 0)))
          ;; writable data: the objects (the constructor's at #x103800, the known one, a Leaf, one whose vptr is a
          ;; vtable in writable data) and that vtable, whose slot 1 is Other's a
          (word obj2 (nth 2 aps))
          (word #x103820 (nth 2 aps))
          (word #x103830 #x103900)
          (word #x103900 (vc-fn :other-a)) (word #x103908 (vc-fn :other-a))))
      (values img aps))))

(defmacro define-vc-image ()
  (multiple-value-bind (img aps) (vc-image)
    `(progn
       (defconstant +vc-der-vt+ ,(nth 1 aps) "Derived's vtable")
       (defconstant +vc-leaf-vt+ ,(nth 2 aps) "Leaf's vtable")
       (defconstant +vc-leaf-bar+ ,(vc-fn :leaf-bar) "Leaf's bar, slot 2 of its vtable")
       (defconstant +vc-new-movz+ ,(vc-word 'isa.a64::movz-64 :rd 0 :imm16 77 :hw 0) "other code for Leaf's bar")
       (declaim (type (simple-array u8 (16384)) *vc-image*))
       (defparameter *vc-image* (make-array 16384 :element-type '(unsigned-byte 8)
                                                  :initial-contents ',(coerce img 'list))))))

(define-vc-image)

(defconstant +vc-none+ #xFFFFFFFFFFFFFFFF "no stop address")

(declaim (type isa.a64::a64 *a* *b*))
(defvar *a* (isa.a64::make-a64))
(defvar *b* (isa.a64::make-a64))

(defun vc-load ()
  "the image in the wide space, read by the RTTI reader"
  (dotimes (i 16384) (host-wmem-write8 (+ +vc-org+ i) (aref *vc-image* i)))
  (core::dvt-reset)
  (core::dvt-ranges #x100000 #x104000 #x101000 #x103000 #x100000 #x101000)
  (core::dvt-learn) (core::dvt-scan) (core::dvt-finish)
  nil)

(defun vc-init (cpu pc x0)
  "CPU at PC, X0 its first argument, every other register 0"
  (declare (type isa.a64::a64 cpu) (type u64 pc x0))
  (dotimes (i 32) (setf (aref (isa.a64::a64-x cpu) i) 0))
  (setf (aref (isa.a64::a64-x cpu) 0) x0
        (isa.a64::a64-nzcv cpu) 0 (isa.a64::a64-fpcr cpu) 0 (isa.a64::a64-fpsr cpu) 0
        (isa.a64::a64-pc cpu) pc (isa.a64::a64-npc cpu) pc (isa.a64::a64-exc cpu) 0
        (isa.a64::a64-excl-on cpu) 0)
  nil)

(defun vc-same-p (na nb)
  "the interpreter's NA instructions and state, *a*'s, those of the recompiled run, NB and *b*'s"
  (declare (type u32 na nb))
  (let ((ok (and (= na nb) (= (isa.a64::a64-nzcv *a*) (isa.a64::a64-nzcv *b*))
                 (= (isa.a64::a64-pc *a*) (isa.a64::a64-pc *b*)) (= (isa.a64::a64-npc *a*) (isa.a64::a64-npc *b*))
                 (= (isa.a64::a64-exc *a*) (isa.a64::a64-exc *b*)))))
    (dotimes (i 32)
      (unless (= (aref (isa.a64::a64-x *a*) i) (aref (isa.a64::a64-x *b*) i)) (setq ok nil)))
    ok))

(defun vc-rest (n budget)
  "*b*'s run on from N instructions run, BUDGET at a time, to its exception -> all it ran"
  (declare (type u32 n budget))
  (loop
    (when (or (/= (isa.a64::a64-exc *b*) 0) (>= n 100)) (return n))
    (setq n (+ n (rec-run *b* +vc-none+ budget)))))

(defun vc-said (ok)
  (host-write-string (if ok " same" " DIFFER")))

(defun vc-phase (what pc x0 len)
  "the code at PC from X0, its first block LEN instructions (the file's header)"
  (declare (type u64 pc x0) (type u32 len))
  (let ((na 0) (linked (rec-linked)))
    (declare (type u32 na) (type u64 linked))
    (vc-init *a* pc x0)
    (setq na (a64-run *a* +vc-none+ 100))
    (host-write-string what) (host-write-string ": ")
    (vc-init *b* pc x0)
    (let* ((n (rec-run *b* +vc-none+ len)) (cell (host-rec-pending-cell)) (plain (aref *rec-cell* (rec-slot pc))))
      (declare (type u32 n cell plain))
      (host-write-string (cond ((or (= cell plain) (= cell (+ plain 1))) "the plain exit")
                               ((= cell +code-full+) "no exit")
                               (t "the direct exit")))
      (host-write-string ", x0 ") (host-write-dec (aref (isa.a64::a64-x *a*) 0))
      (host-write-string "; first block then the rest")
      (vc-said (vc-same-p na (vc-rest n 100))))
    (setq linked (rec-linked))
    (vc-init *b* pc x0)
    (host-write-string ", whole") (vc-said (vc-same-p na (vc-rest 0 100)))
    (host-write-string (if (> (rec-linked) linked) " linked" " not linked"))
    (vc-init *b* pc x0)
    (host-write-string ", one at a time") (vc-said (vc-same-p na (vc-rest 0 1)))
    (host-newline)))

(define-entry main "main" ()
  (host-wmem-reserve 39)
  (rec-reset)
  (vc-load)
  (vc-phase "a constructor's vptr, proven" #x100800 #x103800 6)
  (vc-phase "a known object's vptr seen, Leaf's" #x100840 0 5)
  (host-wmem-write64 #x103810 +vc-der-vt+)
  (vc-phase "the same object, its vptr Derived's" #x100840 0 5)
  (host-wmem-write64 #x103810 +vc-leaf-vt+)
  (vc-phase "the same object, Leaf's again" #x100840 0 5)
  (vc-phase "an object not known, a Leaf, slot 1" #x100880 #x103820 3)
  (vc-phase "an object not known, another vtable's slot 1" #x100880 #x103830 3)
  ;; the target's code gone (as Horizon's OS-CODE-GONE says) and other code there: its block alone is dropped
  (host-wmem-write32 +vc-leaf-bar+ +vc-new-movz+)
  (os.horizon.kernel::os-code-gone +vc-leaf-bar+ 8)
  (rec-drop-stale)
  (vc-phase "the target's code gone, other code there" #x100840 0 5)
  ;; the link cells' count at its end, a direct exit living (the one above): the next block's cells are given
  ;; out again, so it does not go in, every block is dropped, and it goes in again with cells from 0. The block
  ;; has to be written for that, so its own code is said to be gone first
  (os.horizon.kernel::os-code-gone #x100800 24)
  (rec-drop-stale)
  (setq *rec-cells* (- +code-links+ 1))
  (vc-phase "a constructor's vptr, the link cells taken again" #x100800 #x103800 6)
  (host-write-string "every block dropped for the link cells ") (host-write-udec *rec-resets-cells*)
  (host-write-string ", link cells given out since then ") (host-write-udec *rec-cells*) (host-newline)
  (host-write-string "guarded exits written ") (host-write-udec *rec-devirt-exits*)
  (host-write-string "; branches through a slot ") (host-write-udec (aref dvf-counts 0))
  (host-write-string ": none ") (host-write-udec (aref dvf-counts 1))
  (host-write-string ", direct ") (host-write-udec (aref dvf-counts 2))
  (host-write-string ", guarded on the vptr ") (host-write-udec (aref dvf-counts 3))
  (host-write-string ", guarded on the slot ") (host-write-udec (aref dvf-counts 4))
  (host-newline)
  0)

#-ctil (main)
