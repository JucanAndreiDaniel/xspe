;;;; nvrm.lisp - the Linux NVIDIA RM host (XSPE_GPU=nvrm) as a hostisa table: declared only.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md. The Linux /dev/nvidiactl + /dev/nvidia* ioctl ABI, QMD v3.00 builders and shared
;;;; SM86/SM89 kernels live in src/hostisa/nvrm/ (tools/ctil/resolute/nvrm). This file gives the frame
;;;; scheduler its hostisa row: RM ioctl, pushbuffer submit and semaphore wait commands; declared only
;;;; (not measured, and the presenter still shows pictures on the platform's screen for now).

(in-package :isel)

(defhostisa nvrm
  :row ("XSPE_GPU" "nvrm")
  :clock :monotonic
  :resources ((device :surface) (channel :queue) (sem :slots 2))
  :sources ((gpu :kind :fence)))

(defhostcmd nvrm rm-ioctl :kind :sync :on :cpu :reads (device))
(defhostcmd nvrm submit-pb :kind :issue :on :cpu :operands ((channel :slot)) :writes (device) :gives done)
(defhostcmd nvrm wait-sem :kind :wait :on :gpu :takes done)
