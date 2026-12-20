;;;; gfx90c.lisp - the GCN 5.1 / Vega model gfx90c: Renoir / Cezanne / Barcelo integrated GPU (Radeon Vega 8).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The integrated GPU of AMD's Ryzen 4000/5000 APUs (Renoir, Lucienne,
;;;; Cezanne, Barcelo; Mesa names the chip family RENOIR [MESADEV]): GCN 5.1
;;;; (gfx9.0.12), 8 CUs, wave64, unified memory (APU/UMA). Linux's amdgpu
;;;; calls the family AMDGPU_FAMILY_RV (142) [LNXAMDGPU-UAPI]; LLVM's
;;;; processor is gfx90c (EF_AMDGPU_MACH_AMDGCN_GFX90C = 0x32) [LLVMAMDGPU].
;;;; PCI 1002:15E7 (Barcelo, Ryzen 7 5825U), 1002:1636 (Renoir), 1002:1638
;;;; (Cezanne), 1002:164C (Lucienne) [PCIIDS].
;;;;
;;;; Uses AMD's "Vega" Instruction Set Architecture Reference Guide (document
;;;; 70656, [VEGAISA]; gen/fmt-gfx9.lisp, gen/gfx9.lisp, gen/sem-gfx9.lisp).
;;;; :gfx 9 selects GFX9 formats, wave64 dispatch/ELF, 6-dword ACQUIRE_MEM,
;;;; 4-VGPR / 8-SGPR COMPUTE_PGM_RSRC1 granules and no COMPUTE_PGM_RSRC3.

(in-package :isa.rdna)

(defmodel gfx90c :family rdna :isa rdna
  :doc "GCN 5.1 / Vega (gfx9.0.12, Renoir / Cezanne / Barcelo: Radeon Vega 8)"
  :gfx 9
  :wave 64
  :features ()
  :opcodes :gfx9
  :vgpr-granule-wave64 4
  :amdgpu-family 142
  :processor "gfx90c")
