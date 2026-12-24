;;;; state.lisp - RISC-V architected state (XLEN = 32, 64 or 128) and shared accessors.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [RVUNPRIV] chapters 2, 4, 5, 7, 8, 9, 11 and 12: 32 integer registers
;;;; x0-x31 of XLEN bits ("x0 is hardwired with all bits equal to 0"), 32
;;;; floating-point registers f0-f31 of FLEN = 64 bits (single-precision
;;;; values NaN-boxed with ones in bits 63:32), fcsr (frm in [7:5], fflags in
;;;; [4:0]), LR/SC reservation state, 4096 CSR slots, and the pc.

(in-package :isa.rv64)

(defisa rv64 :width 32 :insn-bytes 4 :endian :little :state rv64
  :doc "RISC-V RV32G / RV64G / RV128G (I, M, A, F, D, Zicsr, Zifencei)")

;;; pending exceptions (rv64-exc)
(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)           ; no instruction of the description has this encoding
(defconstant +exc-ecall+ 2)             ; ECALL environment call
(defconstant +exc-ebreak+ 3)            ; EBREAK breakpoint

;;; Compile-time XLEN helpers (expand to native 32/64/128-bit core forms)
(defmacro xwrap (v) `(wrap ,*rv-xlen* ,v))
(defmacro xsext (v) `(sext ,*rv-xlen* ,v))
(defmacro xshamt (v) `(wrap ,(ecase *rv-xlen* (32 5) (64 6) (128 7)) ,v))
(defmacro xaddr (v) (if (= *rv-xlen* 128) `(wrap 64 ,v) v))
(defmacro xallones () (1- (ash 1 *rv-xlen*)))
(defmacro xsmin () (ash 1 (1- *rv-xlen*)))
(defmacro xsign32 (v) (if (= *rv-xlen* 32) `(wrap 32 ,v) `(wrap ,*rv-xlen* (sext 32 ,v))))
(defmacro xsign64 (v) (if (= *rv-xlen* 128) `(wrap 128 (sext 64 ,v)) `(wrap 64 ,v)))

(defmacro define-rv-state ()
  (let* ((xlen *rv-xlen*)
         (alen (if (= xlen 128) 64 xlen)))
    `(progn
       (defstruct (rv64 (:conc-name rv64-))
         (x (make-array 32 :element-type '(unsigned-byte ,xlen) :initial-element 0)
          :type (simple-array (unsigned-byte ,xlen) (32)))
         (f (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
          :type (simple-array (unsigned-byte 64) (32)))
         (fcsr 0 :type (unsigned-byte 32))     ; [7:5] frm, [4:0] fflags (NV DZ OF UF NX)
         (lr-valid 0 :type (unsigned-byte 8))  ; 1 when an LR reservation is held
         (lr-addr 0 :type (unsigned-byte ,alen)) ; reserved address
         (csr (make-array 4096 :element-type '(unsigned-byte ,xlen) :initial-element 0)
          :type (simple-array (unsigned-byte ,xlen) (4096)))
         (pc 0 :type (unsigned-byte ,alen))    ; the instruction being executed
         (npc 0 :type (unsigned-byte ,alen))   ; the next one (a taken branch writes it)
         (exc 0 :type (unsigned-byte 8)))      ; a pending exception, polled by the run loop

       (defexceptions rv64 :place (rv64-exc cpu)
         :kinds ((:illegal +exc-illegal+) (:ecall +exc-ecall+) (:ebreak +exc-ebreak+)))

       (defregs rv64
         (gpr :count 32 :width ,xlen :zero 0 :role :gpr :slot rv64-x)
         (fpr :count 32 :width 64 :role :fpr :slot rv64-f))
       (defcontrol rv64 :pc (rv64-pc cpu) :npc (rv64-npc cpu) :addr-width ,alen :rel-base :pc)
       (defmem rv64 :order :le :addr-width ,alen)

       (defun rv-csr-read (cpu idx)
         (declare (type rv64 cpu) (type (unsigned-byte 16) idx))
         (case idx
           (#x001 (bit-field (rv64-fcsr cpu) 0 5))
           (#x002 (bit-field (rv64-fcsr cpu) 5 3))
           (#x003 (bit-field (rv64-fcsr cpu) 0 8))
           (t (aref (rv64-csr cpu) (wrap 12 idx)))))

       (defun rv-csr-write (cpu idx val)
         (declare (type rv64 cpu) (type (unsigned-byte 16) idx) (type (unsigned-byte ,xlen) val))
         (case idx
           (#x001 (setf (rv64-fcsr cpu) (logior (logand (rv64-fcsr cpu) #xE0) (bit-field val 0 5))))
           (#x002 (setf (rv64-fcsr cpu) (logior (logand (rv64-fcsr cpu) #x1F) (ash (bit-field val 0 3) 5))))
           (#x003 (setf (rv64-fcsr cpu) (bit-field val 0 8)))
           (t (setf (aref (rv64-csr cpu) (wrap 12 idx)) (wrap ,xlen val))))
         nil))))

(define-rv-state)

;; an N-bit access at address A for code outside an instruction (loaders, tests)
(defmacro rv-load (n a) `(with-isa (rv64) (mem ,n ,a)))
(defmacro rv-store (n a v) `(with-isa (rv64) (set-mem ,n ,a ,v)))

;;; immediates ([RVUNPRIV] 2.3, "Immediate Encoding Variants"): each is
;;; spelled from the encoding's fields, as riscv-opcodes names them
;; I-type: imm[11:0] in imm12
(defmacro i-imm () `(sext 12 imm12))
;; S-type: imm[11:5] in imm12hi, imm[4:0] in imm12lo
(defmacro s-imm () `(sext 12 (logior (ash imm12hi 5) imm12lo)))
;; B-type: imm[12|10:5] in bimm12hi, imm[4:1|11] in bimm12lo; imm[0] = 0
(defmacro b-imm ()
  `(sext 13 (logior (ash (bit-at bimm12hi 6) 12) (ash (bit-at bimm12lo 0) 11)
                    (ash (bit-field bimm12hi 0 6) 5) (ash (bit-field bimm12lo 1 4) 1))))
;; U-type: imm[31:12] in imm20, sign-extended from 32 bits to XLEN ([RVUNPRIV] 4.2.1)
(defmacro u-imm () `(sext 32 (ash imm20 12)))
;; J-type: imm[20|10:1|11|19:12] in jimm20; imm[0] = 0
(defmacro j-imm ()
  `(sext 21 (logior (ash (bit-at jimm20 19) 20) (ash (bit-field jimm20 0 8) 12)
                    (ash (bit-at jimm20 8) 11) (ash (bit-field jimm20 9 10) 1))))

;;; ---- 128-bit high-half multiply helpers (for RV128M MULH/MULHSU/MULHU) ----

(defun rv-mulh128-u (a b)
  "Exact upper 128 bits of unsigned 128x128 product A * B using 64x64->128 halves."
  (declare (type (unsigned-byte 128) a b))
  (let* ((a0 (wrap 64 a))
         (a1 (ash a -64))
         (b0 (wrap 64 b))
         (b1 (ash b -64))
         (p00 (* a0 b0))
         (p01 (* a0 b1))
         (p10 (* a1 b0))
         (p11 (* a1 b1))
         (mid (+ (ash p00 -64) (wrap 64 p01) (wrap 64 p10))))
    (wrap 128 (+ p11 (ash p01 -64) (ash p10 -64) (ash mid -64)))))

(defun rv-mulh128-s (a b)
  "Exact upper 128 bits of signed 128x128 product A * B."
  (declare (type (unsigned-byte 128) a b))
  (let* ((hi (rv-mulh128-u a b))
         (c1 (if (= (bit-at a 127) 1) b 0))
         (c2 (if (= (bit-at b 127) 1) a 0)))
    (wrap 128 (- (- hi c1) c2))))

(defun rv-mulh128-su (a b)
  "Exact upper 128 bits of signed A * unsigned B (128x128)."
  (declare (type (unsigned-byte 128) a b))
  (let* ((hi (rv-mulh128-u a b))
         (c1 (if (= (bit-at a 127) 1) b 0)))
    (wrap 128 (- hi c1))))

;;; ---- floating-point helpers ([RVUNPRIV] ch. 11, 12) -----------------------

(defconstant +rv-f32-qnan+ #x7FC00000)
(defconstant +rv-f64-qnan+ #x7FF8000000000000)

(defun rv-unbox-f32 (v)
  "Unbox a single-precision value from a 64-bit FP register ([RVUNPRIV] 12.2):
   valid when upper 32 bits are all 1s, else canonical single-precision qNaN."
  (declare (type (unsigned-byte 64) v))
  (if (= (bit-field v 32 32) #xFFFFFFFF)
      (wrap 32 v)
      +rv-f32-qnan+))

(defun rv-box-f32 (v)
  "NaN-box a 32-bit single-precision value into a 64-bit FP register."
  (declare (type (unsigned-byte 32) v))
  (logior #xFFFFFFFF00000000 (wrap 32 v)))

(defsemantics rv64 rv-rm-code ((rm (unsigned-byte 8)))
  "Resolve RISC-V rounding mode RM (0..7; 7 = dynamic fcsr.frm) to core's code
   (0=:rne 1=:rna 2=:rtz 3=:rup 4=:rdn), or 255 when reserved."
  (let ((eff (if (= rm 7) (bit-field (rv64-fcsr cpu) 5 3) rm)))
    (case eff
      (0 0)  ; RNE -> :rne
      (1 2)  ; RTZ -> :rtz
      (2 4)  ; RDN -> :rdn
      (3 3)  ; RUP -> :rup
      (4 1)  ; RMM -> :rna
      (t 255))))

(defun rv-accrue-fflags (cpu cflags)
  "OR core float flags (bit0=NV bit1=DZ bit2=OF bit3=UF bit4=NX) into
   rv64-fcsr[4:0] (RISC-V bit order: bit4=NV bit3=DZ bit2=OF bit1=UF bit0=NX)."
  (declare (type rv64 cpu) (type (unsigned-byte 8) cflags))
  (let ((rv (logior (if (/= (logand cflags 1) 0) #x10 0)
                    (if (/= (logand cflags 2) 0) #x08 0)
                    (if (/= (logand cflags 4) 0) #x04 0)
                    (if (/= (logand cflags 8) 0) #x02 0)
                    (if (/= (logand cflags 16) 0) #x01 0))))
    (setf (rv64-fcsr cpu) (logior (rv64-fcsr cpu) rv))
    nil))
