;;;; sys.lisp - Infineon TriCore CSFRs, CSA context chain, and privileged/system instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [TC16ARCH] Vol. 1 Ch. 3-6, 10 and Vol. 2 (MFCR, MTCR, SVLCX, RSLCX, BISR,
;;;; LDLCX, STLCX, LDUCX, STUCX, RET, RFE, RFM, ENABLE, DISABLE, ISYNC, DSYNC,
;;;; DEBUG, SYSCALL, TRAPV, TRAPSV, RSTV, CACHEA/CACHEI).

(in-package :isa.tricore)

;;; ---- CSFR dispatch generated via macro -------------------------------------

(defmacro def-tc-csfr-accessors (entries)
  "Generate TC-CSFR-READ and TC-CSFR-WRITE from ((offset accessor :mode ...) ...)
   plus DPR0..15 (#xC000..#xC07C), CPR0..7 (#xD000..#xD03C), CPXE/DPRE/DPWE (#xE000..#xE02C)."
  `(progn
     (defun tc-csfr-read (cpu off)
       (declare (type tricore cpu) (type (unsigned-byte 16) off))
       (cond
         ,@(loop for e in entries
                 for addr = (first e)
                 for acc = (second e)
                 collect `((= off ,addr) (,acc cpu)))
         ((and (>= off #xC000) (<= off #xC07C))
          (aref (tricore-dprs cpu) (ash (- off #xC000) -2)))
         ((and (>= off #xD000) (<= off #xD03C))
          (aref (tricore-cprs cpu) (ash (- off #xD000) -2)))
         ((and (>= off #xE000) (<= off #xE00C))
          (aref (tricore-cpxe cpu) (ash (- off #xE000) -2)))
         ((and (>= off #xE010) (<= off #xE01C))
          (aref (tricore-dpre cpu) (ash (- off #xE010) -2)))
         ((and (>= off #xE020) (<= off #xE02C))
          (aref (tricore-dpwe cpu) (ash (- off #xE020) -2)))
         (t (aref (tricore-csfr cpu) (ash off -2)))))

     (defun tc-csfr-write (cpu off val)
       (declare (type tricore cpu) (type (unsigned-byte 16) off) (type (unsigned-byte 32) val))
       (cond
         ,@(loop for e in entries
                 for addr = (first e)
                 for acc = (second e)
                 for opts = (cddr e)
                 for ro = (getf opts :ro)
                 for mask = (getf opts :mask)
                 for keep-mask = (getf opts :keep-mask)
                 collect
                 (cond
                   (ro `((= off ,addr) nil))
                   (keep-mask
                    `((= off ,addr)
                      (setf (,acc cpu)
                            (logior (logand (,acc cpu) ,keep-mask)
                                    (logand val ,(logxor #xFFFFFFFF keep-mask))))))
                   (mask
                    `((= off ,addr) (setf (,acc cpu) (logand val ,mask))))
                   (t
                    `((= off ,addr) (setf (,acc cpu) val)))))
         ((and (>= off #xC000) (<= off #xC07C))
          (setf (aref (tricore-dprs cpu) (ash (- off #xC000) -2)) val))
         ((and (>= off #xD000) (<= off #xD03C))
          (setf (aref (tricore-cprs cpu) (ash (- off #xD000) -2)) val))
         ((and (>= off #xE000) (<= off #xE00C))
          (setf (aref (tricore-cpxe cpu) (ash (- off #xE000) -2)) val))
         ((and (>= off #xE010) (<= off #xE01C))
          (setf (aref (tricore-dpre cpu) (ash (- off #xE010) -2)) val))
         ((and (>= off #xE020) (<= off #xE02C))
          (setf (aref (tricore-dpwe cpu) (ash (- off #xE020) -2)) val))
         (t (setf (aref (tricore-csfr cpu) (ash off -2)) val)))
       0)))

(def-tc-csfr-accessors
  ((#xFE00 tricore-pcxi)
   (#xFE04 tricore-psw)
   (#xFE08 tricore-pc      :ro t)
   (#xFE14 tricore-syscon)
   (#xFE18 tricore-cpu-id  :ro t)
   (#xFE1C tricore-core-id :ro t)
   (#xFE20 tricore-biv)
   (#xFE24 tricore-btv)
   (#xFE28 tricore-isp)
   ;; ICR.PIPN[23:16] is hardware-driven read-only; software writes IE and CCPN
   (#xFE2C tricore-icr     :keep-mask #x00FF0000)
   (#xFE38 tricore-fcx     :mask #x000FFFFF)
   (#xFE3C tricore-lcx     :mask #x000FFFFF)))

(defun tc-set-cpu-id (cpu val)
  "Internal reset/start setter for the read-only CPU_ID CSFR (#xFE18)."
  (declare (type tricore cpu) (type (unsigned-byte 32) val))
  (setf (tricore-cpu-id cpu) val)
  0)

;;; ---- Privilege check macro (PSW.IO[11:10] == 2 is Supervisor) --------------

(defmacro tc-supervisor-only (&body body)
  `(if (/= (bit-field (tricore-psw cpu) 10 2) 2)
       (progn (setf (tricore-tin cpu) +tin-priv+)
              (raise :protection))
       (progn ,@body)))

;;; ---- Context Save Area (CSA) upper & lower context chain -------------------
;;;
;;; Upper context (16 words, PCXI.UL = 1):
;;;   +0 PCXI, +4 PSW, +8 A10, +12 A11, +16..+28 D8..D11, +32..+44 A12..A15, +48..+60 D12..D15
;;; Lower context (16 words, PCXI.UL = 0):
;;;   +0 PCXI, +4 A11, +8 A2,  +12 A3,  +16..+28 D0..D3,  +32..+44 A4..A7,   +48..+60 D4..D7

(defun tc-csa-ea (link)
  "Effective memory address of a CSA entry from a PCXI/FCX link word: seg[19:16]<<28 | off[15:0]<<6."
  (declare (type (unsigned-byte 32) link))
  (logior (ash (bit-field link 16 4) 28) (ash (bit-field link 0 16) 6)))

(defun tc-make-pcxi (link ul-bit icr)
  "Build TC1.6 PCXI word: PCPN[29:22]=ICR.CCPN, PIE[21]=ICR.IE, UL[20]=UL-BIT, PCX[19:0]=LINK."
  (declare (type (unsigned-byte 32) link icr) (type (unsigned-byte 1) ul-bit))
  (logior (ash (logand icr +icr-ccpn-mask+) +pcxi-pcpn-shift+)
          (if (/= (logand icr +icr-ie-bit+) 0) +pcxi-pie-bit+ 0)
          (if (/= ul-bit 0) +pcxi-ul-bit+ 0)
          (logand link +pcxi-pcx-mask+)))

(defmacro def-tc-ctx-ops (kind ul-bit slots)
  "Generate store/load/save/restore CSA helpers for UPPER or LOWER context SLOTS
   (list of (byte-offset reg-read-form reg-write-fn))."
  (let ((store-fn (intern (format nil "TC-STORE-~A-CTX" kind) :isa.tricore))
        (load-fn  (intern (format nil "TC-LOAD-~A-CTX" kind) :isa.tricore))
        (save-fn  (intern (format nil "TC-SAVE-~A-CTX" kind) :isa.tricore))
        (rest-fn  (intern (format nil "TC-RESTORE-~A-CTX" kind) :isa.tricore)))
    `(progn
       (def-tc-semantics ,store-fn ((ea (unsigned-byte 32)))
         (with-isa (tricore)
           (set-mem 32 ea (tricore-pcxi cpu))
           ,@(loop for s in slots
                   for off = (first s)
                   for getter = (second s)
                   collect `(set-mem 32 (wrap 32 (+ ea ,off)) ,getter)))
         0)

       (def-tc-semantics ,load-fn ((ea (unsigned-byte 32)))
         (with-isa (tricore)
           ,@(loop for s in slots
                   for off = (first s)
                   for setter = (third s)
                   collect `(,@setter (mem 32 (wrap 32 (+ ea ,off))))))
         0)

       (def-tc-semantics ,save-fn ()
         (let ((fcx (logand (tricore-fcx cpu) +pcxi-pcx-mask+)))
           (if (= fcx 0)
               (when (/= (tricore-sys-mode cpu) 0)
                 (setf (tricore-exc cpu) +exc-ctx+
                       (tricore-tin cpu) +tin-fcu+))
               (let* ((ea (tc-csa-ea fcx))
                      (next-fcx (logand (with-isa (tricore) (mem 32 ea)) +pcxi-pcx-mask+)))
                 (,store-fn cpu ea)
                 (setf (tricore-pcxi cpu) (tc-make-pcxi fcx ,ul-bit (tricore-icr cpu))
                       (tricore-fcx cpu) next-fcx)
                 (when (and (/= (tricore-sys-mode cpu) 0)
                            (/= (tricore-lcx cpu) 0)
                            (= next-fcx (logand (tricore-lcx cpu) +pcxi-pcx-mask+)))
                   (setf (tricore-syscon cpu) (logior (tricore-syscon cpu) +syscon-fcdsf+)
                         (tricore-exc cpu) +exc-ctx+
                         (tricore-tin cpu) +tin-fcd+)))))
         0)

       (def-tc-semantics ,rest-fn ()
         (let* ((pcxi (tricore-pcxi cpu))
                (link (logand pcxi +pcxi-pcx-mask+)))
           (cond
             ((= link 0)
              (when (/= (tricore-sys-mode cpu) 0)
                (setf (tricore-exc cpu) +exc-ctx+
                      (tricore-tin cpu) +tin-csu+)))
             ((and (/= (tricore-sys-mode cpu) 0)
                   (/= (bit-at pcxi 20) ,ul-bit))
              (setf (tricore-exc cpu) +exc-ctx+
                    (tricore-tin cpu) +tin-ctyp+))
             (t
              (let* ((ea (tc-csa-ea link))
                     (prev-pcxi (with-isa (tricore) (mem 32 ea))))
                (,load-fn cpu ea)
                (with-isa (tricore) (set-mem 32 ea (tricore-fcx cpu)))
                (setf (tricore-fcx cpu) link
                      (tricore-pcxi cpu) prev-pcxi)))))
         0))))

(def-tc-ctx-ops upper 1
  ((4  (reg psw)  (set-reg psw))
   (8  (reg a 10) (set-reg a 10))
   (12 (reg a 11) (set-reg a 11))
   (16 (reg d 8)  (set-reg d 8))
   (20 (reg d 9)  (set-reg d 9))
   (24 (reg d 10) (set-reg d 10))
   (28 (reg d 11) (set-reg d 11))
   (32 (reg a 12) (set-reg a 12))
   (36 (reg a 13) (set-reg a 13))
   (40 (reg a 14) (set-reg a 14))
   (44 (reg a 15) (set-reg a 15))
   (48 (reg d 12) (set-reg d 12))
   (52 (reg d 13) (set-reg d 13))
   (56 (reg d 14) (set-reg d 14))
   (60 (reg d 15) (set-reg d 15))))

(def-tc-ctx-ops lower 0
  ((4  (reg a 11) (set-reg a 11))
   (8  (reg a 2)  (set-reg a 2))
   (12 (reg a 3)  (set-reg a 3))
   (16 (reg d 0)  (set-reg d 0))
   (20 (reg d 1)  (set-reg d 1))
   (24 (reg d 2)  (set-reg d 2))
   (28 (reg d 3)  (set-reg d 3))
   (32 (reg a 4)  (set-reg a 4))
   (36 (reg a 5)  (set-reg a 5))
   (40 (reg a 6)  (set-reg a 6))
   (44 (reg a 7)  (set-reg a 7))
   (48 (reg d 4)  (set-reg d 4))
   (52 (reg d 5)  (set-reg d 5))
   (56 (reg d 6)  (set-reg d 6))
   (60 (reg d 7)  (set-reg d 7))))

;;; ---- Shared return/BISR helpers --------------------------------------------

(defmacro do-tc-ret ()
  `(let ((ra (logandc2 (ga 11) 1)))
     (tc-restore-upper-ctx cpu)
     (when (/= (tricore-exc cpu) 0) (return-from tc-sem 0))
     (branch-to ra)))

(defmacro do-tc-rfe ()
  `(let ((ra (logandc2 (ga 11) 1))
         (pcxi (tricore-pcxi cpu)))
     (tc-restore-upper-ctx cpu)
     (when (/= (tricore-exc cpu) 0) (return-from tc-sem 0))
     ;; RFE restores ICR.IE from PCXI.PIE and ICR.CCPN from PCXI.PCPN [TC16ARCH]
     (let ((pie (if (/= (logand pcxi +pcxi-pie-bit+) 0) +icr-ie-bit+ 0))
           (pcpn (bit-field pcxi +pcxi-pcpn-shift+ 8)))
       (setf (tricore-icr cpu)
             (logior (logand (tricore-icr cpu) #x00FF7F00) pie pcpn)))
     (end-block)
     (branch-to ra)))

(defmacro do-tc-bisr (prio-expr)
  `(tc-supervisor-only
     (tc-save-lower-ctx cpu)
     (when (/= (tricore-exc cpu) 0) (return-from tc-sem 0))
     (let ((prio (logand ,prio-expr #xFF)))
       (setf (tricore-icr cpu)
             (logior (logand (tricore-icr cpu) #x00FF7F00) +icr-ie-bit+ prio)))
     (end-block)))

;;; ---- CSFR instructions -----------------------------------------------------

(deftricore rlc.mfcr (:doc "MFCR D[c], #csfr16")
  (set-d d (tc-csfr-read cpu const16)))

(deftricore rlc.mtcr (:doc "MTCR #csfr16, D[a] (privileged)")
  (tc-supervisor-only
    (tc-csfr-write cpu const16 (gd s1))
    (end-block)))

;;; ---- CSA context instructions ----------------------------------------------

(deftricore sys.svlcx (:doc "SVLCX (Save Lower Context)")
  (tc-save-lower-ctx cpu)
  (when (/= (tricore-exc cpu) 0) (return-from tc-sem 0)))

(deftricore sys.rslcx (:doc "RSLCX (Restore Lower Context)")
  (tc-restore-lower-ctx cpu)
  (when (/= (tricore-exc cpu) 0) (return-from tc-sem 0)))

(deftricore sc.bisr (:doc "16-bit BISR #const8 (Begin ISR, privileged)")
  (do-tc-bisr const8))

(deftricore rc.bisr (:doc "BISR #const9 (Begin ISR, privileged)")
  (do-tc-bisr const9))

(deftricore abs.ldlcx (:doc "LDLCX off18 (Load Lower Context from EA)")
  (tc-load-lower-ctx cpu (logand (tc-abs18) #xFFFFFFC0)))

(deftricore abs.stlcx (:doc "STLCX off18 (Store Lower Context to EA)")
  (tc-store-lower-ctx cpu (logand (tc-abs18) #xFFFFFFC0)))

(deftricore abs.lducx (:doc "LDUCX off18 (Load Upper Context from EA)")
  (tc-load-upper-ctx cpu (logand (tc-abs18) #xFFFFFFC0)))

(deftricore abs.stucx (:doc "STUCX off18 (Store Upper Context to EA)")
  (tc-store-upper-ctx cpu (logand (tc-abs18) #xFFFFFFC0)))

(deftricore bo.ldlcx-shortoff (:doc "LDLCX [A[b]]+off10")
  (tc-load-lower-ctx cpu (logand (wrap 32 (+ (ga s2) (tc-off10))) #xFFFFFFC0)))

(deftricore bo.stlcx-shortoff (:doc "STLCX [A[b]]+off10")
  (tc-store-lower-ctx cpu (logand (wrap 32 (+ (ga s2) (tc-off10))) #xFFFFFFC0)))

(deftricore bo.lducx-shortoff (:doc "LDUCX [A[b]]+off10")
  (tc-load-upper-ctx cpu (logand (wrap 32 (+ (ga s2) (tc-off10))) #xFFFFFFC0)))

(deftricore bo.stucx-shortoff (:doc "STUCX [A[b]]+off10")
  (tc-store-upper-ctx cpu (logand (wrap 32 (+ (ga s2) (tc-off10))) #xFFFFFFC0)))

;;; ---- Return, interrupt-enable, sync, debug, trap & syscall instructions ----

(deftricore sr.ret (:doc "16-bit RET") (do-tc-ret))
(deftricore sys.ret (:doc "RET") (do-tc-ret))

(deftricore sr.rfe (:doc "16-bit RFE (Return from Exception/Interrupt)") (do-tc-rfe))
(deftricore sys.rfe (:doc "RFE (Return from Exception/Interrupt)") (do-tc-rfe))

(deftricore sys.rfm (:doc "RFM (Return from Debug Monitor, privileged)")
  (tc-supervisor-only
    ;; Clear DBGSR.HALT bits and branch to A[11]
    (let ((dbgsr (tc-csfr-read cpu #xFD00)))
      (tc-csfr-write cpu #xFD00 (logand dbgsr #xFFFFFFF9)))
    (end-block)
    (branch-to (logandc2 (ga 11) 1))))

(deftricore sys.enable (:doc "ENABLE (Enable Interrupts, privileged)")
  (tc-supervisor-only
    (setf (tricore-icr cpu) (logior (tricore-icr cpu) +icr-ie-bit+))
    (end-block)))

(deftricore sys.disable (:doc "DISABLE (Disable Interrupts, privileged)")
  (tc-supervisor-only
    (setf (tricore-icr cpu) (logandc2 (tricore-icr cpu) +icr-ie-bit+))
    (end-block)))

(deftricore sys.disable-d (:since :tc16) (:doc "DISABLE D[a] (Save ICR.IE and Disable, privileged)")
  (tc-supervisor-only
    (let ((ie (if (/= (logand (tricore-icr cpu) +icr-ie-bit+) 0) 1 0)))
      (set-d s1d ie)
      (setf (tricore-icr cpu) (logandc2 (tricore-icr cpu) +icr-ie-bit+))
      (end-block))))

(deftricore sys.dsync (:doc "DSYNC (Synchronize Data)")
  (order-accesses :ll :ls :ss :sl)
  (end-block))

(deftricore sys.isync (:doc "ISYNC (Synchronize Instructions)")
  (order-accesses :ll :ls :ss :sl)
  (end-block))

(deftricore sys.rstv (:doc "RSTV (Reset Overflow Flags)")
  (setf (tricore-psw cpu) (logand (tricore-psw cpu) #x87FFFFFF)))

(deftricore sys.trapv (:doc "TRAPV (Trap on Overflow)")
  (when (= (bit-at (tricore-psw cpu) 30) 1)
    (setf (tricore-tin cpu) +tin-ovf+)
    (raise :overflow)))

(deftricore sys.trapsv (:doc "TRAPSV (Trap on Sticky Overflow)")
  (when (= (bit-at (tricore-psw cpu) 29) 1)
    (setf (tricore-tin cpu) +tin-sovf+)
    (raise :overflow)))

(deftricore sr.debug (:doc "16-bit DEBUG")
  (let ((dbgsr (tc-csfr-read cpu #xFD00)))
    (tc-csfr-write cpu #xFD00 (logior dbgsr 2)))
  (setf (tricore-tin cpu) 0)
  (raise :debug))

(deftricore sys.debug (:doc "DEBUG")
  (let ((dbgsr (tc-csfr-read cpu #xFD00)))
    (tc-csfr-write cpu #xFD00 (logior dbgsr 2)))
  (setf (tricore-tin cpu) 0)
  (raise :debug))

(deftricore rc.syscall (:doc "SYSCALL #const9")
  (setf (tricore-tin cpu) (wrap 8 const9))
  (raise :syscall))

;;; ---- Cache management (coherent flat memory no-ops with writeback) ---------

(defmacro def-tc-cache-nops (&rest specs)
  `(progn
     ,@(loop for s in specs
             for name = (first s)
             for mode = (second s)
             collect
             (ecase mode
               (:none `(deftricore ,name (:doc "Cache op (coherent flat memory)") nil))
               (:inc  `(deftricore ,name (:doc "Cache op with address update")
                         (set-a s2 (+ (ga s2) (tc-off10)))))))))

(def-tc-cache-nops
  (bo.cachea-i-shortoff :none)  (bo.cachea-i-postinc :inc)  (bo.cachea-i-preinc :inc)
  (bo.cachea-w-shortoff :none)  (bo.cachea-w-postinc :inc)  (bo.cachea-w-preinc :inc)
  (bo.cachea-wi-shortoff :none) (bo.cachea-wi-postinc :inc) (bo.cachea-wi-preinc :inc)
  (bo.cachei-w-shortoff :none)  (bo.cachei-w-postinc :inc)  (bo.cachei-w-preinc :inc)
  (bo.cachei-wi-shortoff :none) (bo.cachei-wi-postinc :inc) (bo.cachei-wi-preinc :inc))
