;;;; decode9.lisp - the RDNA decoder on llvm-mc's gfx90c words, GCN 5.1 / Vega's (after dectable.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Instructions assembled by LLVM 23.1.7 `llvm-mc --triple=amdgcn
;;;; -mcpu=gfx90c -show-encoding` [LLVMMC-AMDGPU] (the bytes in the
;;;; calls): each one's name and length in dwords. Covers GFX9 deltas:
;;;; wave64 SALU, SMEM imm/sgpr offset, VOP2 v_add_u32/v_sub_u32/carry,
;;;; VOP3A/VOP3B/VOP3P (erratum V-1 bit 23 = 1), DPP/SDWA (no DPP8),
;;;; VINTRP, DS, MUBUF, MTBUF (dfmt/nfmt), MIMG (no NSA), FLAT/GLOBAL/
;;;; SCRATCH (13-bit offset, saddr 0 vs 127), and EXP.

(in-package :isa.rdna)

(format t "M0 ~D, SADDR-OFF ~D, WAVE ~D~%" +src-m0+ +src-saddr-off+ (rdna-wave-size))
(llvm "s_add_u32 s0, s1, 0x12345678" #x01 #xff #x00 #x80 #x78 #x56 #x34 #x12)
(llvm "s_mov_b32 s0, -1" #xc1 #x00 #x80 #xbe)
(llvm "s_and_saveexec_b64 s[4:5], vcc" #x6a #x20 #x84 #xbe)
(llvm "s_and_b64 s[4:5], s[6:7], exec" #x06 #x7e #x84 #x86)
(llvm "s_or_b64 s[4:5], s[6:7], s[8:9]" #x06 #x08 #x84 #x87)
(llvm "s_andn2_b64 s[4:5], exec, vcc" #x7e #x6a #x84 #x89)
(llvm "s_not_b64 s[4:5], s[6:7]" #x06 #x05 #x84 #xbe)
(llvm "s_setreg_imm32_b32 hwreg(HW_REG_MODE), 5" #x01 #xf8 #x00 #xba #x05 #x00 #x00 #x00)
(llvm "s_waitcnt vmcnt(0) lgkmcnt(0)" #x70 #x00 #x8c #xbf)
(llvm "s_endpgm" #x00 #x00 #x81 #xbf)
(llvm "s_load_dword s0, s[2:3], 0x10" #x01 #x00 #x02 #xc0 #x10 #x00 #x00 #x00)
(llvm "s_load_dwordx4 s[4:7], s[0:1], 0x0" #x00 #x01 #x0a #xc0 #x00 #x00 #x00 #x00)
(llvm "s_load_dword s0, s[2:3], s4" #x01 #x00 #x00 #xc0 #x04 #x00 #x00 #x00)
(llvm "v_add_u32_e32 v0, s1, v2" #x01 #x04 #x00 #x68)
(llvm "v_sub_u32_e32 v0, v1, v2" #x01 #x05 #x00 #x6a)
(llvm "v_add_co_u32_e32 v0, vcc, v1, v2" #x01 #x05 #x00 #x32)
(llvm "v_addc_co_u32_e32 v0, vcc, v1, v2, vcc" #x01 #x05 #x00 #x38)
(llvm "v_madmk_f32 v0, v1, 0x40490fdb, v2" #x01 #x05 #x00 #x2e #xdb #x0f #x49 #x40)
(llvm "v_madak_f32 v0, v1, v2, 0x3f800000" #x01 #x05 #x00 #x30 #x00 #x00 #x80 #x3f)
(llvm "v_cndmask_b32_e32 v0, v1, v2, vcc" #x01 #x05 #x00 #x00)
(llvm "v_mov_b32_e32 v0, 0x12345678" #xff #x02 #x00 #x7e #x78 #x56 #x34 #x12)
(llvm "v_cvt_f32_u32_e32 v0, v1" #x01 #x0d #x00 #x7e)
(llvm "v_cmp_eq_u32_e32 vcc, v0, v1" #x00 #x03 #x94 #x7d)
(llvm "v_add_u32_e64 v0, v1, v2" #x00 #x00 #x34 #xd1 #x01 #x05 #x02 #x00)
(llvm "v_add_co_u32_e64 v0, s[4:5], v1, v2" #x00 #x04 #x19 #xd1 #x01 #x05 #x02 #x00)
(llvm "v_addc_co_u32_e64 v0, s[4:5], v1, v2, s[6:7]" #x00 #x04 #x1c #xd1 #x01 #x05 #x1a #x00)
(llvm "v_add3_u32 v0, v1, v2, v3" #x00 #x00 #xff #xd1 #x01 #x05 #x0e #x04)
(llvm "v_lshl_add_u32 v0, v1, 2, v2" #x00 #x00 #xfd #xd1 #x01 #x05 #x09 #x04)
(llvm "v_xad_u32 v0, v1, v2, v3" #x00 #x00 #xf3 #xd1 #x01 #x05 #x0e #x04)
(llvm "v_fma_f32 v0, v1, v2, v3" #x00 #x00 #xcb #xd1 #x01 #x05 #x0e #x04)
(llvm "v_fma_f64 v[0:1], v[2:3], v[4:5], v[6:7]" #x00 #x00 #xcc #xd1 #x02 #x09 #x1a #x04)
(llvm "v_cmp_lt_f32_e64 s[0:1], v1, v2" #x00 #x00 #x41 #xd0 #x01 #x05 #x02 #x00)
(llvm "v_pk_fma_f16 v0, v1, v2, v3" #x00 #x40 #x8e #xd3 #x01 #x05 #x0e #x1c)
(llvm "v_mad_mix_f32 v0, v1, v2, v3" #x00 #x00 #xa0 #xd3 #x01 #x05 #x0e #x04)
(llvm "v_mov_b32_dpp v0, v1 quad_perm:[0,1,2,3] row_mask:0xf bank_mask:0xf"
      #xfa #x02 #x00 #x7e #x01 #xe4 #x00 #xff)
(llvm "v_add_u32_sdwa v0, v1, v2 dst_sel:DWORD dst_unused:UNUSED_PAD src0_sel:DWORD src1_sel:DWORD"
      #xf9 #x04 #x00 #x68 #x01 #x06 #x06 #x06)
(llvm "v_interp_p1_f32_e32 v0, v1, attr1.x" #x01 #x04 #x00 #xd4)
(llvm "ds_add_u32 v0, v1" #x00 #x00 #x00 #xd8 #x00 #x01 #x00 #x00)
(llvm "buffer_load_dword v0, v1, s[4:7], 0 offen" #x00 #x10 #x50 #xe0 #x01 #x00 #x01 #x80)
(llvm "tbuffer_load_format_x v0, v1, s[4:7], 0 format:[BUF_DATA_FORMAT_32,BUF_NUM_FORMAT_FLOAT] offen"
      #x00 #x10 #xa0 #xeb #x01 #x00 #x01 #x80)
(llvm "image_load v[0:3], v4, s[8:15] dmask:0xf" #x00 #x0f #x00 #xf0 #x04 #x00 #x02 #x00)
(llvm "image_sample v[0:3], v[4:5], s[8:15], s[16:19] dmask:0xf" #x00 #x0f #x80 #xf0 #x04 #x00 #x82 #x00)
(llvm "flat_load_dword v0, v[1:2] offset:16" #x10 #x00 #x50 #xdc #x01 #x00 #x00 #x00)
(llvm "global_load_dword v0, v1, s[2:3] offset:16" #x10 #x80 #x50 #xdc #x01 #x00 #x02 #x00)
(llvm "global_load_dword v0, v[1:2], off offset:-16" #xf0 #x9f #x50 #xdc #x01 #x00 #x7f #x00)
(llvm "global_store_dword v1, v0, s[2:3] offset:16" #x10 #x80 #x70 #xdc #x01 #x00 #x02 #x00)
(llvm "global_atomic_add v0, v1, v2, s[2:3] glc" #x00 #x80 #x09 #xdd #x01 #x02 #x02 #x00)
(llvm "scratch_load_dword v0, v1, off offset:16" #x10 #x40 #x50 #xdc #x01 #x00 #x7f #x00)
(llvm "exp mrt0, v0, v1, v2, v3 done" #x0f #x08 #x00 #xc4 #x00 #x01 #x02 #x03)
