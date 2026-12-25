;;;; c816.lisp - the WDC W65C816S: 24-bit bus, 8/16-bit ALU and addressing modes, all 256 opcodes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Complete description of the WDC 65C816S ([W65C816S], verified cycle by
;;;; cycle against [SST65816] in both emulation and native modes):
;;;;   - 16-bit A (C = B:A), X, Y, S and Direct Page D; 8-bit PBR (K) and DBR (B)
;;;;   - Emulation mode (E=1: M=1, X=1, SH=1, XH=YH=0, 6502 vectors, branch
;;;;     page-cross cycle, direct-page wrap when DL=0) and Native mode (E=0:
;;;;     real M and X width bits, 16-bit S, native vectors, no branch cross cycle)
;;;;   - All 256 opcodes, 24-bit address bus, 8-bit and 16-bit binary and
;;;;     decimal ADC/SBC, block moves (MVN/MVP), WAI and STP.

(in-package :isa.m6502)

;;; ---- 24-bit bus cycles and mode predicates --------------------------------------------

(defmacro c816-rd (a)
  (let ((g (gensym "A")))
    `(let ((,g (wrap 24 ,a)))
       ,@(rdy-hold-forms g)
       (tick)
       (mem 8 ,g))))

(defmacro c816-wr (a v)
  (let ((g (gensym "A")) (gv (gensym "V")))
    `(let ((,g (wrap 24 ,a)) (,gv (wrap 8 ,v)))
       (tick)
       (set-mem 8 ,g ,gv)
       nil)))

(defmacro c816-io () `(io))

(defmacro pbr-addr (a)
  `(logior (ash (reg pbr) 16) (wrap 16 ,a)))

(defmacro dbr-addr (a)
  `(logior (ash (reg dbr) 16) (wrap 16 ,a)))

(defmacro c816-fetch-byte (k)
  `(c816-rd (pbr-addr (+ (insn-pc) ,k))))

(defmacro emu-p () `(/= (m6502-e cpu) 0))
(defmacro m8-p () `(or (/= (m6502-e cpu) 0) (/= (flag mw) 0)))
(defmacro x8-p () `(or (/= (m6502-e cpu) 0) (/= (flag xw) 0)))

(defmacro c816-crossed (base ea)
  `(/= (logand ,base #xFFFF00) (logand ,ea #xFFFF00)))

;;; ---- register & flag helpers ----------------------------------------------------------

(defmacro c816-set-a8 (v) `(set-reg-ext gpr +ra+ 8 ,v :keep))
(defmacro c816-set-a16 (v) `(set-reg gpr +ra+ (wrap 16 ,v)))
(defmacro c816-set-x8 (v) `(set-reg gpr +rx+ (wrap 8 ,v)))
(defmacro c816-set-x16 (v) `(set-reg gpr +rx+ (wrap 16 ,v)))
(defmacro c816-set-y8 (v) `(set-reg gpr +ry+ (wrap 8 ,v)))
(defmacro c816-set-y16 (v) `(set-reg gpr +ry+ (wrap 16 ,v)))

(defmacro c816-nz8 (v)
  (let ((g (gensym "V")))
    `(let ((,g (wrap 8 ,v)))
       (set-reg-fields p n (bit-at ,g 7) z (b2i (= ,g 0))))))

(defmacro c816-nz16 (v)
  (let ((g (gensym "V")))
    `(let ((,g (wrap 16 ,v)))
       (set-reg-fields p n (bit-at ,g 15) z (b2i (= ,g 0))))))

(defmacro c816-fix-regs ()
  `(progn
     (when (emu-p)
       (set-reg p (logior (reg p) #x30))
       (set-reg s (logior #x0100 (wrap 8 (reg s)))))
     (when (x8-p)
       (set-reg gpr +rx+ (wrap 8 (reg-x)))
       (set-reg gpr +ry+ (wrap 8 (reg-y))))))

;;; ---- stack helpers --------------------------------------------------------------------
;;; Old 6502/65C02 stack ops wrap S inside page 1 when E=1; new 65C816 stack ops
;;; decrement/increment full 16-bit S during the instruction (e.g. $0100 -> $00FF,
;;; $01FF -> $0200), then E=1 forces SH=1 at instruction end [W65C816S] [SST65816].

(defmacro c816-push-old (v)
  (let ((gv (gensym "V")) (sp (gensym "SP")))
    `(let ((,gv (wrap 8 ,v)) (,sp (reg s)))
       (if (emu-p)
           (progn
             (c816-wr (logior #x0100 (wrap 8 ,sp)) ,gv)
             (set-reg s (logior #x0100 (wrap 8 (- ,sp 1)))))
           (progn
             (c816-wr ,sp ,gv)
             (set-reg s (wrap 16 (- ,sp 1)))))
       nil)))

(defmacro c816-pull-old ()
  `(progn
     (set-reg s (if (emu-p)
                    (logior #x0100 (wrap 8 (+ (reg s) 1)))
                    (wrap 16 (+ (reg s) 1))))
     (c816-rd (reg s))))

(defmacro c816-push-new (v)
  (let ((gv (gensym "V")) (sp (gensym "SP")))
    `(let ((,gv (wrap 8 ,v)) (,sp (reg s)))
       (c816-wr ,sp ,gv)
       (set-reg s (wrap 16 (- ,sp 1)))
       nil)))

(defmacro c816-pull-new ()
  `(progn
     (set-reg s (wrap 16 (+ (reg s) 1)))
     (c816-rd (reg s))))

(defmacro c816-fix-emu-s ()
  `(when (emu-p)
     (set-reg s (logior #x0100 (wrap 8 (reg s))))))

;;; ---- direct page & 16-bit memory helpers ----------------------------------------------

(defmacro c816-dp-extra ()
  `(when (/= (logand (reg dp) #xFF) 0) (c816-io)))

(defmacro c816-dp-wrap-p ()
  `(and (emu-p) (= (logand (reg dp) #xFF) 0)))

(defmacro c816-dp-add (off)
  (let ((g (gensym "OFF")))
    `(let ((,g ,off))
       (if (c816-dp-wrap-p)
           (logior (logand (reg dp) #xFF00) (wrap 8 ,g))
           (wrap 16 (+ (reg dp) ,g))))))

(defmacro c816-dp-ptr16 (a)
  "Read 16-bit pointer at direct page address A (wraps page DH when E=1 and DL=0)"
  (let ((ga (gensym "A")) (lo (gensym "LO")) (hi (gensym "HI")))
    `(let* ((,ga ,a)
            (,lo (c816-rd ,ga))
            (,hi (c816-rd (if (c816-dp-wrap-p)
                              (logior (logand ,ga #xFF00) (wrap 8 (+ ,ga 1)))
                              (wrap 16 (+ ,ga 1))))))
       (logior ,lo (ash ,hi 8)))))

(defmacro c816-dp-ptr24 (a)
  "Read 24-bit pointer at direct page address A (wraps bank 0 at 16 bits, never page-wraps)"
  (let ((ga (gensym "A")) (lo (gensym "LO")) (hi (gensym "HI")) (bk (gensym "BK")))
    `(let* ((,ga ,a)
            (,lo (c816-rd ,ga))
            (,hi (c816-rd (wrap 16 (+ ,ga 1))))
            (,bk (c816-rd (wrap 16 (+ ,ga 2)))))
       (logior ,lo (ash ,hi 8) (ash ,bk 16)))))

;;; ---- addressing mode operand builder for DEFOP ----------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; High byte address of a 16-bit data access: bank-0 wrapped for direct page & sr, 24-bit otherwise
  (defun c816-hi-ea (mode ea-sym)
    (if (member mode '(:zp :zpx :zpy :sr))
        `(wrap 16 (+ ,ea-sym 1))
        `(wrap 24 (+ ,ea-sym 1))))

  (defun c816-ea-form (mode access)
    (let ((always-fix (member access '(:write :writex :rmw))))
      (ecase mode
        (:zp `(let ((off (c816-fetch-byte 1)))
                (c816-dp-extra)
                (wrap 16 (+ (reg dp) off))))
        (:zpx `(let ((off (c816-fetch-byte 1)))
                 (c816-dp-extra)
                 (c816-io)
                 (c816-dp-add (+ off (reg-x)))))
        (:zpy `(let ((off (c816-fetch-byte 1)))
                 (c816-dp-extra)
                 (c816-io)
                 (c816-dp-add (+ off (reg-y)))))
        (:zpi `(let ((off (c816-fetch-byte 1)))
                 (c816-dp-extra)
                 (dbr-addr (c816-dp-ptr16 (wrap 16 (+ (reg dp) off))))))
        (:indx `(let ((off (c816-fetch-byte 1)))
                  (c816-dp-extra)
                  (c816-io)
                  (dbr-addr (c816-dp-ptr16 (c816-dp-add (+ off (reg-x)))))))
        (:indy `(let ((off (c816-fetch-byte 1)))
                  (c816-dp-extra)
                  (let* ((base (dbr-addr (c816-dp-ptr16 (wrap 16 (+ (reg dp) off)))))
                         (ea (wrap 24 (+ base (reg-y)))))
                    ,(if always-fix
                         '(c816-io)
                         '(when (or (not (x8-p)) (c816-crossed base ea)) (c816-io)))
                    ea)))
        (:zpil `(let ((off (c816-fetch-byte 1)))
                  (c816-dp-extra)
                  (c816-dp-ptr24 (wrap 16 (+ (reg dp) off)))))
        (:zpily `(let ((off (c816-fetch-byte 1)))
                   (c816-dp-extra)
                   (wrap 24 (+ (c816-dp-ptr24 (wrap 16 (+ (reg dp) off))) (reg-y)))))
        (:sr `(let ((off (c816-fetch-byte 1)))
                (c816-io)
                (wrap 16 (+ (reg s) off))))
        (:sry `(let ((off (c816-fetch-byte 1)))
                 (c816-io)
                 (let* ((a (wrap 16 (+ (reg s) off)))
                        (lo (c816-rd a))
                        (hi (c816-rd (wrap 16 (+ a 1)))))
                   (c816-io)
                   (wrap 24 (+ (dbr-addr (logior lo (ash hi 8))) (reg-y))))))
        (:abs `(let* ((lo (c816-fetch-byte 1))
                      (hi (c816-fetch-byte 2)))
                 (dbr-addr (logior lo (ash hi 8)))))
        ((:absx :absy)
         (let ((idx (if (eq mode :absx) '(reg-x) '(reg-y))))
           `(let* ((lo (c816-fetch-byte 1))
                   (hi (c816-fetch-byte 2))
                   (base (dbr-addr (logior lo (ash hi 8))))
                   (ea (wrap 24 (+ base ,idx))))
              ,(if always-fix
                   '(c816-io)
                   '(when (or (not (x8-p)) (c816-crossed base ea)) (c816-io)))
              ea)))
        (:long `(let* ((lo (c816-fetch-byte 1))
                       (hi (c816-fetch-byte 2))
                       (bk (c816-fetch-byte 3)))
                  (logior lo (ash hi 8) (ash bk 16))))
        (:longx `(let* ((lo (c816-fetch-byte 1))
                        (hi (c816-fetch-byte 2))
                        (bk (c816-fetch-byte 3)))
                   (wrap 24 (+ (logior lo (ash hi 8) (ash bk 16)) (reg-x))))))))

  (defun c816-operand-form (mode access body)
    (let ((body8 (subst nil 'w16 body))
          (body16 (subst t 'w16 body)))
      (cond
        ((eq access :none) `(progn ,@body))
        ((eq access :imp) `(progn (c816-io) ,@body))
        ((and (eq mode :acc) (eq access :rmw))
         `(progn
            (c816-io)
            (if (m8-p)
                (let ((v (wrap 8 (reg-a))))
                  (c816-set-a8 (progn ,@body8)))
                (let ((v (wrap 16 (reg-a))))
                  (c816-set-a16 (progn ,@body16))))))
        ((eq mode :imm)
         (let ((is8 (ecase access (:read '(m8-p)) (:readx '(x8-p)))))
           `(if ,is8
                (let ((v (c816-fetch-byte 1)))
                  ,@body8)
                (let* ((lo (c816-fetch-byte 1))
                       (hi (c816-fetch-byte 2))
                       (v (logior lo (ash hi 8))))
                  ,@body16))))
        (t
         (let ((ea-expr (c816-ea-form mode access))
               (hi-expr (c816-hi-ea mode 'ea)))
           (ecase access
             ((:read :readx)
              (let ((is8 (if (eq access :read) '(m8-p) '(x8-p))))
                `(let ((ea ,ea-expr))
                   (if ,is8
                       (let ((v (c816-rd ea)))
                         ,@body8)
                       (let* ((lo (c816-rd ea))
                              (hi (c816-rd ,hi-expr))
                              (v (logior lo (ash hi 8))))
                         ,@body16)))))
             ((:write :writex)
              (let ((is8 (if (eq access :write) '(m8-p) '(x8-p))))
                `(let ((ea ,ea-expr))
                   (if ,is8
                       (c816-wr ea (progn ,@body8))
                       (let ((val (progn ,@body16)))
                         (c816-wr ea val)
                         (c816-wr ,hi-expr (ash val -8)))))))
             (:rmw
              `(let ((ea ,ea-expr))
                 (if (m8-p)
                     (let ((v (c816-rd ea)))
                       (c816-io)
                       (c816-wr ea (progn ,@body8)))
                     (let* ((lo (c816-rd ea))
                            (hi (c816-rd ,hi-expr))
                            (v (logior lo (ash hi 8))))
                       (c816-io)
                       (let ((val (progn ,@body16)))
                         (c816-wr ,hi-expr (ash val -8))
                         (c816-wr ea val)))))))))))))

;;; ---- 8-bit and 16-bit ALU helpers -----------------------------------------------------

(defmacro c816-adc8 (b)
  `(let ((a (wrap 8 (reg-a))) (b (wrap 8 ,b)) (c (flag c)))
     (if (= (flag d) 1)
         (let* ((d0 (+ (logand a #xF) (logand b #xF) c))
                (c1 (b2i (> d0 9)))
                (r0 (logand (if (> d0 9) (+ d0 6) d0) #xF))
                (d1 (+ (ash a -4) (ash b -4) c1))
                (t1 (logior (ash (logand d1 #xF) 4) r0))
                (vbit (bit-at (logand (lognot (logxor a b)) (logxor a t1)) 7))
                (d1a (if (> d1 9) (+ d1 6) d1))
                (res (logior (ash (logand d1a #xF) 4) r0)))
           (set-reg-fields p c (b2i (> d1a 15)) v vbit n (bit-at res 7) z (b2i (= res 0)))
           (c816-set-a8 res))
         (let ((res (wrap 8 (+ a b c))))
           (set-reg-fields p c (carry-out 8 a b c) v (add-overflow 8 a b c)
                             n (bit-at res 7) z (b2i (= res 0)))
           (c816-set-a8 res)))))

(defmacro c816-adc16 (b)
  `(let ((a (wrap 16 (reg-a))) (b (wrap 16 ,b)) (c (flag c)))
     (if (= (flag d) 1)
         (let* ((d0 (+ (logand a #xF) (logand b #xF) c))
                (c1 (b2i (> d0 9)))
                (r0 (logand (if (> d0 9) (+ d0 6) d0) #xF))
                (d1 (+ (logand (ash a -4) #xF) (logand (ash b -4) #xF) c1))
                (c2 (b2i (> d1 9)))
                (r1 (logand (if (> d1 9) (+ d1 6) d1) #xF))
                (d2 (+ (logand (ash a -8) #xF) (logand (ash b -8) #xF) c2))
                (c3 (b2i (> d2 9)))
                (r2 (logand (if (> d2 9) (+ d2 6) d2) #xF))
                (d3 (+ (ash a -12) (ash b -12) c3))
                (t3 (ash (logand d3 #xF) 12))
                (vbit (bit-at (logand (lognot (logxor a b)) (logxor a t3)) 15))
                (d3a (if (> d3 9) (+ d3 6) d3))
                (res (logior r0 (ash r1 4) (ash r2 8) (ash (logand d3a #xF) 12))))
           (set-reg-fields p c (b2i (> d3a 15)) v vbit n (bit-at res 15) z (b2i (= res 0)))
           (c816-set-a16 res))
         (let ((res (wrap 16 (+ a b c))))
           (set-reg-fields p c (carry-out 16 a b c) v (add-overflow 16 a b c)
                             n (bit-at res 15) z (b2i (= res 0)))
           (c816-set-a16 res)))))

(defmacro c816-sbc8 (b)
  `(let ((a (wrap 8 (reg-a))) (b (wrap 8 ,b)) (c (flag c)))
     (if (= (flag d) 1)
         (let* ((nb (logxor b #xFF))
                (d0 (+ (logand a #xF) (logand nb #xF) c))
                (c1 (b2i (> d0 15)))
                (r0 (logand (if (= c1 0) (- d0 6) d0) #xF))
                (d1 (+ (ash a -4) (ash nb -4) c1))
                (t1 (logior (ash (logand d1 #xF) 4) r0))
                (vbit (bit-at (logand (lognot (logxor a nb)) (logxor a t1)) 7))
                (c2 (b2i (> d1 15)))
                (r1 (logand (if (= c2 0) (- d1 6) d1) #xF))
                (res (logior (ash r1 4) r0)))
           (set-reg-fields p c c2 v vbit n (bit-at res 7) z (b2i (= res 0)))
           (c816-set-a8 res))
         (let ((res (wrap 8 (- a b (- 1 c)))))
           (set-reg-fields p c (- 1 (borrow-out 8 a b (- 1 c))) v (sub-overflow 8 a b (- 1 c))
                             n (bit-at res 7) z (b2i (= res 0)))
           (c816-set-a8 res)))))

(defmacro c816-sbc16 (b)
  `(let ((a (wrap 16 (reg-a))) (b (wrap 16 ,b)) (c (flag c)))
     (if (= (flag d) 1)
         (let* ((nb (logxor b #xFFFF))
                (d0 (+ (logand a #xF) (logand nb #xF) c))
                (c1 (b2i (> d0 15)))
                (r0 (logand (if (= c1 0) (- d0 6) d0) #xF))
                (d1 (+ (logand (ash a -4) #xF) (logand (ash nb -4) #xF) c1))
                (c2 (b2i (> d1 15)))
                (r1 (logand (if (= c2 0) (- d1 6) d1) #xF))
                (d2 (+ (logand (ash a -8) #xF) (logand (ash nb -8) #xF) c2))
                (c3 (b2i (> d2 15)))
                (r2 (logand (if (= c3 0) (- d2 6) d2) #xF))
                (d3 (+ (ash a -12) (ash nb -12) c3))
                (t3 (ash (logand d3 #xF) 12))
                (vbit (bit-at (logand (lognot (logxor a nb)) (logxor a t3)) 15))
                (c4 (b2i (> d3 15)))
                (r3 (logand (if (= c4 0) (- d3 6) d3) #xF))
                (res (logior r0 (ash r1 4) (ash r2 8) (ash r3 12))))
           (set-reg-fields p c c4 v vbit n (bit-at res 15) z (b2i (= res 0)))
           (c816-set-a16 res))
         (let ((res (wrap 16 (- a b (- 1 c)))))
           (set-reg-fields p c (- 1 (borrow-out 16 a b (- 1 c))) v (sub-overflow 16 a b (- 1 c))
                             n (bit-at res 15) z (b2i (= res 0)))
           (c816-set-a16 res)))))

(defmacro c816-cmp (reg-val v w16)
  `(if ,w16
       (let ((a (wrap 16 ,reg-val)) (b (wrap 16 ,v)))
         (set-reg-fields p c (b2i (>= a b)) n (bit-at (wrap 16 (- a b)) 15) z (b2i (= a b))))
       (let ((a (wrap 8 ,reg-val)) (b (wrap 8 ,v)))
         (set-reg-fields p c (b2i (>= a b)) n (bit-at (wrap 8 (- a b)) 7) z (b2i (= a b))))))

(defmacro c816-shift (kind v w16)
  `(if ,w16
       (let* ((g (wrap 16 ,v))
              (r ,(ecase kind
                    (:asl `(wrap 16 (ash g 1)))
                    (:lsr `(ash g -1))
                    (:rol `(wrap 16 (logior (ash g 1) (flag c))))
                    (:ror `(logior (ash g -1) (ash (flag c) 15))))))
         (set-reg-fields p c ,(if (member kind '(:asl :rol)) '(bit-at g 15) '(bit-at g 0))
                           n (bit-at r 15) z (b2i (= r 0)))
         r)
       (let* ((g (wrap 8 ,v))
              (r ,(ecase kind
                    (:asl `(wrap 8 (ash g 1)))
                    (:lsr `(ash g -1))
                    (:rol `(wrap 8 (logior (ash g 1) (flag c))))
                    (:ror `(logior (ash g -1) (ash (flag c) 7))))))
         (set-reg-fields p c ,(if (member kind '(:asl :rol)) '(bit-at g 7) '(bit-at g 0))
                           n (bit-at r 7) z (b2i (= r 0)))
         r)))

(defmacro c816-step-op (delta v w16)
  `(if ,w16
       (let ((r (wrap 16 (+ ,v ,delta)))) (c816-nz16 r) r)
       (let ((r (wrap 8 (+ ,v ,delta)))) (c816-nz8 r) r)))

;;; ---- loads and stores -----------------------------------------------------------------

(defop (lda :c816) "Load Accumulator with Memory" :read
    ((:imm #xA9) (:zp #xA5) (:zpx #xB5) (:abs #xAD) (:absx #xBD) (:absy #xB9)
     (:indx #xA1) (:indy #xB1) (:zpi #xB2) (:zpil #xA7) (:zpily #xB7)
     (:sr #xA3) (:sry #xB3) (:long #xAF) (:longx #xBF))
  (if w16 (progn (c816-set-a16 v) (c816-nz16 v))
          (progn (c816-set-a8 v) (c816-nz8 v))))

(defop (ldx :c816) "Load Index Register X from Memory" :readx
    ((:imm #xA2) (:zp #xA6) (:zpy #xB6) (:abs #xAE) (:absy #xBE))
  (if w16 (progn (c816-set-x16 v) (c816-nz16 v))
          (progn (c816-set-x8 v) (c816-nz8 v))))

(defop (ldy :c816) "Load Index Register Y from Memory" :readx
    ((:imm #xA0) (:zp #xA4) (:zpx #xB4) (:abs #xAC) (:absx #xBC))
  (if w16 (progn (c816-set-y16 v) (c816-nz16 v))
          (progn (c816-set-y8 v) (c816-nz8 v))))

(defop (sta :c816) "Store Accumulator in Memory" :write
    ((:zp #x85) (:zpx #x95) (:abs #x8D) (:absx #x9D) (:absy #x99)
     (:indx #x81) (:indy #x91) (:zpi #x92) (:zpil #x87) (:zpily #x97)
     (:sr #x83) (:sry #x93) (:long #x8F) (:longx #x9F))
  (if w16 (wrap 16 (reg-a)) (wrap 8 (reg-a))))

(defop (stx :c816) "Store Index Register X in Memory" :writex
    ((:zp #x86) (:zpy #x96) (:abs #x8E))
  (if w16 (wrap 16 (reg-x)) (wrap 8 (reg-x))))

(defop (sty :c816) "Store Index Register Y in Memory" :writex
    ((:zp #x84) (:zpx #x94) (:abs #x8C))
  (if w16 (wrap 16 (reg-y)) (wrap 8 (reg-y))))

(defop (stz :c816) "Store Zero in Memory" :write
    ((:zp #x64) (:zpx #x74) (:abs #x9C) (:absx #x9E))
  0)

;;; ---- arithmetic and logic -------------------------------------------------------------

(defop (adc :c816) "Add Memory to Accumulator with Carry" :read
    ((:imm #x69) (:zp #x65) (:zpx #x75) (:abs #x6D) (:absx #x7D) (:absy #x79)
     (:indx #x61) (:indy #x71) (:zpi #x72) (:zpil #x67) (:zpily #x77)
     (:sr #x63) (:sry #x73) (:long #x6F) (:longx #x7F))
  (if w16 (c816-adc16 v) (c816-adc8 v)))

(defop (sbc :c816) "Subtract Memory from Accumulator with Borrow" :read
    ((:imm #xE9) (:zp #xE5) (:zpx #xF5) (:abs #xED) (:absx #xFD) (:absy #xF9)
     (:indx #xE1) (:indy #xF1) (:zpi #xF2) (:zpil #xE7) (:zpily #xF7)
     (:sr #xE3) (:sry #xF3) (:long #xEF) (:longx #xFF))
  (if w16 (c816-sbc16 v) (c816-sbc8 v)))

(defop (and :c816) "AND Memory with Accumulator" :read
    ((:imm #x29) (:zp #x25) (:zpx #x35) (:abs #x2D) (:absx #x3D) (:absy #x39)
     (:indx #x21) (:indy #x31) (:zpi #x32) (:zpil #x27) (:zpily #x37)
     (:sr #x23) (:sry #x33) (:long #x2F) (:longx #x3F))
  (if w16
      (let ((r (logand (wrap 16 (reg-a)) v))) (c816-set-a16 r) (c816-nz16 r))
      (let ((r (logand (wrap 8 (reg-a)) v))) (c816-set-a8 r) (c816-nz8 r))))

(defop (ora :c816) "OR Memory with Accumulator" :read
    ((:imm #x09) (:zp #x05) (:zpx #x15) (:abs #x0D) (:absx #x1D) (:absy #x19)
     (:indx #x01) (:indy #x11) (:zpi #x12) (:zpil #x07) (:zpily #x17)
     (:sr #x03) (:sry #x13) (:long #x0F) (:longx #x1F))
  (if w16
      (let ((r (logior (wrap 16 (reg-a)) v))) (c816-set-a16 r) (c816-nz16 r))
      (let ((r (logior (wrap 8 (reg-a)) v))) (c816-set-a8 r) (c816-nz8 r))))

(defop (eor :c816) "Exclusive-OR Memory with Accumulator" :read
    ((:imm #x49) (:zp #x45) (:zpx #x55) (:abs #x4D) (:absx #x5D) (:absy #x59)
     (:indx #x41) (:indy #x51) (:zpi #x52) (:zpil #x47) (:zpily #x57)
     (:sr #x43) (:sry #x53) (:long #x4F) (:longx #x5F))
  (if w16
      (let ((r (logxor (wrap 16 (reg-a)) v))) (c816-set-a16 r) (c816-nz16 r))
      (let ((r (logxor (wrap 8 (reg-a)) v))) (c816-set-a8 r) (c816-nz8 r))))

(defop (cmp :c816) "Compare Memory and Accumulator" :read
    ((:imm #xC9) (:zp #xC5) (:zpx #xD5) (:abs #xCD) (:absx #xDD) (:absy #xD9)
     (:indx #xC1) (:indy #xD1) (:zpi #xD2) (:zpil #xC7) (:zpily #xD7)
     (:sr #xC3) (:sry #xD3) (:long #xCF) (:longx #xDF))
  (c816-cmp (reg-a) v w16))

(defop (cpx :c816) "Compare Memory and Index X" :readx
    ((:imm #xE0) (:zp #xE4) (:abs #xEC))
  (c816-cmp (reg-x) v w16))

(defop (cpy :c816) "Compare Memory and Index Y" :readx
    ((:imm #xC0) (:zp #xC4) (:abs #xCC))
  (c816-cmp (reg-y) v w16))

(defop (bit :c816) "Test Bits in Memory with Accumulator" :read
    ((:zp #x24) (:zpx #x34) (:abs #x2C) (:absx #x3C))
  (if w16
      (set-reg-fields p z (b2i (= (logand (wrap 16 (reg-a)) v) 0)) n (bit-at v 15) v (bit-at v 14))
      (set-reg-fields p z (b2i (= (logand (wrap 8 (reg-a)) v) 0)) n (bit-at v 7) v (bit-at v 6))))

;; BIT #: Z only; N and V untouched [W65C816S]
(defop (bit :c816) "Test Bits in Memory with Accumulator" :read ((:imm #x89))
  (if w16
      (set-reg-field p z (b2i (= (logand (wrap 16 (reg-a)) v) 0)))
      (set-reg-field p z (b2i (= (logand (wrap 8 (reg-a)) v) 0)))))

;;; ---- read-modify-write ----------------------------------------------------------------

(defop (asl :c816) "Arithmetic Shift Left" :rmw
    ((:acc #x0A) (:zp #x06) (:zpx #x16) (:abs #x0E) (:absx #x1E))
  (c816-shift :asl v w16))

(defop (lsr :c816) "Logical Shift Right" :rmw
    ((:acc #x4A) (:zp #x46) (:zpx #x56) (:abs #x4E) (:absx #x5E))
  (c816-shift :lsr v w16))

(defop (rol :c816) "Rotate Left" :rmw
    ((:acc #x2A) (:zp #x26) (:zpx #x36) (:abs #x2E) (:absx #x3E))
  (c816-shift :rol v w16))

(defop (ror :c816) "Rotate Right" :rmw
    ((:acc #x6A) (:zp #x66) (:zpx #x76) (:abs #x6E) (:absx #x7E))
  (c816-shift :ror v w16))

(defop (inc :c816) "Increment Memory or Accumulator by One" :rmw
    ((:acc #x1A) (:zp #xE6) (:zpx #xF6) (:abs #xEE) (:absx #xFE))
  (c816-step-op 1 v w16))

(defop (dec :c816) "Decrement Memory or Accumulator by One" :rmw
    ((:acc #x3A) (:zp #xC6) (:zpx #xD6) (:abs #xCE) (:absx #xDE))
  (c816-step-op -1 v w16))

(defop (tsb :c816) "Test and Set Memory Bits with Accumulator" :rmw ((:zp #x04) (:abs #x0C))
  (if w16
      (progn (set-reg-field p z (b2i (= (logand (wrap 16 (reg-a)) v) 0)))
             (logior v (wrap 16 (reg-a))))
      (progn (set-reg-field p z (b2i (= (logand (wrap 8 (reg-a)) v) 0)))
             (logior v (wrap 8 (reg-a))))))

(defop (trb :c816) "Test and Reset Memory Bits with Accumulator" :rmw ((:zp #x14) (:abs #x1C))
  (if w16
      (progn (set-reg-field p z (b2i (= (logand (wrap 16 (reg-a)) v) 0)))
             (logand v (wrap 16 (lognot (reg-a)))))
      (progn (set-reg-field p z (b2i (= (logand (wrap 8 (reg-a)) v) 0)))
             (logand v (wrap 8 (lognot (reg-a)))))))

;;; ---- register increments, decrements and transfers ------------------------------------

(defop (inx :c816) "Increment Index X by One" :imp ((:imp #xE8))
  (if (x8-p)
      (let ((r (wrap 8 (+ (reg-x) 1)))) (c816-set-x8 r) (c816-nz8 r))
      (let ((r (wrap 16 (+ (reg-x) 1)))) (c816-set-x16 r) (c816-nz16 r))))

(defop (iny :c816) "Increment Index Y by One" :imp ((:imp #xC8))
  (if (x8-p)
      (let ((r (wrap 8 (+ (reg-y) 1)))) (c816-set-y8 r) (c816-nz8 r))
      (let ((r (wrap 16 (+ (reg-y) 1)))) (c816-set-y16 r) (c816-nz16 r))))

(defop (dex :c816) "Decrement Index X by One" :imp ((:imp #xCA))
  (if (x8-p)
      (let ((r (wrap 8 (- (reg-x) 1)))) (c816-set-x8 r) (c816-nz8 r))
      (let ((r (wrap 16 (- (reg-x) 1)))) (c816-set-x16 r) (c816-nz16 r))))

(defop (dey :c816) "Decrement Index Y by One" :imp ((:imp #x88))
  (if (x8-p)
      (let ((r (wrap 8 (- (reg-y) 1)))) (c816-set-y8 r) (c816-nz8 r))
      (let ((r (wrap 16 (- (reg-y) 1)))) (c816-set-y16 r) (c816-nz16 r))))

(defop (tax :c816) "Transfer Accumulator to Index X" :imp ((:imp #xAA))
  (if (x8-p)
      (let ((r (wrap 8 (reg-a)))) (c816-set-x8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-a)))) (c816-set-x16 r) (c816-nz16 r))))

(defop (tay :c816) "Transfer Accumulator to Index Y" :imp ((:imp #xA8))
  (if (x8-p)
      (let ((r (wrap 8 (reg-a)))) (c816-set-y8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-a)))) (c816-set-y16 r) (c816-nz16 r))))

(defop (txa :c816) "Transfer Index X to Accumulator" :imp ((:imp #x8A))
  (if (m8-p)
      (let ((r (wrap 8 (reg-x)))) (c816-set-a8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-x)))) (c816-set-a16 r) (c816-nz16 r))))

(defop (tya :c816) "Transfer Index Y to Accumulator" :imp ((:imp #x98))
  (if (m8-p)
      (let ((r (wrap 8 (reg-y)))) (c816-set-a8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-y)))) (c816-set-a16 r) (c816-nz16 r))))

(defop (txy :c816) "Transfer Index X to Index Y" :imp ((:imp #x9B))
  (if (x8-p)
      (let ((r (wrap 8 (reg-x)))) (c816-set-y8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-x)))) (c816-set-y16 r) (c816-nz16 r))))

(defop (tyx :c816) "Transfer Index Y to Index X" :imp ((:imp #xBB))
  (if (x8-p)
      (let ((r (wrap 8 (reg-y)))) (c816-set-x8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg-y)))) (c816-set-x16 r) (c816-nz16 r))))

(defop (tsx :c816) "Transfer Stack Pointer to Index X" :imp ((:imp #xBA))
  (if (x8-p)
      (let ((r (wrap 8 (reg s)))) (c816-set-x8 r) (c816-nz8 r))
      (let ((r (wrap 16 (reg s)))) (c816-set-x16 r) (c816-nz16 r))))

(defop (txs :c816) "Transfer Index X to Stack Pointer" :imp ((:imp #x9A))
  (if (emu-p)
      (set-reg s (logior #x0100 (wrap 8 (reg-x))))
      (set-reg s (wrap 16 (reg-x)))))

(defop (tcd :c816) "Transfer 16-bit Accumulator to Direct Page" :imp ((:imp #x5B))
  (let ((r (wrap 16 (reg-a)))) (set-reg dp r) (c816-nz16 r)))

(defop (tdc :c816) "Transfer Direct Page to 16-bit Accumulator" :imp ((:imp #x7B))
  (let ((r (wrap 16 (reg dp)))) (c816-set-a16 r) (c816-nz16 r)))

(defop (tcs :c816) "Transfer 16-bit Accumulator to Stack Pointer" :imp ((:imp #x1B))
  (if (emu-p)
      (set-reg s (logior #x0100 (wrap 8 (reg-a))))
      (set-reg s (wrap 16 (reg-a)))))

(defop (tsc :c816) "Transfer Stack Pointer to 16-bit Accumulator" :imp ((:imp #x3B))
  (let ((r (wrap 16 (reg s)))) (c816-set-a16 r) (c816-nz16 r)))

(defop (xba :c816) "Exchange B and A Accumulators" :none ((:imp #xEB))
  (c816-io)
  (c816-io)
  (let* ((c (wrap 16 (reg-a)))
         (lo (ash c -8))
         (hi (wrap 8 c)))
    (c816-set-a16 (logior lo (ash hi 8)))
    (c816-nz8 lo)))

;;; ---- flags, REP, SEP, XCE, NOP, WDM, WAI, STP -----------------------------------------

(defop (clc :c816) "Clear Carry Flag" :imp ((:imp #x18)) (set-reg-field p c 0))
(defop (sec :c816) "Set Carry Flag" :imp ((:imp #x38)) (set-reg-field p c 1))
(defop (cli :c816) "Clear Interrupt Disable" :imp ((:imp #x58)) (set-reg-field p i 0))
(defop (sei :c816) "Set Interrupt Disable" :imp ((:imp #x78)) (set-reg-field p i 1))
(defop (cld :c816) "Clear Decimal Mode" :imp ((:imp #xD8)) (set-reg-field p d 0))
(defop (sed :c816) "Set Decimal Mode" :imp ((:imp #xF8)) (set-reg-field p d 1))
(defop (clv :c816) "Clear Overflow Flag" :imp ((:imp #xB8)) (set-reg-field p v 0))

(defop (xce :c816) "Exchange Carry and Emulation Flags" :imp ((:imp #xFB))
  (let ((old-c (flag c)) (old-e (if (emu-p) 1 0)))
    (set-reg-field p c old-e)
    (setf (m6502-e cpu) old-c)
    (c816-fix-regs)))

(defop (rep :c816) "Reset Processor Status Bits" :none ((:imm #xC2))
  (let ((mask (c816-fetch-byte 1)))
    (c816-io)
    (set-reg p (logand (reg p) (wrap 8 (lognot mask))))
    (c816-fix-regs)))

(defop (sep :c816) "Set Processor Status Bits" :none ((:imm #xE2))
  (let ((mask (c816-fetch-byte 1)))
    (c816-io)
    (set-reg p (logior (reg p) mask))
    (c816-fix-regs)))

(defop (nop :c816) "No Operation" :imp ((:imp #xEA)) nil)

(defop (wdm :c816) "Reserved for Future Expansion" :none ((:imm #x42))
  (c816-io))

(defop (wai :c816) "Wait for Interrupt" :none ((:imp #xCB))
  (c816-io)
  (c816-io)
  (setf (m6502-halt cpu) +halt-wai+))

(defop (stp :c816) "Stop the Clock" :none ((:imp #xDB))
  (c816-io)
  (c816-io)
  (setf (m6502-halt cpu) +halt-stp+))

;;; ---- branches -------------------------------------------------------------------------

(defmacro c816-branch-if (test)
  `(let ((off (c816-fetch-byte 1)))
     (when ,test
       (let* ((next (wrap 16 (+ (insn-pc) 2)))
              (target (wrap 16 (+ next (sext 8 off)))))
         (c816-io)
         (when (and (emu-p) (crossed next target))
           (c816-io))
         (branch-to target)))))

(defop (bpl :c816) "Branch on Result Plus" :none ((:rel #x10)) (c816-branch-if (= (flag n) 0)))
(defop (bmi :c816) "Branch on Result Minus" :none ((:rel #x30)) (c816-branch-if (= (flag n) 1)))
(defop (bvc :c816) "Branch on Overflow Clear" :none ((:rel #x50)) (c816-branch-if (= (flag v) 0)))
(defop (bvs :c816) "Branch on Overflow Set" :none ((:rel #x70)) (c816-branch-if (= (flag v) 1)))
(defop (bcc :c816) "Branch on Carry Clear" :none ((:rel #x90)) (c816-branch-if (= (flag c) 0)))
(defop (bcs :c816) "Branch on Carry Set" :none ((:rel #xB0)) (c816-branch-if (= (flag c) 1)))
(defop (bne :c816) "Branch on Result not Zero" :none ((:rel #xD0)) (c816-branch-if (= (flag z) 0)))
(defop (beq :c816) "Branch on Result Zero" :none ((:rel #xF0)) (c816-branch-if (= (flag z) 1)))
(defop (bra :c816) "Branch Always" :none ((:rel #x80)) (c816-branch-if t))

(defop (brl :c816) "Branch Always Long" :none ((:rell #x82))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (off (logior lo (ash hi 8))))
    (c816-io)
    (branch-to (wrap 16 (+ (insn-pc) 3 (sext 16 off))))))

;;; ---- jumps, calls and returns ---------------------------------------------------------

(defop (jmp :c816) "Jump to New Location" :none ((:abs #x4C))
  (let* ((lo (c816-fetch-byte 1)) (hi (c816-fetch-byte 2)))
    (branch-to (logior lo (ash hi 8)))))

(defop (jmp :c816) "Jump to New Location" :none ((:ind #x6C))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (ptr (logior lo (ash hi 8)))
         (tlo (c816-rd ptr))
         (thi (c816-rd (wrap 16 (+ ptr 1)))))
    (branch-to (logior tlo (ash thi 8)))))

(defop (jmp :c816) "Jump to New Location" :none ((:absxi #x7C))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (ptr (wrap 16 (+ (logior lo (ash hi 8)) (reg-x)))))
    (c816-io)
    (let* ((tlo (c816-rd (pbr-addr ptr)))
           (thi (c816-rd (pbr-addr (+ ptr 1)))))
      (branch-to (logior tlo (ash thi 8))))))

(defop (jml :c816) "Jump Long" :none ((:long #x5C))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (bk (c816-fetch-byte 3)))
    (set-reg pbr bk)
    (branch-to (logior lo (ash hi 8)))))

(defop (jml :c816) "Jump Long Indirect" :none ((:indl #xDC))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (ptr (logior lo (ash hi 8)))
         (tlo (c816-rd ptr))
         (thi (c816-rd (wrap 16 (+ ptr 1))))
         (tbk (c816-rd (wrap 16 (+ ptr 2)))))
    (set-reg pbr tbk)
    (branch-to (logior tlo (ash thi 8)))))

(defop (jsr :c816) "Jump to Subroutine" :none ((:abs #x20))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (ret (wrap 16 (+ (insn-pc) 2))))
    (c816-io)
    (c816-push-old (ash ret -8))
    (c816-push-old (wrap 8 ret))
    (branch-to (logior lo (ash hi 8)))))

(defop (jsr :c816) "Jump to Subroutine Indexed Indirect" :none ((:absxi #xFC))
  (let* ((lo (c816-fetch-byte 1))
         (ret (wrap 16 (+ (insn-pc) 2))))
    (c816-push-new (ash ret -8))
    (c816-push-new (wrap 8 ret))
    (let* ((hi (c816-fetch-byte 2))
           (ptr (wrap 16 (+ (logior lo (ash hi 8)) (reg-x)))))
      (c816-io)
      (let* ((tlo (c816-rd (pbr-addr ptr)))
             (thi (c816-rd (pbr-addr (+ ptr 1)))))
        (c816-fix-emu-s)
        (branch-to (logior tlo (ash thi 8)))))))

(defop (jsl :c816) "Jump to Subroutine Long" :none ((:long #x22))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (ret (wrap 16 (+ (insn-pc) 3))))
    (c816-push-new (reg pbr))
    (c816-io)
    (let ((bk (c816-fetch-byte 3)))
      (c816-push-new (ash ret -8))
      (c816-push-new (wrap 8 ret))
      (c816-fix-emu-s)
      (set-reg pbr bk)
      (branch-to (logior lo (ash hi 8))))))

(defop (rts :c816) "Return from Subroutine" :none ((:imp #x60))
  (c816-io)
  (c816-io)
  (let* ((lo (c816-pull-old))
         (hi (c816-pull-old))
         (ret (logior lo (ash hi 8))))
    (c816-io)
    (branch-to (wrap 16 (+ ret 1)))))

(defop (rtl :c816) "Return from Subroutine Long" :none ((:imp #x6B))
  (c816-io)
  (c816-io)
  (let* ((lo (c816-pull-new))
         (hi (c816-pull-new))
         (bk (c816-pull-new))
         (ret (logior lo (ash hi 8))))
    (c816-fix-emu-s)
    (set-reg pbr bk)
    (branch-to (wrap 16 (+ ret 1)))))

(defop (rti :c816) "Return from Interrupt" :none ((:imp #x40))
  (c816-io)
  (c816-io)
  (let ((pv (c816-pull-old)))
    (set-reg p pv)
    (c816-fix-regs)
    (let* ((lo (c816-pull-old))
           (hi (c816-pull-old)))
      (unless (emu-p)
        (set-reg pbr (c816-pull-old)))
      (branch-to (logior lo (ash hi 8))))))

;;; ---- stack pushes and pulls -----------------------------------------------------------

(defop (pha :c816) "Push Accumulator on Stack" :imp ((:imp #x48))
  (if (m8-p)
      (c816-push-old (wrap 8 (reg-a)))
      (progn (c816-push-old (ash (reg-a) -8))
             (c816-push-old (wrap 8 (reg-a))))))

(defop (pla :c816) "Pull Accumulator from Stack" :imp ((:imp #x68))
  (c816-io)
  (if (m8-p)
      (let ((r (c816-pull-old))) (c816-set-a8 r) (c816-nz8 r))
      (let* ((lo (c816-pull-old)) (hi (c816-pull-old)) (r (logior lo (ash hi 8))))
        (c816-set-a16 r) (c816-nz16 r))))

(defop (phx :c816) "Push Index X on Stack" :imp ((:imp #xDA))
  (if (x8-p)
      (c816-push-old (wrap 8 (reg-x)))
      (progn (c816-push-old (ash (reg-x) -8))
             (c816-push-old (wrap 8 (reg-x))))))

(defop (plx :c816) "Pull Index X from Stack" :imp ((:imp #xFA))
  (c816-io)
  (if (x8-p)
      (let ((r (c816-pull-old))) (c816-set-x8 r) (c816-nz8 r))
      (let* ((lo (c816-pull-old)) (hi (c816-pull-old)) (r (logior lo (ash hi 8))))
        (c816-set-x16 r) (c816-nz16 r))))

(defop (phy :c816) "Push Index Y on Stack" :imp ((:imp #x5A))
  (if (x8-p)
      (c816-push-old (wrap 8 (reg-y)))
      (progn (c816-push-old (ash (reg-y) -8))
             (c816-push-old (wrap 8 (reg-y))))))

(defop (ply :c816) "Pull Index Y from Stack" :imp ((:imp #x7A))
  (c816-io)
  (if (x8-p)
      (let ((r (c816-pull-old))) (c816-set-y8 r) (c816-nz8 r))
      (let* ((lo (c816-pull-old)) (hi (c816-pull-old)) (r (logior lo (ash hi 8))))
        (c816-set-y16 r) (c816-nz16 r))))

(defop (php :c816) "Push Processor Status on Stack" :imp ((:imp #x08))
  (c816-push-old (if (emu-p) (logior (reg p) #x30) (reg p))))

(defop (plp :c816) "Pull Processor Status from Stack" :imp ((:imp #x28))
  (c816-io)
  (set-reg p (c816-pull-old))
  (c816-fix-regs))

(defop (phd :c816) "Push Direct Page Register on Stack" :imp ((:imp #x0B))
  (c816-push-new (ash (reg dp) -8))
  (c816-push-new (wrap 8 (reg dp)))
  (c816-fix-emu-s))

(defop (pld :c816) "Pull Direct Page Register from Stack" :imp ((:imp #x2B))
  (c816-io)
  (let* ((lo (c816-pull-new)) (hi (c816-pull-new)) (r (logior lo (ash hi 8))))
    (c816-fix-emu-s)
    (set-reg dp r)
    (c816-nz16 r)))

(defop (phk :c816) "Push Program Bank Register on Stack" :imp ((:imp #x4B))
  (c816-push-new (reg pbr))
  (c816-fix-emu-s))

(defop (phb :c816) "Push Data Bank Register on Stack" :imp ((:imp #x8B))
  (c816-push-new (reg dbr))
  (c816-fix-emu-s))

(defop (plb :c816) "Pull Data Bank Register from Stack" :imp ((:imp #xAB))
  (c816-io)
  (let ((r (c816-pull-new)))
    (c816-fix-emu-s)
    (set-reg dbr r)
    (c816-nz8 r)))

(defop (pea :c816) "Push Effective Absolute Address" :none ((:abs #xF4))
  (let* ((lo (c816-fetch-byte 1)) (hi (c816-fetch-byte 2)))
    (c816-push-new hi)
    (c816-push-new lo)
    (c816-fix-emu-s)))

(defop (pei :c816) "Push Effective Indirect Address" :none ((:zp #xD4))
  (let ((off (c816-fetch-byte 1)))
    (c816-dp-extra)
    (let* ((a (wrap 16 (+ (reg dp) off)))
           (lo (c816-rd a))
           (hi (c816-rd (wrap 16 (+ a 1)))))
      (c816-push-new hi)
      (c816-push-new lo)
      (c816-fix-emu-s))))

(defop (per :c816) "Push Effective PC Relative Indirect Address" :none ((:rell #x62))
  (let* ((lo (c816-fetch-byte 1))
         (hi (c816-fetch-byte 2))
         (val (wrap 16 (+ (insn-pc) 3 (logior lo (ash hi 8))))))
    (c816-io)
    (c816-push-new (ash val -8))
    (c816-push-new (wrap 8 val))
    (c816-fix-emu-s)))

;;; ---- block moves (MVN, MVP) -----------------------------------------------------------

(defmacro c816-block-move (delta)
  `(let* ((dst (c816-fetch-byte 1))
          (src (c816-fetch-byte 2))
          (v (c816-rd (logior (ash src 16) (reg-x)))))
     (c816-wr (logior (ash dst 16) (reg-y)) v)
     (set-reg dbr dst)
     (c816-io)
     (c816-io)
     (if (x8-p)
         (progn (c816-set-x8 (wrap 8 (+ (reg-x) ,delta)))
                (c816-set-y8 (wrap 8 (+ (reg-y) ,delta))))
         (progn (c816-set-x16 (wrap 16 (+ (reg-x) ,delta)))
                (c816-set-y16 (wrap 16 (+ (reg-y) ,delta)))))
     (let ((rem (wrap 16 (- (reg-a) 1))))
       (c816-set-a16 rem)
       (when (/= rem #xFFFF)
         (branch-to (insn-pc))))))

(defop (mvn :c816) "Block Move Next" :none ((:bm #x54)) (c816-block-move 1))
(defop (mvp :c816) "Block Move Previous" :none ((:bm #x44)) (c816-block-move -1))

;;; ---- BRK, COP and interrupts ----------------------------------------------------------

(defconstant +c816-vec-cop-n+   #xFFE4)
(defconstant +c816-vec-brk-n+   #xFFE6)
(defconstant +c816-vec-abort-n+ #xFFE8)
(defconstant +c816-vec-nmi-n+   #xFFEA)
(defconstant +c816-vec-irq-n+   #xFFEE)
(defconstant +c816-vec-cop-e+   #xFFF4)
(defconstant +c816-vec-abort-e+ #xFFF8)
(defconstant +c816-vec-nmi-e+   #xFFFA)
(defconstant +c816-vec-rst-e+   #xFFFC)
(defconstant +c816-vec-irq-e+   #xFFFE)

(defmacro c816-soft-int (vec-n vec-e)
  `(let ((ret (wrap 16 (+ (insn-pc) 2))))
     (c816-fetch-byte 1)
     (if (emu-p)
         (progn
           (c816-push-old (ash ret -8))
           (c816-push-old (wrap 8 ret))
           (c816-push-old (logior (reg p) #x30))
           (set-reg-fields p i 1 d 0)
           (set-reg pbr 0)
           (let* ((lo (c816-rd ,vec-e)) (hi (c816-rd (+ ,vec-e 1))))
             (branch-to (logior lo (ash hi 8)))))
         (progn
           (c816-push-old (reg pbr))
           (c816-push-old (ash ret -8))
           (c816-push-old (wrap 8 ret))
           (c816-push-old (reg p))
           (set-reg-fields p i 1 d 0)
           (set-reg pbr 0)
           (let* ((lo (c816-rd ,vec-n)) (hi (c816-rd (+ ,vec-n 1))))
             (branch-to (logior lo (ash hi 8))))))
     (set-reg ipoll 0)))

(defop (brk :c816) "Software Break" :none ((:imm #x00))
  (c816-soft-int +c816-vec-brk-n+ +c816-vec-irq-e+))

(defop (cop :c816) "Co-Processor Enable" :none ((:imm #x02))
  (c816-soft-int +c816-vec-cop-n+ +c816-vec-cop-e+))
