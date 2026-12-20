;;;; encode9.lisp - GCN 5.1 / Vega (gfx90c) encoder against llvm-mc's disassembler (rdna_encode_llvm_gfx90c).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each line is an instruction as LLVM's AMDGPU disassembler prints it for
;;;; gfx90c, a bar, and the dwords src/isa/rdna/encode.lisp writes for it
;;;; (little-endian bytes); tests/isa/rdna/encode.cmake disassembles the bytes
;;;; with llvm-mc -mcpu=gfx90c and requires the same text.

(in-package :isa.rdna)

(defun en-bytes (word n)
  (format nil "~{~A~^,~}" (loop for i below (* 4 n) collect (format nil "0x~(~2,'0X~)" (ldb (byte 8 (* 8 i)) word)))))

(defun en-line (text word n)
  (format t "~A|[~A]~%" text (en-bytes word n)))

(defmacro en (text enc &rest args)
  `(multiple-value-bind (w n) (,enc ,@args) (en-line ,text w n)))

;; SALU 32-bit and wave64 64-bit
(en "s_mov_b32 s21, -1" rdna-encode 's_mov_b32 :sdst 21 :ssrc0 (rdna-inline-operand #xFFFFFFFF))
(en "s_lshl_b32 s10, s2, 6" rdna-encode 's_lshl_b32 :sdst 10 :ssrc0 2 :ssrc1 (rdna-inline-operand 6))
(en "s_and_saveexec_b64 s[4:5], vcc" rdna-encode 's_and_saveexec_b64 :sdst 4 :ssrc0 +src-vcc-lo+)
(en "s_and_b64 s[4:5], s[6:7], exec" rdna-encode 's_and_b64 :sdst 4 :ssrc0 6 :ssrc1 +src-exec-lo+)
(en "s_or_b64 s[4:5], s[6:7], s[8:9]" rdna-encode 's_or_b64 :sdst 4 :ssrc0 6 :ssrc1 8)
(en "s_andn2_b64 s[4:5], exec, vcc" rdna-encode 's_andn2_b64 :sdst 4 :ssrc0 +src-exec-lo+ :ssrc1 +src-vcc-lo+)
(en "s_not_b64 s[4:5], s[6:7]" rdna-encode 's_not_b64 :sdst 4 :ssrc0 6)
(en "s_mov_b64 exec, s[4:5]" rdna-encode 's_mov_b64 :sdst +src-exec-lo+ :ssrc0 4)
;; SMEM (imm=1 immediate byte offset)
(en "s_load_dword s0, s[2:3], 0x10" rdna-encode 's_load_dword :sdata 0 :sbase 1 :offset #x10 :imm 1)
(en "s_load_dwordx4 s[4:7], s[0:1], 0x0" rdna-encode 's_load_dwordx4 :sdata 4 :sbase 0 :offset 0 :imm 1)
;; VOP2, VOP1, VOPC
(en "v_add_u32_e32 v5, v1, v2" rdna-encode 'v_add_u32 :vdst 5 :src0 (rdna-vgpr-operand 1) :vsrc1 2)
(en "v_add_co_u32_e32 v0, vcc, v1, v2" rdna-encode 'v_add_co_u32 :vdst 0 :src0 (rdna-vgpr-operand 1) :vsrc1 2)
(en "v_addc_co_u32_e32 v0, vcc, v1, v2, vcc" rdna-encode 'v_addc_co_u32 :vdst 0 :src0 (rdna-vgpr-operand 1) :vsrc1 2)
(en "v_cndmask_b32_e32 v5, v1, v2, vcc" rdna-encode 'v_cndmask_b32 :vdst 5 :src0 (rdna-vgpr-operand 1) :vsrc1 2)
(en "v_lshlrev_b32_e32 v2, 10, v1" rdna-encode 'v_lshlrev_b32 :vdst 2 :src0 (rdna-inline-operand 10) :vsrc1 1)
(multiple-value-bind (w n) (rdna-encode 'v_mov_b32 :vdst 9 :src0 +src-literal+)
  (en-line "v_mov_b32_e32 v9, 0x12345678" (logior w (ash #x12345678 32)) (1+ n)))
(en "v_cmp_eq_u32_e32 vcc, 0, v4" rdna-encode 'v_cmp_eq_u32 :src0 (rdna-inline-operand 0) :vsrc1 4)
;; VOP3A, VOP3B, VOP3P
(en "v_add_u32_e64 v6, -1, s10" rdna-encode-vop3 'v_add_u32 :vdst 6 :src0 (rdna-inline-operand #xFFFFFFFF) :src1 10)
(en "v_add_co_u32_e64 v0, s[4:5], v1, v2" rdna-encode-vop3 'v_add_co_u32 :vdst 0 :sdst 4
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2))
(en "v_addc_co_u32_e64 v0, s[4:5], v1, v2, s[6:7]" rdna-encode-vop3 'v_addc_co_u32 :vdst 0 :sdst 4
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2) :src2 6)
(en "v_add3_u32 v0, v1, v2, v3" rdna-encode-vop3 'v_add3_u32 :vdst 0
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2) :src2 (rdna-vgpr-operand 3))
(en "v_lshl_add_u32 v0, v1, 2, v2" rdna-encode-vop3 'v_lshl_add_u32 :vdst 0
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-inline-operand 2) :src2 (rdna-vgpr-operand 2))
(en "v_fma_f32 v5, v1, v2, v3" rdna-encode-vop3 'v_fma_f32 :vdst 5
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2) :src2 (rdna-vgpr-operand 3))
(en "v_fma_f64 v[0:1], v[2:3], v[4:5], v[6:7]" rdna-encode-vop3 'v_fma_f64 :vdst 0
    :src0 (rdna-vgpr-operand 2) :src1 (rdna-vgpr-operand 4) :src2 (rdna-vgpr-operand 6))
(en "v_cmp_lt_u32_e64 s[0:1], v1, v2" rdna-encode-vop3 'v_cmp_lt_u32 :vdst 0
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2))
(en "v_pk_fma_f16 v0, v1, v2, v3" rdna-encode 'v_pk_fma_f16 :vdst 0
    :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 2) :src2 (rdna-vgpr-operand 3)
    :opsel-hi 3 :opsel-hi2 1)
;; VINTRP, DS, GLOBAL, FLAT, SCRATCH, EXP, waits, endpgm
(en "v_interp_p1_f32_e32 v0, v1, attr1.x" rdna-encode 'v_interp_p1_f32 :vdst 0 :vsrc 1 :attr 1 :attr-chan 0)
(en "ds_add_u32 v0, v1" rdna-encode 'ds_add_u32 :addr 0 :data0 1)
(en "global_load_dword v1, v0, s[4:5] offset:4" rdna-encode 'global_load_dword :vdst 1 :addr 0 :saddr 4 :offset 4)
(en "global_load_dword v0, v[1:2], off offset:16" rdna-encode 'global_load_dword :vdst 0 :addr 1 :saddr +src-saddr-off+ :offset 16)
(en "global_store_dword v0, v5, s[4:5] offset:512" rdna-encode 'global_store_dword :addr 0 :data 5 :saddr 4 :offset 512)
(en "global_atomic_add v0, v1, v2, s[2:3] glc" rdna-encode 'global_atomic_add :vdst 0 :addr 1 :data 2 :saddr 2 :glc 1)
(en "flat_load_dword v0, v[1:2] offset:16" rdna-encode 'flat_load_dword :vdst 0 :addr 1 :saddr 0 :offset 16)
(en "scratch_load_dword v0, v1, off offset:16" rdna-encode 'scratch_load_dword :vdst 0 :addr 1 :saddr +src-saddr-off+ :offset 16)
(en "exp mrt0, v0, v1, v2, v3 done" rdna-encode 'exp :en 15 :target 0 :done 1 :vsrc0 0 :vsrc1 1 :vsrc2 2 :vsrc3 3)
(en "s_waitcnt vmcnt(0) lgkmcnt(0)" rdna-encode 's_waitcnt :simm16 #x0070)
(en "s_endpgm" rdna-encode 's_endpgm)
