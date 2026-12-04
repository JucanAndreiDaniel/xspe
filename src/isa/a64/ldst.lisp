;;;; ldst.lisp - A64 integer loads and stores, the exclusives, the ordered accesses, SVC, written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp: the Sail of gen/stubs.lisp ([SCARLETNX]'s a64.sail, from
;;;; [SAILARM]) in the normalized vocabulary (docs/norm.md). The execute
;;;; functions of a64.sail's loads and stores
;;;; (execute_aarch64_instrs_memory_single_general_*, _pair_general_*,
;;;; _literal_general, _exclusive_*, _ordered*) all do the same steps, which
;;;; the macros below write once:
;;;;
;;;;   address = X[n] or the SP for Rn 31; + offset unless post-indexed
;;;;   a load: X[t] = the data, zero- or sign-extended to regsize (Rt 31 is XZR)
;;;;   a store: the data is X[t] (XZR for Rt 31), read before the write-back
;;;;   the write-back: Xn or the SP = address (+ offset when post-indexed)
;;;;
;;;; nx.sail's fixups: little-endian data, no alignment fault (of the SP's
;;;; or of an access), no tag check; a CONSTRAINED UNPREDICTABLE encoding (a
;;;; load's write-back register its destination, a pair's two destinations
;;;; one, a store-exclusive's status register one it reads) runs as it is
;;;; written, in the order the Sail writes. A prefetch does nothing. The
;;;; acquire and release forms (LDAR, STLR, LDAXR, STLXR, LDAPR, LDAPUR, STLUR,
;;;; LDLAR, STLLR) are the plain accesses: one guest thread runs at a time on
;;;; the interpreter; the ordering a host thread form needs is a host
;;;; primitive still to come (src/isa/a64/README.md).
;;;;
;;;; A field a decode clause fixes in part (size<0> at 30 of a W or X load,
;;;; opc<0> at 22 of a signed byte or halfword load, opc<1> at 31 of a pair)
;;;; is unnamed in gen/enc.lisp: each of its values is an instruction here,
;;;; -32 or -64 by the register size (DEFA64X fixes the bit).

(in-package :isa.a64)

;;; ---- the steps -------------------------------------------------------------------------

;; one register: OP :load, :store or :prefetch, of DATASIZE bits, a load
;; into REGSIZE bits (SIGNED: sign-extended), at Xn|SP + OFFSET; MODE
;; :offset, :pre (written back) or :post (the address is Xn|SP, Xn|SP +
;; OFFSET written back)
(defmacro ldst1 (op regsize datasize signed offset mode)
  `(let* ((base (xreg-sp rn 64))
          (off ,offset)
          (addr ,(if (eq mode :post) 'base '(wrap 64 (+ base off)))))
     ,(ecase op
        (:load `(let ((data (mem ,datasize addr)))
                  (set-x rt ,regsize ,(if signed `(wrap ,regsize (sext ,datasize data)) 'data))))
        (:store `(set-mem ,datasize addr (xreg rt ,datasize)))
        (:prefetch nil))
     ,@(ecase mode
         (:offset nil)
         (:pre '((set-x-sp rn 64 addr)))
         (:post '((set-x-sp rn 64 (wrap 64 (+ addr off))))))))

;; a pair: Rt at the address, Rt2 at the next DATASIZE bits; a load of
;; words SIGNED (LDPSW) into 64 bits
(defmacro ldst2 (op datasize signed offset mode)
  (let ((regsize (if signed 64 datasize)) (bytes (floor datasize 8)))
    `(let* ((base (xreg-sp rn 64))
            (off ,offset)
            (addr ,(if (eq mode :post) 'base '(wrap 64 (+ base off)))))
       ,(ecase op
          (:load `(let ((data1 (mem ,datasize addr)) (data2 (mem ,datasize (wrap 64 (+ addr ,bytes)))))
                    (set-x rt ,regsize ,(if signed `(wrap 64 (sext 32 data1)) 'data1))
                    (set-x rt2 ,regsize ,(if signed `(wrap 64 (sext 32 data2)) 'data2))))
          (:store `(let ((data1 (xreg rt ,datasize)) (data2 (xreg rt2 ,datasize)))
                     (set-mem ,datasize addr data1)
                     (set-mem ,datasize (wrap 64 (+ addr ,bytes)) data2))))
       ,@(ecase mode
           (:offset nil)
           (:pre '((set-x-sp rn 64 addr)))
           (:post '((set-x-sp rn 64 (wrap 64 (+ addr off)))))))))

;; the register offset: ExtendReg(m, option, S ? scale : 0); an option with
;; bit 1 clear (UXTB, UXTH, SXTB, SXTH) is undefined
(defmacro reg-offset (scale) `(extend-reg 64 rm option (* s ,scale)))
(defmacro unless-reg-option (&body body)
  `(if (= (bit-at option 1) 0) (raise :illegal) (progn ,@body)))

;;; ---- the single register forms ---------------------------------------------------------
;;; (defldst name base fixes op regsize datasize signed scale) defines NAME's
;;; post-indexed, pre-indexed and unsigned offset forms (BASE,
;;; BASE-pre-idx, BASE-immediate-unsigned), its unscaled form (UNSCALED),
;;; its unprivileged one (UNPRIV, EL0's as any other: nx.sail) and its
;;; register offset (REG), each on its encoding with FIXES fixed.

(defmacro defldst (name &key base unscaled unpriv reg fixes op regsize datasize signed)
  (let ((scale (- (integer-length datasize) 4)))
    (flet ((nm (suffix) (intern (format nil "~A~A" (symbol-name name) suffix) :isa.a64))
           (enc (s) (intern (format nil "~A~A" (symbol-name base) s) :isa.a64)))
      `(progn
         ,@(when base
             `((defa64x ,(nm "-POST") ,(enc "") ,fixes (:doc ,(format nil "~(~A~), post-indexed" name))
                 (ldst1 ,op ,regsize ,datasize ,signed (sext 9 imm9) :post))
               (defa64x ,(nm "-PRE") ,(enc "-PRE-IDX") ,fixes (:doc ,(format nil "~(~A~), pre-indexed" name))
                 (ldst1 ,op ,regsize ,datasize ,signed (sext 9 imm9) :pre))
               (defa64x ,(nm "-UIMM") ,(enc "-IMMEDIATE-UNSIGNED") ,fixes
                 (:doc ,(format nil "~(~A~), unsigned offset" name))
                 (ldst1 ,op ,regsize ,datasize ,signed (ash imm12 ,scale) :offset))))
         ,@(when unscaled
             `((defa64x ,(nm "-UNSCALED") ,unscaled ,fixes (:doc ,(format nil "~(~A~), unscaled (ldur, stur)" name))
                 (ldst1 ,op ,regsize ,datasize ,signed (sext 9 imm9) :offset))))
         ,@(when unpriv
             `((defa64x ,(nm "-UNPRIV") ,unpriv ,fixes (:doc ,(format nil "~(~A~), unprivileged (ldtr, sttr)" name))
                 (ldst1 ,op ,regsize ,datasize ,signed (sext 9 imm9) :offset))))
         ,@(when reg
             `((defa64x ,(nm "-REG") ,reg ,fixes (:doc ,(format nil "~(~A~), register offset" name))
                 (unless-reg-option (ldst1 ,op ,regsize ,datasize ,signed (reg-offset ,scale) :offset)))))))))

;; [a64.sail] execute_aarch64_instrs_memory_single_general_immediate_signed_post_idx,
;; _pre_idx, _immediate_unsigned, _immediate_signed_offset_normal and _unpriv, _register
(defldst ldr-32 :base ldr-imm-gen :unscaled ldur-gen :unpriv ldtr :reg ldr-reg-gen :fixes ((30 0))
  :op :load :regsize 32 :datasize 32)
(defldst ldr-64 :base ldr-imm-gen :unscaled ldur-gen :unpriv ldtr :reg ldr-reg-gen :fixes ((30 1))
  :op :load :regsize 64 :datasize 64)
(defldst str-32 :base str-imm-gen :unscaled stur-gen :unpriv sttr :reg str-reg-gen :fixes ((30 0))
  :op :store :regsize 32 :datasize 32)
(defldst str-64 :base str-imm-gen :unscaled stur-gen :unpriv sttr :reg str-reg-gen :fixes ((30 1))
  :op :store :regsize 64 :datasize 64)
(defldst ldrb :base ldrb-imm :unscaled ldurb :unpriv ldtrb :reg ldrb-reg :op :load :regsize 32 :datasize 8)
(defldst ldrh :base ldrh-imm :unscaled ldurh :unpriv ldtrh :reg ldrh-reg :op :load :regsize 32 :datasize 16)
(defldst strb :base strb-imm :unscaled sturb :unpriv sttrb :reg strb-reg :op :store :regsize 32 :datasize 8)
(defldst strh :base strh-imm :unscaled sturh :unpriv sttrh :reg strh-reg :op :store :regsize 32 :datasize 16)
;; the signed bytes and halfwords: opc 10 into X, 11 into W (opc<0> at 22)
(defldst ldrsb-64 :base ldrsb-imm :unscaled ldursb :unpriv ldtrsb :reg ldrsb-reg :fixes ((22 0))
  :op :load :regsize 64 :datasize 8 :signed t)
(defldst ldrsb-32 :base ldrsb-imm :unscaled ldursb :unpriv ldtrsb :reg ldrsb-reg :fixes ((22 1))
  :op :load :regsize 32 :datasize 8 :signed t)
(defldst ldrsh-64 :base ldrsh-imm :unscaled ldursh :unpriv ldtrsh :reg ldrsh-reg :fixes ((22 0))
  :op :load :regsize 64 :datasize 16 :signed t)
(defldst ldrsh-32 :base ldrsh-imm :unscaled ldursh :unpriv ldtrsh :reg ldrsh-reg :fixes ((22 1))
  :op :load :regsize 32 :datasize 16 :signed t)
(defldst ldrsw :base ldrsw-imm :unscaled ldursw :unpriv ldtrsw :reg ldrsw-reg
  :op :load :regsize 64 :datasize 32 :signed t)

;; PRFM (immediate, register, literal) and PRFUM: hints that do nothing
;; (nx.sail's Prefetch). PRFUM's clause is a root of ScarletNX's a64.roots
;; that sailscaf does not write; its encoding is the clause's
;; (__DecodeA64_LoadStore, SEE 686: size 11, opc 10)
(defa64 prfm-imm (:doc "prfm, unsigned offset") nil)
(defa64 prfm-reg (:doc "prfm, register offset") nil)
(defa64 prfm-lit (:doc "prfm, literal") nil)
(definsn a64 prfum "11111000100 imm9:9 00 rn:5 rt:5" (:doc "prfum") nil)

;;; ---- the literal loads ([a64.sail] execute_..._memory_literal_general) -------------------
;; pc + imm19 * 4 (+-1 MiB)
(defa64x ldr-lit-32 ldr-lit-gen ((30 0)) (:doc "ldr w, literal")
  (set-x rt 32 (mem 32 (pc-rel (sext 21 (ash imm19 2))))))
(defa64x ldr-lit-64 ldr-lit-gen ((30 1)) (:doc "ldr x, literal")
  (set-x rt 64 (mem 64 (pc-rel (sext 21 (ash imm19 2))))))
(defa64 ldrsw-lit (:doc "ldrsw, literal")
  (set-x rt 64 (wrap 64 (sext 32 (mem 32 (pc-rel (sext 21 (ash imm19 2))))))))

;;; ---- the pairs ([a64.sail] execute_..._memory_pair_general_*) ---------------------------
;; imm7 scaled by the register's bytes; opc<1> at 31: 0 words, 1 doublewords
(defmacro defpair (name enc fixes op datasize signed)
  (let ((scale (- (integer-length datasize) 4)))
    (flet ((nm (suffix) (intern (format nil "~A~A" (symbol-name name) suffix) :isa.a64))
           (en (suffix) (intern (format nil "~A~A" (symbol-name enc) suffix) :isa.a64)))
      `(progn
         (defa64x ,(nm "-POST") ,(en "") ,fixes (:doc ,(format nil "~(~A~), post-indexed" name))
           (ldst2 ,op ,datasize ,signed (ash (sext 7 imm7) ,scale) :post))
         (defa64x ,(nm "-PRE") ,(en "-PRE-IDX") ,fixes (:doc ,(format nil "~(~A~), pre-indexed" name))
           (ldst2 ,op ,datasize ,signed (ash (sext 7 imm7) ,scale) :pre))
         (defa64x ,(nm "-OFF") ,(en "-GENERAL-OFFSET") ,fixes (:doc ,(format nil "~(~A~), signed offset" name))
           (ldst2 ,op ,datasize ,signed (ash (sext 7 imm7) ,scale) :offset))))))

(defpair ldp-32 ldp-gen ((31 0)) :load 32 nil)
(defpair ldp-64 ldp-gen ((31 1)) :load 64 nil)
(defpair stp-32 stp-gen ((31 0)) :store 32 nil)
(defpair stp-64 stp-gen ((31 1)) :store 64 nil)
(defpair ldpsw ldpsw nil :load 32 t)
;; LDNP and STNP: a pair with a hint not to cache it
(defa64x ldnp-32 ldnp-gen ((31 0)) (:doc "ldnp w") (ldst2 :load 32 nil (ash (sext 7 imm7) 2) :offset))
(defa64x ldnp-64 ldnp-gen ((31 1)) (:doc "ldnp x") (ldst2 :load 64 nil (ash (sext 7 imm7) 3) :offset))
(defa64x stnp-32 stnp-gen ((31 0)) (:doc "stnp w") (ldst2 :store 32 nil (ash (sext 7 imm7) 2) :offset))
(defa64x stnp-64 stnp-gen ((31 1)) (:doc "stnp x") (ldst2 :store 64 nil (ash (sext 7 imm7) 3) :offset))

;;; ---- the ordered accesses ([a64.sail] execute_..._memory_ordered, _ordered_rcpc,
;;; ---- _immediate_signed_offset_lda_stl): plain accesses on the interpreter ---------
(defmacro deford (name enc fixes op regsize datasize signed &optional unscaled)
  `(defa64x ,name ,enc ,fixes (:doc ,(string-downcase (symbol-name name)))
     (ldst1 ,op ,regsize ,datasize ,signed ,(if unscaled '(sext 9 imm9) 0) :offset)))

(deford ldar-32 ldar ((30 0)) :load 32 32 nil)
(deford ldar-64 ldar ((30 1)) :load 64 64 nil)
(deford ldarb ldarb nil :load 32 8 nil)
(deford ldarh ldarh nil :load 32 16 nil)
(deford ldlar-32 ldlar ((30 0)) :load 32 32 nil)
(deford ldlar-64 ldlar ((30 1)) :load 64 64 nil)
(deford ldlarb ldlarb nil :load 32 8 nil)
(deford ldlarh ldlarh nil :load 32 16 nil)
(deford stlr-32 stlr ((30 0)) :store 32 32 nil)
(deford stlr-64 stlr ((30 1)) :store 64 64 nil)
(deford stlrb stlrb nil :store 32 8 nil)
(deford stlrh stlrh nil :store 32 16 nil)
(deford stllr-32 stllr ((30 0)) :store 32 32 nil)
(deford stllr-64 stllr ((30 1)) :store 64 64 nil)
(deford stllrb stllrb nil :store 32 8 nil)
(deford stllrh stllrh nil :store 32 16 nil)
(deford ldapr-32 ldapr ((30 0)) :load 32 32 nil)
(deford ldapr-64 ldapr ((30 1)) :load 64 64 nil)
(deford ldaprb ldaprb nil :load 32 8 nil)
(deford ldaprh ldaprh nil :load 32 16 nil)
(deford ldapur-32 ldapur-gen ((30 0)) :load 32 32 nil t)
(deford ldapur-64 ldapur-gen ((30 1)) :load 64 64 nil t)
(deford ldapurb ldapurb nil :load 32 8 nil t)
(deford ldapurh ldapurh nil :load 32 16 nil t)
(deford ldapursb-64 ldapursb ((22 0)) :load 64 8 t t)
(deford ldapursb-32 ldapursb ((22 1)) :load 32 8 t t)
(deford ldapursh-64 ldapursh ((22 0)) :load 64 16 t t)
(deford ldapursh-32 ldapursh ((22 1)) :load 32 16 t t)
(deford ldapursw ldapursw nil :load 64 32 t t)
(deford stlur-32 stlur-gen ((30 0)) :store 32 32 nil t)
(deford stlur-64 stlur-gen ((30 1)) :store 64 64 nil t)
(deford stlurb stlurb nil :store 32 8 nil t)
(deford stlurh stlurh nil :store 32 16 nil t)

;;; ---- the exclusives ([a64.sail] execute_..._memory_exclusive_single, _pair) ---------
;;; The monitor (state.lisp) as nx.sail and cpu.h make it: LDXR arms it with
;;; the address, log2 of the size and the value; STXR stores when it is
;;; armed at the address for a size at least the store's (a narrow store
;;; into a wide load's value: cpu.h's stx) and the memory still holds the
;;; value, then clears it. Rs gets 0 when stored, else 1. With the a64-cas
;;; switch (XSPE_THREADS_HOST: guest threads on host threads, src/sched) the
;;; compare and the store are one host compare-and-swap (core's cas-mem), so
;;; that no other thread's store comes between them. It runs in the stripe of
;;; the address's 128-byte line (core's line-locked), atomic with the other
;;; reservation stores of that line (another ISA's: the PS3's SPU putllc).

(defmacro ldx1 (regsize datasize)
  `(let* ((addr (xreg-sp rn 64)) (data (mem ,datasize addr)))
     (setf (a64-excl-on cpu) 1 (a64-excl-addr cpu) addr
           (a64-excl-size cpu) ,(- (integer-length datasize) 4)
           (a64-excl-lo cpu) data (a64-excl-hi cpu) 0)
     (set-x rt ,regsize data)))

(defmacro stx1 (datasize)
  (if (build-has :a64-cas)
      `(let* ((addr (xreg-sp rn 64))
              (data (xreg rt ,datasize))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr)
                       (<= ,(- (integer-length datasize) 4) (logand (a64-excl-size cpu) 3))
                       (= (line-locked addr (cas-mem ,datasize addr (wrap ,datasize (a64-excl-lo cpu)) data)) 1))))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))
      `(let* ((addr (xreg-sp rn 64))
              (data (xreg rt ,datasize))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr)
                       (<= ,(- (integer-length datasize) 4) (logand (a64-excl-size cpu) 3))
                       (= (mem ,datasize addr) (wrap ,datasize (a64-excl-lo cpu))))))
         (when ok (set-mem ,datasize addr data))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))))

(defa64x ldxr-32 ldxr ((30 0)) (:doc "ldxr w") (ldx1 32 32))
(defa64x ldxr-64 ldxr ((30 1)) (:doc "ldxr x") (ldx1 64 64))
(defa64 ldxrb (:doc "ldxrb") (ldx1 32 8))
(defa64 ldxrh (:doc "ldxrh") (ldx1 32 16))
(defa64x ldaxr-32 ldaxr ((30 0)) (:doc "ldaxr w") (ldx1 32 32))
(defa64x ldaxr-64 ldaxr ((30 1)) (:doc "ldaxr x") (ldx1 64 64))
(defa64 ldaxrb (:doc "ldaxrb") (ldx1 32 8))
(defa64 ldaxrh (:doc "ldaxrh") (ldx1 32 16))
(defa64x stxr-32 stxr ((30 0)) (:doc "stxr w") (stx1 32))
(defa64x stxr-64 stxr ((30 1)) (:doc "stxr x") (stx1 64))
(defa64 stxrb (:doc "stxrb") (stx1 8))
(defa64 stxrh (:doc "stxrh") (stx1 16))
(defa64x stlxr-32 stlxr ((30 0)) (:doc "stlxr w") (stx1 32))
(defa64x stlxr-64 stlxr ((30 1)) (:doc "stlxr x") (stx1 64))
(defa64 stlxrb (:doc "stlxrb") (stx1 8))
(defa64 stlxrh (:doc "stlxrh") (stx1 16))

;; a pair of words is one 64-bit access, Rt the low word; a pair of
;; doublewords two (nx.sail's pair path, cpu.h's ldxp and stxp). A pair's
;; store needs the monitor of a pair of its size
(defmacro ldxp (datasize)
  (if (= datasize 32)
      `(let* ((addr (xreg-sp rn 64)) (both (mem 64 addr)))
         (setf (a64-excl-on cpu) 1 (a64-excl-addr cpu) addr (a64-excl-size cpu) 18
               (a64-excl-lo cpu) both (a64-excl-hi cpu) 0)
         (set-x rt 32 (wrap 32 both))
         (set-x rt2 32 (ash both -32)))
      `(let* ((addr (xreg-sp rn 64)) (lo (mem 64 addr)) (hi (mem 64 (wrap 64 (+ addr 8)))))
         (setf (a64-excl-on cpu) 1 (a64-excl-addr cpu) addr (a64-excl-size cpu) 19
               (a64-excl-lo cpu) lo (a64-excl-hi cpu) hi)
         (set-x rt 64 lo)
         (set-x rt2 64 hi))))

(defmacro stxp (datasize)
  (if (build-has :a64-cas) `(stxp-cas ,datasize) `(stxp-plain ,datasize)))

;; the pair's store as one compare-and-swap (the a64-cas switch): a pair of
;; words is one 64-bit word, a pair of doublewords one of 128 bits
(defmacro stxp-cas (datasize)
  (if (= datasize 32)
      `(let* ((addr (xreg-sp rn 64))
              (data (logior (xreg rt 32) (ash (xreg rt2 32) 32)))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr) (= (a64-excl-size cpu) 18)
                       (= (line-locked addr (cas-mem 64 addr (a64-excl-lo cpu) data)) 1))))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))
      `(let* ((addr (xreg-sp rn 64))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr) (= (a64-excl-size cpu) 19)
                       (= (line-locked addr (cas-mem128 addr (a64-excl-lo cpu) (a64-excl-hi cpu) (xreg rt 64) (xreg rt2 64))) 1))))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))))

(defmacro stxp-plain (datasize)
  (if (= datasize 32)
      `(let* ((addr (xreg-sp rn 64))
              (data (logior (xreg rt 32) (ash (xreg rt2 32) 32)))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr) (= (a64-excl-size cpu) 18)
                       (= (mem 64 addr) (a64-excl-lo cpu)))))
         (when ok (set-mem 64 addr data))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))
      `(let* ((addr (xreg-sp rn 64))
              (lo (xreg rt 64))
              (hi (xreg rt2 64))
              (ok (and (= (a64-excl-on cpu) 1) (= (a64-excl-addr cpu) addr) (= (a64-excl-size cpu) 19)
                       (= (mem 64 addr) (a64-excl-lo cpu))
                       (= (mem 64 (wrap 64 (+ addr 8))) (a64-excl-hi cpu)))))
         (when ok
           (set-mem 64 addr lo)
           (set-mem 64 (wrap 64 (+ addr 8)) hi))
         (setf (a64-excl-on cpu) 0)
         (set-x rs 32 (if ok 0 1)))))

(defa64x ldxp-32 ldxp ((30 0)) (:doc "ldxp w") (ldxp 32))
(defa64x ldxp-64 ldxp ((30 1)) (:doc "ldxp x") (ldxp 64))
(defa64x ldaxp-32 ldaxp ((30 0)) (:doc "ldaxp w") (ldxp 32))
(defa64x ldaxp-64 ldaxp ((30 1)) (:doc "ldaxp x") (ldxp 64))
(defa64x stxp-32 stxp ((30 0)) (:doc "stxp w") (stxp 32))
(defa64x stxp-64 stxp ((30 1)) (:doc "stxp x") (stxp 64))
(defa64x stlxp-32 stlxp ((30 0)) (:doc "stlxp w") (stxp 32))
(defa64x stlxp-64 stlxp ((30 1)) (:doc "stlxp x") (stxp 64))

;; CLREX ([a64.sail] execute_..._system_monitors): the monitor is clear
(defa64 clrex (:doc "clrex") (setf (a64-excl-on cpu) 0))

;;; ---- SVC, BRK, HLT ([a64.sail] decode clauses __DecodeA64_BranchExcSys) -------------
;; SVC #imm16: a supervisor call; the machine reads imm16 from the word at the
;; pc, which stays on the SVC (docs/norm.md, topic 3), and goes on past it.
;; BRK: a breakpoint. HLT: undefined at EL0 with no halting debug (Arm ARM
;; C6.2.112: HaltingAllowed() is false)
(defa64 svc (:doc "svc") (raise :syscall))
(defa64 brk (:doc "brk") (raise :breakpoint))
(defa64 hlt (:doc "hlt") (raise :illegal))
