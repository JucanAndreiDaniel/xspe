;;;; ops.lisp - NEC V810 integer, multiply/divide, shifts, bit-string, branches,
;;;;            memory/I/O, atomic CAXI, system registers and exception semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

;;; ---- Format I (16-bit Register-Register) -----------------------------------

(defv810 mov (:asm "mov" r1 r2) (:doc "Move Register")
  (set-reg gpr r2 (reg gpr r1)))

(defv810 add (:asm "add" r1 r2) (:doc "Add Register")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (wrap 32 (+ a b))))
    (v810-set-zsoc cpu res (add-overflow 32 a b 0) (carry-out 32 a b 0))
    (set-reg gpr r2 res)))

(defv810 sub (:asm "sub" r1 r2) (:doc "Subtract Register (r2 -= r1)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (wrap 32 (- a b))))
    (v810-set-zsoc cpu res (sub-overflow 32 a b 0) (borrow-out 32 a b 0))
    (set-reg gpr r2 res)))

(defv810 cmp (:asm "cmp" r1 r2) (:doc "Compare Register (r2 - r1 -> PSW)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (wrap 32 (- a b))))
    (v810-set-zsoc cpu res (sub-overflow 32 a b 0) (borrow-out 32 a b 0))))

(defun v810-do-shl (cpu r2 cnt)
  (declare (type v810 cpu) (type (unsigned-byte 8) r2 cnt))
  (let* ((a (aref (v810-r cpu) r2))
         (k (logand cnt 31))
         (cy (if (= k 0) 0 (bit-at a (- 32 k))))
         (res (wrap 32 (ash a k))))
    (v810-set-zsoc cpu res 0 cy)
    (when (/= r2 0) (setf (aref (v810-r cpu) r2) res)))
  nil)

(defun v810-do-shr (cpu r2 cnt)
  (declare (type v810 cpu) (type (unsigned-byte 8) r2 cnt))
  (let* ((a (aref (v810-r cpu) r2))
         (k (logand cnt 31))
         (cy (if (= k 0) 0 (bit-at a (- k 1))))
         (res (ash a (- k))))
    (v810-set-zsoc cpu res 0 cy)
    (when (/= r2 0) (setf (aref (v810-r cpu) r2) res)))
  nil)

(defun v810-do-sar (cpu r2 cnt)
  (declare (type v810 cpu) (type (unsigned-byte 8) r2 cnt))
  (let* ((a (aref (v810-r cpu) r2))
         (k (logand cnt 31))
         (cy (if (= k 0) 0 (bit-at a (- k 1))))
         (res (wrap 32 (ash (sext 32 a) (- k)))))
    (v810-set-zsoc cpu res 0 cy)
    (when (/= r2 0) (setf (aref (v810-r cpu) r2) res)))
  nil)

(defv810 shl (:asm "shl" r1 r2) (:doc "Shift Left Logical by Register")
  (v810-do-shl cpu r2 (logand (reg gpr r1) 31)))

(defv810 shr (:asm "shr" r1 r2) (:doc "Shift Right Logical by Register")
  (v810-do-shr cpu r2 (logand (reg gpr r1) 31)))

(defv810 sar (:asm "sar" r1 r2) (:doc "Shift Right Arithmetic by Register")
  (v810-do-sar cpu r2 (logand (reg gpr r1) 31)))

(defv810 jmp (:asm "jmp" r1) (:doc "Jump Indirect ([r1] & ~1)")
  (branch-to (logand (reg gpr r1) #xFFFFFFFE)))

(defv810 mul (:asm "mul" r1 r2) (:doc "Signed 32x32->64 Multiply (r30:r2 = r2 * r1)")
  (let* ((prod (* (sext 32 (reg gpr r2)) (sext 32 (reg gpr r1))))
         (p64 (wrap 64 prod))
         (lo (bit-field p64 0 32))
         (hi (bit-field p64 32 32))
         (ov (b2i (/= prod (sext 32 lo)))))
    (set-reg gpr 30 hi)
    (set-reg gpr r2 lo)
    (v810-set-zso cpu lo ov)))

(defv810 mulu (:asm "mulu" r1 r2) (:doc "Unsigned 32x32->64 Multiply (r30:r2 = r2 * r1)")
  (let* ((prod (* (reg gpr r2) (reg gpr r1)))
         (lo (bit-field prod 0 32))
         (hi (bit-field prod 32 32))
         (ov (b2i (/= hi 0))))
    (set-reg gpr 30 hi)
    (set-reg gpr r2 lo)
    (v810-set-zso cpu lo ov)))

(defv810 div (:asm "div" r1 r2) (:doc "Signed 32/32 Divide (r2 = r2/r1, r30 = r2%r1)")
  (let ((n (sext 32 (reg gpr r2))) (d (sext 32 (reg gpr r1))))
    (cond
      ((= d 0)
       (setf (aref (v810-sr cpu) +sr-eipc+) (insn-pc)
             (aref (v810-sr cpu) +sr-eipsw+) (v810-psw cpu)
             (aref (v810-sr cpu) +sr-ecr+) #x0000FF80
             (aref (v810-sr cpu) +sr-psw+) (logior (v810-psw cpu) +psw-ep+ +psw-id+))
       (raise :divide-zero))
      ((and (= n #x-80000000) (= d -1))
       (set-reg gpr 30 0)
       (set-reg gpr r2 #x80000000)
       (v810-set-zso cpu #x80000000 1))
      (t
       (let ((q (wrap 32 (truncate n d)))
             (r (wrap 32 (rem n d))))
         (set-reg gpr 30 r)
         (set-reg gpr r2 q)
         (v810-set-zso cpu q 0))))))

(defv810 divu (:asm "divu" r1 r2) (:doc "Unsigned 32/32 Divide (r2 = r2/r1, r30 = r2%r1)")
  (let ((n (reg gpr r2)) (d (reg gpr r1)))
    (if (= d 0)
        (progn
          (setf (aref (v810-sr cpu) +sr-eipc+) (insn-pc)
                (aref (v810-sr cpu) +sr-eipsw+) (v810-psw cpu)
                (aref (v810-sr cpu) +sr-ecr+) #x0000FF80
                (aref (v810-sr cpu) +sr-psw+) (logior (v810-psw cpu) +psw-ep+ +psw-id+))
          (raise :divide-zero))
        (let ((q (truncate n d))
              (r (rem n d)))
          (set-reg gpr 30 r)
          (set-reg gpr r2 q)
          (v810-set-zso cpu q 0)))))

(defv810 or (:asm "or" r1 r2) (:doc "Bitwise OR")
  (let ((res (logior (reg gpr r2) (reg gpr r1))))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 and (:asm "and" r1 r2) (:doc "Bitwise AND")
  (let ((res (logand (reg gpr r2) (reg gpr r1))))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 xor (:asm "xor" r1 r2) (:doc "Bitwise XOR")
  (let ((res (logxor (reg gpr r2) (reg gpr r1))))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 not (:asm "not" r1 r2) (:doc "Bitwise NOT (r2 = ~r1)")
  (let ((res (wrap 32 (lognot (reg gpr r1)))))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

;;; ---- Format II (16-bit Immediate & System Instructions) --------------------

(defv810 mov-i (:asm "movi" (simm imm5) r2) (:doc "Move 5-bit Signed Immediate")
  (set-reg gpr r2 (wrap 32 (sext 5 imm5))))

(defv810 add-i (:asm "add5" (simm imm5) r2) (:doc "Add 5-bit Signed Immediate")
  (let* ((a (reg gpr r2)) (b (wrap 32 (sext 5 imm5)))
         (res (wrap 32 (+ a b))))
    (v810-set-zsoc cpu res (add-overflow 32 a b 0) (carry-out 32 a b 0))
    (set-reg gpr r2 res)))

(defv810 setf (:asm "setf" cond r2) (:doc "Set Flag Condition into Register (0 or 1)")
  (set-reg gpr r2 (v810-eval-cond cpu cond)))

(defv810 cmp-i (:asm "cmpi" (simm imm5) r2) (:doc "Compare 5-bit Signed Immediate (r2 - sext(imm5))")
  (let* ((a (reg gpr r2)) (b (wrap 32 (sext 5 imm5)))
         (res (wrap 32 (- a b))))
    (v810-set-zsoc cpu res (sub-overflow 32 a b 0) (borrow-out 32 a b 0))))

(defv810 shl-i (:asm "shli" uimm5 r2) (:doc "Shift Left Logical Immediate")
  (v810-do-shl cpu r2 uimm5))

(defv810 shr-i (:asm "shri" uimm5 r2) (:doc "Shift Right Logical Immediate")
  (v810-do-shr cpu r2 uimm5))

(defv810 sar-i (:asm "sari" uimm5 r2) (:doc "Shift Right Arithmetic Immediate")
  (v810-do-sar cpu r2 uimm5))

(defv810 ei (:asm "ei") (:doc "Enable Interrupts (clear PSW.ID)")
  (setf (aref (v810-sr cpu) +sr-psw+) (logand (v810-psw cpu) (logxor #xFFFFFFFF +psw-id+))))

(defv810 di (:asm "di") (:doc "Disable Interrupts (set PSW.ID)")
  (setf (aref (v810-sr cpu) +sr-psw+) (logior (v810-psw cpu) +psw-id+)))

(defv810 trap (:asm "trap" vec5) (:doc "Software Trap (vector 0..31)")
  (setf (aref (v810-sr cpu) +sr-eipc+) (v810-npc cpu)
        (aref (v810-sr cpu) +sr-eipsw+) (v810-psw cpu)
        (aref (v810-sr cpu) +sr-ecr+) (logior #xFFA0 vec5)
        (aref (v810-sr cpu) +sr-psw+) (logior (v810-psw cpu) +psw-ep+ +psw-id+)
        (v810-trap-vec cpu) vec5)
  (raise :trap))

(defv810 reti (:asm "reti") (:doc "Return from Exception/Interrupt (restores PC/PSW from FE* if NP=1 else EI*)")
  (if (/= (logand (v810-psw cpu) +psw-np+) 0)
      (progn
        (let ((pc (aref (v810-sr cpu) +sr-fepc+)))
          (v810-sr-write cpu +sr-psw+ (aref (v810-sr cpu) +sr-fepsw+))
          (branch-to (logand pc #xFFFFFFFE))))
      (progn
        (let ((pc (aref (v810-sr cpu) +sr-eipc+)))
          (v810-sr-write cpu +sr-psw+ (aref (v810-sr cpu) +sr-eipsw+))
          (branch-to (logand pc #xFFFFFFFE))))))

(defv810 halt (:asm "halt") (:doc "Halt Processor")
  (raise :halt))

(defv810 ldsr (:asm "ldsr" r2 regid) (:doc "Load System Register (sr[regid] = r2)")
  (v810-sr-write cpu regid (reg gpr r2)))

(defv810 stsr (:asm "stsr" regid r2) (:doc "Store System Register (r2 = sr[regid])")
  (set-reg gpr r2 (v810-sr-read cpu regid)))

;;; ---- Bit-String Instructions (0x1F, 12 ops) --------------------------------
;;; Implicit registers: r26=dst bit off, r27=src bit off, r28=bit count, r29=dst addr, r30=src addr

(defun v810-bit-read (word-addr bit-off)
  (declare (type (unsigned-byte 32) word-addr) (type (unsigned-byte 8) bit-off))
  (let ((w (v810-load 32 (logand word-addr #xFFFFFFFC))))
    (bit-at w (logand bit-off 31))))

(defun v810-bit-write (word-addr bit-off bit-val)
  (declare (type (unsigned-byte 32) word-addr) (type (unsigned-byte 8) bit-off bit-val))
  (let* ((a (logand word-addr #xFFFFFFFC))
         (b (logand bit-off 31))
         (w (v810-load 32 a))
         (mask (ash 1 b))
         (nw (if (/= (logand bit-val 1) 0) (logior w mask) (logand w (logxor #xFFFFFFFF mask)))))
    (v810-store 32 a nw))
  nil)

;;; BY HAND (#4508): a loop on a register's count
(defun v810-do-bsearch (cpu target-bit dir-down)
  "Bit-string search (SCH{0,1}BS{U,D}): search r28 bits from (r30,r27) for TARGET-BIT.
Stores offset in r29; PSW.Z = 1 if not found, 0 if found."
  (declare (type v810 cpu) (type (unsigned-byte 8) target-bit dir-down))
  (let ((sbit (logand (aref (v810-r cpu) 27) 31))
        (cnt (aref (v810-r cpu) 28))
        (saddr (logand (aref (v810-r cpu) 30) #xFFFFFFFC))
        (steps 0)
        (found 0))
    (declare (type (unsigned-byte 8) sbit found) (type (unsigned-byte 32) cnt saddr steps))
    (loop while (and (> cnt 0) (= found 0))
          do (let ((b (v810-bit-read saddr sbit)))
               (setq cnt (- cnt 1))
               (if (= b target-bit)
                   (setq found 1)
                   (progn
                     (setq steps (+ steps 1))
                     (if (/= dir-down 0)
                         (if (= sbit 0)
                             (setq sbit 31 saddr (wrap 32 (- saddr 4)))
                             (setq sbit (- sbit 1)))
                         (if (= sbit 31)
                             (setq sbit 0 saddr (wrap 32 (+ saddr 4)))
                             (setq sbit (+ sbit 1))))))))
    (setf (aref (v810-r cpu) 27) sbit
          (aref (v810-r cpu) 28) cnt
          (aref (v810-r cpu) 29) steps
          (aref (v810-r cpu) 30) saddr)
    (let ((psw (v810-psw cpu)))
      (setf (aref (v810-sr cpu) +sr-psw+)
            (if (/= found 0) (logand psw #xFFFFFFFE) (logior psw +psw-z+)))))
  nil)

;;; BY HAND (#4508): a loop on a register's count
(defun v810-do-btransfer (cpu op)
  "Bit-string upward boolean transfer (0=or 1=and 2=xor 3=mov 4=orn 5=andn 6=xorn 7=not)."
  (declare (type v810 cpu) (type (unsigned-byte 8) op))
  (let ((dbit (logand (aref (v810-r cpu) 26) 31))
        (sbit (logand (aref (v810-r cpu) 27) 31))
        (cnt (aref (v810-r cpu) 28))
        (daddr (logand (aref (v810-r cpu) 29) #xFFFFFFFC))
        (saddr (logand (aref (v810-r cpu) 30) #xFFFFFFFC)))
    (declare (type (unsigned-byte 8) dbit sbit) (type (unsigned-byte 32) cnt daddr saddr))
    (loop while (> cnt 0)
          do (let* ((sb (v810-bit-read saddr sbit))
                    (db (v810-bit-read daddr dbit))
                    (nsb (logxor sb 1))
                    (res (case op
                           (0 (logior db sb))
                           (1 (logand db sb))
                           (2 (logxor db sb))
                           (3 sb)
                           (4 (logior db nsb))
                           (5 (logand db nsb))
                           (6 (logxor db nsb))
                           (t nsb))))
               (v810-bit-write daddr dbit res)
               (setq cnt (- cnt 1))
               (if (= dbit 31)
                   (setq dbit 0 daddr (wrap 32 (+ daddr 4)))
                   (setq dbit (+ dbit 1)))
               (if (= sbit 31)
                   (setq sbit 0 saddr (wrap 32 (+ saddr 4)))
                   (setq sbit (+ sbit 1)))))
    (setf (aref (v810-r cpu) 26) dbit
          (aref (v810-r cpu) 27) sbit
          (aref (v810-r cpu) 28) 0
          (aref (v810-r cpu) 29) daddr
          (aref (v810-r cpu) 30) saddr))
  nil)

(defv810 sch0bsu (:asm "sch0bsu") (:doc "Search 0 Bit String Upward")    (v810-do-bsearch cpu 0 0))
(defv810 sch0bsd (:asm "sch0bsd") (:doc "Search 0 Bit String Downward")  (v810-do-bsearch cpu 0 1))
(defv810 sch1bsu (:asm "sch1bsu") (:doc "Search 1 Bit String Upward")    (v810-do-bsearch cpu 1 0))
(defv810 sch1bsd (:asm "sch1bsd") (:doc "Search 1 Bit String Downward")  (v810-do-bsearch cpu 1 1))
(defv810 orbsu   (:asm "orbsu")   (:doc "OR Bit String Upward")          (v810-do-btransfer cpu 0))
(defv810 andbsu  (:asm "andbsu")  (:doc "AND Bit String Upward")         (v810-do-btransfer cpu 1))
(defv810 xorbsu  (:asm "xorbsu")  (:doc "XOR Bit String Upward")         (v810-do-btransfer cpu 2))
(defv810 movbsu  (:asm "movbsu")  (:doc "Move Bit String Upward")        (v810-do-btransfer cpu 3))
(defv810 ornbsu  (:asm "ornbsu")  (:doc "OR-NOT Bit String Upward")      (v810-do-btransfer cpu 4))
(defv810 andnbsu (:asm "andnbsu") (:doc "AND-NOT Bit String Upward")     (v810-do-btransfer cpu 5))
(defv810 xornbsu (:asm "xornbsu") (:doc "XOR-NOT Bit String Upward")     (v810-do-btransfer cpu 6))
(defv810 notbsu  (:asm "notbsu")  (:doc "NOT Bit String Upward")         (v810-do-btransfer cpu 7))

;;; ---- Format III (16-bit Conditional Branches & NOP) ------------------------

(defmacro defv810-bcond (name mnem cond-num doc)
  `(defv810 ,name (:asm ,mnem (rel9 disp9)) (:doc ,doc)
     (when (/= (v810-eval-cond cpu ,cond-num) 0)
       (branch-to (logand (pc-rel (sext 9 disp9)) #xFFFFFFFE)))))

(defv810-bcond bv  "bv"  0  "Branch if Overflow (OV=1)")
(defv810-bcond bl  "bl"  1  "Branch if Lower/Carry (CY=1)")
(defv810-bcond be  "be"  2  "Branch if Equal/Zero (Z=1)")
(defv810-bcond bnh "bnh" 3  "Branch if Not Higher (CY|Z=1)")
(defv810-bcond bn  "bn"  4  "Branch if Negative (S=1)")
(defv810-bcond br  "br"  5  "Branch Always")
(defv810-bcond blt "blt" 6  "Branch if Less Than (S^OV=1)")
(defv810-bcond ble "ble" 7  "Branch if Less or Equal ((S^OV)|Z=1)")
(defv810-bcond bnv "bnv" 8  "Branch if No Overflow (OV=0)")
(defv810-bcond bnl "bnl" 9  "Branch if Not Lower (CY=0)")
(defv810-bcond bne "bne" 10 "Branch if Not Equal (Z=0)")
(defv810-bcond bh  "bh"  11 "Branch if Higher (CY|Z=0)")
(defv810-bcond bp  "bp"  12 "Branch if Positive (S=0)")
(defv810-bcond bge "bge" 14 "Branch if Greater or Equal (S^OV=0)")
(defv810-bcond bgt "bgt" 15 "Branch if Greater Than ((S^OV)|Z=0)")

(defv810 nop (:asm "nop") (:doc "No Operation (Bcond 13 = never)")
  (declare (ignore disp9))
  nil)

;;; ---- Format IV/V (32-bit Immediate & Long Jump/Call) -----------------------

(defv810 movea (:asm "movea" (simm imm16) r1 r2) (:doc "Move Effective Address (r2 = r1 + sext(imm16), no flags)")
  (set-reg gpr r2 (wrap 32 (+ (reg gpr r1) (sext 16 imm16)))))

(defv810 addi (:asm "addi" (simm imm16) r1 r2) (:doc "Add 16-bit Signed Immediate")
  (let* ((a (reg gpr r1)) (b (wrap 32 (sext 16 imm16)))
         (res (wrap 32 (+ a b))))
    (v810-set-zsoc cpu res (add-overflow 32 a b 0) (carry-out 32 a b 0))
    (set-reg gpr r2 res)))

(defv810 jr (:asm "jr" (rel26 disp26)) (:doc "Jump Relative 26-bit")
  (branch-to (logand (pc-rel (sext 26 disp26)) #xFFFFFFFE)))

(defv810 jal (:asm "jal" (rel26 disp26)) (:doc "Jump and Link 26-bit (r31 = PC + 4)")
  (set-reg gpr 31 (v810-npc cpu))
  (branch-to (logand (pc-rel (sext 26 disp26)) #xFFFFFFFE)))

(defv810 ori (:asm "ori" uimm16 r1 r2) (:doc "Bitwise OR 16-bit Unsigned Immediate")
  (let ((res (logior (reg gpr r1) uimm16)))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 andi (:asm "andi" uimm16 r1 r2) (:doc "Bitwise AND 16-bit Unsigned Immediate")
  (let ((res (logand (reg gpr r1) uimm16)))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 xori (:asm "xori" uimm16 r1 r2) (:doc "Bitwise XOR 16-bit Unsigned Immediate")
  (let ((res (logxor (reg gpr r1) uimm16)))
    (v810-set-zso cpu res 0)
    (set-reg gpr r2 res)))

(defv810 movhi (:asm "movhi" uimm16 r1 r2) (:doc "Move High Immediate (r2 = r1 + (uimm16 << 16), no flags)")
  (set-reg gpr r2 (wrap 32 (+ (reg gpr r1) (ash uimm16 16)))))

;;; ---- Format VI (32-bit Loads, Stores, I/O & Atomic CAXI) -------------------

(defv810 ldb (:asm "ldb" (simm disp16) r1 r2) (:doc "Load Byte Signed")
  (set-reg gpr r2 (wrap 32 (sext 8 (v810-load 8 (wrap 32 (+ (reg gpr r1) (sext 16 disp16))))))))

(defv810 ldh (:asm "ldh" (simm disp16) r1 r2) (:doc "Load Halfword Signed")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFE)))
    (set-reg gpr r2 (wrap 32 (sext 16 (v810-load 16 ea))))))

(defv810 ldw (:asm "ldw" (simm disp16) r1 r2) (:doc "Load Word")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFC)))
    (set-reg gpr r2 (v810-load 32 ea))))

(defv810 stb (:asm "stb" r2 (simm disp16) r1) (:doc "Store Byte")
  (v810-store 8 (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) (wrap 8 (reg gpr r2))))

(defv810 sth (:asm "sth" r2 (simm disp16) r1) (:doc "Store Halfword")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFE)))
    (v810-store 16 ea (wrap 16 (reg gpr r2)))))

(defv810 stw (:asm "stw" r2 (simm disp16) r1) (:doc "Store Word")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFC)))
    (v810-store 32 ea (reg gpr r2))))

;; V810 IN.* zero-extends (unlike LD.* which sign-extends!) and asserts M/IO# low (I/O space)
(defv810 inb (:asm "inb" (simm disp16) r1 r2) (:doc "Input Byte Unsigned (I/O space)")
  (set-reg gpr r2 (v810-io-load 8 (wrap 32 (+ (reg gpr r1) (sext 16 disp16))))))

(defv810 inh (:asm "inh" (simm disp16) r1 r2) (:doc "Input Halfword Unsigned (I/O space)")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFE)))
    (set-reg gpr r2 (v810-io-load 16 ea))))

(defv810 inw (:asm "inw" (simm disp16) r1 r2) (:doc "Input Word (I/O space)")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFC)))
    (set-reg gpr r2 (v810-io-load 32 ea))))

(defv810 outb (:asm "outb" r2 (simm disp16) r1) (:doc "Output Byte (I/O space)")
  (v810-io-store 8 (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) (wrap 8 (reg gpr r2))))

(defv810 outh (:asm "outh" r2 (simm disp16) r1) (:doc "Output Halfword (I/O space)")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFE)))
    (v810-io-store 16 ea (wrap 16 (reg gpr r2)))))

(defv810 outw (:asm "outw" r2 (simm disp16) r1) (:doc "Output Word (I/O space)")
  (let ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFC)))
    (v810-io-store 32 ea (reg gpr r2))))

(defv810 caxi (:asm "caxi" (simm disp16) r1 r2) (:doc "Compare and Exchange Interlocked (compare r30 vs mem[ea])")
  (let* ((ea (logand (wrap 32 (+ (reg gpr r1) (sext 16 disp16))) #xFFFFFFFC))
         (old (v810-load 32 ea))
         (cmp-val (reg gpr 30))
         (diff (wrap 32 (- cmp-val old))))
    (v810-set-zsoc cpu diff (sub-overflow 32 cmp-val old 0) (borrow-out 32 cmp-val old 0))
    (if (= old cmp-val)
        (v810-store 32 ea (reg gpr r2))
        (v810-store 32 ea old))
    (set-reg gpr r2 old)))
