;;;; mem.lisp - SPARC v7/v8/v9 integer, floating-point, FSR, alternate-space (ASI)
;;;;            loads & stores, prefetch, and atomics (LDSTUB, SWAP, CASA, CASXA).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

;;; ---- Helpers for dual [rs1+rs2] / [rs1+simm13] & ASI forms -----------------

(defmacro sparc-ea-r () `(sparc-mask-addr (+ (rget rs1) (rget rs2))))
(defmacro sparc-ea-i () `(sparc-mask-addr (+ (rget rs1) (sparc-op2-i))))

(defmacro defsparc-mem2 (base asm-r asm-i rd-field doc &body body)
  "Define register (<BASE>-r) and immediate (<BASE>-i) primary memory ops; BODY sees EA."
  (let ((rname (intern (format nil "~A-R" (symbol-name base)) :isa.sparc))
        (iname (intern (format nil "~A-I" (symbol-name base)) :isa.sparc)))
    `(progn
       (defsparc ,rname (:asm ,asm-r rs1 rs2 ,rd-field) (:doc ,(format nil "~A (register)" doc))
         (let ((ea (sparc-ea-r))) ,@body))
       (defsparc ,iname (:asm ,asm-i rs1 (simm simm13) ,rd-field) (:doc ,(format nil "~A (immediate)" doc))
         (let ((ea (sparc-ea-i))) ,@body)))))

(defmacro defsparc-asia2 (base asm-r asm-i rd-field doc &body body)
  "Define register (<BASE>-r, explicit imm_asi) and immediate (<BASE>-i, %asi) alternate-space ops; BODY sees EA, EFF-ASI."
  (let ((rname (intern (format nil "~A-R" (symbol-name base)) :isa.sparc))
        (iname (intern (format nil "~A-I" (symbol-name base)) :isa.sparc)))
    `(progn
       (defsparc ,rname (:asm ,asm-r rs1 rs2 asi ,rd-field) (:doc ,(format nil "~A (imm_asi)" doc))
         (let ((ea (sparc-ea-r)) (eff-asi asi)) ,@body))
       (defsparc ,iname (:asm ,asm-i rs1 (simm simm13) ,rd-field) (:doc ,(format nil "~A (%asi, v9)" doc))
         (let ((ea (sparc-ea-i)) (eff-asi (sparc-asi cpu))) ,@body)))))

;;; ---- Primary Integer Loads & Stores ----------------------------------------

(defmacro sparc-ld-guard (bits addr var &body body)
  "Load BITS from ADDR via SPARC-SYS-LOAD into VAR and run BODY only if no exception occurred."
  `(let ((,var (sparc-sys-load cpu ,bits ,addr)))
     (when (= (sparc-exc cpu) 0)
       ,@body)))

(defmacro sparc-asild-guard (bits addr asi var &body body)
  "Load BITS from ADDR under ASI via SPARC-SYS-ASI-LOAD into VAR and run BODY only if no exception occurred."
  `(let ((,var (sparc-sys-asi-load cpu ,bits ,addr ,asi)))
     (when (= (sparc-exc cpu) 0)
       ,@body)))

(defsparc-mem2 lduw "lduw" "lduwi" rd "Load Unsigned Word"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-ld-guard 32 ea v (rset rd v))))

(defsparc-mem2 ldub "ldub" "ldubi" rd "Load Unsigned Byte"
  (sparc-ld-guard 8 ea v (rset rd v)))

(defsparc-mem2 lduh "lduh" "lduhi" rd "Load Unsigned Halfword"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-ld-guard 16 ea v (rset rd v))))

(defsparc-mem2 ldd "ldd" "lddi" rd "Load Doubleword into Register Pair (rd, rd+1)"
  (cond ((/= (logand ea 7) 0) (raise :mem-not-aligned))
        ((/= (logand rd 1) 0) (raise :illegal))
        (t (sparc-ld-guard 32 ea hi
             (sparc-ld-guard 32 (sparc-mask-addr (+ ea 4)) lo
               (rset rd hi)
               (rset (+ rd 1) lo))))))

(defsparc-mem2 ldsw "ldsw" "ldswi" rd "Load Signed Word (v9)"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-ld-guard 32 ea v (rset rd (wrap 64 (sext 32 v))))))

(defsparc-mem2 ldsb "ldsb" "ldsbi" rd "Load Signed Byte"
  (sparc-ld-guard 8 ea v (rset rd (sparc-mask-val (sext 8 v)))))

(defsparc-mem2 ldsh "ldsh" "ldshi" rd "Load Signed Halfword"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-ld-guard 16 ea v (rset rd (sparc-mask-val (sext 16 v))))))

(defsparc-mem2 ldx "ldx" "ldxi" rd "Load Extended Word 64-bit (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-ld-guard 64 ea v (rset rd v))))

(defsparc-mem2 stw "stw" "stwi" rd "Store Word"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-sys-store cpu 32 ea (wrap 32 (rget rd)))))

(defsparc-mem2 stb "stb" "stbi" rd "Store Byte"
  (sparc-sys-store cpu 8 ea (wrap 8 (rget rd))))

(defsparc-mem2 sth "sth" "sthi" rd "Store Halfword"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-sys-store cpu 16 ea (wrap 16 (rget rd)))))

(defsparc-mem2 std "std" "stdi" rd "Store Doubleword from Register Pair (rd, rd+1)"
  (cond ((/= (logand ea 7) 0) (raise :mem-not-aligned))
        ((/= (logand rd 1) 0) (raise :illegal))
        (t (sparc-sys-store cpu 32 ea (wrap 32 (rget rd)))
           (when (= (sparc-exc cpu) 0)
             (sparc-sys-store cpu 32 (sparc-mask-addr (+ ea 4)) (wrap 32 (rget (+ rd 1))))))))

(defsparc-mem2 stx "stx" "stxi" rd "Store Extended Word 64-bit (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-sys-store cpu 64 ea (rget rd))))

;;; ---- Primary Atomics (LDSTUB, SWAP) ----------------------------------------

(defsparc-mem2 ldstub "ldstub" "ldstubi" rd "Atomic Load-Store Unsigned Byte"
  (sparc-ld-guard 8 ea old
    (sparc-sys-store cpu 8 ea #xFF)
    (when (= (sparc-exc cpu) 0) (rset rd old))))

(defsparc-mem2 swap "swap" "swapi" rd "Atomic Swap 32-bit Word"
  (if (/= (logand ea 3) 0)
      (raise :mem-not-aligned)
      (sparc-ld-guard 32 ea old
        (sparc-sys-store cpu 32 ea (wrap 32 (rget rd)))
        (when (= (sparc-exc cpu) 0) (rset rd old)))))

;;; ---- Floating-Point, FSR & Prefetch Loads/Stores ---------------------------

(defsparc-mem2 ldf "ldf" "ldfi" frd "Load Floating-Point Single"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-ld-guard 32 ea v (sparc-fset-s cpu frd (wrap 32 v)))))

(defsparc-mem2 lddf "lddf" "lddfi" frd "Load Floating-Point Double"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-ld-guard 64 ea v (sparc-fset-d cpu frd v))))

(defsparc-mem2 stf "stf" "stfi" frd "Store Floating-Point Single"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-sys-store cpu 32 ea (sparc-fget-s cpu frd))))

(defsparc-mem2 stdf "stdf" "stdfi" frd "Store Floating-Point Double"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-sys-store cpu 64 ea (sparc-fget-d cpu frd))))

(defsparc-mem2 prefetch "prefetch" "prefetchi" fcn "Prefetch Data (v9)"
  (declare (ignore fcn ea))
  nil)

(defsparc ldfsr-r (:asm "ldfsr" rs1 rs2) (:doc "Load Low 32 Bits of FSR (register)")
  (let ((ea (sparc-ea-r)))
    (if (/= (logand ea 3) 0)
        (raise :mem-not-aligned)
        (sparc-ld-guard 32 ea v
          (setf (sparc-fsr cpu) (logior (logand (sparc-fsr cpu) #xFFFFFFFF00000000) (wrap 32 v)))))))

(defsparc ldfsr-i (:asm "ldfsri" rs1 (simm simm13)) (:doc "Load Low 32 Bits of FSR (immediate)")
  (let ((ea (sparc-ea-i)))
    (if (/= (logand ea 3) 0)
        (raise :mem-not-aligned)
        (sparc-ld-guard 32 ea v
          (setf (sparc-fsr cpu) (logior (logand (sparc-fsr cpu) #xFFFFFFFF00000000) (wrap 32 v)))))))

(defsparc ldxfsr-r (:asm "ldxfsr" rs1 rs2) (:doc "Load 64-bit FSR (register, v9)")
  (let ((ea (sparc-ea-r)))
    (if (/= (logand ea 7) 0)
        (raise :mem-not-aligned)
        (sparc-ld-guard 64 ea v (setf (sparc-fsr cpu) v)))))

(defsparc ldxfsr-i (:asm "ldxfsri" rs1 (simm simm13)) (:doc "Load 64-bit FSR (immediate, v9)")
  (let ((ea (sparc-ea-i)))
    (if (/= (logand ea 7) 0)
        (raise :mem-not-aligned)
        (sparc-ld-guard 64 ea v (setf (sparc-fsr cpu) v)))))

(defsparc stfsr-r (:asm "stfsr" rs1 rs2) (:doc "Store Low 32 Bits of FSR (register)")
  (let ((ea (sparc-ea-r)))
    (if (/= (logand ea 3) 0)
        (raise :mem-not-aligned)
        (sparc-sys-store cpu 32 ea (wrap 32 (sparc-fsr cpu))))))

(defsparc stfsr-i (:asm "stfsri" rs1 (simm simm13)) (:doc "Store Low 32 Bits of FSR (immediate)")
  (let ((ea (sparc-ea-i)))
    (if (/= (logand ea 3) 0)
        (raise :mem-not-aligned)
        (sparc-sys-store cpu 32 ea (wrap 32 (sparc-fsr cpu))))))

(defsparc stxfsr-r (:asm "stxfsr" rs1 rs2) (:doc "Store 64-bit FSR (register, v9)")
  (let ((ea (sparc-ea-r)))
    (if (/= (logand ea 7) 0)
        (raise :mem-not-aligned)
        (sparc-sys-store cpu 64 ea (sparc-fsr cpu)))))

(defsparc stxfsr-i (:asm "stxfsri" rs1 (simm simm13)) (:doc "Store 64-bit FSR (immediate, v9)")
  (let ((ea (sparc-ea-i)))
    (if (/= (logand ea 7) 0)
        (raise :mem-not-aligned)
        (sparc-sys-store cpu 64 ea (sparc-fsr cpu)))))

;;; ---- Alternate-Space (ASI) Loads, Stores, Prefetch & Atomics ---------------

(defsparc-asia2 lduwa "lduwa" "lduwai" rd "Load Unsigned Word from Alternate Space"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-asild-guard 32 ea eff-asi v (rset rd v))))

(defsparc-asia2 lduba "lduba" "ldubai" rd "Load Unsigned Byte from Alternate Space"
  (sparc-asild-guard 8 ea eff-asi v (rset rd v)))

(defsparc-asia2 lduha "lduha" "lduhai" rd "Load Unsigned Halfword from Alternate Space"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-asild-guard 16 ea eff-asi v (rset rd v))))

(defsparc-asia2 ldda "ldda" "lddai" rd "Load Doubleword from Alternate Space"
  (cond ((/= (logand ea 7) 0) (raise :mem-not-aligned))
        ((/= (logand rd 1) 0) (raise :illegal))
        (t (sparc-asild-guard 32 ea eff-asi hi
             (sparc-asild-guard 32 (sparc-mask-addr (+ ea 4)) eff-asi lo
               (rset rd hi)
               (rset (+ rd 1) lo))))))

(defsparc-asia2 stwa "stwa" "stwai" rd "Store Word to Alternate Space"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-sys-asi-store cpu 32 ea (wrap 32 (rget rd)) eff-asi)))

(defsparc-asia2 stba "stba" "stbai" rd "Store Byte to Alternate Space"
  (sparc-sys-asi-store cpu 8 ea (wrap 8 (rget rd)) eff-asi))

(defsparc-asia2 stha "stha" "sthai" rd "Store Halfword to Alternate Space"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-sys-asi-store cpu 16 ea (wrap 16 (rget rd)) eff-asi)))

(defsparc-asia2 stda "stda" "stdai" rd "Store Doubleword to Alternate Space"
  (cond ((/= (logand ea 7) 0) (raise :mem-not-aligned))
        ((/= (logand rd 1) 0) (raise :illegal))
        (t (sparc-sys-asi-store cpu 32 ea (wrap 32 (rget rd)) eff-asi)
           (when (= (sparc-exc cpu) 0)
             (sparc-sys-asi-store cpu 32 (sparc-mask-addr (+ ea 4)) (wrap 32 (rget (+ rd 1))) eff-asi)))))

(defsparc-asia2 ldswa "ldswa" "ldswai" rd "Load Signed Word from Alternate Space (v9)"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-asild-guard 32 ea eff-asi v (rset rd (wrap 64 (sext 32 v))))))

(defsparc-asia2 ldsba "ldsba" "ldsbai" rd "Load Signed Byte from Alternate Space"
  (sparc-asild-guard 8 ea eff-asi v (rset rd (sparc-mask-val (sext 8 v)))))

(defsparc-asia2 ldsha "ldsha" "ldshai" rd "Load Signed Halfword from Alternate Space"
  (if (/= (logand ea 1) 0) (raise :mem-not-aligned) (sparc-asild-guard 16 ea eff-asi v (rset rd (sparc-mask-val (sext 16 v))))))

(defsparc-asia2 ldxa "ldxa" "ldxai" rd "Load Extended Word from Alternate Space (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-asild-guard 64 ea eff-asi v (rset rd v))))

(defsparc-asia2 ldstuba "ldstuba" "ldstubai" rd "Atomic Load-Store Unsigned Byte in Alternate Space"
  (sparc-asild-guard 8 ea eff-asi old
    (sparc-sys-asi-store cpu 8 ea #xFF eff-asi)
    (when (= (sparc-exc cpu) 0) (rset rd old))))

(defsparc-asia2 stxa "stxa" "stxai" rd "Store Extended Word to Alternate Space (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-sys-asi-store cpu 64 ea (rget rd) eff-asi)))

(defsparc-asia2 swapa "swapa" "swapai" rd "Atomic Swap Word in Alternate Space"
  (if (/= (logand ea 3) 0)
      (raise :mem-not-aligned)
      (sparc-asild-guard 32 ea eff-asi old
        (sparc-sys-asi-store cpu 32 ea (wrap 32 (rget rd)) eff-asi)
        (when (= (sparc-exc cpu) 0) (rset rd old)))))

(defsparc-asia2 ldfa "ldfa" "ldfai" frd "Load FP Single from Alternate Space (v9)"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-asild-guard 32 ea eff-asi v (sparc-fset-s cpu frd (wrap 32 v)))))

(defsparc-asia2 lddfa "lddfa" "lddfai" frd "Load FP Double from Alternate Space (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-asild-guard 64 ea eff-asi v (sparc-fset-d cpu frd v))))

(defsparc-asia2 stfa "stfa" "stfai" frd "Store FP Single to Alternate Space (v9)"
  (if (/= (logand ea 3) 0) (raise :mem-not-aligned) (sparc-sys-asi-store cpu 32 ea (sparc-fget-s cpu frd) eff-asi)))

(defsparc-asia2 stdfa "stdfa" "stdfai" frd "Store FP Double to Alternate Space (v9)"
  (if (/= (logand ea 7) 0) (raise :mem-not-aligned) (sparc-sys-asi-store cpu 64 ea (sparc-fget-d cpu frd) eff-asi)))

(defsparc-asia2 prefetcha "prefetcha" "prefetchai" fcn "Prefetch from Alternate Space (v9)"
  (declare (ignore fcn ea eff-asi))
  nil)

;;; ---- Compare-and-Swap Atomics (CASA / CASXA, v9) ---------------------------

(defun sparc-do-casa (cpu ea eff-asi rs2 rd)
  (declare (type sparc cpu) (type (unsigned-byte 64) ea) (type (unsigned-byte 8) eff-asi rs2 rd))
  (if (/= (logand ea 3) 0)
      (with-isa (sparc) (raise :mem-not-aligned))
      (let ((old (sparc-sys-asi-load cpu 32 ea eff-asi)))
        (when (= (sparc-exc cpu) 0)
          (let ((cmp (wrap 32 (rget rs2)))
                (new (wrap 32 (rget rd))))
            (when (= old cmp)
              (sparc-sys-asi-store cpu 32 ea new eff-asi))
            (when (= (sparc-exc cpu) 0)
              (rset rd old))))))
  nil)

(defun sparc-do-casxa (cpu ea eff-asi rs2 rd)
  (declare (type sparc cpu) (type (unsigned-byte 64) ea) (type (unsigned-byte 8) eff-asi rs2 rd))
  (if (/= (logand ea 7) 0)
      (with-isa (sparc) (raise :mem-not-aligned))
      (let ((old (sparc-sys-asi-load cpu 64 ea eff-asi)))
        (when (= (sparc-exc cpu) 0)
          (let ((cmp (rget rs2))
                (new (rget rd)))
            (when (= old cmp)
              (sparc-sys-asi-store cpu 64 ea new eff-asi))
            (when (= (sparc-exc cpu) 0)
              (rset rd old))))))
  nil)

(defsparc casa-r (:asm "casa" rs1 asi rs2 rd) (:doc "Compare and Swap Word in Alternate Space (imm_asi, v9)")
  (sparc-do-casa cpu (sparc-mask-addr (rget rs1)) asi rs2 rd))

(defsparc casa-i (:asm "casai" rs1 rs2 rd) (:doc "Compare and Swap Word in Alternate Space (%asi, v9)")
  (sparc-do-casa cpu (sparc-mask-addr (rget rs1)) (sparc-asi cpu) rs2 rd))

(defsparc casxa-r (:asm "casxa" rs1 asi rs2 rd) (:doc "Compare and Swap Extended Word in Alternate Space (imm_asi, v9)")
  (sparc-do-casxa cpu (sparc-mask-addr (rget rs1)) asi rs2 rd))

(defsparc casxa-i (:asm "casxai" rs1 rs2 rd) (:doc "Compare and Swap Extended Word in Alternate Space (%asi, v9)")
  (sparc-do-casxa cpu (sparc-mask-addr (rget rs1)) (sparc-asi cpu) rs2 rd))
