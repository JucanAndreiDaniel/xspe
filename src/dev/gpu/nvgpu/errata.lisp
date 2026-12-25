;;;; errata.lisp - known faults and required workarounds for host NVIDIA GPU models (docs/errata.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.gpu.nvgpu)

(deferrata pascal-vtx-oob-read
  :models (gp107 gp108)
  :revisions ("GP107" "GP106")
  :driver "nvidia-rm"
  :blame :chip
  :worst :lost-channel
  :what "a vertex read past a stream's end goes to address 0 and loses the channel unless SET_VERTEX_STREAM_SUBSTITUTE_A/B is set"
  :source (:run :date "2026-12-23"
                :card "GTX 1050 (GP107) and GTX 1060 (GP106)"
                :program "nvrm_input3d_hw"
                :kernel-msg "NVRM channel fault on OOB vertex fetch at VA 0")
  :test "nvrm_input3d_hw"
  :needs-card t
  :effect (:substitute :from :vertex-oob-read
                       :to :set-vertex-stream-substitute
                       :note "program SET_VERTEX_STREAM_SUBSTITUTE_A/B to a zero buffer VA"))
