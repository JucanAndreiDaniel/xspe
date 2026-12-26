;;;; atomic.lisp - architectural single-copy atomicity and locked RMW facts on x86-64 DEFINSNs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; Kept outside src/isa/x86/gen/*.lisp so sdmgen's generated tables remain byte-identical
;;;; to the manual tables (tests/isa/x86/regen.cmake). Every fact cites [SDM] (docs/refs.md):
;;;;
;;;;   - Vol. 3A 9.1.1 "Guaranteed Atomic Operations": naturally aligned 8/16/32/64-bit loads
;;;;     and stores are guaranteed single-copy atomic on every x86-64 processor; on processors
;;;;     enumerating CPUID.01H:ECX.AVX (:avx), 16-byte aligned 128-bit memory accesses by
;;;;     MOVDQA/MOVAPS/MOVAPD, VEX VMOVDQA/VMOVAPS/VMOVAPD, and unmasked EVEX
;;;;     VMOVDQA32/VMOVDQA64/VMOVAPS/VMOVAPD (:no-mask t) are guaranteed single-copy atomic.
;;;;   - Vol. 3A 9.2.2 "Memory Ordering in P6 and More Recent Processor Families": x86-64 TSO
;;;;     gives every aligned load acquire order and every aligned store release order without
;;;;     a fence; only store-to-load ordering (:seq-cst) requires a barrier or locked RMW.
;;;;   - Vol. 3A 9.1.2 "Bus Locking" & Vol. 2: XCHG with a memory operand implicitly asserts
;;;;     LOCK; XADD, CMPXCHG, CMPXCHG8B and CMPXCHG16B (:when :cx16) are atomic RCsc RMWs
;;;;     when preceded by the LOCK prefix (:prefix :lock).

(in-package :isa.x86)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; Plain naturally aligned integer loads (TSO acquire, [SDM] Vol. 3A 9.1.1 & 9.2.2)
  (declare-insn-atomic 'x86 'mov.r8.r/m8
    :op :load :width 8 :align 1 :order :acquire :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r16.r/m16
    :op :load :width 16 :align 2 :order :acquire :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r32.r/m32
    :op :load :width 32 :align 4 :order :acquire :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r64.r/m64
    :op :load :width 64 :align 8 :order :acquire :ref "[SDM] Vol. 3A 9.1.1")

  ;; Plain naturally aligned integer stores (TSO release, [SDM] Vol. 3A 9.1.1 & 9.2.2)
  (declare-insn-atomic 'x86 'mov.r/m8.r8
    :op :store :width 8 :align 1 :order :release :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r/m16.r16
    :op :store :width 16 :align 2 :order :release :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r/m32.r32
    :op :store :width 32 :align 4 :order :release :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'mov.r/m64.r64
    :op :store :width 64 :align 8 :order :release :ref "[SDM] Vol. 3A 9.1.1")

  ;; 128-bit single-copy atomic aligned moves when :avx is enumerated ([SDM] Vol. 3A 9.1.1).
  ;; Integer VEX VMOVDQA is priced at 1 ahead of FP VEX VMOVAPS/VMOVAPD and legacy SSE (cost 2-3,
  ;; avoiding integer/FP domain crossings and SSE/AVX transition penalties); EVEX forms carry
  ;; :no-mask t because atomicity requires opmask k0 (no write mask).
  (declare-insn-atomic 'x86 'vmovdqa.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovdqa.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovaps.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovaps.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovapd.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovapd.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")

  (declare-insn-atomic 'x86 'movdqa.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'movdqa.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'movaps.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 3 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'movaps.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 3 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'movapd.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when :avx :cost 3 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'movapd.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when :avx :cost 3 :ref "[SDM] Vol. 3A 9.1.1")

  (declare-insn-atomic 'x86 'vmovdqa64.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovdqa64.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovdqa32.xmm.xmm/m128
    :op :load :width 128 :align 16 :order :acquire :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovdqa32.xmm/m128.xmm
    :op :store :width 128 :align 16 :order :release :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 1 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovaps.xmm.xmm/m128~2
    :op :load :width 128 :align 16 :order :acquire :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovaps.xmm/m128.xmm~2
    :op :store :width 128 :align 16 :order :release :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovapd.xmm.xmm/m128~2
    :op :load :width 128 :align 16 :order :acquire :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 2 :ref "[SDM] Vol. 3A 9.1.1")
  (declare-insn-atomic 'x86 'vmovapd.xmm/m128.xmm~2
    :op :store :width 128 :align 16 :order :release :when '(:avx :avx512f :avx512vl)
    :no-mask t :cost 2 :ref "[SDM] Vol. 3A 9.1.1")

  ;; Implicitly locked atomic swap ([SDM] Vol. 2C XCHG; Vol. 3A 9.1.2)
  (declare-insn-atomic 'x86 'xchg.r/m8.r8
    :op :swap :width 8 :align 1 :order :seq-cst :ref "[SDM] Vol. 2C XCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xchg.r/m16.r16
    :op :swap :width 16 :align 2 :order :seq-cst :ref "[SDM] Vol. 2C XCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xchg.r/m32.r32
    :op :swap :width 32 :align 4 :order :seq-cst :ref "[SDM] Vol. 2C XCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xchg.r/m64.r64
    :op :swap :width 64 :align 8 :order :seq-cst :ref "[SDM] Vol. 2C XCHG; Vol. 3A 9.1.2")

  ;; LOCK-prefixed fetch-and-add ([SDM] Vol. 2C XADD; Vol. 3A 9.1.2)
  (declare-insn-atomic 'x86 'xadd.r/m8.r8
    :op :add :width 8 :align 1 :order :seq-cst :prefix :lock :ref "[SDM] Vol. 2C XADD; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xadd.r/m16.r16
    :op :add :width 16 :align 2 :order :seq-cst :prefix :lock :ref "[SDM] Vol. 2C XADD; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xadd.r/m32.r32
    :op :add :width 32 :align 4 :order :seq-cst :prefix :lock :ref "[SDM] Vol. 2C XADD; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'xadd.r/m64.r64
    :op :add :width 64 :align 8 :order :seq-cst :prefix :lock :ref "[SDM] Vol. 2C XADD; Vol. 3A 9.1.2")

  ;; LOCK-prefixed compare-and-exchange ([SDM] Vol. 2A CMPXCHG, CMPXCHG8B/CMPXCHG16B; Vol. 3A 9.1.2)
  (declare-insn-atomic 'x86 'cmpxchg.r/m8.r8
    :op :cas :width 8 :align 1 :order :seq-cst :prefix :lock :cost 2 :ref "[SDM] Vol. 2A CMPXCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'cmpxchg.r/m16.r16
    :op :cas :width 16 :align 2 :order :seq-cst :prefix :lock :cost 2 :ref "[SDM] Vol. 2A CMPXCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'cmpxchg.r/m32.r32
    :op :cas :width 32 :align 4 :order :seq-cst :prefix :lock :cost 2 :ref "[SDM] Vol. 2A CMPXCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'cmpxchg.r/m64.r64
    :op :cas :width 64 :align 8 :order :seq-cst :prefix :lock :cost 2 :ref "[SDM] Vol. 2A CMPXCHG; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'cmpxchg8b.m64
    :op :cas :width 64 :align 8 :order :seq-cst :prefix :lock :cost 3 :ref "[SDM] Vol. 2A CMPXCHG8B/CMPXCHG16B; Vol. 3A 9.1.2")
  (declare-insn-atomic 'x86 'cmpxchg16b.m128
    :op :cas :width 128 :align 16 :order :seq-cst :prefix :lock :when :cx16 :cost 4
    :ref "[SDM] Vol. 2A CMPXCHG8B/CMPXCHG16B; Vol. 3A 9.1.2"))
