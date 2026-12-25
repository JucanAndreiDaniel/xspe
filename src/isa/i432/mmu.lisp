;;;; mmu.lisp - Intel iAPX 432 capability addressing: Access Descriptors, OTD/OT, Descriptors and Rights.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [I432-GDP] chapters 4, 5, 9 (Object Addressing, Access Descriptors, Object Table Directory,
;;;; Object Tables, Storage & Refinement Descriptors, System Object Types, Rights Checking):
;;;;
;;;;   Access Descriptor (AD, 32 bits; exact bit positions from OCR scan *(unverified)*):
;;;;     bit  0     : Valid (1 = valid capability, 0 = invalid/null AD)
;;;;     bit  1     : Delete rights
;;;;     bit  2     : Unchecked Copy / Heap rights
;;;;     bit  3     : Read rights
;;;;     bit  4     : Write rights
;;;;     bits 7:5   : Type Rights (3 bits: e.g. Send=bit0, Receive=bit1, Enter=bit2)
;;;;     bits 19:8  : Directory Index (12 bits, 0..4095 -> selects Object Table in OTD)
;;;;     bits 31:20 : Segment Index (12 bits, 0..4095 -> selects Object Descriptor in OT)
;;;;
;;;;   Object Descriptor (16 bytes = 4 x 32-bit little-endian words in OTD or OT):
;;;;     Word 0:
;;;;       bit  0     : Valid (1 = descriptor valid)
;;;;       bits 3:1   : Descriptor Type (0=free, 1=storage, 2=refinement, 3=storage-claim, 4=interconnect)
;;;;       bits 7:4   : Base Type / System Object Type (0=generic, 1=OT, 2=domain, 3=instruction,
;;;;                    4=context, 5=process, 6=processor, 7=port, 8=carrier, 9=storage-res, 10=TDO)
;;;;       bit  8     : Accessed (R)
;;;;       bit  9     : Altered (D)
;;;;       bits 15:10 : Level / Reclamation / Flags
;;;;       bits 31:16 : Data-part length in bytes (0..65535; for refinement: sub-data length)
;;;;     Word 1:
;;;;       Storage:    bits 23:0 = 24-bit physical base address of data part (access part follows or at Word 2)
;;;;                   bits 31:24 = flags
;;;;       Refinement: Parent Object AD (32 bits)
;;;;     Word 2:
;;;;       Storage:    bits 23:0 = 24-bit physical base address of access part (0 -> immediately after data part)
;;;;                   bits 31:24 = reserved
;;;;       Refinement: bits 15:0 = data displacement in parent, bits 31:16 = access displacement (in AD slots)
;;;;     Word 3:
;;;;       Storage:    bits 15:0 = access-part length in bytes (multiple of 4), bits 31:16 = Type Definition AD idx
;;;;       Refinement: bits 15:0 = sub-access length in bytes (multiple of 4), bits 31:16 = flags

(in-package :isa.i432)

;;; ---- Access Descriptor (AD) bitfields --------------------------------------

(defconstant +ad-valid+       #x00000001)
(defconstant +ad-delete+      #x00000002)
(defconstant +ad-copy+        #x00000004)
(defconstant +ad-read+        #x00000008)
(defconstant +ad-write+       #x00000010)
(defconstant +ad-tr-send+     #x00000020) ; Type right 0: Port Send
(defconstant +ad-tr-recv+     #x00000040) ; Type right 1: Port Receive
(defconstant +ad-tr-enter+    #x00000080) ; Type right 2: Domain/Context Enter

;;; ---- Object Descriptor types (Word 0 bits 3:1) -----------------------------

(defconstant +od-free+         0)
(defconstant +od-storage+      1)
(defconstant +od-refinement+   2)
(defconstant +od-claim+        3)
(defconstant +od-interconnect+ 4)

;;; ---- System Object Types (Word 0 bits 7:4, [I432-GDP] ch. 5 & 9) -----------

(defconstant +stype-generic+     0)
(defconstant +stype-ot+          1) ; Object Table
(defconstant +stype-domain+      2) ; Domain Object
(defconstant +stype-instruction+ 3) ; Instruction Object
(defconstant +stype-context+     4) ; Context Object
(defconstant +stype-process+     5) ; Process Object
(defconstant +stype-processor+   6) ; Processor Object
(defconstant +stype-port+        7) ; Port Object
(defconstant +stype-carrier+     8) ; Carrier Object
(defconstant +stype-storage-res+ 9) ; Storage Resource Object
(defconstant +stype-tdo+        10) ; Type Definition Object

;;; ---- Constructors / Accessors for ADs and Object Descriptors ---------------

(defun i432-make-ad (dir-idx seg-idx rights)
  "Construct a 32-bit iAPX 432 Access Descriptor."
  (declare (type (unsigned-byte 16) dir-idx seg-idx) (type (unsigned-byte 8) rights))
  (logior (ash (logand seg-idx #xFFF) 20)
          (ash (logand dir-idx #xFFF) 8)
          rights))

(defun i432-ad-dir (ad)
  "Extract 12-bit Directory Index from AD."
  (declare (type (unsigned-byte 32) ad))
  (bit-field ad 8 12))

(defun i432-ad-seg (ad)
  "Extract 12-bit Segment Index from AD."
  (declare (type (unsigned-byte 32) ad))
  (bit-field ad 20 12))

(defun i432-ad-check-rights (cpu ad req-rights)
  "Verify AD is valid and grants all bits in REQ-RIGHTS; raises :ad-invalid or :rights -> 1 if ok, 0 on fault."
  (declare (type gdp cpu) (type (unsigned-byte 32) ad) (type (unsigned-byte 8) req-rights))
  (when (= (logand ad +ad-valid+) 0)
    (setf (gdp-exc cpu) +exc-ad-invalid+ (gdp-fault cpu) ad)
    (return-from i432-ad-check-rights 0))
  (when (/= (logand ad req-rights) req-rights)
    (setf (gdp-exc cpu) +exc-rights+ (gdp-fault cpu) ad)
    (return-from i432-ad-check-rights 0))
  1)

(defun i432-write-storage-desc (addr stype dbase dlen abase alen)
  "Write a 16-byte valid Storage Object Descriptor at physical ADDR."
  (declare (type (unsigned-byte 32) addr dbase dlen abase alen) (type (unsigned-byte 8) stype))
  (with-isa (i432)
    (let ((w0 (logior (ash (logand dlen #xFFFF) 16)
                      (ash (logand stype #x0F) 4)
                      (ash +od-storage+ 1)
                      1))
          (w1 (logand dbase #x00FFFFFF))
          (w2 (logand abase #x00FFFFFF))
          (w3 (logand alen #xFFFF)))
      (set-mem 32 addr w0)
      (set-mem 32 (wrap 32 (+ addr 4)) w1)
      (set-mem 32 (wrap 32 (+ addr 8)) w2)
      (set-mem 32 (wrap 32 (+ addr 12)) w3)))
  nil)

(defun i432-write-refinement-desc (addr stype parent-ad ddisp dlen adisp alen)
  "Write a 16-byte valid Refinement Object Descriptor at physical ADDR."
  (declare (type (unsigned-byte 32) addr parent-ad ddisp dlen adisp alen)
           (type (unsigned-byte 8) stype))
  (with-isa (i432)
    (let ((w0 (logior (ash (logand dlen #xFFFF) 16)
                      (ash (logand stype #x0F) 4)
                      (ash +od-refinement+ 1)
                      1))
          (w2 (logior (ash (logand adisp #xFFFF) 16) (logand ddisp #xFFFF)))
          (w3 (logand alen #xFFFF)))
      (set-mem 32 addr w0)
      (set-mem 32 (wrap 32 (+ addr 4)) parent-ad)
      (set-mem 32 (wrap 32 (+ addr 8)) w2)
      (set-mem 32 (wrap 32 (+ addr 12)) w3)))
  nil)

;;; ---- 2-Level OTD -> OT Capability Resolution (with Refinement chaining) ----

(defun i432-resolve-ad (cpu ad req-rights req-stype)
  "Resolve 32-bit AD through OTD -> OT (and any Refinement descriptors up to depth 8).
REQ-STYPE = #xFF matches any system object type. Populates GDP-RES-* slots -> 1 on success, 0 on fault."
  (declare (type gdp cpu) (type (unsigned-byte 32) ad) (type (unsigned-byte 8) req-rights req-stype))
  (setf (gdp-res-valid cpu) 0)
  (when (= (i432-ad-check-rights cpu ad req-rights) 0)
    (return-from i432-resolve-ad 0))
  (with-isa (i432)
    (let ((cur-ad ad)
          (acc-ddisp 0)
          (acc-dlen #xFFFFFFFF)
          (acc-adisp 0)
          (acc-alen #xFFFFFFFF)
          (top-stype #xFF)
          (depth 0))
      (declare (type (unsigned-byte 32) cur-ad acc-ddisp acc-dlen acc-adisp acc-alen)
               (type (unsigned-byte 8) top-stype depth))
      (loop
        (when (>= depth 8)
          (setf (gdp-exc cpu) +exc-refinement+ (gdp-fault cpu) ad)
          (return-from i432-resolve-ad 0))
        (let ((dir-idx (i432-ad-dir cur-ad))
              (seg-idx (i432-ad-seg cur-ad)))
          (declare (type (unsigned-byte 16) dir-idx seg-idx))
          ;; Level 1: Object Table Directory lookup
          (when (>= dir-idx (gdp-otd-len cpu))
            (setf (gdp-exc cpu) +exc-ot-fault+ (gdp-fault cpu) cur-ad)
            (return-from i432-resolve-ad 0))
          (let* ((otd-ea (wrap 32 (+ (gdp-otd-base cpu) (ash dir-idx 4))))
                 (ot-w0 (mem 32 otd-ea))
                 (ot-w1 (mem 32 (wrap 32 (+ otd-ea 4)))))
            (declare (type (unsigned-byte 32) otd-ea ot-w0 ot-w1))
            (when (or (= (logand ot-w0 1) 0)
                      (/= (bit-field ot-w0 1 3) +od-storage+))
              (setf (gdp-exc cpu) +exc-ot-fault+ (gdp-fault cpu) cur-ad)
              (return-from i432-resolve-ad 0))
            (let ((ot-base (logand ot-w1 #x00FFFFFF))
                  (ot-bytes (bit-field ot-w0 16 16)))
              (declare (type (unsigned-byte 32) ot-base ot-bytes))
              ;; Level 2: Object Table lookup (16 bytes per Object Descriptor)
              (when (>= (ash seg-idx 4) ot-bytes)
                (setf (gdp-exc cpu) +exc-ot-fault+ (gdp-fault cpu) cur-ad)
                (return-from i432-resolve-ad 0))
              (let* ((od-ea (wrap 32 (+ ot-base (ash seg-idx 4))))
                     (w0 (mem 32 od-ea))
                     (w1 (mem 32 (wrap 32 (+ od-ea 4))))
                     (w2 (mem 32 (wrap 32 (+ od-ea 8))))
                     (w3 (mem 32 (wrap 32 (+ od-ea 12))))
                     (dtype (bit-field w0 1 3))
                     (stype (bit-field w0 4 4)))
                (declare (type (unsigned-byte 32) od-ea w0 w1 w2 w3)
                         (type (unsigned-byte 8) dtype stype))
                (when (= (logand w0 1) 0)
                  (setf (gdp-exc cpu) +exc-ot-fault+ (gdp-fault cpu) cur-ad)
                  (return-from i432-resolve-ad 0))
                (when (= depth 0)
                  (setq top-stype stype)
                  (when (and (/= req-stype #xFF) (/= stype req-stype))
                    (setf (gdp-exc cpu) +exc-type+ (gdp-fault cpu) cur-ad)
                    (return-from i432-resolve-ad 0)))
                ;; Mark Accessed (bit 8) and Altered (bit 9 if write requested) in descriptor
                (let ((nw0 (logior w0 #x100 (if (/= (logand req-rights +ad-write+) 0) #x200 0))))
                  (when (/= nw0 w0)
                    (set-mem 32 od-ea nw0)))
                (cond
                  ((or (= dtype +od-storage+) (= dtype +od-interconnect+))
                   (let* ((raw-dbase (logand w1 #x00FFFFFF))
                          (raw-dlen (bit-field w0 16 16))
                          (raw-abase (let ((ab (logand w2 #x00FFFFFF)))
                                       (if (= ab 0) (wrap 32 (+ raw-dbase raw-dlen)) ab)))
                          (raw-alen (bit-field w3 0 16))
                          (fin-dlen (if (= acc-dlen #xFFFFFFFF) raw-dlen acc-dlen))
                          (fin-alen (if (= acc-alen #xFFFFFFFF) raw-alen acc-alen)))
                     (declare (type (unsigned-byte 32) raw-dbase raw-dlen raw-abase raw-alen fin-dlen fin-alen))
                     (when (or (> (+ acc-ddisp fin-dlen) raw-dlen)
                               (> (+ (ash acc-adisp 2) fin-alen) raw-alen))
                       (setf (gdp-exc cpu) +exc-refinement+ (gdp-fault cpu) ad)
                       (return-from i432-resolve-ad 0))
                     (setf (gdp-res-valid cpu) 1
                           (gdp-res-dtype cpu) dtype
                           (gdp-res-stype cpu) top-stype
                           (gdp-res-dbase cpu) (wrap 32 (+ raw-dbase acc-ddisp))
                           (gdp-res-dlen cpu) fin-dlen
                           (gdp-res-abase cpu) (wrap 32 (+ raw-abase (ash acc-adisp 2)))
                           (gdp-res-alen cpu) fin-alen)
                     (return-from i432-resolve-ad 1)))
                  ((= dtype +od-refinement+)
                   ;; Refine sub-object window into parent AD (word 1)
                   (let ((r-dlen (bit-field w0 16 16))
                         (r-ddisp (bit-field w2 0 16))
                         (r-adisp (bit-field w2 16 16))
                         (r-alen (bit-field w3 0 16)))
                     (declare (type (unsigned-byte 32) r-dlen r-ddisp r-adisp r-alen))
                     (when (= (logand w1 +ad-valid+) 0)
                       (setf (gdp-exc cpu) +exc-refinement+ (gdp-fault cpu) cur-ad)
                       (return-from i432-resolve-ad 0))
                     (when (= acc-dlen #xFFFFFFFF) (setq acc-dlen r-dlen))
                     (when (= acc-alen #xFFFFFFFF) (setq acc-alen r-alen))
                     (when (or (> (+ acc-ddisp acc-dlen) r-dlen)
                               (> (+ (ash acc-adisp 2) acc-alen) r-alen))
                       (setf (gdp-exc cpu) +exc-refinement+ (gdp-fault cpu) cur-ad)
                       (return-from i432-resolve-ad 0))
                     (setq acc-ddisp (+ acc-ddisp r-ddisp)
                           acc-adisp (+ acc-adisp r-adisp)
                           cur-ad w1
                           depth (+ depth 1))))
                  (t
                   (setf (gdp-exc cpu) +exc-ot-fault+ (gdp-fault cpu) cur-ad)
                   (return-from i432-resolve-ad 0)))))))))))

;;; ---- Access Environment Loading (ENV 0..3 -> 256-slot AD cache) ------------

(defun i432-enter-env (cpu env-num seg-ad)
  "Enter Access Segment SEG-AD into environment ENV-NUM (0..3), populating the 64-entry AD cache."
  (declare (type gdp cpu) (type (unsigned-byte 8) env-num) (type (unsigned-byte 32) seg-ad))
  (let ((env (logand env-num 3)))
    (declare (type (unsigned-byte 8) env))
    (setf (aref (gdp-env-ad cpu) env) seg-ad)
    ;; Clear previous 64 slots of this environment
    (let ((base-slot (ash env 6)))
      (declare (type (unsigned-byte 16) base-slot))
      (dotimes (i 64)
        (let ((s (+ base-slot i)))
          (setf (aref (gdp-ad-raw cpu) s) 0
                (aref (gdp-ad-base cpu) s) 0
                (aref (gdp-ad-len cpu) s) 0
                (aref (gdp-ad-abase cpu) s) 0
                (aref (gdp-ad-alen cpu) s) 0
                (aref (gdp-ad-stype cpu) s) 0)))
      (when (= (logand seg-ad +ad-valid+) 0)
        (return-from i432-enter-env 0))
      (when (= (i432-resolve-ad cpu seg-ad +ad-read+ #xFF) 0)
        (return-from i432-enter-env 0))
      (let* ((abase (gdp-res-abase cpu))
             (count (min 64 (ash (gdp-res-alen cpu) -2))))
        (declare (type (unsigned-byte 32) abase count))
        (with-isa (i432)
          (dotimes (i count)
            (let ((slot (+ base-slot i))
                  (entry-ad (mem 32 (wrap 32 (+ abase (ash i 2))))))
              (declare (type (unsigned-byte 16) slot) (type (unsigned-byte 32) entry-ad))
              (setf (aref (gdp-ad-raw cpu) slot) entry-ad)
              (when (/= (logand entry-ad +ad-valid+) 0)
                (let ((saved-exc (gdp-exc cpu)))
                  (when (/= (i432-resolve-ad cpu entry-ad 0 #xFF) 0)
                    (setf (aref (gdp-ad-base cpu) slot) (gdp-res-dbase cpu)
                          (aref (gdp-ad-len cpu) slot) (gdp-res-dlen cpu)
                          (aref (gdp-ad-abase cpu) slot) (gdp-res-abase cpu)
                          (aref (gdp-ad-alen cpu) slot) (gdp-res-alen cpu)
                          (aref (gdp-ad-stype cpu) slot) (gdp-res-stype cpu)))
                  (setf (gdp-exc cpu) saved-exc)))))))))
  1)

(defun i432-read-obj-ad (cpu obj-ad access-idx)
  "Read Access Descriptor at slot ACCESS-IDX from the access part of OBJ-AD -> 32-bit AD (or 0 on fault)."
  (declare (type gdp cpu) (type (unsigned-byte 32) obj-ad) (type (unsigned-byte 16) access-idx))
  (when (= (i432-resolve-ad cpu obj-ad +ad-read+ #xFF) 0)
    (return-from i432-read-obj-ad 0))
  (let ((off (ash access-idx 2)))
    (when (> (+ off 4) (gdp-res-alen cpu))
      (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) off)
      (return-from i432-read-obj-ad 0))
    (with-isa (i432)
      (mem 32 (wrap 32 (+ (gdp-res-abase cpu) off))))))

(defun i432-write-obj-ad (cpu obj-ad access-idx val-ad)
  "Write Access Descriptor VAL-AD to slot ACCESS-IDX in the access part of OBJ-AD -> 1 on ok, 0 on fault."
  (declare (type gdp cpu) (type (unsigned-byte 32) obj-ad val-ad) (type (unsigned-byte 16) access-idx))
  (when (= (i432-resolve-ad cpu obj-ad +ad-write+ #xFF) 0)
    (return-from i432-write-obj-ad 0))
  (let ((off (ash access-idx 2)))
    (when (> (+ off 4) (gdp-res-alen cpu))
      (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) off)
      (return-from i432-write-obj-ad 0))
    (with-isa (i432)
      (set-mem 32 (wrap 32 (+ (gdp-res-abase cpu) off)) val-ad)))
  1)
