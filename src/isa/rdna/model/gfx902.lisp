;;;; gfx902.lisp - the GCN 5.0 / Vega model gfx902: Raven Ridge / Picasso integrated GPU (Radeon Vega 8).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The integrated GPU of AMD's Ryzen 2000/3000 APUs (Raven Ridge,
;;;; Picasso; Mesa names the chip family RAVEN [MESADEV]): GCN 5.0
;;;; (gfx9.0.2), 8 CUs, wave64, unified memory (APU/UMA). Linux's amdgpu
;;;; calls the family AMDGPU_FAMILY_RV (142) [LNXAMDGPU-UAPI]; LLVM's
;;;; processor is gfx902 (EF_AMDGPU_MACH_AMDGCN_GFX902 = 0x2D) [LLVMAMDGPU].
;;;; PCI 1002:15D8 (Picasso, Ryzen 5 3550H) and 1002:15DD (Raven Ridge)
;;;; [PCIIDS].
;;;;
;;;; Uses AMD's "Vega" Instruction Set Architecture Reference Guide (document
;;;; 70656, [VEGAISA]; gen/fmt-gfx9.lisp, gen/gfx9.lisp, gen/sem-gfx9.lisp).
;;;; :gfx 9 selects GFX9 formats, wave64 dispatch/ELF, 6-dword ACQUIRE_MEM,
;;;; 4-VGPR / 8-SGPR COMPUTE_PGM_RSRC1 granules and no COMPUTE_PGM_RSRC3.

(in-package :isa.rdna)

(defmodel gfx902 :family rdna :isa rdna
  :doc "GCN 5.0 / Vega (gfx9.0.2, Raven Ridge / Picasso: Radeon Vega 8)"
  :gfx 9
  :wave 64
  :features ()
  :opcodes :gfx9
  :vgpr-granule-wave64 4
  :amdgpu-family 142
  :processor "gfx902")
