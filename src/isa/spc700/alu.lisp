;;;; alu.lisp - Sony SPC700 memory/stack/direct-page helpers, 8/16-bit ALU, MUL, DIV, DAA/DAS.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.spc700)

;;; ---- Bus, Direct Page & Stack Helpers -----------------------------------------------------------

(defun-in-place spc-rd8 (addr)
  "the byte at ADDR, through the machine's bus"
  (declare (type u16 addr))
  (spc700-bus-read8 addr))

(defun-in-place spc-wr8 (addr val)
  "VAL to the byte at ADDR, through the machine's bus"
  (declare (type u16 addr) (type u8 val))
  (spc700-bus-write8 addr val)
  nil)

(defun-in-place spc-rd16 (addr)
  "the little-endian word at ADDR"
  (declare (type u16 addr))
  (let ((lo (spc-rd8 addr))
        (hi (spc-rd8 (logand (+ addr 1) #xFFFF))))
    (declare (type u8 lo hi))
    (logior lo (ash hi 8))))

(defsemantics spc700 spc-dp-addr ((off u8))
  "compute direct-page address: (P << 8) | (off & FFh)"
  (let ((base (if (/= (logand (reg psw) +psw-p+) 0) #x100 0)))
    (declare (type u16 base))
    (logior base off)))

(defsemantics spc700 spc-dp-rd16 ((off u8))
  "read 16-bit value from direct page wrapping within the 256-byte direct page"
  (let ((lo (spc-rd8 (spc-dp-addr cpu off)))
        (hi (spc-rd8 (spc-dp-addr cpu (logand (+ off 1) #xFF)))))
    (declare (type u8 lo hi))
    (logior lo (ash hi 8))))

(defsemantics spc700 spc-fetch8 ()
  (let* ((pc (spc700-pc cpu))
         (v (spc-rd8 pc)))
    (declare (type u16 pc) (type u8 v))
    (setf (spc700-pc cpu) (logand (+ pc 1) #xFFFF))
    v))

(defsemantics spc700 spc-fetch16 ()
  (let* ((lo (spc-fetch8 cpu))
         (hi (spc-fetch8 cpu)))
    (declare (type u8 lo hi))
    (logior lo (ash hi 8))))

(defsemantics spc700 spc-push8 ((val u8))
  (let ((sp (reg sp)))
    (declare (type u8 sp))
    (spc-wr8 (logior #x100 sp) val)
    (set-reg sp (logand (- sp 1) #xFF)))
  nil)

(defsemantics spc700 spc-pop8 ()
  (let ((sp (logand (+ (reg sp) 1) #xFF)))
    (declare (type u8 sp))
    (set-reg sp sp)
    (spc-rd8 (logior #x100 sp))))

(defsemantics spc700 spc-push16 ((val u16))
  (spc-push8 cpu (logand (ash val -8) #xFF))
  (spc-push8 cpu (logand val #xFF))
  nil)

(defsemantics spc700 spc-pop16 ()
  (let* ((lo (spc-pop8 cpu))
         (hi (spc-pop8 cpu)))
    (declare (type u8 lo hi))
    (logior lo (ash hi 8))))

(defsemantics spc700 spc700-ya ()
  (logior (reg a) (ash (reg y) 8)))

(defsemantics spc700 spc700-set-ya ((val u16))
  (progn (set-reg a (logand val #xFF))
         (set-reg y (logand (ash val -8) #xFF)))
  nil)

(defsemantics spc700 spc-add-cycles ((n u32))
  (setf (spc700-cycles cpu) (wrap 64 (+ (spc700-cycles cpu) n)))
  nil)

;;; ---- Flag Helpers -------------------------------------------------------------------------------

(defsemantics spc700 spc-set-flag ((mask u8) (on-p u8))
  (if (/= on-p 0)
      (set-reg psw (logior (reg psw) mask))
      (set-reg psw (logand (reg psw) (logxor #xFF mask))))
  nil)

(defsemantics spc700 spc-set-nz8 ((v u8))
  (let ((p (logand (reg psw) #x7D)))
    (declare (type u8 p))
    (when (= v 0) (setq p (logior p +psw-z+)))
    (when (/= (logand v #x80) 0) (setq p (logior p +psw-n+)))
    (set-reg psw p))
  v)

(defsemantics spc700 spc-set-nz16 ((v u16))
  (let ((p (logand (reg psw) #x7D)))
    (declare (type u8 p))
    (when (= v 0) (setq p (logior p +psw-z+)))
    (when (/= (logand v #x8000) 0) (setq p (logior p +psw-n+)))
    (set-reg psw p))
  v)

(defsemantics spc700 spc-branch ((rel u8) (cond-p u8))
  (if (/= cond-p 0)
      (let* ((s (if (>= rel #x80) (- (the s32 rel) 256) (the s32 rel)))
             (npc (logand (+ (the s32 (spc700-pc cpu)) s) #xFFFF)))
        (declare (type s32 s) (type u16 npc))
        (setf (spc700-pc cpu) npc)
        (spc-add-cycles cpu 2))
      nil)
  nil)

;;; ---- 8-bit ALU ----------------------------------------------------------------------------------

(defsemantics spc700 spc-or8 ((x u8) (y u8))
  (spc-set-nz8 cpu (logior x y)))

(defsemantics spc700 spc-and8 ((x u8) (y u8))
  (spc-set-nz8 cpu (logand x y)))

(defsemantics spc700 spc-eor8 ((x u8) (y u8))
  (spc-set-nz8 cpu (logxor x y)))

(defsemantics spc700 spc-cmp8 ((x u8) (y u8))
  (let ((r (logand (- x y) #xFF)))
    (declare (type u8 r))
    (spc-set-flag cpu +psw-c+ (if (>= x y) 1 0))
    (spc-set-nz8 cpu r))
  nil)

(defsemantics spc700 spc-adc8 ((x u8) (y u8))
  (let* ((c (if (/= (logand (reg psw) +psw-c+) 0) 1 0))
         (sum (+ (the u16 x) y c))
         (res (logand sum #xFF))
         (h (if (> (+ (logand x #x0F) (logand y #x0F) c) #x0F) 1 0))
         (v (if (/= (logand (logxor (logxor x y) #xFF) (logxor x res) #x80) 0) 1 0)))
    (declare (type u8 c res h v) (type u16 sum))
    (spc-set-flag cpu +psw-c+ (if (> sum #xFF) 1 0))
    (spc-set-flag cpu +psw-h+ h)
    (spc-set-flag cpu +psw-v+ v)
    (spc-set-nz8 cpu res)))

(defsemantics spc700 spc-sbc8 ((x u8) (y u8))
  (spc-adc8 cpu x (logxor y #xFF)))

(defsemantics spc700 spc-asl8 ((v u8))
  (spc-set-flag cpu +psw-c+ (if (/= (logand v #x80) 0) 1 0))
  (spc-set-nz8 cpu (logand (ash v 1) #xFF)))

(defsemantics spc700 spc-lsr8 ((v u8))
  (spc-set-flag cpu +psw-c+ (logand v 1))
  (spc-set-nz8 cpu (ash v -1)))

(defsemantics spc700 spc-rol8 ((v u8))
  (let ((c (logand (reg psw) +psw-c+)))
    (declare (type u8 c))
    (spc-set-flag cpu +psw-c+ (if (/= (logand v #x80) 0) 1 0))
    (spc-set-nz8 cpu (logior (logand (ash v 1) #xFE) c))))

(defsemantics spc700 spc-ror8 ((v u8))
  (let ((c (if (/= (logand (reg psw) +psw-c+) 0) #x80 0)))
    (declare (type u8 c))
    (spc-set-flag cpu +psw-c+ (logand v 1))
    (spc-set-nz8 cpu (logior (ash v -1) c))))

(defsemantics spc700 spc-daa ()
  (let ((a (reg a))
        (c (/= (logand (reg psw) +psw-c+) 0))
        (h (/= (logand (reg psw) +psw-h+) 0)))
    (declare (type u8 a))
    (when (or c (> a #x99))
      (setq a (logand (+ a #x60) #xFF))
      (spc-set-flag cpu +psw-c+ 1))
    (when (or h (> (logand a #x0F) 9))
      (setq a (logand (+ a #x06) #xFF)))
    (set-reg a (spc-set-nz8 cpu a)))
  nil)

(defsemantics spc700 spc-das ()
  (let ((a (reg a))
        (c (/= (logand (reg psw) +psw-c+) 0))
        (h (/= (logand (reg psw) +psw-h+) 0)))
    (declare (type u8 a))
    (when (or (not c) (> a #x99))
      (setq a (logand (- a #x60) #xFF))
      (spc-set-flag cpu +psw-c+ 0))
    (when (or (not h) (> (logand a #x0F) 9))
      (setq a (logand (- a #x06) #xFF)))
    (set-reg a (spc-set-nz8 cpu a)))
  nil)

;;; ---- 16-bit YA ALU, MUL YA & Silicon 9-step DIV YA,X --------------------------------------------

(defsemantics spc700 spc-addw ((ya u16) (val u16))
  (let* ((lo (+ (logand ya #xFF) (logand val #xFF)))
         (c0 (if (> lo #xFF) 1 0))
         (hi-a (ash ya -8))
         (hi-b (ash val -8))
         (hi (+ hi-a hi-b c0))
         (res (logior (logand lo #xFF) (ash (logand hi #xFF) 8)))
         (h (if (> (+ (logand hi-a #x0F) (logand hi-b #x0F) c0) #x0F) 1 0))
         (v (if (/= (logand (logxor (logxor hi-a hi-b) #xFF) (logxor hi-a (logand hi #xFF)) #x80) 0) 1 0)))
    (declare (type u16 lo hi res) (type u8 c0 hi-a hi-b h v))
    (spc-set-flag cpu +psw-c+ (if (> hi #xFF) 1 0))
    (spc-set-flag cpu +psw-h+ h)
    (spc-set-flag cpu +psw-v+ v)
    (spc700-set-ya cpu (spc-set-nz16 cpu res)))
  nil)

(defsemantics spc700 spc-subw ((ya u16) (val u16))
  (let* ((lo (- (the s32 (logand ya #xFF)) (the s32 (logand val #xFF))))
         (b0 (if (< lo 0) 1 0))
         (hi-a (ash ya -8))
         (hi-b (ash val -8))
         (hi (- (- (the s32 hi-a) (the s32 hi-b)) b0))
         (res (logior (logand lo #xFF) (ash (logand hi #xFF) 8)))
         (h (if (>= (- (- (the s32 (logand hi-a #x0F)) (the s32 (logand hi-b #x0F))) b0) 0) 1 0))
         (v (if (/= (logand (logxor hi-a hi-b) (logxor hi-a (logand hi #xFF)) #x80) 0) 1 0)))
    (declare (type s32 lo hi) (type u16 res) (type u8 b0 hi-a hi-b h v))
    (spc-set-flag cpu +psw-c+ (if (>= hi 0) 1 0))
    (spc-set-flag cpu +psw-h+ h)
    (spc-set-flag cpu +psw-v+ v)
    (spc700-set-ya cpu (spc-set-nz16 cpu res)))
  nil)

(defsemantics spc700 spc-mul ()
  (let ((prod (* (the u16 (reg y)) (the u16 (reg a)))))
    (declare (type u16 prod))
    (spc700-set-ya cpu prod)
    ;; MUL sets N and Z strictly from the upper byte Y
    (spc-set-nz8 cpu (reg y)))
  nil)

(defsemantics spc700 spc-div ()
  "hardware-exact 9-step 17-bit shift/subtract DIV YA,X (including Y>=X overflow & X=0)"
  (let ((y (reg y))
        (a (reg a))
        (x (reg x)))
    (declare (type u8 y a x))
    (spc-set-flag cpu +psw-h+ (if (>= (logand y #x0F) (logand x #x0F)) 1 0))
    (spc-set-flag cpu +psw-v+ (if (>= y x) 1 0))
    (let ((yva (logior (ash (the u32 y) 8) a))
          (x9  (ash (the u32 x) 9)))
      (declare (type u32 yva x9))
      (dotimes (i 9)
        (setq yva (logand (logior (ash yva 1) (logand (ash yva -16) 1)) #x1FFFF))
        (when (>= yva x9)
          (setq yva (logxor yva 1)))
        (when (/= (logand yva 1) 0)
          (setq yva (logand (- yva x9) #x1FFFF))))
      (progn (set-reg a (logand yva #xFF))
         (set-reg y (logand (ash yva -9) #xFF)))
      (spc-set-nz8 cpu (reg a))))
  nil)
