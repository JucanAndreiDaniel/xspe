;;;; mem.lisp - MicroBlaze IMM prefix, loads/stores, LL/SC, MSR/SPR, FSL and cache ops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MBREF] chapter 5 (Instruction Set): 38 instructions covering the 16-bit
;;;; IMM prefix latch, byte/halfword/word loads and stores (normal, reversed
;;;; endian, extended address, immediate offset, and lwx/swx atomic LL/SC),
;;;; MSR/SPR access, memory barrier, FSL stream channels, and cache ops.

(in-package :isa.microblaze)

;;; ---- IMM prefix (latches upper 16 bits for the next Type B instruction) ---

(defmb imm (:asm "imm" imm) (:doc "Latch Upper 16-Bit Immediate for Next Instruction")
  (setf (mb-imm-val cpu) (wrap 32 (ash imm 16))
        (mb-imm-valid cpu) 1
        (mb-imm-set cpu) 1))

;;; ---- Loads (normal, reversed endian, extended address, LL, immediate) -----

(defmacro mb-def-vload (name asm doc bits fn addr-form)
  `(defmb ,name ,asm ,doc
     (let ((v (,fn cpu ,bits ,addr-form)))
       (when (= (mb-exc cpu) 0)
         (set-reg gpr rd v)))))

(mb-def-vload lbu  (:asm "lbu" rd ra rb)          (:doc "Load Byte Unsigned")           8  mb-vload     (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lbur (:asm "lbur" rd ra rb)         (:doc "Load Byte Unsigned Reversed")  8  mb-vload-rev (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lbui (:asm "lbui" rd ra (imm16 imm)) (:doc "Load Byte Unsigned Immediate") 8  mb-vload     (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))
(mb-def-vload lhu  (:asm "lhu" rd ra rb)          (:doc "Load Halfword Unsigned")       16 mb-vload     (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lhur (:asm "lhur" rd ra rb)         (:doc "Load Halfword Unsigned Reversed") 16 mb-vload-rev (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lhui (:asm "lhui" rd ra (imm16 imm)) (:doc "Load Halfword Unsigned Immediate") 16 mb-vload (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))
(mb-def-vload lw   (:asm "lw" rd ra rb)           (:doc "Load Word")                    32 mb-vload     (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lwr  (:asm "lwr" rd ra rb)          (:doc "Load Word Reversed")           32 mb-vload-rev (wrap 32 (+ (reg gpr ra) (reg gpr rb))))
(mb-def-vload lwi  (:asm "lwi" rd ra (imm16 imm)) (:doc "Load Word Immediate")          32 mb-vload     (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))

(defmb lbuea (:asm "lbuea" rd ra rb) (:doc "Load Byte Unsigned Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (set-reg gpr rd (mb-load 8 (reg gpr rb)))))

(defmb lhuea (:asm "lhuea" rd ra rb) (:doc "Load Halfword Unsigned Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (set-reg gpr rd (mb-load 16 (reg gpr rb)))))

(defmb lwea (:asm "lwea" rd ra rb) (:doc "Load Word Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (set-reg gpr rd (mb-load 32 (reg gpr rb)))))

(defmb lwx (:asm "lwx" rd ra rb) (:doc "Load Word Exclusive (sets LL reservation, clears MSR.C)")
  (let* ((addr (logandc2 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) 3))
         (v (mb-vload cpu 32 addr)))
    (when (= (mb-exc cpu) 0)
      (set-reg gpr rd v)
      (setf (mb-lr-valid cpu) 1
            (mb-lr-addr cpu) addr)
      (mb-set-carry 0))))

;;; ---- Stores (normal, reversed endian, extended address, SC, immediate) ----

(defmb sb (:asm "sb" rd ra rb) (:doc "Store Byte")
  (mb-vstore cpu 8 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb sbr (:asm "sbr" rd ra rb) (:doc "Store Byte Reversed")
  (mb-vstore-rev cpu 8 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb sbea (:asm "sbea" rd ra rb) (:doc "Store Byte Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (mb-store 8 (reg gpr rb) (reg gpr rd))))

(defmb sbi (:asm "sbi" rd ra (imm16 imm)) (:doc "Store Byte Immediate")
  (mb-vstore cpu 8 (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))) (reg gpr rd)))

(defmb sh (:asm "sh" rd ra rb) (:doc "Store Halfword")
  (mb-vstore cpu 16 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb shr (:asm "shr" rd ra rb) (:doc "Store Halfword Reversed")
  (mb-vstore-rev cpu 16 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb shea (:asm "shea" rd ra rb) (:doc "Store Halfword Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (mb-store 16 (reg gpr rb) (reg gpr rd))))

(defmb shi (:asm "shi" rd ra (imm16 imm)) (:doc "Store Halfword Immediate")
  (mb-vstore cpu 16 (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))) (reg gpr rd)))

(defmb sw (:asm "sw" rd ra rb) (:doc "Store Word")
  (mb-vstore cpu 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb swr (:asm "swr" rd ra rb) (:doc "Store Word Reversed")
  (mb-vstore-rev cpu 32 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) (reg gpr rd)))

(defmb swea (:asm "swea" rd ra rb) (:doc "Store Word Extended Address (privileged, physical)")
  (declare (ignore ra))
  (mb-priv-check (mb-store 32 (reg gpr rb) (reg gpr rd))))

(defmb swx (:asm "swx" rd ra rb) (:doc "Store Word Exclusive (MSR.C = 0 on success, 1 on fail)")
  (let ((addr (logandc2 (wrap 32 (+ (reg gpr ra) (reg gpr rb))) 3)))
    (if (and (/= (mb-lr-valid cpu) 0) (= (mb-lr-addr cpu) addr))
        (progn
          (mb-vstore cpu 32 addr (reg gpr rd))
          (when (= (mb-exc cpu) 0)
            (mb-set-carry 0)))
        (mb-set-carry 1))
    (when (= (mb-exc cpu) 0)
      (setf (mb-lr-valid cpu) 0))))

(defmb swi (:asm "swi" rd ra (imm16 imm)) (:doc "Store Word Immediate")
  (mb-vstore cpu 32 (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))) (reg gpr rd)))

;;; ---- MSR, SPR, Memory Barrier, FSL Streams and Cache Ops ------------------

(defmb mfs (:asm "mfs" rd e rs) (:doc "Move From Special-Purpose Register (privileged)")
  (declare (ignore e))
  (mb-priv-check (set-reg gpr rd (mb-spr-read cpu rs))))

(defmb mts (:asm "mts" e ra rs) (:doc "Move To Special-Purpose Register (privileged)")
  (declare (ignore e))
  (mb-priv-check (mb-spr-write cpu rs (reg gpr ra))))

(defmb msrclr (:asm "msrclr" rd imm) (:doc "Read Old MSR to rD and Clear Bit Mask (privileged except C)")
  (if (and (/= (reg-field msr um) 0) (/= (logandc2 imm #x0004) 0))
      (raise :privileged)
      (let* ((old (reg msr))
             (next (logandc2 (logandc2 old imm) #x400)))
        (set-reg gpr rd old)
        (set-reg msr (dpb (bit-at next 2) (byte 1 31) next)))))

(defmb msrset (:asm "msrset" rd imm) (:doc "Read Old MSR to rD and Set Bit Mask (privileged except C)")
  (if (and (/= (reg-field msr um) 0) (/= (logandc2 imm #x0004) 0))
      (raise :privileged)
      (let* ((old (reg msr))
             (next (logandc2 (logior old imm) #x400)))
        (set-reg gpr rd old)
        (set-reg msr (dpb (bit-at next 2) (byte 1 31) next)))))

(defmb mbar (:asm "mbar" imm) (:doc "Memory Barrier")
  (declare (ignore imm))
  nil)

(defmb get (:asm "get" rd ctrl imm) (:doc "Read FSL Stream Channel")
  (declare (ignore ctrl))
  (set-reg gpr rd (aref (mb-fsl cpu) (logand imm 15)))
  (mb-set-carry 0))

(defmb getd (:asm "getd" rd rb ctrl) (:doc "Read Dynamic FSL Stream Channel")
  (declare (ignore ctrl))
  (set-reg gpr rd (aref (mb-fsl cpu) (logand (reg gpr rb) 15)))
  (mb-set-carry 0))

(defmb put (:asm "put" ra ctrl imm) (:doc "Write FSL Stream Channel")
  (declare (ignore ctrl))
  (setf (aref (mb-fsl cpu) (logand imm 15)) (reg gpr ra))
  (mb-set-carry 0))

(defmb putd (:asm "putd" ra rb ctrl) (:doc "Write Dynamic FSL Stream Channel")
  (declare (ignore ctrl))
  (setf (aref (mb-fsl cpu) (logand (reg gpr rb) 15)) (reg gpr ra))
  (mb-set-carry 0))

(defmb wdc (:asm "wdc") (:doc "Write Data Cache (privileged, architectural no-op)")
  (mb-priv-check nil))

(defmb wic (:asm "wic") (:doc "Write Instruction Cache (privileged, architectural no-op)")
  (mb-priv-check nil))
