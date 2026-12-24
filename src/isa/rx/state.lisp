;;;; state.lisp - the Renesas RX state: R0-R15, PC/NPC, PSW, FPSW, control registers, DSP accumulators, memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rx)

(defmacro defrxsem (name params &body body)
  "DEFSEMANTICS for the whole family: under the ISA of the first model that the build loads (the body asks no model)"
  `(defsemantics ,(rx-model-isa (first (rx-models))) ,name ,params ,@body))

(defstruct (rx (:conc-name rx-))
  (r (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (psw 0 :type (unsigned-byte 32))
  (fpsw #x00000100 :type (unsigned-byte 32))
  (isp 0 :type (unsigned-byte 32))
  (usp 0 :type (unsigned-byte 32))
  (bpsw 0 :type (unsigned-byte 32))
  (bpc 0 :type (unsigned-byte 32))
  (fintv 0 :type (unsigned-byte 32))
  (intb 0 :type (unsigned-byte 32))
  (extb 0 :type (unsigned-byte 32))
  (acc 0 :type (unsigned-byte 64))
  (acc1 0 :type (unsigned-byte 64))
  (dr (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (dpsw 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 16))
  (trap-vec 0 :type (unsigned-byte 8))
  (faddr 0 :type (unsigned-byte 32))
  (stop 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8)))

;;; ---- PSW bit masks ----

(defconstant +psw-c+ #x00000001)
(defconstant +psw-z+ #x00000002)
(defconstant +psw-s+ #x00000004)
(defconstant +psw-o+ #x00000008)
(defconstant +psw-i+ #x00010000)
(defconstant +psw-u+ #x00020000)
(defconstant +psw-pm+ #x00100000)
(defconstant +psw-ipl-mask+ #x0F000000)
(defconstant +psw-valid-mask+ #x0F13000F)

;;; ---- Exception codes ----

(defconstant +exc-priv+ 20)
(defconstant +exc-access+ 21)
(defconstant +exc-ill+ 23)
(defconstant +exc-fpu+ 25)
(defconstant +exc-brk+ 26)
(defconstant +exc-int+ 27)
(defconstant +exc-refused+ #x100)
(defconstant +refused-undescribed+ 1)

;;; ---- core declarations ----

(defregs rx
  (r :count 16 :width 32 :role :gpr)
  (psw :width 32 :fields ((c 0) (z 1) (s 2) (o 3) (i 16) (u 17) (pm 20) (ipl 24 4)))
  (fpsw :width 32)
  (acc :width 64))

(defcontrol rx :pc (rx-pc cpu) :npc (rx-npc cpu) :addr-width 32 :insn-bytes 1 :rel-base :pc)

(defexceptions rx :place (rx-exc cpu)
  :record ((:address (rx-faddr cpu) 32))
  :exit (return-from rx-sem 0)
  :kinds ((:priv +exc-priv+)
          (:access +exc-access+)
          (:illegal +exc-ill+)
          (:float +exc-fpu+)
          (:brk +exc-brk+)
          (:int +exc-int+)
          (:not-described +exc-refused+)))

(defmem rx :order :le :addr-width 32)

(defmacro refuse (what)
  `(progn (setf (rx-refused cpu) ,what) (raise :not-described)))

;;; ---- instruction stream fetch helpers (advance rx-npc) ----

(defun rx-fetch8 (cpu)
  (declare (type rx cpu))
  (let* ((a (rx-npc cpu))
         (v (mem-read 8 a :le)))
    (declare (type u32 a) (type u8 v))
    (setf (rx-npc cpu) (wrap 32 (+ a 1)))
    v))

(defun rx-fetch16 (cpu)
  (declare (type rx cpu))
  (let* ((a (rx-npc cpu))
         (v (mem-read 16 a :le)))
    (declare (type u32 a) (type u16 v))
    (setf (rx-npc cpu) (wrap 32 (+ a 2)))
    v))

(defun rx-fetch32 (cpu)
  (declare (type rx cpu))
  (let* ((a (rx-npc cpu))
         (v (mem-read 32 a :le)))
    (declare (type u32 a v))
    (setf (rx-npc cpu) (wrap 32 (+ a 4)))
    v))

(defun rx-fetch-li (cpu sz)
  "fetch RX variable-length sign-extended immediate (sz: 1=s8, 2=s16, 3=s24, 0=32)"
  (declare (type rx cpu) (type u8 sz))
  (case sz
    (1 (wrap 32 (sext 8 (rx-fetch8 cpu))))
    (2 (wrap 32 (sext 16 (rx-fetch16 cpu))))
    (3 (let* ((lo (rx-fetch16 cpu))
              (hi (rx-fetch8 cpu))
              (v (logior lo (ash hi 16))))
         (declare (type u32 lo hi v))
         (wrap 32 (sext 24 v))))
    (t (rx-fetch32 cpu))))

;;; ---- QEMU decodetree expanders (target/rx/translate.c) ----

(defmacro dt-fn-li (sz)
  `(rx-fetch-li cpu ,sz))

(defmacro dt-fn-bdsp-s (d)
  (let ((g (gensym "D")))
    `(let ((,g ,d))
       (declare (type s64 ,g))
       (if (< ,g 3) (+ ,g 8) ,g))))

;;; ---- memory & operand helpers ----

(defun rx-index-addr (cpu ld sz reg)
  "compute dsp[Rreg] advancing rx-npc for ld=1 (u8<<sz) or ld=2 (u16<<sz)"
  (declare (type rx cpu) (type u8 ld sz reg))
  (let ((base (aref (rx-r cpu) (logand reg 15))))
    (declare (type u32 base))
    (case ld
      (0 base)
      (1 (wrap 32 (+ base (ash (rx-fetch8 cpu) sz))))
      (2 (wrap 32 (+ base (ash (rx-fetch16 cpu) sz))))
      (t base))))

(defun rx-mem-ld-s (sz addr)
  "load signed 8/16/32-bit value (sz: 0=B, 1=W, 2=L) as u32"
  (declare (type u8 sz) (type u32 addr))
  (case sz
    (0 (wrap 32 (sext 8 (mem-read 8 addr :le))))
    (1 (wrap 32 (sext 16 (mem-read 16 addr :le))))
    (t (mem-read 32 addr :le))))

(defun rx-mem-ld-u (sz addr)
  "load unsigned 8/16/32-bit value (sz: 0=B, 1=W, 2=L) as u32"
  (declare (type u8 sz) (type u32 addr))
  (case sz
    (0 (mem-read 8 addr :le))
    (1 (mem-read 16 addr :le))
    (t (mem-read 32 addr :le))))

(defun rx-mem-st (sz addr val)
  "store 8/16/32-bit value (sz: 0=B, 1=W, 2=L)"
  (declare (type u8 sz) (type u32 addr val))
  (case sz
    (0 (mem-write 8 addr (logand val #xFF) :le))
    (1 (mem-write 16 addr (logand val #xFFFF) :le))
    (t (mem-write 32 addr val :le)))
  0)

(defun rx-mi-size (mi)
  "log2 byte size for RX mi code (0=SB, 1=SW, 2=L, 3=UW, 4=UB)"
  (declare (type u8 mi))
  (case mi
    (0 0)
    (1 1)
    (2 2)
    (3 1)
    (t 0)))

(defrxsem rx-load-source ((ld (unsigned-byte 2)) (mi (unsigned-byte 3)) (rs (unsigned-byte 4)))
  "read RX register-or-memory source operand (ld=3 -> R[rs]; ld<3 -> mem[dsp[R[rs]]] with mi)"
  (if (= ld 3)
      (aref (rx-r cpu) (logand rs 15))
      (let* ((sz (rx-mi-size mi))
             (addr (rx-index-addr cpu ld sz rs)))
        (declare (type u8 sz) (type u32 addr))
        (case mi
          (0 (wrap 32 (sext 8 (mem-read 8 addr :le))))
          (1 (wrap 32 (sext 16 (mem-read 16 addr :le))))
          (2 (mem-read 32 addr :le))
          (3 (mem-read 16 addr :le))
          (t (mem-read 8 addr :le))))))

(defun rx-push (cpu sz val)
  (declare (type rx cpu) (type u8 sz) (type u32 val))
  (let* ((bytes (ash 1 sz))
         (sp (wrap 32 (- (aref (rx-r cpu) 0) bytes))))
    (declare (type u32 bytes sp))
    (setf (aref (rx-r cpu) 0) sp)
    (rx-mem-st sz sp val))
  0)

(defun rx-pop (cpu sz)
  (declare (type rx cpu) (type u8 sz))
  (let* ((bytes (ash 1 sz))
         (sp (aref (rx-r cpu) 0))
         (val (rx-mem-ld-u sz sp)))
    (declare (type u32 bytes sp val))
    (setf (aref (rx-r cpu) 0) (wrap 32 (+ sp bytes)))
    val))

;;; ---- PSW flags & conditions ----

(defun rx-set-flag (cpu mask val)
  (declare (type rx cpu) (type u32 mask) (type u8 val))
  (if (/= val 0)
      (setf (rx-psw cpu) (logior (rx-psw cpu) mask))
      (setf (rx-psw cpu) (logandc2 (rx-psw cpu) mask)))
  0)

(defun rx-set-zs (cpu res)
  (declare (type rx cpu) (type u32 res))
  (let* ((z (if (= res 0) +psw-z+ 0))
         (s (if (logbitp 31 res) +psw-s+ 0))
         (keep (logandc2 (rx-psw cpu) (logior +psw-z+ +psw-s+))))
    (declare (type u32 z s keep))
    (setf (rx-psw cpu) (logior keep z s)))
  0)

(defun rx-set-zso (cpu res o)
  (declare (type rx cpu) (type u32 res) (type u8 o))
  (let* ((z (if (= res 0) +psw-z+ 0))
         (s (if (logbitp 31 res) +psw-s+ 0))
         (ov (if (/= o 0) +psw-o+ 0))
         (keep (logandc2 (rx-psw cpu) (logior +psw-z+ +psw-s+ +psw-o+))))
    (declare (type u32 z s ov keep))
    (setf (rx-psw cpu) (logior keep z s ov)))
  0)

(defun rx-set-czso (cpu res c o)
  (declare (type rx cpu) (type u32 res) (type u8 c o))
  (let* ((cf (if (/= c 0) +psw-c+ 0))
         (z (if (= res 0) +psw-z+ 0))
         (s (if (logbitp 31 res) +psw-s+ 0))
         (ov (if (/= o 0) +psw-o+ 0))
         (keep (logandc2 (rx-psw cpu) (logior +psw-c+ +psw-z+ +psw-s+ +psw-o+))))
    (declare (type u32 cf z s ov keep))
    (setf (rx-psw cpu) (logior keep cf z s ov)))
  0)

(defrxsem rx-psw-cond ((cd (unsigned-byte 4)))
  "evaluate RX 4-bit condition code CD (0..15) against PSW flags C, Z, S, O"
  (let* ((p (rx-psw cpu))
         (c (not (zerop (logand p +psw-c+))))
         (z (not (zerop (logand p +psw-z+))))
         (s (not (zerop (logand p +psw-s+))))
         (o (not (zerop (logand p +psw-o+)))))
    (declare (type u32 p))
    (case (logand cd 15)
      (0 z)                             ; EQ / Z
      (1 (not z))                       ; NE / NZ
      (2 c)                             ; GEU / C
      (3 (not c))                       ; LTU / NC
      (4 (and c (not z)))               ; GTU
      (5 (or (not c) z))                ; LEU
      (6 (not s))                       ; PZ
      (7 s)                             ; N
      (8 (eq s o))                      ; GE
      (9 (not (eq s o)))                ; LT
      (10 (and (eq s o) (not z)))       ; GT
      (11 (or (not (eq s o)) z))        ; LE
      (12 o)                            ; O
      (13 (not o))                      ; NO
      (14 t)                            ; always
      (t nil))))                        ; never

;;; ---- control register read/write (keeping R0 in sync with ISP/USP) ----

(defrxsem rx-write-psw ((new-psw (unsigned-byte 32)))
  (let* ((old-u (not (zerop (logand (rx-psw cpu) +psw-u+))))
         (v (logand new-psw +psw-valid-mask+))
         (new-u (not (zerop (logand v +psw-u+)))))
    (declare (type u32 v))
    (when (not (eq old-u new-u))
      (if old-u
          (setf (rx-usp cpu) (aref (rx-r cpu) 0)
                (aref (rx-r cpu) 0) (rx-isp cpu))
          (setf (rx-isp cpu) (aref (rx-r cpu) 0)
                (aref (rx-r cpu) 0) (rx-usp cpu))))
    (setf (rx-psw cpu) v))
  0)

(defrxsem rx-cr-read ((cr (unsigned-byte 5)))
  (case (logand cr 15)
    (0 (rx-psw cpu))
    (1 (rx-pc cpu))
    (2 (if (not (zerop (logand (rx-psw cpu) +psw-u+)))
           (aref (rx-r cpu) 0)
           (rx-usp cpu)))
    (3 (rx-fpsw cpu))
    (8 (rx-bpsw cpu))
    (9 (rx-bpc cpu))
    (10 (if (zerop (logand (rx-psw cpu) +psw-u+))
            (aref (rx-r cpu) 0)
            (rx-isp cpu)))
    (11 (rx-fintv cpu))
    (12 (rx-intb cpu))
    (13 (rx-extb cpu))
    (t 0)))

(defrxsem rx-cr-write ((cr (unsigned-byte 5)) (val (unsigned-byte 32)))
  (case (logand cr 15)
    (0 (rx-write-psw cpu val))
    (2 (if (not (zerop (logand (rx-psw cpu) +psw-u+)))
           (setf (aref (rx-r cpu) 0) val)
           (setf (rx-usp cpu) val)))
    (3 (setf (rx-fpsw cpu) val))
    (8 (setf (rx-bpsw cpu) (logand val +psw-valid-mask+)))
    (9 (setf (rx-bpc cpu) val))
    (10 (if (zerop (logand (rx-psw cpu) +psw-u+))
            (setf (aref (rx-r cpu) 0) val)
            (setf (rx-isp cpu) val)))
    (11 (setf (rx-fintv cpu) val))
    (12 (setf (rx-intb cpu) val))
    (13 (setf (rx-extb cpu) val))
    (t nil))
  0)
