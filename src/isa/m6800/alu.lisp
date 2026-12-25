;;;; alu.lisp - MC6800/MC6801/MC6803 stack, memory, ALU, shifts, DAA, MUL and branches.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.m6800)

(defsemantics m6800 m6800-add-cycles ((n u32))
  (setf (m6800-cycles cpu) (wrap 64 (+ (m6800-cycles cpu) n)))
  nil)

(defsemantics m6800 m6800-d ()
  (logior (ash (reg a) 8) (reg b)))

(defsemantics m6800 m6800-set-d ((v u16))
  (progn (set-reg a (logand (ash v -8) #xFF))
         (set-reg b (logand v #xFF)))
  nil)

(defun-in-place m6800-rd8 (a)
  "the byte at A, through the machine's bus"
  (declare (type u16 a))
  (m6800-bus-read8 a))

(defun-in-place m6800-wr8 (a v)
  "V to the byte at A, through the machine's bus"
  (declare (type u16 a) (type u8 v))
  (m6800-bus-write8 a v)
  nil)

(defun-in-place m6800-rd16 (a)
  "big-endian 16-bit read at A"
  (declare (type u16 a))
  (let ((hi (m6800-rd8 a))
        (lo (m6800-rd8 (wrap 16 (+ a 1)))))
    (declare (type u8 hi lo))
    (logior (ash hi 8) lo)))

(defun-in-place m6800-wr16 (a v)
  "big-endian 16-bit write at A"
  (declare (type u16 a) (type u16 v))
  (m6800-wr8 a (logand (ash v -8) #xFF))
  (m6800-wr8 (wrap 16 (+ a 1)) (logand v #xFF))
  nil)

(defsemantics m6800 m6800-cpu-rd8 ((a u16))
  "Read byte at A, routing #x0000..#x001F to internal MC6801/6803 I/O page when sys-mode = 1."
  (if (and (/= (m6800-sys-mode cpu) 0) (< a #x0020))
      (m6800-io-read cpu (logand a #x1F))
      (m6800-bus-read8 a)))

(defsemantics m6800 m6800-cpu-wr8 ((a u16) (v u8))
  "Write byte V at A, routing #x0000..#x001F to internal MC6801/6803 I/O page when sys-mode = 1."
  (if (and (/= (m6800-sys-mode cpu) 0) (< a #x0020))
      (m6800-io-write cpu (logand a #x1F) v)
      (m6800-bus-write8 a v))
  nil)

(defsemantics m6800 m6800-cpu-rd16 ((a u16))
  "Big-endian 16-bit CPU read at A (routes #x0000..#x001F in sys-mode = 1)."
  (let ((hi (m6800-cpu-rd8 cpu a))
        (lo (m6800-cpu-rd8 cpu (wrap 16 (+ a 1)))))
    (declare (type u8 hi lo))
    (logior (ash hi 8) lo)))

(defsemantics m6800 m6800-cpu-wr16 ((a u16) (v u16))
  "Big-endian 16-bit CPU write at A (routes #x0000..#x001F in sys-mode = 1)."
  (m6800-cpu-wr8 cpu a (logand (ash v -8) #xFF))
  (m6800-cpu-wr8 cpu (wrap 16 (+ a 1)) (logand v #xFF))
  nil)

(defsemantics m6800 m6800-fetch8 ()
  (let ((pc (m6800-pc cpu)))
    (declare (type u16 pc))
    (setf (m6800-pc cpu) (wrap 16 (+ pc 1)))
    (m6800-cpu-rd8 cpu pc)))

(defsemantics m6800 m6800-fetch16 ()
  (let ((hi (m6800-fetch8 cpu))
        (lo (m6800-fetch8 cpu)))
    (declare (type u8 hi lo))
    (logior (ash hi 8) lo)))

(defun-in-place m6800-s8 (b)
  "the byte B read as a signed displacement"
  (declare (type u8 b))
  (if (logbitp 7 b) (- b 256) b))

;;; ---- Stack (SP points to next free byte: write-then-dec / inc-then-read) ----------------------

(defsemantics m6800 m6800-push8 ((v u8))
  (let ((sp (reg sp)))
    (declare (type u16 sp))
    (m6800-cpu-wr8 cpu sp v)
    (set-reg sp (wrap 16 (- sp 1))))
  nil)

(defsemantics m6800 m6800-push16 ((v u16))
  (m6800-push8 cpu (logand v #xFF))
  (m6800-push8 cpu (logand (ash v -8) #xFF))
  nil)

(defsemantics m6800 m6800-pull8 ()
  (let ((sp (wrap 16 (+ (reg sp) 1))))
    (declare (type u16 sp))
    (set-reg sp sp)
    (m6800-cpu-rd8 cpu sp)))

(defsemantics m6800 m6800-pull16 ()
  (let ((hi (m6800-pull8 cpu))
        (lo (m6800-pull8 cpu)))
    (declare (type u8 hi lo))
    (logior (ash hi 8) lo)))

;;; ---- Condition Code Flag Helpers --------------------------------------------------------------

(defsemantics m6800 m6800-set-cc ((mask u8) (bits u8))
  (set-reg cc (logior +cc-fixed+
                (logand (reg cc) (logxor #xFF mask))
                (logand bits mask)))
  nil)

(defsemantics m6800 m6800-nzv0-8 ((v u8))
  (let ((fl (logior (if (logbitp 7 v) +cc-n+ 0)
                    (if (= v 0) +cc-z+ 0))))
    (declare (type u8 fl))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+) fl))
  v)

(defsemantics m6800 m6800-nzv0-16 ((v u16))
  (let ((fl (logior (if (logbitp 15 v) +cc-n+ 0)
                    (if (= v 0) +cc-z+ 0))))
    (declare (type u8 fl))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+) fl))
  v)

;;; ---- 8-bit ALU --------------------------------------------------------------------------------

(defsemantics m6800 m6800-add8 ((a u8) (b u8) (cin u8))
  (let* ((sum (+ a b cin))
         (r (logand sum #xFF))
         (h (if (> (+ (logand a #x0F) (logand b #x0F) cin) #x0F) +cc-h+ 0))
         (v (if (logbitp 7 (logand (logxor a r) (logxor b r))) +cc-v+ 0))
         (c (if (> sum #xFF) +cc-c+ 0))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0)))
    (declare (type u16 sum) (type u8 r h v c n z))
    (m6800-set-cc cpu (logior +cc-h+ +cc-n+ +cc-z+ +cc-v+ +cc-c+)
                  (logior h n z v c))
    r))

(defsemantics m6800 m6800-sub8 ((a u8) (b u8) (cin u8))
  (let* ((diff (- a b cin))
         (r (logand diff #xFF))
         (v (if (logbitp 7 (logand (logxor a b) (logxor a r))) +cc-v+ 0))
         (c (if (< diff 0) +cc-c+ 0))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0)))
    (declare (type s32 diff) (type u8 r v c n z))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+)
                  (logior n z v c))
    r))

(defsemantics m6800 m6800-neg8 ((v u8))
  (let* ((r (logand (- 0 v) #xFF))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (= r #x80) +cc-v+ 0))
         (c (if (/= r 0) +cc-c+ 0)))
    (declare (type u8 r n z ov c))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c))
    r))

(defsemantics m6800 m6800-com8 ((v u8))
  (let* ((r (logxor v #xFF))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0)))
    (declare (type u8 r n z))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z +cc-c+))
    r))

(defsemantics m6800 m6800-lsr8 ((v u8))
  (let* ((c (if (logbitp 0 v) +cc-c+ 0))
         (r (ash v -1))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= c 0) +cc-v+ 0))) ; V = N xor C = 0 xor C
    (declare (type u8 c r z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior z ov c))
    r))

(defsemantics m6800 m6800-ror8 ((v u8))
  (let* ((cin (if (/= (logand (reg cc) +cc-c+) 0) #x80 0))
         (c (if (logbitp 0 v) +cc-c+ 0))
         (r (logior cin (ash v -1)))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= (if (/= n 0) 1 0) (if (/= c 0) 1 0)) +cc-v+ 0)))
    (declare (type u8 cin c r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c))
    r))

(defsemantics m6800 m6800-asr8 ((v u8))
  (let* ((c (if (logbitp 0 v) +cc-c+ 0))
         (r (logior (logand v #x80) (ash v -1)))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= (if (/= n 0) 1 0) (if (/= c 0) 1 0)) +cc-v+ 0)))
    (declare (type u8 c r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c))
    r))

(defsemantics m6800 m6800-asl8 ((v u8))
  (let* ((c (if (logbitp 7 v) +cc-c+ 0))
         (r (logand (ash v 1) #xFF))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= (if (/= n 0) 1 0) (if (/= c 0) 1 0)) +cc-v+ 0)))
    (declare (type u8 c r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c))
    r))

(defsemantics m6800 m6800-rol8 ((v u8))
  (let* ((cin (if (/= (logand (reg cc) +cc-c+) 0) 1 0))
         (c (if (logbitp 7 v) +cc-c+ 0))
         (r (logior (logand (ash v 1) #xFF) cin))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= (if (/= n 0) 1 0) (if (/= c 0) 1 0)) +cc-v+ 0)))
    (declare (type u8 cin c r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c))
    r))

(defsemantics m6800 m6800-dec8 ((v u8))
  (let* ((r (logand (- v 1) #xFF))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (= v #x80) +cc-v+ 0)))
    (declare (type u8 r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+) (logior n z ov))
    r))

(defsemantics m6800 m6800-inc8 ((v u8))
  (let* ((r (logand (+ v 1) #xFF))
         (n (if (logbitp 7 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (= v #x7F) +cc-v+ 0)))
    (declare (type u8 r n z ov))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+) (logior n z ov))
    r))

(defsemantics m6800 m6800-tst8 ((v u8))
  (let ((n (if (logbitp 7 v) +cc-n+ 0))
        (z (if (= v 0) +cc-z+ 0)))
    (declare (type u8 n z))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z)))
  v)

(defsemantics m6800 m6800-clr8 ()
  (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) +cc-z+)
  0)

(defsemantics m6800 m6800-daa ()
  "Motorola MC6800 decimal adjust accumulator A after ADD/ADC/ABA"
  (let* ((a (reg a))
         (cc (reg cc))
         (lo (logand a #x0F))
         (hi (logand (ash a -4) #x0F))
         (cf (if (/= (logand cc +cc-c+) 0) 1 0))
         (hf (if (/= (logand cc +cc-h+) 0) 1 0))
         (corr 0)
         (new-c cf))
    (declare (type u8 a cc lo hi cf hf corr new-c))
    (when (or (= hf 1) (> lo 9))
      (setq corr (logior corr #x06)))
    (when (or (= cf 1) (> hi 9) (and (> hi 8) (> lo 9)))
      (setq corr (logior corr #x60) new-c 1))
    (let* ((sum (+ a corr))
           (r (logand sum #xFF))
           (n (if (logbitp 7 r) +cc-n+ 0))
           (z (if (= r 0) +cc-z+ 0))
           (c (if (or (= new-c 1) (> sum #xFF)) +cc-c+ 0)))
      (declare (type u16 sum) (type u8 r n z c))
      (set-reg a r)
      (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-c+) (logior n z c))))
  nil)

;;; ---- 16-bit ALU (MC6800 CPX + MC6801/MC6803 ADDD/SUBD/ASLD/LSRD/MUL) --------------------------

(defsemantics m6800 m6800-add16 ((a u16) (b u16))
  (let* ((sum (+ a b))
         (r (logand sum #xFFFF))
         (v (if (logbitp 15 (logand (logxor a r) (logxor b r))) +cc-v+ 0))
         (c (if (> sum #xFFFF) +cc-c+ 0))
         (n (if (logbitp 15 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0)))
    (declare (type u32 sum) (type u16 r) (type u8 v c n z))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z v c))
    r))

(defsemantics m6800 m6800-sub16 ((a u16) (b u16))
  (let* ((diff (- a b))
         (r (logand diff #xFFFF))
         (v (if (logbitp 15 (logand (logxor a b) (logxor a r))) +cc-v+ 0))
         (c (if (< diff 0) +cc-c+ 0))
         (n (if (logbitp 15 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0)))
    (declare (type s32 diff) (type u16 r) (type u8 v c n z))
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z v c))
    r))

(defsemantics m6800 m6800-lsrd ()
  (let* ((d (m6800-d cpu))
         (c (if (logbitp 0 d) +cc-c+ 0))
         (r (ash d -1))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= c 0) +cc-v+ 0)))
    (declare (type u16 d r) (type u8 c z ov))
    (m6800-set-d cpu r)
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior z ov c)))
  nil)

(defsemantics m6800 m6800-asld ()
  (let* ((d (m6800-d cpu))
         (c (if (logbitp 15 d) +cc-c+ 0))
         (r (logand (ash d 1) #xFFFF))
         (n (if (logbitp 15 r) +cc-n+ 0))
         (z (if (= r 0) +cc-z+ 0))
         (ov (if (/= (if (/= n 0) 1 0) (if (/= c 0) 1 0)) +cc-v+ 0)))
    (declare (type u16 d r) (type u8 c n z ov))
    (m6800-set-d cpu r)
    (m6800-set-cc cpu (logior +cc-n+ +cc-z+ +cc-v+ +cc-c+) (logior n z ov c)))
  nil)

(defsemantics m6800 m6800-mul ()
  "MC6801/MC6803 unsigned 8x8 -> 16-bit multiply: D = A * B; C = bit 7 of B"
  (let* ((prod (* (reg a) (reg b)))
         (c (if (logbitp 7 (logand prod #xFF)) +cc-c+ 0)))
    (declare (type u16 prod) (type u8 c))
    (m6800-set-d cpu prod)
    (m6800-set-cc cpu +cc-c+ c))
  nil)

;;; ---- Branch Conditions (20h..2Fh) -------------------------------------------------------------

(defun-in-place m6800-branch-cond (cc cond-code)
  "1 when branch condition COND-CODE holds in the flags CC"
  (declare (type u8 cc cond-code))
  (let ((c (if (/= (logand cc +cc-c+) 0) 1 0))
        (v (if (/= (logand cc +cc-v+) 0) 1 0))
        (z (if (/= (logand cc +cc-z+) 0) 1 0))
        (n (if (/= (logand cc +cc-n+) 0) 1 0)))
    (declare (type u8 c v z n))
    (case (logand cond-code #x0F)
      (#x0 1)                                     ; BRA
      (#x1 0)                                     ; BRN (6801/6803)
      (#x2 (if (and (= c 0) (= z 0)) 1 0))        ; BHI
      (#x3 (if (or (= c 1) (= z 1)) 1 0))         ; BLS
      (#x4 (if (= c 0) 1 0))                      ; BCC / BHS
      (#x5 (if (= c 1) 1 0))                      ; BCS / BLO
      (#x6 (if (= z 0) 1 0))                      ; BNE
      (#x7 (if (= z 1) 1 0))                      ; BEQ
      (#x8 (if (= v 0) 1 0))                      ; BVC
      (#x9 (if (= v 1) 1 0))                      ; BVS
      (#xA (if (= n 0) 1 0))                      ; BPL
      (#xB (if (= n 1) 1 0))                      ; BMI
      (#xC (if (= n v) 1 0))                      ; BGE
      (#xD (if (/= n v) 1 0))                     ; BLT
      (#xE (if (and (= z 0) (= n v)) 1 0))        ; BGT
      (t   (if (or (= z 1) (/= n v)) 1 0)))))     ; BLE
