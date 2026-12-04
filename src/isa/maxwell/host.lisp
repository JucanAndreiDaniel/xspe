;;;; host.lisp - the GPU's host interface: GPFIFO entries, pushbuffer command headers, the puller's methods.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/gpu/pushbuffer.h ([SCARLETNX]), which is
;;;; ported from Eden (src/video_core/dma_pusher.h, src/video_core/engines/puller.h):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2021 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: 2022 yuzu Emulator Project
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; Method numbers are method indices: the byte offset that NVIDIA's class
;;;; headers give, divided by 4. Where Eden reads a field otherwise, the field
;;;; positions are those of NVIDIA's open-gpu-doc cla16f.h (the Kepler host
;;;; class, which the GM20B's matches), as ScarletNX takes them.
;;;;
;;;; A GPFIFO entry (Eden's CommandListHeader), 64 bits: the segment's GPU
;;;; address in bits 39:2 (word aligned, 40 bits), its length in words in
;;;; bits 62:42, SYNC in bit 63 (the words from this entry on are fetched
;;;; when the stream gets here).
;;;;
;;;; A command header (Eden's CommandHeader), 32 bits: the method in bits
;;;; 11:0 (cla16f's NVA16F_DMA_METHOD_ADDRESS; Eden reads 13 bits), the
;;;; subchannel in 15:13, the count in 28:16, the mode in 31:29. The modes:
;;;; 1 increasing (word k to method + k), 3 non-increasing (each word to the
;;;; method), 4 inline (the count field is the one data word), 5 increase
;;;; once (the first word to the method, the rest to method + 1); 0 and 2,
;;;; Fermi's old modes, have no data words in this stream.

(in-package :isa.maxwell)

(defmacro gpfifo-addr (e) `(logand ,e #xFFFFFFFFFC))
(defmacro gpfifo-size (e) `(ldb (byte 21 42) ,e))
(defmacro gpfifo-sync (e) `(ldb (byte 1 63) ,e))

(defmacro pb-header-method (w) `(ldb (byte 12 0) ,w))
(defmacro pb-header-subchannel (w) `(ldb (byte 3 13) ,w))
(defmacro pb-header-count (w) `(ldb (byte 13 16) ,w))
(defmacro pb-header-mode (w) `(ldb (byte 3 29) ,w))

(defconstant +pb-increasing+ 1)
(defconstant +pb-non-increasing+ 3)
(defconstant +pb-inline+ 4)
(defconstant +pb-increase-once+ 5)

(defun pb-header (mode sub method count)
  "a command header (for tests and fixed sequences)"
  (declare (type (unsigned-byte 32) mode sub method count))
  (logior (ash (logand mode 7) 29) (ash (logand count #x1FFF) 16) (ash (logand sub 7) 13) (logand method #xFFF)))

;;; ---- subchannels and the classes they bind (Eden's EngineID) ----------------------------------------------------

(defconstant +subchannels+ 8)
(defconstant +class-fermi-twod-a+ #x902D)               ; the 2D engine
(defconstant +class-maxwell-b+ #xB197)                  ; the 3D engine
(defconstant +class-kepler-compute-b+ #xB1C0)           ; compute
(defconstant +class-kepler-inline-to-memory-b+ #xA140)  ; inline to memory
(defconstant +class-maxwell-dma-copy-a+ #xB0B5)         ; the copy engine

;;; ---- the puller's methods (Eden's BufferMethods, cla16f.h), on every subchannel below +PULLER-METHODS+ -------------

(defconstant +puller-methods+ #x40)                     ; from here on the subchannel's engine's
(defconstant +p-bind-object+ #x0)                       ; the class of the subchannel, bits 15:0
(defconstant +p-semaphore-a+ #x4)                       ; the semaphore's address, bits 39:32 in bits 7:0
(defconstant +p-semaphore-b+ #x5)                       ; its bits 31:0
(defconstant +p-semaphore-c+ #x6)                       ; the payload released or compared with
(defconstant +p-semaphore-d+ #x7)                       ; the operation, on the three before
(defconstant +p-syncpoint-a+ #x1C)                      ; the threshold a syncpoint wait waits for
(defconstant +p-syncpoint-b+ #x1D)                      ; a syncpoint's increment or wait

;; SEMAPHORED: the operation in bits 4:0 (Eden's GpuSemaphoreOperation, cla16f's NVA16F_SEMAPHORED_OPERATION),
;; RELEASE_SIZE in bit 24 (1: the payload's 4 bytes, 0: 16 bytes, the payload, 0 and the GPU's timestamp)
(defconstant +sem-acquire-equal+ #x1)
(defconstant +sem-release+ #x2)
(defconstant +sem-acquire-gequal+ #x4)
(defconstant +sem-acquire-mask+ #x8)
(defconstant +sem-reduction+ #x10)

;; SYNCPOINTB (Eden's FenceAction): bit 0 set increments, clear waits (Acquire); the syncpoint in bits 19:8
;; (cla16f's NVA16F_SYNCPOINTB_SYNCPT_INDEX; Eden reads 24 bits)
(defmacro syncpointb-increment-p (v) `(logbitp 0 ,v))
(defmacro syncpointb-id (v) `(ldb (byte 12 8) ,v))
