;;;; flow.lisp - NS32000 branches, calls, loops, processor/MMU registers, cache and traps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ns32k)

;;; ---- Conditional and unconditional branches (all 16) ----

(defmacro def-ns32k-branches ()
  `(progn
     ,@(loop for (nm cc) in
             '((beq 0) (bne 1) (bcs 2) (bcc 3) (bhi 4) (bls 5) (bgt 6) (ble 7)
               (bfs 8) (bfc 9) (blo 10) (bhs 11) (blt 12) (bge 13) (br 14) (buf 15))
             collect `(defns32k ,nm ()
                        (let ((disp (ns32k-stream-disp cpu)))
                          (when (ns32k-cond-p cpu ,cc)
                            (setf (ns32k-npc cpu) (n32 (+ (ns32k-pc cpu) disp)))))))))
(def-ns32k-branches)

;;; ---- Subroutine calls, jumps, loops, case ----

(defns32k bsr ()
  (let ((disp (ns32k-stream-disp cpu)))
    (ns32k-push32 cpu (ns32k-npc cpu))
    (setf (ns32k-npc cpu) (n32 (+ (ns32k-pc cpu) disp)))))

(defns32k ret ()
  (let* ((disp (ns32k-stream-disp cpu))
         (retpc (ns32k-pop32 cpu)))
    (ns32k-set-sp cpu (n32 (+ (ns32k-sp cpu) disp)))
    (setf (ns32k-npc cpu) retpc)))

(defns32k jsr ()
  (ns32k-prep1 cpu g1 4 0)
  (let ((target (ns32k-op-ea cpu 0)))
    (ns32k-push32 cpu (ns32k-npc cpu))
    (setf (ns32k-npc cpu) target)))

(defns32k jump ()
  (ns32k-prep1 cpu g1 4 0)
  (setf (ns32k-npc cpu) (ns32k-op-ea cpu 0)))

(def-ns32k-bwd acb (sz)
  (ns32k-prep1 cpu g1 sz 0)
  (let* ((disp (ns32k-stream-disp cpu))
         (inc (ns32k-sext32 q 4))
         (cur (ns32k-op-read32 cpu 0 sz 1))
         (next (logand (n32 (+ cur inc)) (ns32k-size-mask sz))))
    (ns32k-op-write32 cpu 0 sz next 1)
    (when (/= next 0)
      (setf (ns32k-npc cpu) (n32 (+ (ns32k-pc cpu) disp))))))

(def-ns32k-bwd case (sz)
  (ns32k-prep1 cpu g1 sz 0)
  (let* ((v (ns32k-op-read32 cpu 0 sz 0))
         (sv (ns32k-sext32 v (ns32k-size-bits sz))))
    (setf (ns32k-npc cpu) (n32 (+ (ns32k-pc cpu) sv)))))

;;; ---- External procedure calls via MOD table (cxp, cxpd, rxp) ----

(defmacro define-ns32k-cxp-model (m)
  (let ((do-cxp (ns32k-sym m 'do-cxp-desc)))
    `(with-ns32k-model-mem ,m
       (defun ,do-cxp (cpu desc)
         (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) desc))
         (let* ((new-mod (logand desc #xFFFF))
                (off (logand (ash desc -16) #xFFFF))
                (new-sb (ns32k-r32 cpu (the (unsigned-byte 32) new-mod)))
                (pb (ns32k-r32 cpu (n32 (+ new-mod 8)))))
           (when (= (ns32k-exc cpu) 0)
             (ns32k-push32 cpu (ns32k-npc cpu))
             (ns32k-push16 cpu 0)
             (ns32k-push16 cpu (ns32k-mod cpu))
             (when (= (ns32k-exc cpu) 0)
               (setf (ns32k-mod cpu) new-mod
                     (ns32k-sb cpu) new-sb
                     (ns32k-npc cpu) (n32 (+ pb off))))))
         0))))

(defmacro define-ns32k-cxps ()
  `(progn ,@(mapcar (lambda (m) `(define-ns32k-cxp-model ,m)) (ns32k-models))))
(define-ns32k-cxps)

(defns32k cxp ()
  (let* ((idx (ns32k-stream-disp cpu))
         (lb (ns32k-r32 cpu (n32 (+ (ns32k-mod cpu) 4))))
         (desc (ns32k-r32 cpu (n32 (+ lb (n32 (* idx 4)))))))
    (when (= (ns32k-exc cpu) 0)
      (ns32k-do-cxp-desc cpu desc))))

(defns32k cxpd ()
  (ns32k-prep1 cpu g1 4 0)
  (let ((desc (ns32k-r32 cpu (ns32k-op-ea cpu 0))))
    (when (= (ns32k-exc cpu) 0)
      (ns32k-do-cxp-desc cpu desc))))

(defns32k rxp ()
  (let* ((disp (ns32k-stream-disp cpu))
         (old-mod (ns32k-pop16 cpu))
         (_pad (ns32k-pop16 cpu))
         (retpc (ns32k-pop32 cpu)))
    (declare (ignore _pad))
    (when (= (ns32k-exc cpu) 0)
      (let ((new-sb (ns32k-r32 cpu (the (unsigned-byte 32) old-mod))))
        (when (= (ns32k-exc cpu) 0)
          (ns32k-set-sp cpu (n32 (+ (ns32k-sp cpu) disp)))
          (setf (ns32k-mod cpu) old-mod
                (ns32k-sb cpu) new-sb
                (ns32k-npc cpu) retpc))))))

;;; ---- Processor & PSR control (model-aware NS32032 vs NS32532 LPR/SPR map) ----

(defun ns32k-read-preg (cpu preg is-532)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) preg is-532))
  (let ((priv-reg (not (or (= preg #x0) (= preg #x8) (= preg #x9) (= preg #xA) (= preg #xF)))))
    (if (and priv-reg (ns32k-flag-p cpu +psr-u+))
        (progn (ns32k-raise cpu +exc-priv+) 0)
        (cond ((= preg #x0) (the (unsigned-byte 32) (logand (ns32k-psr cpu) #xFF))) ; UPSR / US
              ((and (= is-532 1) (>= preg #x1) (<= preg #x4))
               (aref (ns32k-dbg cpu) preg))
              ((= preg #x8) (ns32k-fp cpu))
              ((= preg #x9) (ns32k-sp cpu))
              ((= preg #xA) (ns32k-sb cpu))
              ((and (= is-532 0) (= preg #xB)) (the (unsigned-byte 32) (ns32k-psr cpu)))
              ((and (= is-532 1) (= preg #xB)) (ns32k-sp1 cpu))                      ; USP
              ((and (= is-532 1) (= preg #xC)) (ns32k-cfg cpu))                      ; CFG
              ((and (= is-532 1) (= preg #xD)) (the (unsigned-byte 32) (ns32k-psr cpu)))
              ((= preg #xE) (ns32k-intbase cpu))
              ((= preg #xF) (the (unsigned-byte 32) (ns32k-mod cpu)))
              (t (ns32k-raise cpu +exc-illegal+) 0)))))

(defun ns32k-write-preg (cpu preg v bytes is-532)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) preg bytes is-532)
           (type (unsigned-byte 32) v))
  (let* ((mask (ns32k-size-mask bytes))
         (val (logand v mask))
         (priv-reg (not (or (= preg #x0) (= preg #x8) (= preg #x9) (= preg #xA) (= preg #xF)))))
    (if (and priv-reg (ns32k-flag-p cpu +psr-u+))
        (ns32k-raise cpu +exc-priv+)
        (cond ((= preg #x0)
               (setf (ns32k-psr cpu) (logior (logand (ns32k-psr cpu) #xFF00) (logand val #xFF))))
              ((and (= is-532 1) (>= preg #x1) (<= preg #x4))
               (setf (aref (ns32k-dbg cpu) preg) val))
              ((= preg #x8) (setf (ns32k-fp cpu) val))
              ((= preg #x9) (ns32k-set-sp cpu val))
              ((= preg #xA) (setf (ns32k-sb cpu) val))
              ((and (= is-532 0) (= preg #xB))
               (setf (ns32k-psr cpu) (logand val #xFFFF)))
              ((and (= is-532 1) (= preg #xB))
               (setf (ns32k-sp1 cpu) val))
              ((and (= is-532 1) (= preg #xC))
               (setf (ns32k-cfg cpu) val))
              ((and (= is-532 1) (= preg #xD))
               (setf (ns32k-psr cpu) (logand val #xFFFF)))
              ((= preg #xE) (setf (ns32k-intbase cpu) val))
              ((= preg #xF) (setf (ns32k-mod cpu) (logand val #xFFFF)))
              (t (ns32k-raise cpu +exc-illegal+)))))
  0)

(def-ns32k-bwd lpr (sz)
  (ns32k-prep1 cpu g1 sz 0)
  (let ((v (ns32k-op-read32 cpu 0 sz 0))
        (is532 (if (eq (prop-val :proc-regs) :ns32532) 1 0)))
    (when (= (ns32k-exc cpu) 0)
      (ns32k-write-preg cpu preg v sz is532))))

(def-ns32k-bwd spr (sz)
  (ns32k-prep1 cpu g1 sz 0)
  (let* ((is532 (if (eq (prop-val :proc-regs) :ns32532) 1 0))
         (v (ns32k-read-preg cpu preg is532)))
    (when (= (ns32k-exc cpu) 0)
      (ns32k-op-write32 cpu 0 sz (logand v (ns32k-size-mask sz)) 0))))

(defns32k bicpsrb ()
  (ns32k-prep1 cpu g1 1 0)
  (let ((m (logand (ns32k-op-read32 cpu 0 1 0) #xFF)))
    (when (= (ns32k-exc cpu) 0)
      (setf (ns32k-psr cpu) (logand (ns32k-psr cpu) (logand #xFFFF (lognot m)))))))

(defns32k bicpsrw ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 2 0)
        (let ((m (logand (ns32k-op-read32 cpu 0 2 0) #xFFFF)))
          (when (= (ns32k-exc cpu) 0)
            (setf (ns32k-psr cpu) (logand (ns32k-psr cpu) (logand #xFFFF (lognot m)))))))))

(defns32k bispsrb ()
  (ns32k-prep1 cpu g1 1 0)
  (let ((m (logand (ns32k-op-read32 cpu 0 1 0) #xFF)))
    (when (= (ns32k-exc cpu) 0)
      (setf (ns32k-psr cpu) (logior (ns32k-psr cpu) m)))))

(defns32k bispsrw ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 2 0)
        (let ((m (logand (ns32k-op-read32 cpu 0 2 0) #xFFFF)))
          (when (= (ns32k-exc cpu) 0)
            (setf (ns32k-psr cpu) (logior (ns32k-psr cpu) m)))))))

(defns32k setcfg ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (setf (ns32k-cfg cpu) (logior (logand (ns32k-cfg cpu) #xFFFFFFF0) (logand cfg #xF)))))

;;; ---- MMU & NS32532 cache instructions ----

(defns32k lmr ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 4 0)
        (let ((v (ns32k-op-read32 cpu 0 4 0)))
          (when (= (ns32k-exc cpu) 0)
            (ns32k-lmr cpu mreg v))))))

(defns32k smr ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 4 0)
        (ns32k-op-write32 cpu 0 4 (ns32k-smr cpu mreg) 0))))

(defns32k rdval ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 4 0)
        (let ((ea (ns32k-op-ea cpu 0)))
          (ns32k-set-flag cpu +psr-f+ (ns32k-mmu-validate cpu ea 0))))))

(defns32k wrval ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 4 0)
        (let ((ea (ns32k-op-ea cpu 0)))
          (ns32k-set-flag cpu +psr-f+ (ns32k-mmu-validate cpu ea 1))))))

(defns32k cinv (:models (:ns32532))
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (progn
        (ns32k-prep1 cpu g1 4 0)
        (ns32k-op-read32 cpu 0 4 0)
        (setf (ns32k-cinv-cnt cpu) (n32 (+ (ns32k-cinv-cnt cpu) 1)))
        (when (/= (ns32k-sys-mode cpu) 0)
          (ns32k-tlb-flush-all cpu)))))

;;; ---- Miscellaneous, traps and returns from trap/interrupt ----

(defns32k nop  () 0)
(defns32k wait () (setf (ns32k-stop cpu) 1))
(defns32k dia  () (setf (ns32k-stop cpu) 1 (ns32k-npc cpu) (ns32k-pc cpu)))
(defns32k bpt  () (ns32k-raise cpu +exc-bpt+))
(defns32k svc  () (ns32k-raise cpu +exc-svc+))
(defns32k flag () (when (ns32k-flag-p cpu +psr-f+) (ns32k-raise cpu +exc-flg+)))

(defns32k rett ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (let* ((disp (ns32k-stream-disp cpu))
             (retpc (ns32k-pop32 cpu))
             (old-mod (ns32k-pop16 cpu))
             (old-psr (ns32k-pop16 cpu)))
        (when (= (ns32k-exc cpu) 0)
          ;; Read old-mod's SB in the restored address space (User if old-psr.U=1 in Dual Space)
          (let* ((target-u (if (/= (logand old-psr +psr-u+) 0) 1 0))
                 (new-sb (the (unsigned-byte 32) (logand (ns32k-rmem-space cpu (the (unsigned-byte 32) old-mod) 4 target-u) #xFFFFFFFF))))
            (when (= (ns32k-exc cpu) 0)
              (ns32k-set-sp cpu (n32 (+ (ns32k-sp cpu) disp)))
              (setf (ns32k-mod cpu) old-mod
                    (ns32k-sb cpu) new-sb
                    (ns32k-psr cpu) old-psr
                    (ns32k-npc cpu) retpc)))))))

(defns32k reti ()
  (if (ns32k-flag-p cpu +psr-u+)
      (ns32k-raise cpu +exc-priv+)
      (let* ((retpc (ns32k-pop32 cpu))
             (old-mod (ns32k-pop16 cpu))
             (old-psr (ns32k-pop16 cpu)))
        (when (= (ns32k-exc cpu) 0)
          ;; Read old-mod's SB in the restored address space (User if old-psr.U=1 in Dual Space)
          (let* ((target-u (if (/= (logand old-psr +psr-u+) 0) 1 0))
                 (new-sb (the (unsigned-byte 32) (logand (ns32k-rmem-space cpu (the (unsigned-byte 32) old-mod) 4 target-u) #xFFFFFFFF))))
            (when (= (ns32k-exc cpu) 0)
              (setf (ns32k-eoi-count cpu) (n32 (+ (ns32k-eoi-count cpu) 1))
                    (ns32k-mod cpu) old-mod
                    (ns32k-sb cpu) new-sb
                    (ns32k-psr cpu) old-psr
                    (ns32k-npc cpu) retpc)))))))
