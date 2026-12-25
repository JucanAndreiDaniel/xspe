;;;; vpcache.lisp - RSX vertex program serial hash & unit-mask cache test (#5150).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps3.present)

(defvar *fails* 0)

(defun chk (name ok)
  (unless ok
    (format t "FAIL ~A~%" name)
    (incf *fails*)))

(defun upload-vp (rsx slot words)
  "Upload 128-bit RSX VP instruction words via NV4097_SET_TRANSFORM_PROGRAM_LOAD/PROGRAM."
  (isa.rsx::rsx-method rsx #x1E9C slot)
  (loop for w in words for i from 0
        do (isa.rsx::rsx-method rsx (+ #x0B80 (* 4 (logand i 3))) w)))

(defun insn->words (insn)
  (loop for k below 4 collect (ldb (byte 32 (* 32 (- 3 k))) insn)))

(defun main ()
  (setq *print-pretty* nil)
  (let ((model (isa.vk:make-vk-model)))
    (setq *present-arena* (isa.vk:vkm-arena model)
          isa.vk:*vk-reference-model* model
          isa.vk:*vk-trace* nil
          *present-trace* nil))
  (when (/= (present-open 64 32 2) 0)
    (error "present_vpcache: present-open failed"))
  (let* ((p *present*)
         (ps *rsx-shaders*)
         (vc (rsh-vp-cache ps))
         (rsx (make-rsx))
         (vp-a (append (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 0 :isrc 0
                                                          :src0 (isa.rsx::vp-src-bits :input 0)))
                       (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 1 :isrc 3
                                                          :src0 (isa.rsx::vp-src-bits :input 0) :end t))))
         (vp-b (append (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :dtmp 0 :isrc 0
                                                          :src0 (isa.rsx::vp-src-bits :input 0)))
                       (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vadd :vres t :dst 0 :isrc 1
                                                          :src0 (isa.rsx::vp-src-bits :temp 0)
                                                          :src1 (isa.rsx::vp-src-bits :input 0)))
                       (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 1 :isrc 3
                                                          :src0 (isa.rsx::vp-src-bits :input 0) :end t))))
         (vp-tex (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :vres t :dst 0 :isrc 0
                                                    :src0 (isa.rsx::vp-src-bits :input 0)
                                                    :src1 (ash 1 2) :end t))))
    (rsx-reset rsx)
    (rsx-vp-cache-reset vc)
    (setf (rvpx-misses vc) 0)
    (rsx-present-key (rsh-key ps) rsx)

    ;; 1. Upload VP A at slot 0, START=0: first call misses once, next 10 calls hit (0 extra misses)
    (upload-vp rsx 0 vp-a)
    (isa.rsx::rsx-method rsx #x1EA0 0)
    (chk "vp-a-ok" (= (rsx-vertex-module p ps rsx) 1))
    (let ((vs1 (rsh-vs ps))
          (e1 (rsh-vs-entry ps))
          (h1 (rvpx-hash vc))
          (u1 (rvpx-units vc)))
      (chk "vp-a-misses-1" (= (rvpx-misses vc) 1))
      (chk "vp-a-hash-exact" (= h1 (isel:rsxgrv-vp-hash (rsx-program rsx) 0 65536)))
      (chk "vp-a-units-exact" (= u1 (isel:rsx-vp-units (rsx-program rsx) 0)))
      (dotimes (i 10)
        (chk "vp-a-repeat-ok" (= (rsx-vertex-module p ps rsx) 1))
        (chk "vp-a-repeat-same-vs" (and (= (rsh-vs ps) vs1) (= (rsh-vs-entry ps) e1))))
      (chk "vp-a-zero-rehash" (= (rvpx-misses vc) 1))

      ;; 2. Overwrite slot 0..2 via NV4097_SET_TRANSFORM_PROGRAM -> serial bumps -> new hash & module
      (upload-vp rsx 0 vp-b)
      (chk "vp-b-ok" (= (rsx-vertex-module p ps rsx) 1))
      (let ((vs2 (rsh-vs ps))
            (e2 (rsh-vs-entry ps)))
        (chk "vp-b-misses-2" (= (rvpx-misses vc) 2))
        (chk "vp-b-new-hash" (/= (rvpx-hash vc) h1))
        (chk "vp-b-new-module" (and (/= vs2 vs1) (/= e2 e1)))
        (chk "vp-b-hash-exact" (= (rvpx-hash vc) (isel:rsxgrv-vp-hash (rsx-program rsx) 0 65536)))

        ;; 3. Upload VP with VTXL unit 1 at slot 4 and move START=4 -> cache miss updates units
        (upload-vp rsx 4 vp-tex)
        (isa.rsx::rsx-method rsx #x1EA0 4)
        (chk "vp-tex-ok" (= (rsx-vertex-module p ps rsx) 1))
        (let ((vs3 (rsh-vs ps))
              (e3 (rsh-vs-entry ps)))
          (chk "vp-tex-misses-3" (= (rvpx-misses vc) 3))
          (chk "vp-tex-units" (= (rvpx-units vc) 2))
          (chk "vp-tex-new-module" (and (/= e3 e1) (/= e3 e2) (/= vs3 vs1) (/= vs3 vs2)))
          ;; Repeat at START=4 hits cache without re-walking rsx-vp-units
          (chk "vp-tex-repeat-ok" (= (rsx-vertex-module p ps rsx) 1))
          (chk "vp-tex-repeat-hit" (= (rvpx-misses vc) 3))

          ;; 4. State load sets rsx-prog-serial = 0 -> direct overwrite must NOT return old vs3
          (rsx-state-loaded rsx)
          (chk "state-loaded-serial-0" (= (rsx-prog-serial rsx) 0))
          ;; Overwrite slot 4 directly (as savestate restore does) with slot 0's VP A
          (dotimes (k 8)
            (setf (aref (rsx-program rsx) (+ 16 k)) (nth k vp-a)))
          (chk "state-loaded-ok" (= (rsx-vertex-module p ps rsx) 1))
          (let ((vs4 (rsh-vs ps))
                (e4 (rsh-vs-entry ps)))
            (chk "state-loaded-misses-4" (= (rvpx-misses vc) 4))
            (chk "state-loaded-not-old" (and (/= e4 e3) (/= vs4 vs3)))
            (chk "state-loaded-units-0" (= (rvpx-units vc) 0))
            ;; Second draw with serial=0 must still not cache
            (chk "state-loaded-repeat-ok" (= (rsx-vertex-module p ps rsx) 1))
            (chk "state-loaded-no-cache" (= (rvpx-misses vc) 5)))))))
  (present-close)
  (format t "present_vpcache: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "present_vpcache failed")))

(main)
