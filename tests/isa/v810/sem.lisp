;;;; sem.lisp - NEC V810 integer, mul/div, shifts, bit-strings, branches, LD/ST/IN/OUT/CAXI, SR/TRAP/RETI.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

(defun check (tag got want)
  (unless (equal got want)
    (error "FAIL ~A: got ~S want ~S" tag got want)))

(defun run-prog (cpu prog &optional (org #x10000) (max 500))
  (let ((end (v810-load-program prog org)))
    (v810-reset-pc cpu org)
    (v810-run cpu end max)))

;; 1. ALU, r0=0, MOVHI+ORI, MUL/MULU/DIV/DIVU (r30 hi/rem), shifts, SETF, Bcond
(let ((cpu (make-v810)))
  (run-prog cpu
    '((movi 7 0)                        ; r0 stays 0
      (movhi #x1234 0 1)                ; r1 = 0x12340000
      (ori #x5678 1 1)                  ; r1 = 0x12345678
      (movi -10 2)                      ; r2 = -10
      (movi 3 3)                        ; r3 = 3
      (mul 3 2)                         ; r2 = -30, r30 = -1 (0xFFFFFFFF)
      (mov 30 4)                        ; r4 = 0xFFFFFFFF
      (addi 100 0 5)                    ; r5 = 100
      (movi 7 6)                        ; r6 = 7
      (divu 6 5)                        ; r5 = 14, r30 = 2
      (mov 30 7)                        ; r7 = 2
      (cmp 5 6)                         ; 7 - 14 < 0 -> S=1, CY=1
      (setf 6 8)                        ; BLT -> 1
      (setf 1 9)                        ; BL (unsigned <) -> 1
      (shli 4 6)                        ; 7 << 4 = 112
      (movi -8 10)
      (sari 1 10)))                     ; -4
  (check "r0-zero" (aref (v810-r cpu) 0) 0)
  (check "movhi+ori" (aref (v810-r cpu) 1) #x12345678)
  (check "mul-lo" (aref (v810-r cpu) 2) #xFFFFFFE2)
  (check "mul-hi" (aref (v810-r cpu) 4) #xFFFFFFFF)
  (check "divu-q" (aref (v810-r cpu) 5) 14)
  (check "divu-r" (aref (v810-r cpu) 7) 2)
  (check "setf-lt" (aref (v810-r cpu) 8) 1)
  (check "setf-l" (aref (v810-r cpu) 9) 1)
  (check "shli" (aref (v810-r cpu) 6) 112)
  (check "sari" (aref (v810-r cpu) 10) #xFFFFFFFC))

;; 2. LD.* (sign-extended) vs IN.* (zero-extended), ST.*, CAXI atomic, JAL/JMP [r31]
(let ((cpu (make-v810)))
  (run-prog cpu
    '((movea #x2000 0 1)
      (ori #x80FF 0 2)
      (sth 2 0 1)                       ; mem[0x2000] = 0xFF, 0x80 (LE)
      (ldb 0 1 3)                       ; sign-extended 0xFF -> 0xFFFFFFFF
      (inb 0 1 4)                       ; zero-extended 0xFF -> 0x000000FF
      (ldh 0 1 5)                       ; sign-extended 0x80FF -> 0xFFFF80FF
      (inh 0 1 6)                       ; zero-extended 0x80FF -> 0x000080FF
      ;; CAXI: store 0x1111, compare r30=0x1111, swap in 0x2222 -> old in r7
      (ori #x1111 0 30)
      (stw 30 4 1)
      (ori #x2222 0 7)
      (caxi 4 1 7)                      ; r7 = old 0x1111, mem[0x2004] = 0x2222, Z=1
      (ldw 4 1 8)                       ; r8 = 0x2222
      (jal fn-inc)
      (br done-fn)
      fn-inc
      (add5 1 8)                        ; r8 = 0x2223
      (jmp 31)
      done-fn
      (nop)))
  (check "ldb-sext" (aref (v810-r cpu) 3) #xFFFFFFFF)
  (check "inb-zext" (aref (v810-r cpu) 4) #x000000FF)
  (check "ldh-sext" (aref (v810-r cpu) 5) #xFFFF80FF)
  (check "inh-zext" (aref (v810-r cpu) 6) #x000080FF)
  (check "caxi-old" (aref (v810-r cpu) 7) #x1111)
  (check "caxi+jal" (aref (v810-r cpu) 8) #x2223))

;; 3. Bit-string operations: all 12 ops (SCH{0,1}BS{U,D}, {OR,AND,XOR,MOV,ORN,ANDN,XORN,NOT}BSU) + multi-word boundary
(let ((cpu (make-v810)))
  (v810-store 32 #x3000 #x00000A50)     ; src bits
  (v810-store 32 #x3010 #x00000000)     ; dst bits
  (run-prog cpu
    '((movea 4 0 26)                    ; dst bit offset = 4
      (movea 4 0 27)                    ; src bit offset = 4
      (movea 8 0 28)                    ; copy 8 bits (bits 11:4 = 0xA5)
      (movea #x3010 0 29)               ; dst addr
      (movea #x3000 0 30)               ; src addr
      (movbsu)                          ; mem[0x3010] becomes #x00000A50!
      ;; Search for first '1' bit upward starting at bit 0 of #x3010 (first 1 is at bit 4!)
      (movea 0 0 27)
      (movea 16 0 28)
      (movea #x3010 0 30)
      (sch1bsu)))                       ; r29 = 4, PSW.Z = 0
  (check "movbsu" (v810-load 32 #x3010) #x00000A50)
  (check "sch1bsu-pos" (aref (v810-r cpu) 29) 4)
  (check "sch1bsu-found" (logand (aref (v810-sr cpu) +sr-psw+) +psw-z+) 0)

  ;; All 8 boolean bit-string transfers across a 32-bit word boundary (bit 28..35)
  (dolist (spec '((orbsu   #x3 #x5 #x7)
                  (andbsu  #x3 #x5 #x1)
                  (xorbsu  #x3 #x5 #x6)
                  (movbsu  #x3 #x5 #x3)
                  (ornbsu  #x3 #x5 #xD)
                  (andnbsu #x3 #x5 #x4)
                  (xornbsu #x3 #x5 #x9)
                  (notbsu  #x3 #x5 #xC)))
    (destructuring-bind (op src-nib dst-nib want-nib) spec
      (v810-store 32 #x3100 (ash (logand src-nib #x3) 30))
      (v810-store 32 #x3104 (ash src-nib -2))
      (v810-store 32 #x3110 (ash (logand dst-nib #x3) 30))
      (v810-store 32 #x3114 (ash dst-nib -2))
      (run-prog cpu
        `((movea 30 0 26)
          (movea 30 0 27)
          (movea 4 0 28)
          (movea #x3110 0 29)
          (movea #x3100 0 30)
          (,op)))
      (let ((got (logior (ash (v810-load 32 #x3110) -30)
                         (ash (logand (v810-load 32 #x3114) #x3) 2))))
        (check (format nil "btransfer-~A" op) got want-nib)
        (check (format nil "btransfer-~A-r26" op) (aref (v810-r cpu) 26) 2)
        (check (format nil "btransfer-~A-r28" op) (aref (v810-r cpu) 28) 0)
        (check (format nil "btransfer-~A-r29" op) (aref (v810-r cpu) 29) #x3114))))

  ;; SCH0BSU / SCH0BSD / SCH1BSD across word boundary + not-found Z=1
  (v810-store 32 #x3200 #xFFFFFFFF)
  (v810-store 32 #x3204 #xFFFFFFFB)     ; bit 2 of word +4 is 0 (5 steps from bit 30 of #x3200)
  (run-prog cpu
    '((movea 30 0 27) (movea 8 0 28) (movea #x3200 0 30) (sch0bsu)))
  (check "sch0bsu-wrap-steps" (aref (v810-r cpu) 29) 4)
  (check "sch0bsu-wrap-addr" (aref (v810-r cpu) 30) #x3204)
  (check "sch0bsu-wrap-z" (logand (aref (v810-sr cpu) +sr-psw+) +psw-z+) 0)

  ;; SCH0BSD downward across word boundary from (#x3204, bit 1) -> #x3200 bit 30
  (v810-store 32 #x3200 #xBFFFFFFF)     ; bit 30 = 0
  (v810-store 32 #x3204 #xFFFFFFFF)
  (run-prog cpu
    '((movea 1 0 27) (movea 8 0 28) (movea #x3204 0 30) (sch0bsd)))
  (check "sch0bsd-wrap-steps" (aref (v810-r cpu) 29) 3)
  (check "sch0bsd-wrap-addr" (aref (v810-r cpu) 30) #x3200)
  (check "sch0bsd-wrap-z" (logand (aref (v810-sr cpu) +sr-psw+) +psw-z+) 0)

  ;; SCH1BSD not-found sets PSW.Z = 1
  (v810-store 32 #x3200 0)
  (run-prog cpu
    '((movea 5 0 27) (movea 4 0 28) (movea #x3200 0 30) (sch1bsd)))
  (check "sch1bsd-notfound-steps" (aref (v810-r cpu) 29) 4)
  (check "sch1bsd-notfound-z" (logand (aref (v810-sr cpu) +sr-psw+) +psw-z+) +psw-z+))

;; 5. Every V810 DEFINSN body expands completely via DEFSEMANTICS (:expansion) and DEFUN-IN-PLACE (:in-place)
(labels ((expand-v810 (form)
           (cond ((atom form) form)
                 ((eq (car form) 'quote) form)
                 ((and (symbolp (car form)) (get (car form) :expansion))
                  (expand-v810 (macroexpand-1 (cons (get (car form) :expansion) (cddr form)))))
                 ((and (symbolp (car form)) (get (car form) :in-place))
                  (expand-v810 (macroexpand-1 (cons (get (car form) :in-place) (cdr form)))))
                 (t (cons (expand-v810 (car form)) (expand-v810 (cdr form))))))
         (opaque-v810-calls (form)
           (let ((bad nil))
             (labels ((walk (x)
                        (when (and (consp x) (not (eq (car x) 'quote)))
                          (let ((h (car x)))
                            (when (and (symbolp h)
                                       (let ((s (symbol-name h)))
                                         (and (>= (length s) 5)
                                              (string= s "V810-" :end1 5)
                                              (not (member h '(v810-load v810-store v810-io-load v810-io-store
                                                               v810-sr v810-npc v810-trap-vec))))))
                              (pushnew h bad)))
                          (walk (car x))
                          (walk (cdr x)))))
               (walk form)
               (nreverse bad)))))
  (dolist (insn (isa-insn-list 'v810))
    (let ((bad (opaque-v810-calls (expand-v810 (insn-body insn)))))
      (unless (null bad)
        (error "v810: unexpanded calls in ~S: ~S" (insn-name insn) bad)))))

;; 4. System registers (DI/EI, STSR PIR, TRAP)
(let ((cpu (make-v810)))
  (run-prog cpu
    '((di)
      (stsr 5 1)                        ; PSW with ID set
      (ei)
      (stsr 5 2)                        ; PSW with ID clear
      (stsr 6 3)                        ; PIR = #x5346
      (trap 9)))
  (check "di-id" (logand (aref (v810-r cpu) 1) +psw-id+) +psw-id+)
  (check "ei-id" (logand (aref (v810-r cpu) 2) +psw-id+) 0)
  (check "pir" (aref (v810-r cpu) 3) #x00005346)
  (check "trap-exc" (v810-exc cpu) +exc-trap+)
  (check "trap-vec" (v810-trap-vec cpu) 9))

(format t "v810_sem OK~%")
