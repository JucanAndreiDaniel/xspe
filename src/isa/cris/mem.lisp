;;;; mem.lisp - Axis CRIS v10 / v32 moves, movem, test, v10 prefixes, lapc and cache ops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Semantics follow [CRISV32PRM] and GNU binutils' cpu/cris.cpu [BINUTILS].

(in-package :isa.cris)

;;; ---- register / memory / quick moves --------------------------------------

(defcris move-r (:asm "move-r" m r1 r2) (:doc "Move register to register (byte/word/dword); alias test")
  (if (= m 3) (raise :illegal)
      (let ((v (cris-gpr-read cpu r1)))
        (cris-gpr-write-sized cpu r2 m v)
        (cris-set-move-flags cpu m v))))

(defcris move-m (:asm "move-m" m i r1 r2) (:doc "Move memory/immediate to register; alias pop")
  (if (= m 3) (raise :illegal)
      (let ((v (cris-read-src-op cpu r1 i (cris-size-bytes m))))
        (when (= (cris-exc cpu) 0)
          (cris-gpr-write-sized cpu r2 m v)
          (cris-set-move-flags cpu m v)))))

(defcris move-rm (:asm "move-rm" m i r2 r1) (:doc "Store register to memory; alias push")
  (if (= m 3) (raise :illegal)
      (progn
        (cris-write-dst-op cpu r1 i (cris-size-bytes m) (cris-gpr-read cpu r2))
        (when (= (cris-exc cpu) 0)
          (cris-reset-xp cpu)))))

(defcris moveq (:asm "moveq" (simm6 imm6) r2) (:doc "Move 6-bit sign-extended quick immediate")
  (let ((v (wrap 32 (sext 6 imm6))))
    (cris-gpr-write cpu r2 v)
    (feature-case
      (:crisv32 (cris-reset-xp cpu))
      (t (cris-set-move-flags cpu 2 v)))))

(defcris movs-r (:asm "movs-r" z r1 r2) (:doc "Move sign-extended byte/word register to dword register")
  (let ((v (cris-ext-z z (cris-gpr-read cpu r1) t)))
    (cris-gpr-write cpu r2 v)
    (cris-set-move-flags cpu 2 v)))

(defcris movs-m (:asm "movs-m" z i r1 r2) (:doc "Move sign-extended byte/word memory/immediate to dword register")
  (let ((v (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) t)))
    (when (= (cris-exc cpu) 0)
      (cris-gpr-write cpu r2 v)
      (cris-set-move-flags cpu 2 v))))

(defcris movu-r (:asm "movu-r" z r1 r2) (:doc "Move zero-extended byte/word register to dword register")
  (let ((v (cris-ext-z z (cris-gpr-read cpu r1) nil)))
    (cris-gpr-write cpu r2 v)
    (cris-set-move-flags cpu 2 v)))

(defcris movu-m (:asm "movu-m" z i r1 r2) (:doc "Move zero-extended byte/word memory/immediate to dword register")
  (let ((v (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) nil)))
    (when (= (cris-exc cpu) 0)
      (cris-gpr-write cpu r2 v)
      (cris-set-move-flags cpu 2 v))))

;;; ---- special register and support register moves --------------------------

(defcris move-rp (:asm "move-rp" r1 p) (:doc "Move general register to special register")
  (if (and (/= (cris-flag cpu 6) 0) (/= (cris-preg-privileged-p p) 0))
      (raise :privileged)
      (progn
        (cris-preg-write cpu p (cris-gpr-read cpu r1))
        (cris-reset-xp cpu))))

(defcris move-pr (:asm "move-pr" p r1) (:doc "Move special register to general register; aliases clear, v10 ret/reti/retb")
  (let ((v (cris-preg-read cpu p))
        (nb (cris-preg-bytes p)))
    (feature-case
      (:crisv10
       (if (= r1 15)
           ;; v10 ret/reti/retb: delayed branch to special register (SRP/IRP/BRP)
           (progn
             (when (or (= p +p-irp+) (= p +p-brp+))
               (cris-set-flag cpu 5 1)) ; re-enable I on reti/retb
             (cris-delay-branch cpu v))
           (cris-gpr-write-sized cpu r1 (case nb (1 0) (2 1) (t 2)) v)))
      (t
       (cris-gpr-write-sized cpu r1 (case nb (1 0) (2 1) (t 2)) v)))
    (cris-reset-xp cpu)))

(defcris move-mp (:asm "move-mp" i r1 p) (:doc "Move memory/immediate to special register; alias pop P")
  (if (and (/= (cris-flag cpu 6) 0) (/= (cris-preg-privileged-p p) 0))
      (raise :privileged)
      (let* ((nb (cris-preg-bytes p))
             (v (cris-read-src-op cpu r1 i nb)))
        (when (= (cris-exc cpu) 0)
          (cris-preg-write cpu p v)
          (cris-reset-xp cpu)))))

(defcris move-pm (:asm "move-pm" p i r1) (:doc "Store special register to memory; aliases clear, push P")
  (let ((nb (cris-preg-bytes p))
        (v (cris-preg-read cpu p)))
    (cris-write-dst-op cpu r1 i nb v)
    (when (= (cris-exc cpu) 0)
      (cris-reset-xp cpu))))

(defcris move-rt (:asm "move-rt" r1 sreg) (:doc "Move general register to support register S0..S15 (v32, privileged)")
  (cris-priv-check
    (cris-supr-write cpu sreg (cris-gpr-read cpu r1))
    (cris-reset-xp cpu)))

(defcris move-tr (:asm "move-tr" sreg r1) (:doc "Move support register S0..S15 to general register (v32, privileged)")
  (cris-priv-check
    (cris-gpr-write cpu r1 (cris-supr-read cpu sreg))
    (cris-reset-xp cpu)))

;;; ---- multiple-register load/store (MOVEM) ---------------------------------

(defcris movem-rm (:asm "movem-rm" i r2 r1) (:doc "Store multiple registers r0..r[r2] (v32 asc / v10 desc)")
  (let* ((was-pfx (cris-prefix-active cpu))
         (addr (if (/= was-pfx 0) (cris-prefix-ea cpu) (cris-gpr-read cpu r1))))
    (feature-case
      (:crisv32
       (loop for k from 0 to r2
             do (when (= (cris-exc cpu) 0)
                  (cris-vwrite cpu 4 addr (cris-gpr-read cpu k))
                  (setq addr (wrap 32 (+ addr 4))))))
      (t
       (loop for k from r2 downto 0
             do (when (= (cris-exc cpu) 0)
                  (cris-vwrite cpu 4 addr (cris-gpr-read cpu k))
                  (setq addr (wrap 32 (+ addr 4)))))))
    (when (= (cris-exc cpu) 0)
      (when (/= i 0)
        (cris-gpr-write cpu r1 (if (/= was-pfx 0) (cris-prefix-ea cpu) addr)))
      (cris-reset-xp cpu))))

(defcris movem-mr (:asm "movem-mr" i r1 r2) (:doc "Load multiple registers r0..r[r2] (v32 asc / v10 desc)")
  (let* ((was-pfx (cris-prefix-active cpu))
         (addr (if (/= was-pfx 0) (cris-prefix-ea cpu) (cris-gpr-read cpu r1))))
    (feature-case
      (:crisv32
       (loop for k from 0 to r2
             do (when (= (cris-exc cpu) 0)
                  (let ((v (cris-vread cpu 4 addr)))
                    (when (= (cris-exc cpu) 0)
                      (cris-gpr-write cpu k v)
                      (setq addr (wrap 32 (+ addr 4))))))))
      (t
       (loop for k from r2 downto 0
             do (when (= (cris-exc cpu) 0)
                  (let ((v (cris-vread cpu 4 addr)))
                    (when (= (cris-exc cpu) 0)
                      (cris-gpr-write cpu k v)
                      (setq addr (wrap 32 (+ addr 4)))))))))
    (when (= (cris-exc cpu) 0)
      (when (/= i 0)
        (cris-gpr-write cpu r1 (if (/= was-pfx 0) (cris-prefix-ea cpu) addr)))
      (cris-reset-xp cpu))))

;;; ---- memory test ----------------------------------------------------------

(defcris test-m (:asm "test-m" m i r1) (:doc "Test memory operand against zero (sets N, Z, clears V, C)")
  (if (= m 3) (raise :illegal)
      (let ((v (cris-read-src-op cpu r1 i (cris-size-bytes m))))
        (cris-do-sub cpu m v 0))))

;;; ---- PC-relative address loading (v32) ------------------------------------

(defcris lapcq (:asm "lapcq" u4 r2) (:doc "Load PC-relative address pc + 2*u4 (v32)")
  (cris-gpr-write cpu r2 (wrap 32 (+ (cris-pc cpu) (ash u4 1))))
  (cris-reset-xp cpu))

(defcris lapc-d (:asm "lapc-d" r2) (:doc "Load PC-relative 32-bit address pc + disp32 (v32)")
  (let ((disp (cris-next32 cpu)))
    (cris-gpr-write cpu r2 (wrap 32 (+ (cris-pc cpu) disp)))
    (cris-reset-xp cpu)))

;;; ---- v10 addressing prefixes (BDAP, BIAP, DIP) ----------------------------

(defcris bdap-q (:asm "bdap-q" (simm8 imm8) r2) (:doc "Base + signed 8-bit displacement addressing prefix (v10)")
  (setf (cris-prefix-ea cpu) (wrap 32 (+ (cris-gpr-read cpu r2) (sext 8 imm8)))
        (cris-prefix-active cpu) 1))

(defcris bdap-m (:asm "bdap-m" m i r1 r2) (:doc "Base + memory/immediate signed displacement prefix (v10)")
  (if (= m 3) (raise :illegal)
      (let* ((raw (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (off (case m (0 (sext 8 raw)) (1 (sext 16 raw)) (t (sext 32 raw)))))
        (setf (cris-prefix-ea cpu) (wrap 32 (+ (cris-gpr-read cpu r2) off))
              (cris-prefix-active cpu) 1))))

(defcris biap (:asm "biap" m r2 r1) (:doc "Base + scaled index prefix: EA = r1 + (r2 << m) (v10)")
  (if (= m 3) (raise :illegal)
      (setf (cris-prefix-ea cpu) (wrap 32 (+ (cris-gpr-read cpu r1) (ash (cris-gpr-read cpu r2) m)))
            (cris-prefix-active cpu) 1)))

(defcris dip (:asm "dip" i r1) (:doc "Double-indirect addressing prefix: EA = mem32([r1(+)]) (v10)")
  (let ((ea (cris-read-src-op cpu r1 i 4)))
    (setf (cris-prefix-ea cpu) ea
          (cris-prefix-active cpu) 1)))

;;; ---- cache flush / prefetch instructions ----------------------------------

(defcris fidxd (:asm "fidxd" r1) (:doc "Flush data cache line by index (v32, privileged)")
  (declare (ignore r1))
  (cris-priv-check
    (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
    (cris-reset-xp cpu)))

(defcris fidxi (:asm "fidxi" r1) (:doc "Flush instruction cache line by index (v32, privileged)")
  (declare (ignore r1))
  (cris-priv-check
    (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
    (cris-reset-xp cpu)))

(defcris ftagd (:asm "ftagd" r1) (:doc "Flush data cache line by tag (v32, privileged)")
  (declare (ignore r1))
  (cris-priv-check
    (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
    (cris-reset-xp cpu)))

(defcris ftagi (:asm "ftagi" r1) (:doc "Flush instruction cache line by tag (v32, privileged)")
  (declare (ignore r1))
  (cris-priv-check
    (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
    (cris-reset-xp cpu)))

(defcris rbf (:asm "rbf" i r1) (:doc "Read block prefetch (v10)")
  (when (/= (cris-prefix-active cpu) 0)
    (when (/= i 0) (cris-gpr-write cpu r1 (cris-prefix-ea cpu))))
  (when (and (= (cris-prefix-active cpu) 0) (/= i 0))
    (cris-gpr-write cpu r1 (wrap 32 (+ (cris-gpr-read cpu r1) 32))))
  (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
  (cris-reset-xp cpu))

(defcris sbfs (:asm "sbfs" i r1) (:doc "Store buffer flush (v10)")
  (when (/= (cris-prefix-active cpu) 0)
    (when (/= i 0) (cris-gpr-write cpu r1 (cris-prefix-ea cpu))))
  (when (and (= (cris-prefix-active cpu) 0) (/= i 0))
    (cris-gpr-write cpu r1 (wrap 32 (+ (cris-gpr-read cpu r1) 32))))
  (setf (cris-flush-count cpu) (wrap 32 (+ (cris-flush-count cpu) 1)))
  (cris-reset-xp cpu))
