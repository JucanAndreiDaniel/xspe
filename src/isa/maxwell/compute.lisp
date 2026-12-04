;;;; compute.lisp - compute (KEPLER_COMPUTE_B), the inline-to-memory class and the 2D engine: what they act on so far.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/gpu/maxwell/compute.c (compute_method,
;;;; kepler_i2m_method), kepler_compute_regs.h, fermi2d.c (fermi2d_method)
;;;; and fermi2d_regs.h ([SCARLETNX]), which are ported from Eden
;;;; (src/video_core/engines/kepler_compute.cpp, kepler_memory.cpp,
;;;; fermi_2d.cpp):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; * Compute (0xB1C0, MAXWELL_COMPUTE_B): the upload block (0x60 to 0x6D,
;;;;   upload.lisp). Its cache invalidations (0x87, 0x5A6) only order work,
;;;;   as the 3D engine's do. Not done yet: SEND_SIGNALING_PCAS_B (0xAF,
;;;;   the launch of the description at SEND_PCAS_A) and the report
;;;;   semaphore (0x6C3).
;;;; * The inline-to-memory class (0xA140): its 0x80 registers and the
;;;;   upload block.
;;;; * The 2D engine (0x902D): its 0x400 registers. Not done yet: the blit
;;;;   that PIXELS_FROM_MEMORY_SRC_Y0_INT (0x237) starts.

(in-package :isa.maxwell)

(defmethod-mx :compute launch-dma (ch v i last)
  (mx-i2m-launch ch 1 (reg-comp ch line-length-in) (reg-comp ch line-count) (reg-comp ch offset-out-upper)
                 (reg-comp ch offset-out) (reg-comp ch pitch-out) v))
(defmethod-mx :compute load-inline-data (ch v i last)
  (mx-i2m-data ch v))
(define-mx-unrun :compute send-signaling-pcas-b set-report-semaphore-d)

(defmethod-mx :i2m launch-dma (ch v i last)
  (mx-i2m-launch ch 2 (reg-i2m ch line-length-in) (reg-i2m ch line-count) (reg-i2m ch offset-out-upper)
                 (reg-i2m ch offset-out) (reg-i2m ch pitch-out) v))
(defmethod-mx :i2m load-inline-data (ch v i last)
  (mx-i2m-data ch v))

(define-mx-unrun :2d pixels-from-memory-src-y0-int)
