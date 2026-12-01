;;;; util.lisp - the PowerPC ISA (PPU), its register accessors and MSB-0 helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PowerPC manuals number bits MSB-0: bit 0 of an n-bit value is its most
;;;; significant bit. The core (src/core/bits.lisp) is LSB-0; the helpers here
;;;; convert. Encoding strings are written MSB first as everywhere.
;;;;
;;;; User code runs in 64-bit mode (MSR[SF] = 1; the Cell's PPU, the cell
;;;; model, always), so every GPR result, CR0 comparison and branch address
;;;; is 64-bit. Effective addresses are 64-bit too; guest main memory
;;;; (mem/set-mem, in the model's byte order) takes them modulo 2^32 (the
;;;; PS3's user address space). The ISA and its state keep the name PPU
;;;; (PowerPC processor unit) whatever the model; model/<name>.lisp has what
;;;; differs between models.
;;;;
;;;; Every macro below that touches the machine state refers to the variable
;;;; CPU, which definsn binds in every semantics body.

(in-package :isa.ppc)

(defisa ppu :width 32 :endian :big :state ppu
  :doc "PowerPC: 64-bit (PowerISA 2.02) with VMX, the model's variants (model/<name>.lisp)")

;;; (defppu name (piece...) options-and-body...) is (definsn ppu name ...)
;;; with the encoding string built from pieces: a string is copied, a list
;;; (value width) becomes width binary digits. So the extended opcodes stay
;;; readable as the decimal numbers the manuals use:
;;;   (defppu add ((31 6) "rt:5 ra:5 rb:5 oe:1" (266 9) "rc:1") ...)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ppu-enc (pieces)
    (format nil "~{~A~^ ~}"
            (mapcar (lambda (p)
                      (if (stringp p) p (format nil "~v,'0B" (second p) (first p))))
                    pieces))))

(defmacro defppu (name pieces &rest options-and-body)
  `(definsn ppu ,name ,(ppu-enc pieces) ,@options-and-body))

;;; pending exceptions (ppu-exc), polled by the step function's caller:
;;; core's RAISE by kind (docs/norm.md, topic 3), these codes in (ppu-exc cpu)
(defconstant +exc-none+ 0)
(defconstant +exc-trap+ 1)              ; :trap, tw/td/twi/tdi condition met
(defconstant +exc-illegal+ 2)           ; :illegal, undefined or unsupported encoding
(defconstant +exc-spr+ 3)               ; :privileged, mfspr/mtspr of an unsupported SPR
(defexceptions ppu :place (ppu-exc cpu)
  :kinds ((:trap 1) (:illegal 2) (:privileged 3)))

;;; control flow (topic 4): the step sets npc to pc + 4, runs the
;;; instruction, then moves pc to npc when no exception is pending
(defcontrol ppu :pc (ppu-pc cpu) :npc (ppu-npc cpu) :addr-width 64 :insn-bytes 4 :rel-base :pc)

;;; memory (topic 8): 64-bit effective addresses, in the model's byte order
;;; (the Cell big-endian; little-endian mode is a model's, chosen at build
;;; time, not MSR[LE] at run time)
(defmem ppu :order (model-value :endian) :addr-width 64)

;;; results Book I leaves undefined (topic 6): (cell-choice V SOURCE OTHER) is
;;; V, what a PS3 gives (SOURCE: the [PS3AUTO] program that shows it, docs/
;;; refs.md), on the cell model, and OTHER, the result with (undefined w)
;;; where it is undefined, on a model nobody observed
(defmacro cell-choice (v source other)
  `(model-case (:cell (model-choice ,v ,source)) (t ,other)))

;;; MSB-0 views

;; bit i (MSB-0) of the n-bit value x
(defmacro msb-bit (n x i) `(bit-at ,x (- ,(1- n) ,i)))

;; w bits of the n-bit value x starting at MSB-0 bit i
(defmacro msb-field (n x i w) `(bit-field ,x (- ,n ,i ,w) ,w))

;; MASK(mb, me) of PowerISA Book I, 64-bit, MSB-0: ones from bit mb to bit me
;; inclusive, wrapping around when mb > me.
(defmacro ppc-mask (mb me)
  (let ((b (gensym "MB")) (e (gensym "ME")))
    `(let* ((,b ,mb) (,e ,me)
            (hi (ash #xFFFFFFFFFFFFFFFF (- ,b)))                  ; bits mb..63
            (lo (wrap 64 (ash #xFFFFFFFFFFFFFFFF (- 63 ,e)))))    ; bits 0..me
       (if (<= ,b ,e) (logand hi lo) (logior hi lo)))))

;; ROTL32(x, n) of Book I: the low word of x doubled (x[32:63] || x[32:63])
;; and rotated left by n, as 64 bits
(defmacro rotl32x (x n)
  (let ((r (gensym "R")))
    `(let ((,r (rotl 32 ,x ,n))) (logior (ash ,r 32) ,r))))

;;; register files

;; Inside the ISA the registers are core's forms ((reg gpr n), (reg0 gpr n),
;; (reg fpr n), (reg vr n), (set-reg ...); docs/norm.md, state.lisp's
;; DEFREGS). deprecated: GPR, FPR and VR stay for code outside an
;; instruction (tests, harnesses), which has no ISA in scope.
(defmacro gpr (n) `(aref (ppu-gpr cpu) ,n))
(defmacro fpr (n) `(aref (ppu-fpr cpu) ,n))
(defmacro vr (n) `(aref (ppu-vr cpu) ,n))

;;; CR: 8 fields of 4 bits, CR0 in the most significant nibble, each field
;;; LT GT EQ SO from its most significant bit down: MSB-0 conveniences over
;;; the CRF fields

;; CR bit i, MSB-0 (0 = CR0[LT])
(defmacro cr-bit (i) `(reg-field cr crb ,i))
(defmacro set-cr-bit (i v) `(set-reg-field cr (crb ,i) ,v))
(defmacro cr-field (n) `(reg-field cr crf ,n))
(defmacro set-cr-field (n v) `(set-reg-field cr (crf ,n) ,v))

;;; XER (64-bit, PowerPC layout): SO = bit 32, OV = 33, CA = 34 (MSB-0),
;;; the string byte count in bits 57..63: its fields (state.lisp)

(defmacro xer-so () `(reg-field xer so))
(defmacro xer-ov () `(reg-field xer ov))
(defmacro xer-ca () `(reg-field xer ca))
(defmacro xer-count () `(reg-field xer count))
(defmacro set-xer-ca (v) `(set-reg-field xer ca ,v))
;; OV <- v; SO <- SO | v
(defmacro set-xer-ov (v)
  (let ((o (gensym "OV")))
    `(let ((,o ,v))
       (set-reg-fields xer ov ,o so (logior (reg-field xer so) ,o)))))

;; a CR field value from a comparison: LT GT EQ, and SO copied from XER
(defmacro cmp-field (lt gt)
  (let ((l (gensym "LT")) (g (gensym "GT")))
    `(let ((,l ,lt) (,g ,gt))
       (logior (ash (b2i ,l) 3) (ash (b2i ,g) 2)
               (ash (b2i (not (or ,l ,g))) 1) (xer-so)))))

;; CR field bf <- signed / unsigned comparison of a and b
(defmacro set-cr-cmps (bf a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b)) (set-cr-field ,bf (cmp-field (< ,x ,y) (> ,x ,y))))))

;; CR0 <- the 64-bit result v compared with 0 (record forms, Rc = 1)
(defmacro update-cr0 (v) `(set-cr-cmps 0 (sext 64 ,v) 0))

;; the record-form tail every Rc instruction shares
(defmacro rc-cr0 (v) `(when (= rc 1) (update-cr0 ,v)))


