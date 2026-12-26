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
            (chk "state-loaded-no-cache" (= (rvpx-misses vc) 5))))))

    ;; 5. Issue #5283: leftover words outside reachable slots must NOT change VP hash or module
    (upload-vp rsx 8 vp-a)
    (isa.rsx::rsx-method rsx #x1EA0 8)
    (chk "leftover-1-ok" (= (rsx-vertex-module p ps rsx) 1))
    (let ((h-clean (rvpx-hash vc))
          (vs-clean (rsh-vs ps))
          (e-clean (rsh-vs-entry ps)))
      ;; Overwrite unrelated slots before START (0..7) and after END (10..15) with different programs
      (upload-vp rsx 0 vp-tex)
      (upload-vp rsx 10 vp-b)
      (upload-vp rsx 14 vp-tex)
      (chk "leftover-hash-same" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 8 65536) h-clean))
      (chk "leftover-units-same" (= (isel:rsx-vp-units (rsx-program rsx) 8) 0))
      (chk "leftover-2-ok" (= (rsx-vertex-module p ps rsx) 1))
      (chk "leftover-reuses-module" (and (= (rsh-vs ps) vs-clean) (= (rsh-vs-entry ps) e-clean))))

    ;; 6. Issue #5283: reachable branches/calls ARE hashed & scanned for units; dead slots behind BRA/END/RET are ignored
    (let ((vp-bra (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 22 :cond 7)))
          (vp-cal (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::scal :target 25 :cond 7)))
          (vp-end (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 0 :isrc 0
                                                     :src0 (isa.rsx::vp-src-bits :input 0) :end t)))
          (vp-end2 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 1 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0) :end t)))
          (vp-sub1 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :dtmp 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 2 2) :sca 'isa.rsx::sret :cond 7)))
          (vp-sub2 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :dtmp 1 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 2 2) :sca 'isa.rsx::sret :cond 7))))
      (upload-vp rsx 20 vp-bra)
      (upload-vp rsx 21 vp-tex)          ; 1-slot dead insn skipped by unconditional BRA 22 (unit 1)
      (upload-vp rsx 22 vp-cal)
      (upload-vp rsx 23 vp-end)
      (upload-vp rsx 24 vp-end2)         ; 1-slot dead insn after END
      (upload-vp rsx 25 vp-sub1)         ; 1-slot reachable CAL target (unit 2) with unconditional RET
      (upload-vp rsx 26 vp-tex)          ; 1-slot dead insn after unconditional RET
      (isa.rsx::rsx-method rsx #x1EA0 20)
      (let ((h-flow (isel:rsxgrv-vp-hash (rsx-program rsx) 20 65536)))
        ;; Reachable unit 2 (bit 2 = 4) found via CAL; dead unit 1 at slot 21 & 26 ignored
        (chk "flow-units-cal-only" (= (isel:rsx-vp-units (rsx-program rsx) 20) 4))
        ;; Changing dead 1-slot locations 21, 24, 26 keeps hash identical
        (upload-vp rsx 21 vp-end2)
        (upload-vp rsx 24 vp-tex)
        (upload-vp rsx 26 vp-end2)
        (chk "flow-dead-ignored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 20 65536) h-flow))
        ;; Changing reachable slot 23 changes hash
        (upload-vp rsx 23 vp-end2)
        (chk "flow-reachable-straight-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 20 65536) h-flow))
        (upload-vp rsx 23 vp-end)
        (chk "flow-restored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 20 65536) h-flow))
        ;; Changing reachable CAL target slot 25 changes hash
        (upload-vp rsx 25 vp-sub2)
        (chk "flow-reachable-cal-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 20 65536) h-flow))))

    ;; 7. Issue #5283 edge cases: conditional sbri, static sbrb/sclb, backward branch cycle, end=1 on branch, start >= 544
    (let ((vp-noop (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :dtmp 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0))))
          (vp-tex0 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :vres t :dst 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 0 2) :end t)))
          (vp-tex1 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :vres t :dst 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 1 2) :end t)))
          (vp-tex2 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :vres t :dst 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 2 2) :end t)))
          (vp-tex3 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :vres t :dst 0 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0)
                                                      :src1 (ash 3 2) :end t)))
          (vp-tex2-loop (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :dtmp 0 :isrc 0
                                                           :src0 (isa.rsx::vp-src-bits :input 0)
                                                           :src1 (ash 2 2))))
          (vp-sub-ret2 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vtxl :dtmp 0 :isrc 0
                                                          :src0 (isa.rsx::vp-src-bits :input 0)
                                                          :src1 (ash 2 2) :sca 'isa.rsx::sret :cond 7)))
          (vp-end2 (insn->words (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 1 :isrc 0
                                                      :src0 (isa.rsx::vp-src-bits :input 0) :end t))))
      ;; 7a. Conditional sbri (cond=2 EQ): both fall-through (31) and target (32) reachable; 33 dead
      (upload-vp rsx 30 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 32 :cond 2)))
      (upload-vp rsx 31 vp-tex1)
      (upload-vp rsx 32 vp-tex2)
      (upload-vp rsx 33 vp-tex3)
      (let ((h-cond (isel:rsxgrv-vp-hash (rsx-program rsx) 30 65536)))
        (chk "cond-sbri-units-both" (= (isel:rsx-vp-units (rsx-program rsx) 30) 6))
        (upload-vp rsx 33 vp-end2)
        (chk "cond-sbri-dead-ignored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 30 65536) h-cond))
        (upload-vp rsx 31 vp-end2)
        (chk "cond-sbri-fallthrough-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 30 65536) h-cond))
        (upload-vp rsx 31 vp-tex1)
        (upload-vp rsx 32 vp-end2)
        (chk "cond-sbri-target-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 30 65536) h-cond)))
      ;; Never-taken sbri (cond=0 FL): only fall-through (36) reachable; target (37) dead
      (upload-vp rsx 35 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 37 :cond 0)))
      (upload-vp rsx 36 vp-tex1)
      (upload-vp rsx 37 vp-tex2)
      (let ((h-fl (isel:rsxgrv-vp-hash (rsx-program rsx) 35 65536)))
        (chk "fl-sbri-units-fallthrough-only" (= (isel:rsx-vp-units (rsx-program rsx) 35) 2))
        (upload-vp rsx 37 vp-end2)
        (chk "fl-sbri-target-ignored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 35 65536) h-fl)))

      ;; 7b. Static sbrb / sclb (ignores ccnd): fall-through + branch/call targets reachable, dead after end/ret ignored
      (upload-vp rsx 40 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbrb :target 42 :cond 0)))
      (upload-vp rsx 41 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sclb :target 44 :cond 0)))
      (upload-vp rsx 42 vp-tex1)
      (upload-vp rsx 43 vp-tex0)
      (upload-vp rsx 44 vp-sub-ret2)
      (upload-vp rsx 45 vp-tex3)
      (let ((h-stat (isel:rsxgrv-vp-hash (rsx-program rsx) 40 65536)))
        (chk "static-sbrb-sclb-units" (= (isel:rsx-vp-units (rsx-program rsx) 40) 6))
        (upload-vp rsx 43 vp-end2)
        (upload-vp rsx 45 vp-end2)
        (chk "static-sbrb-sclb-dead-ignored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 40 65536) h-stat))
        (upload-vp rsx 44 vp-end2)
        (chk "static-sclb-target-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 40 65536) h-stat)))

      ;; 7c. Backward branch cycles (conditional & unconditional): terminate cleanly without infinite loop
      (upload-vp rsx 50 vp-noop)
      (upload-vp rsx 51 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 50 :cond 2)))
      (upload-vp rsx 52 vp-tex1)
      (upload-vp rsx 53 vp-tex2)
      (chk "back-branch-cond-units" (= (isel:rsx-vp-units (rsx-program rsx) 50) 2))
      (upload-vp rsx 54 vp-tex2-loop)
      (upload-vp rsx 55 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 54 :cond 7)))
      (upload-vp rsx 56 vp-tex3)
      (let ((h-loop (isel:rsxgrv-vp-hash (rsx-program rsx) 54 65536)))
        (chk "back-branch-uncond-units" (= (isel:rsx-vp-units (rsx-program rsx) 54) 4))
        (upload-vp rsx 56 vp-end2)
        (chk "back-branch-dead-ignored" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 54 65536) h-loop))
        (upload-vp rsx 54 vp-noop)
        (chk "back-branch-loop-body-diff" (/= (isel:rsxgrv-vp-hash (rsx-program rsx) 54 65536) h-loop)))

      ;; 7d. end=1 on branch: neither fall-through nor branch target is reachable
      (upload-vp rsx 60 (insn->words (isa.rsx::vp-assemble :sca 'isa.rsx::sbri :target 62 :cond 7 :end t)))
      (upload-vp rsx 61 vp-tex1)
      (upload-vp rsx 62 vp-tex2)
      (let ((h-end (isel:rsxgrv-vp-hash (rsx-program rsx) 60 65536)))
        (chk "end-on-branch-units-0" (= (isel:rsx-vp-units (rsx-program rsx) 60) 0))
        (upload-vp rsx 61 vp-end2)
        (upload-vp rsx 62 vp-end2)
        (chk "end-on-branch-ignores-target-and-next" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 60 65536) h-end)))

      ;; 7e. start >= 544: empty reachable set, units=0, hash invariant to program changes
      (upload-vp rsx 543 vp-tex1)
      (let ((h-oob (isel:rsxgrv-vp-hash (rsx-program rsx) 544 65536)))
        (chk "start-544-units-0" (= (isel:rsx-vp-units (rsx-program rsx) 544) 0))
        (chk "start-600-units-0" (= (isel:rsx-vp-units (rsx-program rsx) 600) 0))
        (upload-vp rsx 0 vp-tex3)
        (upload-vp rsx 543 vp-end2)
        (chk "start-544-hash-invariant" (= (isel:rsxgrv-vp-hash (rsx-program rsx) 544 65536) h-oob)))))
  (present-close)
  (format t "present_vpcache: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "present_vpcache failed")))

(main)
