;;;; emit.lisp - Emit reference vertex, fragment ([[color(0)]]), and compute MTLB/AIR modules.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.air)

(defvar *air-out-dir* nil
  "When bound to a directory path, print vs/fs/cs/tw.metallib with tests/isel/fileout.lisp for the script to write.")

(defun write-metallib-file (name sh len)
  (isel::file-out-bytes name (air-shader-mtlb-bytes sh) len))

(defun show-mtlb (label sh len)
  (let* ((lib (ash-mtlb sh))
         (buf (air-mtlb-bytes lib)))
    (format t "~A: failed=~D overflow=~D bc=~D mtlb=~D type=~D magic=#x~2,'0X~2,'0X~2,'0X~2,'0X ver=~D.~D.~D hash="
            label
            (ais-failed sh)
            (am-overflow lib)
            (air-bc-length (ash-bc sh))
            len
            (aref (am-fn-type lib) 0)
            (aref buf 3) (aref buf 2) (aref buf 1) (aref buf 0)
            (logand (aref buf 4) #xFF) (aref buf 6) (aref buf 8))
    (dotimes (k 32)
      (format t "~2,'0X" (aref (am-fn-hash lib) k)))
    (terpri)))

(defun build-ref-vertex (sh)
  (let ((iface (make-shade-iface)))
    (shade-iface-reset iface (gfx-code shade-stage vertex))
    (shade-iface-input iface 0 (gfx-code shade-slot attribute) 0 (gfx-code shade-interp smooth))
    (shade-iface-input iface 1 (gfx-code shade-slot attribute) 1 (gfx-code shade-interp smooth))
    (setf (sif-in-used iface) #b11)
    (shade-iface-output iface 0 (gfx-code shade-slot position) 0)
    (shade-iface-output iface 1 (gfx-code shade-slot varying) 0)
    (setf (sif-out-used iface) #b11)
    (ais-begin-vertex sh iface)
    (ais-out sh 0 (ais-in sh 0))
    (ais-out sh 1 (ais-in sh 1))
    (ais-finish sh)))

(defun build-ref-fragment (sh)
  ;; Fragment shader with [[color(0)]] programmable blending: out = in.col + prev
  (let ((iface (make-shade-iface)))
    (shade-iface-reset iface (gfx-code shade-stage fragment))
    (shade-iface-input iface 0 (gfx-code shade-slot frag-coord) 0 (gfx-code shade-interp noperspective))
    (shade-iface-input iface 1 (gfx-code shade-slot varying) 0 (gfx-code shade-interp smooth))
    (setf (sif-in-used iface) #b11)
    (setf (sif-reads-color iface) 1)
    (shade-iface-output iface 0 (gfx-code shade-slot color) 0)
    (setf (sif-out-used iface) #b1)
    (ais-begin-fragment sh iface)
    (let* ((col (ais-in sh 1))
           (prev (ash-color-in-handle sh))
           (sum (ais-fop sh +aty-v4f32+ +binop-add+ col prev)))
      (ais-out sh 0 sum))
    (ais-finish sh)))

(defun build-ref-compute (sh)
  ;; Compute kernel: out[tid] = a[tid] + b[tid] (device float4 buffers 0,1,2)
  (ais-begin-compute sh)
  (let* ((pa (ais-add-param sh +ap-buf-dev-ro+ +aty-ptr-v4f32-dev+ 0 0))
         (pb (ais-add-param sh +ap-buf-dev-ro+ +aty-ptr-v4f32-dev+ 1 0))
         (pout (ais-add-param sh +ap-buf-dev-rw+ +aty-ptr-v4f32-dev+ 2 0))
         (tid (ais-add-param sh +ap-tid+ +aty-i32+ 0 0))
         (va (ais-buffer-load sh pa +aty-v4f32+ +aty-ptr-v4f32-dev+ tid 16))
         (vb (ais-buffer-load sh pb +aty-v4f32+ +aty-ptr-v4f32-dev+ tid 16))
         (sum (ais-fop sh +aty-v4f32+ +binop-add+ va vb)))
    (ais-buffer-store sh pout +aty-v4f32+ +aty-ptr-v4f32-dev+ tid sum 16)
    (ais-ret sh 0))
  (ais-finish sh))

(defun build-ref-tex-write (sh)
  ;; Compute kernel: write uint4(1,1,1,1) at (3,5) to a 2D texture
  (ais-begin-compute sh)
  (let* ((tex (ais-add-param sh +ap-tex2d-rw+ +aty-ptr-i32-dev+ 0 0))
         (zero (ais-const-i32 sh 0))
         (one (ais-const-i32 sh 1))
         (v0 (ais-undef sh +aty-v2i32+))
         (v1 (ais-insertelt sh +aty-v2i32+ v0 (ais-const-i32 sh 3) zero))
         (coord (ais-insertelt sh +aty-v2i32+ v1 (ais-const-i32 sh 5) one))
         (t0 (ais-undef sh +aty-v4i32+))
         (t1 (ais-insertelt sh +aty-v4i32+ t0 one zero))
         (t2 (ais-insertelt sh +aty-v4i32+ t1 one one))
         (t3 (ais-insertelt sh +aty-v4i32+ t2 one (ais-const-i32 sh 2)))
         (texel (ais-insertelt sh +aty-v4i32+ t3 one (ais-const-i32 sh 3))))
    (ais-call sh +ax-write-tex2d-u+ +aty-void+ 5 tex coord texel zero (ais-const-i32 sh 2))
    (ais-ret sh 0))
  (ais-finish sh))

(defun build-ref-private (sh)
  ;; Compute kernel: out[tid] = a private i32 that 7 was stored to. An alloca's record has the element's type, the
  ;; size's type, the size and the packed alignment ([LLVMBC]); air_val reads it back with llvm-dis
  (ais-begin-compute sh)
  (let* ((pout (ais-add-param sh +ap-buf-dev-rw+ +aty-ptr-i32-dev+ 0 0))
         (tid (ais-add-param sh +ap-tid+ +aty-i32+ 0 0))
         (p (ais-alloca sh +aty-i32+ +aty-ptr-i32-priv+ 4)))
    (ais-store sh p (ais-const-i32 sh 7) 4)
    (ais-buffer-store sh pout +aty-i32+ +aty-ptr-i32-dev+ tid (ais-load sh +aty-i32+ p 4) 4)
    (ais-ret sh 0))
  (ais-finish sh))

(let ((sh (make-air-shader)))
  (let ((vs-len (build-ref-vertex sh)))
    (show-mtlb "vs" sh vs-len)
    (when *air-out-dir*
      (write-metallib-file "vs.metallib" sh vs-len)))
  (let ((fs-len (build-ref-fragment sh)))
    (show-mtlb "fs" sh fs-len)
    (when *air-out-dir*
      (write-metallib-file "fs.metallib" sh fs-len)))
  (let ((cs-len (build-ref-compute sh)))
    (show-mtlb "cs" sh cs-len)
    (when *air-out-dir*
      (write-metallib-file "cs.metallib" sh cs-len)))
  (let ((tw-len (build-ref-tex-write sh)))
    (show-mtlb "tw" sh tw-len)
    (when *air-out-dir*
      (write-metallib-file "tw.metallib" sh tw-len)))
  (let ((pv-len (build-ref-private sh)))
    (show-mtlb "pv" sh pv-len)
    (when *air-out-dir*
      (write-metallib-file "pv.metallib" sh pv-len))))
