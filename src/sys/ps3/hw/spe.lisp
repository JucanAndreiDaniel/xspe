;;;; spe.lisp - the Cell's SPEs as the PPU sees them: local storage, problem state, privilege areas 1 and 2.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each SPE n has four MMIO areas from BE_MMIO_Base ([CBEREG] Table 1-3,
;;;; be.lisp): its local storage (LS) at x'80000' * n, 256 KiB; its problem
;;;; state at x'40000' above that; its privilege-2 area at x'60000' above
;;;; that; and its privilege-1 area at x'400000' + x'2000' * n.
;;;;
;;;; The problem state ([CBEREG] 3.4, [CBEARCH] Appendix A):
;;;;   x'3004' .. x'3014'  the MFC proxy command: MFC_LSA, MFC_EAH and
;;;;     MFC_EAL, MFC_Size and MFC_Tag, then MFC_ClassID_CMD, whose write
;;;;     enqueues the command. A read there is MFC_CMDStatus.
;;;;   x'3104'  MFC_QStatus. x'3204', x'321C', x'322C'  the proxy tag-group
;;;;     query type, mask and status.
;;;;   x'4004' SPU_Out_Mbox, x'400C' SPU_In_Mbox, x'4014' SPU_Mbox_Stat,
;;;;     x'401C' SPU_RunCntl, x'4024' SPU_Status, x'4034' SPU_NPC.
;;;;   x'1400C', x'1C00C'  SPU signal notification 1 and 2.
;;;; The privilege-2 area's x'4000' is SPU_Out_Intr_Mbox, and its x'3000'
;;;; is MFC_CNTL ([CBEARCH] 15.10). No command is ever outstanding here, so
;;;; each request of MFC_CNTL is done at once: Sc (unless Sm) gives the
;;;; suspended status Ss 11, and Sc 0 gives 00; Pc gives the purge status
;;;; Ps 11, and a write without Pc gives 00 *(our reading: [CBEARCH] gives
;;;; no event that resets Ps)*; R needs no reissue; Q reads 1; Ds reads 0;
;;;; Dh keeps what is written. Its other
;;;; registers, and those of the privilege-1 area, keep what is written and
;;;; read it back, except the interrupt status registers (privilege 1
;;;; x'140', x'148', x'150'), where a 1 written resets the bit ([CBEARCH]).
;;;; Their effects (MFC_SR1's translation, the interrupt routes) are not
;;;; described yet: the first write of each register is named.
;;;;
;;;; A proxy command (put and get, with or without a fence or barrier) is
;;;; done at once, between the LS and the effective addresses through the
;;;; MFC's translation: the queue is always empty, and each tag group is
;;;; complete.
;;;;
;;;; The MFC's translation ([CBEARCH] 15.1, 14.2; [CBEREG] 3.2.6, 3.3.1):
;;;; MFC_SR1 (privilege 1 x'0000') bit 59 R (LSB-0 x'10') turns it on, and
;;;; bit 60 PR (x'08') gives the MFC problem-state keys. With R 0 an
;;;; effective address is real (the real-mode offset control is not
;;;; described). With R 1 the MFC's SLB, eight entries, maps the segment:
;;;; privilege 2 x'1108' SLB_Index (bits 61:63) selects the entry, x'1118'
;;;; SLB_VSID writes its VSID word (VSID 15:51, Ks Kp N L C 52:56, LP 59,
;;;; the PPU's layout), x'1110' SLB_ESID its ESID word (ESID 0:35, V 36),
;;;; x'1120' SLB_Invalidate_Entry clears the valid entry of an ESID and
;;;; x'1128' SLB_Invalidate_All clears all. The page table is the one
;;;; MFC_SDR (privilege 1 x'0400', SDR1's format) names, searched as the
;;;; PPU searches it (src/isa/ppc/slb.lisp), with the PTE's R and C set
;;;; and its PP checked under the key. Small pages only: a large page
;;;; needs SMM_HID's page size decode (privilege 1 x'0580'), which is not
;;;; described, and a large page is named and refused.
;;;;
;;;; A fault ([CBEARCH] 15.4, 15.5, 21.5.2): every page of an access is
;;;; translated before any byte moves. A segment with no valid SLB entry
;;;; sets INT_Stat_class1 SF (LSB-0 bit 0); a missing PTE sets MFC_DSISR M
;;;; (MSB-0 bit 33), a page whose protection refuses the access sets P (36),
;;;; with S (38) for a put, and INT_Stat_class1 MF (LSB-0 bit 1). MFC_DAR
;;;; (privilege 1 x'0620') holds the effective address. The access waits:
;;;; MFC_CNTL R (MSB-0 bit 31) written with 1 does it again ([CBEARCH] 15.10),
;;;; a proxy command, or the work of an isolated module (appldr.lisp).
;;;;
;;;; No SPU runs here. A run request (SPU_RunCntl 01) is refused and named.
;;;; An isolation load request (11, [CBEARCH] 11: the image's address in
;;;; the two signal notification registers) is the isolation boundary: the
;;;; image's own work is not run (isolate.lisp).

(in-package :sys.ps3.hw)

(defconstant +spe-n+ 8)
(defconstant +ls-size+ #x40000)
(defconstant +p1-base+ #x20000400000)      ; BE_MMIO_Base + x'400000'
(defconstant +p1-words+ 1024)              ; x'2000' bytes
(defconstant +p2-words+ 2568)              ; x'0000' .. x'503F' of the privilege-2 area

;; SPU_Status's bits ([CBEARCH] Appendix A, [CBEREG] 3.4.3.4): LSB-0
(defconstant +st-r+ #x1)                   ; running
(defconstant +st-p+ #x2)                   ; stopped by a stop-and-signal
(defconstant +st-is+ #x80)                 ; isolated
(defconstant +st-l+ #x200)                 ; an isolation load in progress
(defconstant +st-e+ #x400)                 ; an isolation exit in progress

(declaim (type (simple-array u64 (8)) *ls*)
         (type (simple-array u32 (8)) *lsa* *eah* *eal* *size-tag* *class-cmd* *cmd-status* *qtype* *qmask*
               *in-n* *out-mbox* *out-full* *oi-mbox* *oi-full* *runcntl* *status* *npc* *sig1* *sig2*)
         (type (simple-array u32 (32)) *in-mbox*)
         (type (simple-array u64 (8192)) *p1*)
         (type (simple-array u64 (20544)) *p2*)
         (type (simple-array u8 (8192)) *p1-named*)
         (type (simple-array u8 (20544)) *p2-named*))
(defparameter *ls* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *lsa* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *eah* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *eal* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *size-tag* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *class-cmd* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *cmd-status* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *qtype* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *qmask* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *in-mbox* (make-array 32 :element-type 'u32 :initial-element 0))   ; 4 entries a SPE
(defparameter *in-n* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *out-mbox* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *out-full* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *oi-mbox* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *oi-full* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *runcntl* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *status* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *npc* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *sig1* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *sig2* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *p1* (make-array 8192 :element-type 'u64 :initial-element 0))
(defparameter *p2* (make-array 20544 :element-type 'u64 :initial-element 0))
(defparameter *p1-named* (make-array 8192 :element-type 'u8 :initial-element 0))
(defparameter *p2-named* (make-array 20544 :element-type 'u8 :initial-element 0))

(declaim (type (simple-array u64 (64)) *mslb-e* *mslb-v*) (type (simple-array u32 (8)) *mslb-i*))
(defparameter *mslb-e* (make-array 64 :element-type 'u64 :initial-element 0))   ; each MFC's 8 ESID words
(defparameter *mslb-v* (make-array 64 :element-type 'u64 :initial-element 0))   ; and VSID words
(defparameter *mslb-i* (make-array 8 :element-type 'u32 :initial-element 0))    ; SLB_Index

(declaim (type (simple-array u64 (8)) *mfc-cntl*))
(defparameter *mfc-cntl* (make-array 8 :element-type 'u64 :initial-element 0))   ; Ss, Ps and Dh as read

;;; The registers. The problem states and the privilege 2 areas are one device, SPE I's 0x80000 I on; a register answers
;;; the size it has (4 bytes, or 8), and any other access of it is unassigned.
(defdevice spe :size #x400000 :width 64 :ports t :rest (spe-rest-read off size) :rest-write ((spe-rest-write off size v)))
(defmacro def-spe (name at &rest words)
  "register NAME at offset AT of each SPE's 0x80000"
  `(defdevreg spe ,name (,at :count 8 :stride #x80000) ,@words))
(defmacro def-spe-ro (name at size &rest words)
  "one that only reads: a write is unassigned"
  `(def-spe ,name ,at :sizes (,size) :access :ro ,@words :write ((unassigned (+ +be-base+ off) size 1 v))))
;; the problem state
(def-spe lsa            #x43004 :sizes (4) :access :wo :place (aref *lsa* i))
(def-spe ea             #x43008 :sizes (8) :access :wo :keep 0
  :write ((setf (aref *eah* i) (ldb (byte 32 32) v) (aref *eal* i) (ldb (byte 32 0) v))))
(def-spe eah            #x43008 :sizes (4) :access :wo :place (aref *eah* i))
(def-spe eal            #x4300C :sizes (4) :access :wo :place (aref *eal* i))
(def-spe size-tag       #x43010 :sizes (4) :access :wo :place (aref *size-tag* i))
(def-spe class-cmd      #x43014 :sizes (4) :access :wo :place (aref *class-cmd* i) :write ((spe-dma i)))
(def-spe cmd-status     #x43014 :sizes (4) :access :ro :place (aref *cmd-status* i))
(def-spe-ro qstatus     #x43104 4 :read #x80000008)                  ; empty, eight free entries
(def-spe query-type     #x43204 :sizes (4) :place (aref *qtype* i))
(def-spe query-mask     #x4321C :sizes (4) :place (aref *qmask* i))
(def-spe-ro tag-status  #x4322C 4 :read (aref *qmask* i))            ; each group of the mask complete
(def-spe-ro out-mbox    #x44004 4 :read (progn (setf (aref *out-full* i) 0) (aref *out-mbox* i)) :read-acts t)
(def-spe in-mbox        #x4400C :sizes (4) :keep 0 :write ((in-mbox-put i (ldb (byte 32 0) v)) (sciso-mbox i)))
(def-spe-ro mbox-stat   #x44014 4 :read (mbox-stat i))
(def-spe runcntl        #x4401C :sizes (4) :place (aref *runcntl* i) :keep 3 :write ((spe-run i (ldb (byte 2 0) v))))
(def-spe-ro status      #x44024 4 :place (aref *status* i))
(def-spe npc            #x44034 :sizes (4) :place (aref *npc* i))
(def-spe sig1           #x5400C :sizes (4) :place (aref *sig1* i))
(def-spe sig2           #x5C00C :sizes (4) :place (aref *sig2* i))
;; privilege 2. The MFC SLB's: [CBEARCH] 14.2, [CBEREG] 3.3.1
(def-spe slb-index      #x61108 :sizes (8) :place (aref *mslb-i* i) :keep 7)
(def-spe slb-esid       #x61110 :sizes (8) :place (aref *mslb-e* (+ (* i 8) (aref *mslb-i* i))) :keep #xFFFFFFFFF8000000)
(def-spe slb-vsid       #x61118 :sizes (8) :place (aref *mslb-v* (+ (* i 8) (aref *mslb-i* i))) :keep #x0001FFFFFFFFFF90)
(def-spe slb-invalidate #x61120 :sizes (8) :access :wo :keep 0
  :write ((dotimes (k 8)
            (when (= (ash (aref *mslb-e* (+ (* i 8) k)) -28) (ash v -28)) (setf (aref *mslb-e* (+ (* i 8) k)) 0)))))
(def-spe slb-invalidate-all #x61128 :sizes (8) :access :wo :keep 0
  :write ((dotimes (k 8) (setf (aref *mslb-e* (+ (* i 8) k)) 0))))
(def-spe mfc-cntl       #x63000 :sizes (8) :keep 0 :read (logior (aref *mfc-cntl* i) +cntl-q+) :write ((mfc-cntl-write i v)))
(def-spe-ro out-intr-mbox   #x64000 8 :read (out-intr-take i) :read-acts t)
(def-spe-ro out-intr-mbox-4 #x64004 4 :read (out-intr-take i) :read-acts t)
(def-spe privcntl       #x64040 :sizes (8) :place (aref *p2* (+ (* i +p2-words+) #x808)) :fields ((below 0 2) (le 2 1) (above 3 61))
  :write ((p2-named i #x4040 v)))

;;; Privilege 1, SPE I's 0x2000 I on.
(defdevice spe-p1 :size #x10000 :width 64 :ports t :rest (p1-rest-read off size) :rest-write ((p1-rest-write off size v)))
(defmacro def-spe-p1 (name at)
  "register NAME at offset AT of each SPE's 0x2000: it keeps what is written"
  `(defdevreg spe-p1 ,name (,at :count 8 :stride #x2000) :sizes (8) :place (aref *p1* (+ (* i +p1-words+) ,(ash at -3)))
     :write ((p1-named i ,at v))))
(def-spe-p1 mfc-sr1   #x000)
(defdevreg spe-p1 int-mask (#x100 :count (3 8) :stride (8 #x2000)) :sizes (8)
  :place (aref *p1* (+ (* i1 +p1-words+) #x20 i0)) :write ((p1-named i1 (+ #x100 (* 8 i0)) v)))
(defdevreg spe-p1 int-stat (#x140 :count (3 8) :stride (8 #x2000)) :sizes (8)
  :place (aref *p1* (+ (* i1 +p1-words+) #x28 i0)) :fields ((conditions 0 64 :w1c)))
(def-spe-p1 int-route #x180)
(def-spe-p1 mfc-sdr   #x400)
(def-spe-p1 mfc-dsisr #x610)
(def-spe-p1 mfc-dar   #x620)

(defun spe-reset ()
  (dotimes (n +spe-n+)
    (when (= (aref *ls* n) 0) (setf (aref *ls* n) (stage-alloc +ls-size+)))
    (dotimes (i +ls-size+) (mem-write 8 (+ (aref *ls* n) i) 0))
    (setf (aref *lsa* n) 0 (aref *eah* n) 0 (aref *eal* n) 0 (aref *size-tag* n) 0 (aref *class-cmd* n) 0
          (aref *cmd-status* n) 0 (aref *qtype* n) 0 (aref *qmask* n) 0 (aref *in-n* n) 0
          (aref *out-mbox* n) 0 (aref *out-full* n) 0 (aref *oi-mbox* n) 0 (aref *oi-full* n) 0
          (aref *runcntl* n) 0 (aref *status* n) 0 (aref *npc* n) 0 (aref *sig1* n) 0 (aref *sig2* n) 0
          (aref *mfc-cntl* n) 0 (aref *mslb-i* n) 0 (aref *mfc-pend* n) 0))
  (dotimes (i 64) (setf (aref *mslb-e* i) 0 (aref *mslb-v* i) 0))
  (dotimes (i 8192) (setf (aref *p1* i) 0 (aref *p1-named* i) 0))
  (dotimes (i 20544) (setf (aref *p2* i) 0 (aref *p2-named* i) 0))
  nil)

(defun spe-p (pa)
  "1 when real address PA is in an SPE's LS, problem state or privilege-2 area, 2 in a privilege-1 area"
  (declare (type u64 pa))
  (cond ((and (>= pa +be-base+) (< pa (+ +be-base+ (* +spe-n+ #x80000)))) 1)
        ((and (>= pa +p1-base+) (< pa (+ +p1-base+ (* +spe-n+ #x2000)))) 2)
        (t 0)))

;;; the local storage, big-endian

(defun ls-read (n a size)
  (declare (type u32 n a size))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (i size) (setq v (logior (ash v 8) (mem-read 8 (+ (aref *ls* n) (logand (+ a i) (- +ls-size+ 1)))))))
    v))

(defun ls-write (n a size v)
  (declare (type u32 n a size) (type u64 v))
  (dotimes (i size)
    (mem-write 8 (+ (aref *ls* n) (logand (+ a i) (- +ls-size+ 1)))
               (ldb (byte 8 (* 8 (- size 1 i))) v)))
  nil)

;;; the MFC's translation

(defconstant +sr1-r+ #x10)                 ; MFC_SR1, LSB-0
(defconstant +sr1-pr+ #x08)
(defconstant +int1-sf+ #x1)                ; INT_Stat_class1, LSB-0: a segment fault
(defconstant +int1-mf+ #x2)                ; a mapping fault (MFC_DSISR)
(defconstant +dsisr-m+ #x40000000)         ; MFC_DSISR, LSB-0: no PTE
(defconstant +dsisr-p+ #x08000000)         ; the protection refuses the access
(defconstant +dsisr-s+ #x02000000)         ; the access was a put
(defconstant +cntl-r+ #x100000000)         ; MFC_CNTL, LSB-0: restart

;; why the last translation failed: 1 no SLB entry, 2 no PTE, 3 the protection, 4 a large page
(declaim (type u32 *mfc-why*) (type (simple-array u32 (8)) *mfc-pend*))
(defparameter *mfc-why* 0)
(defparameter *mfc-pend* (make-array 8 :element-type 'u32 :initial-element 0))  ; 1: a proxy command, 2: a module's work

(defun mfc-translate (n ea store)
  "the real address of EA for SPE N's MFC (a store when STORE is 1), or +PPC64-FAULT+, named"
  (declare (type u32 n store) (type u64 ea))
  (let ((sr1 (devreg spe-p1 mfc-sr1 n)))
    (declare (type u64 sr1))
    (if (= (logand sr1 +sr1-r+) 0)
        ea
        (let ((slot 8))
          (declare (type u32 slot))
          (dotimes (i 8)
            (let ((e (aref *mslb-e* (+ (* n 8) i))))
              (when (and (= slot 8) (logbitp 27 e) (= (ash e -28) (ash ea -28))) (setq slot i))))
          (if (= slot 8)
              (progn (setq *mfc-why* 1) +ppc64-fault+)
              (let ((slbw (aref *mslb-v* (+ (* n 8) slot))))
                (declare (type u64 slbw))
                (if (logbitp 8 slbw)
                    (progn (setq *mfc-why* 4) +ppc64-fault+)
                    (let ((pte (ppc64-pte-search (devreg spe-p1 mfc-sdr n) slbw ea 12)))
                      (declare (type u64 pte))
                      (if (= pte +ppc64-fault+)
                          (progn (setq *mfc-why* 2) +ppc64-fault+)
                          (let* ((dw1 (phys-read (+ pte 8) 8))
                                 (key (if (= (logand sr1 +sr1-pr+) 0) (ldb (byte 1 11) slbw) (ldb (byte 1 10) slbw)))
                                 (pp (ldb (byte 2 0) dw1)))
                            (declare (type u64 dw1) (type u32 key pp))
                            (if (if (= store 1) (not (ppc64-pp-write-p key pp)) (not (ppc64-pp-read-p key pp)))
                                (progn (setq *mfc-why* 3) +ppc64-fault+)
                                (let ((dw1b (logior dw1 (ash 1 8) (if (= store 1) (ash 1 7) 0))))
                                  (declare (type u64 dw1b))
                                  (when (/= dw1b dw1) (phys-write (+ pte 8) 8 dw1b))
                                  (logior (logand dw1 #x3FFFFFFFFFFFF000) (logand ea #xFFF))))))))))))))

(defun mfc-reach (n ea size store pend)
  "1 when every page of SIZE bytes at EA translates for SPE N's MFC (a put when STORE is 1); else 0, with
   the fault raised and the access PEND (1 a proxy command, 2 a module's work) waiting for MFC_CNTL R"
  (declare (type u32 n size store pend) (type u64 ea))
  (let ((a (logandc2 ea #xFFF)) (ok 1))
    (declare (type u64 a) (type u32 ok))
    (loop
      (when (or (= ok 0) (>= a (+ ea (max size 1)))) (return))
      (let ((at (max a ea)))
        (declare (type u64 at))
        (when (= (mfc-translate n at store) +ppc64-fault+)
          (setq ok 0)
          (if (= *mfc-why* 4)
              (say 1 "ps3: spe " (udec n) ": the MFC's large page at " (hex at 16)
                   " is not described (SMM_HID's page size decode): the access is not done")
              (progn
                (setf (devreg spe-p1 mfc-dar n) at (aref *mfc-pend* n) pend)
                (if (= *mfc-why* 1)
                    (mfc-int-raise n 1 +int1-sf+)
                    (progn
                      (setf (devreg spe-p1 mfc-dsisr n)
                            (logior (devreg spe-p1 mfc-dsisr n)
                                    (if (= *mfc-why* 2) +dsisr-m+ +dsisr-p+) (if (= store 1) +dsisr-s+ 0)))
                      (mfc-int-raise n 1 +int1-mf+)))))))
      (setq a (+ a #x1000)))
    ok))

(defun mfc-restart (n)
  "MFC_CNTL R written on SPE N: the access that faulted is done again"
  (declare (type u32 n))
  (let ((pend (aref *mfc-pend* n)))
    (declare (type u32 pend))
    (setf (aref *mfc-pend* n) 0)
    (cond ((= pend 1) (spe-dma n))
          ((= pend 2) (sciso-resume n))))
  nil)

(defun mfc-copy (n lsa ea size get)
  "SIZE bytes between SPE N's LS at LSA and EA through the MFC's translation, a page at a time: into
   the LS when GET is 1 -> 1 when done, 0 when an address faulted (the bytes before it are moved)"
  (declare (type u32 n lsa size get) (type u64 ea))
  (let ((i 0) (ok 1))
    (declare (type u32 i ok))
    (loop
      (when (or (>= i size) (= ok 0)) (return ok))
      (let* ((a (+ ea i))
             (k (min (- size i) (- #x1000 (logand a #xFFF))))
             (ra (mfc-translate n a (- 1 get))))
        (declare (type u64 a ra) (type u32 k))
        (if (= ra +ppc64-fault+)
            (setq ok 0)
            (progn
              (dotimes (j k)
                (let ((l (logand (+ lsa i j) (- +ls-size+ 1))))
                  (if (= get 1)
                      (ls-write n l 1 (phys-read (+ ra j) 1))
                      (phys-write (+ ra j) 1 (ls-read n l 1)))))
              (setq i (+ i k))))))))

(defun mfc-read (n ea size)
  "SIZE bytes (1 to 8) at EA through SPE N's translation, big-endian, as the MFC reads them; 0 when faulted"
  (declare (type u32 n size) (type u64 ea))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (i size)
      (let ((ra (mfc-translate n (+ ea i) 0)))
        (declare (type u64 ra))
        (setq v (logior (ash v 8) (if (= ra +ppc64-fault+) 0 (phys-read ra 1))))))
    v))

(defun mfc-write (n ea size v)
  "SIZE bytes (1 to 8) of V to EA through SPE N's translation, big-endian, as the MFC writes them"
  (declare (type u32 n size) (type u64 ea v))
  (dotimes (i size)
    (let ((ra (mfc-translate n (+ ea i) 1)))
      (declare (type u64 ra))
      (unless (= ra +ppc64-fault+) (phys-write ra 1 (ldb (byte 8 (* 8 (- size 1 i))) v)))))
  nil)

;;; the MFC proxy command

(defun spe-dma (n)
  "the proxy command just written to SPE N: done at once, and its return code set"
  (declare (type u32 n))
  (let* ((cmd (ldb (byte 8 0) (aref *class-cmd* n)))
         (size (ldb (byte 16 16) (aref *size-tag* n)))
         (lsa (logand (aref *lsa* n) (- +ls-size+ 1)))
         (ea (logior (ash (aref *eah* n) 32) (aref *eal* n)))
         (get (if (or (= cmd #x40) (= cmd #x41) (= cmd #x42)) 1 0))
         (put (if (or (= cmd #x20) (= cmd #x21) (= cmd #x22)) 1 0)))
    (declare (type u32 cmd size lsa get put) (type u64 ea))
    (setf (aref *cmd-status* n) (logand (aref *class-cmd* n) #x03030000))
    (cond ((and (= get 0) (= put 0))
           (say 1 "ps3: spe " (udec n) ": the proxy command " (hex cmd 2) " is not described (pc " (hex *pc-now* 8) ")"))
          ((> size #x4000)
           (say 1 "ps3: spe " (udec n) ": a proxy command of " (hex size 4) " bytes, over 16 KiB, is refused"))
          ((= (mfc-reach n ea size (- 1 get) 1) 1) (mfc-copy n lsa ea size get))))
  nil)

;;; the mailboxes and the run state

(defun mbox-stat (n)
  "SPU_Mbox_Stat: I (bit 15), the inbound free count S (21:23) and P (bit 31), MSB-0"
  (declare (type u32 n))
  (logior (ash (aref *oi-full* n) 16) (ash (- 4 (aref *in-n* n)) 8) (aref *out-full* n)))

(defun in-mbox-put (n v)
  "V to SPE N's inbound mailbox; a write to a full mailbox overwrites its last entry ([CBEARCH])"
  (declare (type u32 n v))
  (if (< (aref *in-n* n) 4)
      (progn (setf (aref *in-mbox* (+ (* n 4) (aref *in-n* n))) v)
             (setf (aref *in-n* n) (+ (aref *in-n* n) 1)))
      (setf (aref *in-mbox* (+ (* n 4) 3)) v))
  nil)

(defun in-mbox-take (n)
  "the oldest entry of SPE N's inbound mailbox, taken (0 when empty)"
  (declare (type u32 n))
  (if (= (aref *in-n* n) 0)
      0
      (let ((v (aref *in-mbox* (* n 4))))
        (dotimes (i 3) (setf (aref *in-mbox* (+ (* n 4) i)) (aref *in-mbox* (+ (* n 4) i 1))))
        (setf (aref *in-n* n) (- (aref *in-n* n) 1))
        v)))

(defun spe-run (n rc)
  "SPU_RunCntl written with RC, its two bits"
  (declare (type u32 n rc))
  (cond ((= rc 0) (setf (aref *status* n) (logand (aref *status* n) (lognot +st-r+))))
        ;; [CBEARCH] Appendix A, 11.2: a load request is ignored unless the SPU is stopped and SPU_PrivCntl[Le]
        ;; (privilege 2 x'4040', bit 61) allows it; an exit request is ignored unless the SPU is stopped
        ((= rc 3) (when (and (= (logand (aref *status* n) +st-r+) 0)
                             (= (devfield spe privcntl le n) 1))
                    (isolate-load n)))
        ((= rc 2) (when (= (logand (aref *status* n) +st-r+) 0) (isolate-exit n)))
        ((and (/= (logand (aref *status* n) +st-is+) 0) (= (module-run n) 1)))   ; a loaded module runs (appldr.lisp)
        (t (say 1 "ps3: spe " (udec n) ": a run of the LS's code is not described (pc " (hex *pc-now* 8) ")")))
  nil)

(defun out-intr-take (n)
  "SPE N's outbound interrupt mailbox, read: it is empty then"
  (declare (type u32 n))
  (setf (aref *oi-full* n) 0)
  (aref *oi-mbox* n))

(defconstant +cntl-sc+ #x1)                ; MFC_CNTL, LSB-0
(defconstant +cntl-sm+ #x10)
(defconstant +cntl-ss+ #x300)
(defconstant +cntl-q+ #x4000)
(defconstant +cntl-pc+ #x8000)
(defconstant +cntl-ps+ #x3000000)
(defconstant +cntl-dh+ #x800000000)

(defun mfc-cntl-write (n v)
  (declare (type u32 n) (type u64 v))
  (let ((c (logand (aref *mfc-cntl* n) +cntl-ss+)))
    (declare (type u64 c))
    (when (= (logand v +cntl-sm+) 0)
      (setq c (if (= (logand v +cntl-sc+) 0) 0 +cntl-ss+)))
    (when (/= (logand v +cntl-pc+) 0) (setq c (logior c +cntl-ps+)))
    (setf (aref *mfc-cntl* n) (logior c (logand v +cntl-dh+))))
  (when (/= (logand v +cntl-r+) 0) (mfc-restart n))
  nil)

;;; what the devices have no name for: privilege 2 and 1 keep it, in 8 bytes, and name its first write

(defun p2-named (n o v)
  (declare (type u32 n o) (type u64 v))
  (let ((i (+ (* n +p2-words+) (ash o -3))))
    (declare (type u32 i))
    (when (= (aref *p2-named* i) 0)
      (setf (aref *p2-named* i) 1)
      (say 2 "ps3: spe " (udec n) ": privilege 2 " (hex o 4) " := " (hex v 16) ", kept (its effect is not described)")))
  nil)

(defun p1-named (n o v)
  (declare (type u32 n o) (type u64 v))
  (let ((i (+ (* n +p1-words+) (ash o -3))))
    (declare (type u32 i))
    (when (= (aref *p1-named* i) 0)
      (setf (aref *p1-named* i) 1)
      (say 2 "ps3: spe " (udec n) ": privilege 1 " (hex o 4) " := " (hex v 16) ", kept (its effect is not described)")))
  nil)

(defun p2-kept (off size)
  "1 when SIZE bytes at OFF of the SPEs' areas are 8 bytes of a privilege 2 area that keeps them"
  (declare (type u32 off size))
  (let ((o (ldb (byte 19 0) off)))
    (declare (type u32 o))
    (if (and (= size 8) (>= o #x60000) (< o (+ #x60000 (* 8 +p2-words+)))) 1 0)))

(defun spe-rest-read (off size)
  (declare (type u32 off size))
  (if (= (p2-kept off size) 1)
      (aref *p2* (+ (* (ash off -19) +p2-words+) (ash (ldb (byte 17 0) off) -3)))
      (progn (unassigned (+ +be-base+ off) size 0 0) 0)))

(defun spe-rest-write (off size v)
  (declare (type u32 off size) (type u64 v))
  (if (= (p2-kept off size) 1)
      (let ((n (ash off -19)) (o (ldb (byte 17 0) off)))
        (declare (type u32 n o))
        (p2-named n o v)
        (setf (aref *p2* (+ (* n +p2-words+) (ash o -3))) v))
      (unassigned (+ +be-base+ off) size 1 v))
  nil)

(defun p1-rest-read (off size)
  (declare (type u32 off size))
  (if (= size 8)
      (aref *p1* (ash off -3))
      (progn (unassigned (+ +p1-base+ off) size 0 0) 0)))

(defun p1-rest-write (off size v)
  (declare (type u32 off size) (type u64 v))
  (if (= size 8)
      (progn (p1-named (ash off -13) (ldb (byte 13 0) off) v)
             (setf (aref *p1* (ash off -3)) v))
      (unassigned (+ +p1-base+ off) size 1 v))
  nil)

;; An MFC's interrupts ([CBEHB] 9.8): a condition sets its bit in INT_Stat_classN (P1 x'140' + 8N) whether
;; or not INT_Mask_classN (x'100' + 8N) enables it. When it sets an enabled bit, the MFC sends an interrupt
;; packet to the destination of INT_Route (x'180'; [CBEREG] 3.2.2.5: class N's priority in MSB-0 bits 16N:16N+3,
;; its destination, node and unit, in 16N+8:16N+15), with the class and the SPE's ISRC ([CBEHB] Table 9-24).
;; A bit already set sends nothing more; a mask written over a bit already set sends nothing *(unverified:
;; [CBEHB] 9.8 does not say)*.
(defun spe-isrc (n)
  "the ISRC of SPE N: its BIF node and unit IDs, the same nibble ([CBEHB] Table 9-24)"
  (declare (type u32 n))
  (let ((id (case n (0 4) (1 7) (2 3) (3 8) (4 2) (5 9) (6 1) (t 10))))
    (declare (type u32 id))
    (logior (ash id 4) id)))

(defun mfc-int-raise (n class bits)
  "conditions BITS of class CLASS on SPE N: recorded, and the packet sent for a newly set enabled bit"
  (declare (type u32 n class) (type u64 bits))
  (let* ((k (+ (* 3 n) class))
         (new (logand bits (lognot (devreg spe-p1 int-stat k)) (devreg spe-p1 int-mask k)))
         (route (devreg spe-p1 int-route n))
         (sh (- 60 (* 16 class))))
    (declare (type u32 k sh) (type u64 new route))
    (setf (devreg spe-p1 int-stat k) (logior (devreg spe-p1 int-stat k) bits))
    (unless (= new 0)
      (iic-send (ldb (byte 8 (- sh 12)) route) (ldb (byte 4 sh) route) class (spe-isrc n))))
  nil)

(define-device-access spe :read spe-register :write spe-set-register)
(define-device-access spe-p1)

(defun spe-read (pa size)
  (declare (type u64 pa) (type u32 size))
  (if (= (spe-p pa) 2)
      (spe-p1-read (wrap 32 (- pa +p1-base+)) size)
      (let ((off (wrap 32 (- pa +be-base+))))
        (declare (type u32 off))
        (if (< (ldb (byte 19 0) off) +ls-size+)
            (ls-read (ash off -19) (ldb (byte 19 0) off) size)
            (spe-register off size)))))

(defun spe-write (pa size v)
  (declare (type u64 pa v) (type u32 size))
  (if (= (spe-p pa) 2)
      (spe-p1-write (wrap 32 (- pa +p1-base+)) size v)
      (let* ((off (wrap 32 (- pa +be-base+))) (n (ash off -19)) (o (ldb (byte 19 0) off)))
        (declare (type u32 off n o))
        (if (< o +ls-size+)
            (progn (ls-write n o size v)
                   (when (and (= o +go-lsa+) (/= (logand (aref *status* n) +st-is+) 0)) (isolate-go n)))
            (spe-set-register off size v))))
  nil)
