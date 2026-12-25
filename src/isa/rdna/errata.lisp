;;;; errata.lisp - known faults, quirks and untried bans for AMD RDNA / GFX9 models (docs/errata.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rdna)

(deferrata gfx9-amraster-untried
  :models (gfx902 gfx90c)
  :steppings :all
  :driver "amdgpu"
  :blame :untried
  :worst :hung-desktop
  :what "amraster has never run on a GFX9 card; kept gated until verified on silicon"
  :source (:none "amraster has never been tested on a GFX9 card; am3d's earlier Vega hang (#4261) was fixed separately")
  :test "n64_gpu_state"
  :needs-card t
  :lifts (:run "n64_gpu_state / present_ps1am on a GFX9 card"
          :card "Radeon Vega 8 (gfx902/gfx90c)"
          :issue 4261)
  :effect (:refuse :scope :amraster
                   :reason "the amdgpu rasterizer: it does not draw on a GFX9 card yet"))
