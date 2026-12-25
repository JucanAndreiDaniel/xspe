;;;; passplan.lisp - tests for the declarative GPU render-pass & barrier DAG planner (src/core/passplan.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Covers:
;;;;   1. Exact hazard DAG preservation (RAW, WAR, WAW) and disjoint byte-range non-aliasing
;;;;   2. Non-adjacent compatible RenderPass fusion (multi-pass compositing workload)
;;;;   3. Prerequisite hoisting (avoiding mid-pass splits around independent dispatches/copies)
;;;;   4. Dead-code elimination (dead clear, dead fill, dead write-back, opaque overwrite -> :load-dont-care,
;;;;      and masked clear preservation)
;;;;   5. Minimal surgical barrier set cover vs naive blanket sync (across :vk, :rdna, :adreno)
;;;;   6. Same core:gfx graph (including gfx-state->pass-op) planned on :vk, :vk-tbdr, :rdna (IMR), :adreno (TBDR)
;;;;      and a split-only host: :tile-read vs :pixel-interlock vs pass-split, engine selection, async overlap
;;;;   7. Formal verifier PASSPLAN-VERIFY passing on every generated plan and catching 7 classes of broken plans

(in-package :core)

(defun pp-assert (cond msg &rest args)
  (unless cond
    (error "passplan test failed: ~?" msg args)))

(defun pp-check-ok (label ops plan &key (live-outs nil live-outs-p) transient)
  (let ((r (if live-outs-p
               (passplan-verify ops plan :live-outs live-outs :transient transient)
               (passplan-verify ops plan :transient transient))))
    (pp-assert (eq (car r) :ok) "~A: verify failed: ~S" label r)
    r))

(defun pp-step-att (step res)
  (find res (getf step :attachments) :key (lambda (a) (getf a :res)) :test #'equal))

(defun pp-find-pass-with-op (plan op-id)
  (find-if (lambda (s)
             (and (eq (getf s :kind) :render-pass)
                  (member op-id (getf s :op-ids))))
           (getf plan :steps)))

(defun pp-find-step-with-op (plan op-id)
  (find-if (lambda (s) (member op-id (getf s :op-ids))) (getf plan :steps)))

;; ================================================================================================
;; 1. Hazard DAG preservation (RAW, WAR, WAW) and disjoint byte-range non-aliasing
;; ================================================================================================
(format t "=== 1. Hazard DAG & byte-range aliasing ===~%")
(let* ((ops (list
              (gfx->pass-op 'copy :id 1 :src '(:host-buf :offset 0 :size 256)
                            :dst '(:vbo :offset 0 :size 256) :label "upload-vbo-lo")
              ;; disjoint byte range on :vbo [256, 512): must NOT conflict with op 1
              (gfx->pass-op 'copy :id 2 :src '(:host-buf :offset 256 :size 256)
                            :dst '(:vbo :offset 256 :size 256) :label "upload-vbo-hi")
              ;; RAW on :vbo [0, 256) (copy -> vertex) and writes :rt0
              (gfx->pass-op 'draw :id 3 :targets '(:rt0)
                            :vertex-buffers '((:vbo :offset 0 :size 256))
                            :full-overwrite t :label "draw-lo")
              ;; WAR on :vbo [0, 256) (vertex -> copy)
              (gfx->pass-op 'copy :id 4 :src '(:host-buf :offset 512 :size 256)
                            :dst '(:vbo :offset 0 :size 256) :label "overwrite-vbo-lo")
              ;; WAW on :rt0 (draw-lo -> draw-over)
              (gfx->pass-op 'draw :id 5 :targets '(:rt0)
                            :vertex-buffers '((:vbo :offset 256 :size 256))
                            :label "draw-hi")
              (gfx->pass-op 'flip :id 6 :src :rt0 :label "present")))
       (edges (passplan-dag ops)))
  ;; No edge between disjoint ranges op 1 and op 2
  (pp-assert (not (find-if (lambda (e) (and (= (pe-from e) 1) (= (pe-to e) 2))) edges))
             "disjoint byte ranges [0,256) and [256,512) must not create a hazard edge")
  ;; RAW 1 -> 3, WAR 3 -> 4, RAW 2 -> 5, WAW 3 -> 5, RAW 5 -> 6
  (pp-assert (find-if (lambda (e) (and (= (pe-from e) 1) (= (pe-to e) 3) (eq (pe-kind e) :raw))) edges)
             "expected RAW edge 1 -> 3")
  (pp-assert (find-if (lambda (e) (and (= (pe-from e) 3) (= (pe-to e) 4) (eq (pe-kind e) :war))) edges)
             "expected WAR edge 3 -> 4")
  (pp-assert (find-if (lambda (e) (and (= (pe-from e) 2) (= (pe-to e) 5) (eq (pe-kind e) :raw))) edges)
             "expected RAW edge 2 -> 5")
  (pp-assert (find-if (lambda (e) (and (= (pe-from e) 3) (= (pe-to e) 5) (eq (pe-kind e) :raw))) edges)
             "expected RAW edge 3 -> 5 on :rt0")
  (dolist (host '(:vk :rdna :adreno))
    (let ((plan (passplan-solve host ops)))
      (pp-check-ok (format nil "test1 ~A" host) ops plan)
      (format t "  ~(~A~): passes ~D -> ~D, cost ~D (naive ~D)~%"
              host (getf plan :naive-render-pass-count) (getf plan :render-pass-count)
              (getf (getf plan :cost) :total) (getf (getf plan :naive-cost) :total)))))

;; ================================================================================================
;; 2. Non-adjacent compatible RenderPass fusion (multi-pass compositing workload)
;; ================================================================================================
(format t "=== 2. Non-adjacent RenderPass fusion (compositing workload) ===~%")
(let ((ops (list
             ;; Pass A part 1 (RT_A + DEPTH_A)
             (gfx->pass-op 'clear :id 1 :targets '(:rt-a) :label "clear-a")
             (gfx->pass-op 'clear :id 2 :depth :depth-a :label "clear-depth-a")
             (gfx->pass-op 'draw  :id 3 :targets '(:rt-a) :depth :depth-a :label "draw-a1")
             ;; Interleaved Pass B part 1 (RT_B, independent of A)
             (gfx->pass-op 'clear :id 4 :targets '(:rt-b) :label "clear-b")
             (gfx->pass-op 'draw  :id 5 :targets '(:rt-b) :label "draw-b1")
             ;; Non-adjacent Pass A part 2 (shares RT_A + DEPTH_A with op 3!)
             (gfx->pass-op 'draw  :id 6 :targets '(:rt-a) :depth :depth-a :label "draw-a2")
             ;; Independent LUT upload needed by final composite
             (gfx->pass-op 'copy  :id 7 :src :lut-staging :dst :lut-tex :label "upload-lut")
             ;; Non-adjacent Pass B part 2 (shares RT_B with op 5!)
             (gfx->pass-op 'draw  :id 8 :targets '(:rt-b) :label "draw-b2")
             ;; Final composite reading RT_A, RT_B and LUT_TEX
             (gfx->pass-op 'clear :id 9 :targets '(:rt-final) :label "clear-final")
             (gfx->pass-op 'draw  :id 10 :targets '(:rt-final)
                           :textures '(:rt-a :rt-b :lut-tex) :label "composite")
             (gfx->pass-op 'flip  :id 11 :src :rt-final :label "present"))))
  (dolist (host '(:adreno :rdna :vk))
    (let ((plan (passplan-solve host ops)))
      (pp-check-ok (format nil "compositing ~A" host) ops plan)
      ;; Naive had >= 5 render passes; fused plan must have exactly 3!
      (pp-assert (> (getf plan :naive-render-pass-count) 3)
                 "expected naive pass count > 3, got ~D" (getf plan :naive-render-pass-count))
      (pp-assert (= (getf plan :render-pass-count) 3)
                 "~A: expected 3 fused render passes, got ~D" host (getf plan :render-pass-count))
      ;; Op 3 and Op 6 must be fused into the same render pass with :load-clear and DEPTH_A :store-dont-care
      (let* ((pa (pp-find-pass-with-op plan 3))
             (pa2 (pp-find-pass-with-op plan 6))
             (att-a (pp-step-att pa :rt-a))
             (att-d (pp-step-att pa :depth-a)))
        (pp-assert (eq pa pa2) "~A: non-adjacent draws 3 and 6 must fuse into one pass" host)
        (pp-assert (eq (getf att-a :load-op) :load-clear) "~A: :rt-a should use :load-clear" host)
        (pp-assert (eq (getf att-a :store-op) :store-ram) "~A: :rt-a is read later, must use :store-ram" host)
        (pp-assert (eq (getf att-d :load-op) :load-clear) "~A: :depth-a should use :load-clear" host)
        (pp-assert (eq (getf att-d :store-op) :store-dont-care)
                   "~A: unread :depth-a must elide store (:store-dont-care)" host))
      ;; Op 5 and Op 8 must be fused into one pass, with :rt-b :load-clear / :store-ram
      (let* ((pb (pp-find-pass-with-op plan 5))
             (pb2 (pp-find-pass-with-op plan 8))
             (att-b (pp-step-att pb :rt-b)))
        (pp-assert (eq pb pb2) "~A: non-adjacent draws 5 and 8 must fuse into one pass" host)
        (pp-assert (eq (getf att-b :load-op) :load-clear) "~A: :rt-b should use :load-clear" host)
        (pp-assert (eq (getf att-b :store-op) :store-ram) "~A: :rt-b is read by composite, must use :store-ram" host))
      ;; Engine check for op 7 (:copy)
      (let ((s7 (pp-find-step-with-op plan 7)))
        (ecase host
          (:adreno (pp-assert (eq (getf s7 :engine) :2d) "adreno: copy should run on :2d"))
          (:rdna   (pp-assert (eq (getf s7 :engine) :copy) "rdna: copy should run on :copy")
                   (pp-assert (getf plan :async-groups) "rdna: copy should overlap asynchronously"))
          (:vk     (pp-assert (eq (getf s7 :engine) :copy) "vk: copy should run on :copy")
                   (pp-assert (getf plan :async-groups) "vk: copy should overlap asynchronously"))))
      ;; Total cost strictly lower than naive baseline
      (pp-assert (< (getf (getf plan :cost) :total) (getf (getf plan :naive-cost) :total))
                 "~A: optimized cost must beat naive cost" host)
      (passplan-report plan ops))))

;; ================================================================================================
;; 3. Prerequisite hoisting (avoiding mid-pass split)
;; ================================================================================================
(format t "=== 3. Prerequisite hoisting ===~%")
(let ((ops (list
             (gfx->pass-op 'clear    :id 1 :targets '(:rt-main) :label "clear-main")
             (gfx->pass-op 'draw     :id 2 :targets '(:rt-main) :label "draw-base")
             ;; Independent compute dispatch whose output is read by draw-overlay
             (gfx->pass-op 'dispatch :id 3 :src :particles-in :dst :particles-out :full-overwrite t :label "sim")
             (gfx->pass-op 'draw     :id 4 :targets '(:rt-main) :buffers '(:particles-out) :label "draw-overlay")
             (gfx->pass-op 'flip     :id 5 :src :rt-main :label "present"))))
  (dolist (host '(:adreno :rdna :vk))
    (let ((plan (passplan-solve host ops)))
      (pp-check-ok (format nil "hoist ~A" host) ops plan)
      ;; Dispatch 3 is hoisted ahead of Pass(RT_MAIN) so 1, 2, 4 fuse into 1 render pass!
      (pp-assert (= (getf plan :render-pass-count) 1)
                 "~A: hoisting dispatch 3 should yield 1 fused render pass, got ~D"
                 host (getf plan :render-pass-count))
      (let ((s3 (pp-find-step-with-op plan 3))
            (sp (pp-find-pass-with-op plan 2)))
        (pp-assert (< (getf s3 :id) (getf sp :id))
                   "~A: dispatch 3 must be hoisted before render pass" host))
      (format t "  ~(~A~): passes ~D -> ~D, cost ~D (naive ~D)~%"
              host (getf plan :naive-render-pass-count) (getf plan :render-pass-count)
              (getf (getf plan :cost) :total) (getf (getf plan :naive-cost) :total)))))

;; ================================================================================================
;; 4. Dead-code elimination (dead clear, dead fill, dead write-back, opaque overwrite)
;; ================================================================================================
(format t "=== 4. Dead-code elimination & masked clear preservation ===~%")
(let ((ops (list
             ;; Op 1: dead clear post-dominated by op 2
             (gfx->pass-op 'clear :id 1 :targets '(:rt0) :label "dead-clear-rt0")
             ;; Op 2: live clear read by masked clear (op 3) and partial draw (op 4)
             (gfx->pass-op 'clear :id 2 :targets '(:rt0) :label "live-clear-rt0")
             ;; Op 3: masked clear (NOT full-overwrite -> must NOT eliminate op 2)
             (gfx->pass-op 'clear-masked :id 3 :targets '(:rt0) :label "masked-clear")
             ;; Op 4: draw on :rt0
             (gfx->pass-op 'draw :id 4 :targets '(:rt0) :label "draw-rt0")
             ;; Op 5: dead clear on :rt1 post-dominated by full-overwrite opaque draw (op 6)
             (gfx->pass-op 'clear :id 5 :targets '(:rt1) :label "dead-clear-rt1")
             (gfx->pass-op 'draw :id 6 :targets '(:rt1) :full-overwrite t :label "opaque-fullscreen-rt1")
             ;; Op 7: dead fill post-dominated by op 8
             (gfx->pass-op 'fill :id 7 :dst :scratch :label "dead-fill")
             (gfx->pass-op 'fill :id 8 :dst :scratch :label "live-fill")
             ;; Op 9: compute reads :scratch and :rt1, writes :out
             (gfx->pass-op 'dispatch :id 9 :textures '(:rt1) :src :scratch :dst :out :full-overwrite t :label "post")
             ;; Op 10: dead write-back post-dominated by op 11 full-overwrite on :host-out
             (gfx->pass-op 'write-back :id 10 :src :out :dst :host-out :label "dead-wb")
             (gfx->pass-op 'write-back :id 11 :src :rt0 :dst :host-out :label "live-wb")
             ;; Op 12: flip :rt0
             (gfx->pass-op 'flip :id 12 :src :rt0 :label "present"))))
  (let* ((plan (passplan-solve :adreno ops))
         (elim-ids (mapcar (lambda (e) (getf e :id)) (getf plan :eliminated-ops))))
    (pp-check-ok "dce" ops plan)
    ;; Dead ops 1, 5, 7, 10 MUST be eliminated; live ops 2, 3, 8, 11 MUST survive!
    (dolist (id '(1 5 7 10))
      (pp-assert (member id elim-ids) "expected op ~D to be eliminated by DCE (got ~S)" id elim-ids))
    (dolist (id '(2 3 4 6 8 9 11 12))
      (pp-assert (not (member id elim-ids)) "live op ~D must NOT be eliminated" id))
    ;; Op 6 (:rt1 opaque full-overwrite) must get :load-dont-care!
    (let* ((p6 (pp-find-pass-with-op plan 6))
           (att1 (pp-step-att p6 :rt1)))
      (pp-assert (eq (getf att1 :load-op) :load-dont-care)
                 "opaque full-overwrite draw 6 should get :load-dont-care, got ~S" (getf att1 :load-op)))
    ;; Op 2 (:rt0 live clear) must fold into :load-clear!
    (let* ((p2 (pp-find-pass-with-op plan 2))
           (att0 (pp-step-att p2 :rt0)))
      (pp-assert (eq (getf att0 :load-op) :load-clear)
                 "live clear 2 should fold into :load-clear, got ~S" (getf att0 :load-op)))
    (passplan-report plan ops)))

;; ================================================================================================
;; 5. Minimal surgical barrier cover DP vs naive blanket sync
;; ================================================================================================
(format t "=== 5. Exact minimum-cost surgical barrier cover ===~%")
(let ((m-ct (core::passplan-domains-mask '(:color :texture)))
      (m-multi (core::passplan-domains-mask '(:color :depth :shader :texture))))
  (let ((vk-ct (passplan-barrier-cover :vk m-ct))
        (rdna-ct (passplan-barrier-cover :rdna m-ct))
        (rdna-m (passplan-barrier-cover :rdna m-multi))
        (adr-ct (passplan-barrier-cover :adreno m-ct)))
    ;; Vulkan picks combined :vk-barrier-color-tex (24 < 16+14=30 < 120)
    (pp-assert (equal (getf vk-ct :primitives) '(:vk-barrier-color-tex))
               "vk color+tex expected (:vk-barrier-color-tex), got ~S" vk-ct)
    (pp-assert (= (getf vk-ct :cost) 24) "vk color+tex expected cost 24")
    ;; RDNA picks surgical pair for color+tex (16+10=26 < 32 < 140), and GL2 for 4 domains (32 < 54 < 140)
    (pp-assert (= (getf rdna-ct :cost) 26) "rdna color+tex expected cost 26, got ~S" rdna-ct)
    (pp-assert (not (member :rdna-wait-for-idle (getf rdna-ct :primitives))) "rdna must not emit wait-for-idle")
    (pp-assert (equal (getf rdna-m :primitives) '(:rdna-acquire-gl2))
               "rdna 4-domain expected (:rdna-acquire-gl2), got ~S" rdna-m)
    (pp-assert (= (getf rdna-m :cost) 32) "rdna 4-domain expected cost 32")
    ;; Adreno picks surgical CCU color flush + UCHE tex inv (22+12=34 << 180 wait-for-idle)
    (pp-assert (= (getf adr-ct :cost) 34) "adreno color+tex expected cost 34, got ~S" adr-ct)
    (pp-assert (not (member :adreno-wait-for-idle (getf adr-ct :primitives))) "adreno must not emit wait-for-idle")
    (format t "  vk     color+tex: ~S (cost ~D vs blanket 120)~%" (getf vk-ct :primitives) (getf vk-ct :cost))
    (format t "  rdna   color+tex: ~S (cost ~D vs blanket 140)~%" (getf rdna-ct :primitives) (getf rdna-ct :cost))
    (format t "  rdna   4-domains: ~S (cost ~D vs blanket 140)~%" (getf rdna-m :primitives) (getf rdna-m :cost))
    (format t "  adreno color+tex: ~S (cost ~D vs blanket 180)~%" (getf adr-ct :primitives) (getf adr-ct :cost))))

;; ================================================================================================
;; 6. Same core:gfx graph (using live core:gfx state) across :adreno, :vk-tbdr, :rdna, :vk, :split-only
;; ================================================================================================
(format t "=== 6. Cross-architecture planning (TBDR vs IMR vs split-only) ===~%")
;; Declare a split-only host with neither :tile-read nor :pixel-interlock
(define-pass-host :split-only
  :architecture :imr
  :engines ((:graphics :ops (:draw :draw-indirect :clear :clear-masked :resolve :flip) :base-cost 4 :switch-cost 10)
            (:compute  :ops (:dispatch :dispatch-indirect :copy :fill :write-back) :base-cost 4 :switch-cost 10)
            (:copy     :ops (:copy :fill :write-back) :base-cost 3 :switch-cost 8))
  :pass-cost (:begin 25 :end 25 :load-ram 30 :store-ram 30 :load-clear 5
              :tile-read nil :pixel-interlock nil)
  :barriers ((:b-color  :cost 15 :domains (:color))
             (:b-depth  :cost 15 :domains (:depth))
             (:b-tex    :cost 12 :domains (:texture))
             (:b-shader :cost 14 :domains (:shader))
             (:b-vtx    :cost 10 :domains (:vertex))
             (:b-copy   :cost 12 :domains (:copy))
             (:b-host   :cost 24 :domains (:host))
             (:b-all    :cost 100 :domains (:all))))

(let* ((st (make-gfx))
       (rt-addr #x100000)
       (depth-addr #x200000)
       (vbo-addr #x300000))
  ;; Configure live core:gfx state for base draw -> programmable-blend feedback draw -> flip
  (setf (gfx-color-target-count st) 1
        (aref (gfx-attachment-address st) 0) rt-addr
        (gfx-depth-attachment-address st) depth-addr
        (gfx-depth-test st) 1
        (gfx-depth-write st) 1
        (aref (gfx-vertex-buffer-address st) 0) vbo-addr
        (aref (gfx-vertex-buffer-size st) 0) 4096)
  (let ((op-clear (gfx-state->pass-op st 'clear :id 1 :label "gfx-clear"))
        (op-draw1 (gfx-state->pass-op st 'draw  :id 2 :label "gfx-base-draw")))
    ;; Enable on-target programmable blend / attachment read in core:gfx state!
    (setf (aref (gfx-attachment-read st) 0) 1)
    (let ((op-pblend (gfx-state->pass-op st 'draw :id 3 :label "gfx-pblend-draw")))
      (setf (gfx-flip-address st) rt-addr)
      (let* ((op-copy  (gfx->pass-op 'copy :id 4 :src :tex-src :dst :tex-dst :label "async-upload"))
             (op-comp  (gfx->pass-op 'dispatch :id 5 :src :sim-in :dst :sim-out :full-overwrite t :label "async-sim"))
             (op-flip  (gfx-state->pass-op st 'flip :id 6 :label "gfx-flip"))
             (ops (list op-clear op-draw1 op-pblend op-copy op-comp op-flip)))
        (pp-assert (po-programmable-blend op-pblend)
                   "gfx-state->pass-op must detect programmable-blend from (gs attachment 0 read)")
        (dolist (host '(:adreno :vk-tbdr :rdna :vk :split-only))
          (let* ((plan (passplan-solve host ops :live-outs (list rt-addr :tex-dst :sim-out)))
                 (p2 (pp-find-pass-with-op plan 2))
                 (p3 (pp-find-pass-with-op plan 3))
                 (syncs (getf p3 :in-pass-syncs))
                 (mech (and syncs (getf (car syncs) :mechanism)))
                 (s4 (pp-find-step-with-op plan 4)))
            (pp-check-ok (format nil "xarch ~A" host) ops plan :live-outs (list rt-addr :tex-dst :sim-out))
            (ecase host
              (:adreno
               (pp-assert (eq p2 p3) "adreno: programmable blend must stay in 1 GMEM pass")
               (pp-assert (eq mech :tile-read) "adreno: expected :tile-read, got ~S" mech)
               (pp-assert (eq (getf s4 :engine) :2d) "adreno: copy must use :2d engine")
               (pp-assert (null (getf plan :async-groups)) "adreno: sequential ring has no async overlap"))
              (:vk-tbdr
               (pp-assert (eq p2 p3) "vk-tbdr: programmable blend must stay in 1 pass")
               (pp-assert (eq mech :tile-read) "vk-tbdr: expected :tile-read, got ~S" mech)
               (pp-assert (eq (getf s4 :engine) :copy) "vk-tbdr: copy must use :copy engine")
               (pp-assert (getf plan :async-groups) "vk-tbdr: copy overlaps asynchronously"))
              (:rdna
               (pp-assert (eq p2 p3) "rdna: programmable blend must stay in 1 pass")
               (pp-assert (eq mech :pixel-interlock) "rdna: expected :pixel-interlock, got ~S" mech)
               (pp-assert (eq (getf s4 :engine) :copy) "rdna: copy must use :copy (SDMA) engine")
               (pp-assert (getf plan :async-groups) "rdna: graphics+compute+copy must overlap asynchronously"))
              (:vk
               (pp-assert (eq p2 p3) "vk: programmable blend must stay in 1 pass")
               (pp-assert (eq mech :pixel-interlock) "vk: expected :pixel-interlock, got ~S" mech)
               (pp-assert (eq (getf s4 :engine) :copy) "vk: copy must use :copy engine")
               (pp-assert (getf plan :async-groups) "vk: copy must overlap asynchronously"))
              (:split-only
               (pp-assert (not (eq p2 p3)) "split-only: must split programmable blend into 2 passes")
               (pp-assert (= (getf plan :render-pass-count) 2) "split-only: expected 2 passes")))
            (format t "  ~(~A~) (~(~A~)): passes ~D, pblend ~(~A~), copy-eng ~(~A~), async-groups ~D, cost ~D (naive ~D)~%"
                    host (getf plan :architecture) (getf plan :render-pass-count)
                    (or mech :pass-split) (getf s4 :engine) (length (getf plan :async-groups))
                    (getf (getf plan :cost) :total) (getf (getf plan :naive-cost) :total))))))))

;; ================================================================================================
;; 7. Formal verifier negative tests (must catch every class of broken plan!)
;; ================================================================================================
(format t "=== 7. Formal verifier negative tests ===~%")
(let* ((ops (list
              (gfx->pass-op 'clear :id 1 :targets '(:rt-a) :label "clear-a")
              (gfx->pass-op 'draw  :id 2 :targets '(:rt-a) :label "draw-a")
              (gfx->pass-op 'draw  :id 3 :targets '(:rt-a) :programmable-blend t :label "pblend-a")
              (gfx->pass-op 'clear :id 4 :targets '(:rt-b) :label "clear-b")
              (gfx->pass-op 'draw  :id 5 :targets '(:rt-b) :textures '(:rt-a) :label "sample-a")
              (gfx->pass-op 'flip  :id 6 :src :rt-b :label "present")))
       (good (passplan-solve :rdna ops)))
  (pp-check-ok "neg-baseline" ops good)

  ;; A. Missing barrier: strip :barriers from GOOD
  (let* ((bad (copy-list good)))
    (setf (getf bad :barriers) nil)
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :missing-barrier))
                 "expected :missing-barrier, got ~S" v)
      (format t "  caught missing barrier: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; B. Reordered RAW hazard: swap pass 1 and pass 2 in :steps
  (let* ((bad (copy-list good))
         (st (copy-list (getf good :steps))))
    (setf (getf bad :steps) (list (second st) (first st) (third st)))
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :hazard-reordered))
                 "expected :hazard-reordered (RAW), got ~S" v)
      (format t "  caught RAW reorder: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; C. Reordered WAW hazard on two writes to same resource
  (let* ((waw-ops (list
                    (gfx->pass-op 'fill :id 1 :dst :buf :full-overwrite t :label "w1")
                    (gfx->pass-op 'draw :id 2 :targets '(:buf) :full-overwrite t :label "w2")
                    (gfx->pass-op 'flip :id 3 :src :buf :label "present")))
         (s1 (list :kind :op :id 1 :engine :graphics :op (second waw-ops) :op-ids '(2)))
         (s2 (list :kind :op :id 2 :engine :copy :op (first waw-ops) :op-ids '(1)))
         (s3 (list :kind :op :id 3 :engine :graphics :op (third waw-ops) :op-ids '(3)))
         (bad (list :host :rdna :steps (list s1 s2 s3) :barriers nil)))
    (let ((v (passplan-verify waw-ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :hazard-reordered))
                 "expected :hazard-reordered (WAW), got ~S" v)
      (format t "  caught WAW reorder: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; D. Wrongly eliminated live write: drop op 2 from pass 1
  (let* ((bad (copy-list good))
         (s0 (copy-list (first (getf good :steps)))))
    (setf (getf s0 :ops) (remove 2 (getf s0 :ops) :key #'po-id)
          (getf s0 :op-ids) (remove 2 (getf s0 :op-ids))
          (getf bad :steps) (cons s0 (cdr (getf good :steps))))
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :live-write-eliminated))
                 "expected :live-write-eliminated, got ~S" v)
      (format t "  caught live write drop: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; E. Missing in-pass programmable-blend sync: strip :in-pass-syncs from pass 1
  (let* ((bad (copy-list good))
         (s0 (copy-list (first (getf good :steps)))))
    (setf (getf s0 :in-pass-syncs) nil
          (getf bad :steps) (cons s0 (cdr (getf good :steps))))
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :missing-in-pass-sync))
                 "expected :missing-in-pass-sync, got ~S" v)
      (format t "  caught missing pblend sync: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; F. Unsafe :store-dont-care on live :rt-a in pass 1
  (let* ((bad (copy-list good))
         (s0 (copy-list (first (getf good :steps))))
         (att0 (copy-list (first (getf s0 :attachments)))))
    (setf (getf att0 :store-op) :store-dont-care
          (getf s0 :attachments) (cons att0 (cdr (getf s0 :attachments)))
          (getf bad :steps) (cons s0 (cdr (getf good :steps))))
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :unsafe-store-dont-care))
                 "expected :unsafe-store-dont-care, got ~S" v)
      (format t "  caught unsafe store-dont-care: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail))))

  ;; G. Unsafe async overlap claiming dependent pass 1 and pass 2 overlap
  (let* ((bad (copy-list good)))
    (setf (getf bad :async-groups)
          (list (list (list :step 1 :engine :graphics :op-ids '(1 2 3))
                      (list :step 2 :engine :compute  :op-ids '(4 5)))))
    (let ((v (passplan-verify ops bad)))
      (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :unsafe-async-overlap))
                 "expected :unsafe-async-overlap, got ~S" v)
      (format t "  caught unsafe async overlap: ~(~A~) - ~A~%" (getf (cdr v) :kind) (getf (cdr v) :detail)))))

;;; =================================================================================================
;;; 8. Compile-time presenter query macros (zero run-time cost in lowered C99)
;;; =================================================================================================

(format t "=== 8. compile-time presenter macros ===~%")
(let ((vk-fold (passplan-fold-clear-p :vk))
      (vk-defer (passplan-defer-clear-p :vk))
      (rdna-defer (passplan-defer-clear-p :rdna))
      (rdna-tiles (passplan-disjoint-tiles-parallel-p :rdna))
      (adreno-defer (passplan-defer-clear-p :adreno))
      (vk-col (passplan-barrier-bits :vk (:color)
                ((:vk-barrier-color . 1) (:vk-barrier-color-tex . 1) (:vk-barrier-all . 7))))
      (vk-cd (passplan-barrier-bits :vk (:color :depth)
               ((:vk-barrier-color . 1) (:vk-barrier-depth . 2) (:vk-barrier-all . 7))))
      (rdna-sh (passplan-barrier-bits :rdna (:shader)
                 ((:rdna-acquire-gl0-shader . 1) (:rdna-acquire-gl2 . 2) (:rdna-wait-for-idle . 7))))
      (rdna-cd (passplan-barrier-bits :rdna (:color :depth)
                 ((:rdna-event-cb-flush . 1) (:rdna-event-db-flush . 2) (:rdna-acquire-gl2 . 3) (:rdna-wait-for-idle . 7))))
      (adreno-cd (passplan-barrier-bits :adreno (:color :depth)
                   ((:adreno-ccu-flush-color . 1) (:adreno-ccu-flush-depth . 2) (:adreno-wait-for-idle . 15)))))
  (pp-assert (= vk-fold 1) "vk fold-clear should be 1")
  (pp-assert (= vk-defer 1) "vk defer-clear should be 1")
  (pp-assert (= rdna-defer 1) "rdna defer-clear should be 1")
  (pp-assert (= rdna-tiles 1) "rdna disjoint-tiles-parallel should be 1")
  (pp-assert (= adreno-defer 1) "adreno defer-clear should be 1")
  (pp-assert (= vk-col 1) "vk color barrier mask should be 1, got ~D" vk-col)
  (pp-assert (= vk-cd 3) "vk color+depth barrier mask should be 3, got ~D" vk-cd)
  (pp-assert (= rdna-sh 1) "rdna shader barrier mask should be 1, got ~D" rdna-sh)
  (pp-assert (= rdna-cd 3) "rdna color+depth barrier mask should be 3, got ~D" rdna-cd)
  (pp-assert (= adreno-cd 3) "adreno color+depth barrier mask should be 3, got ~D" adreno-cd)
  (format t "  vk fold=~D defer=~D col=~D col+depth=~D | rdna defer=~D tiles=~D sh=~D cd=~D | adreno defer=~D cd=~D~%"
          vk-fold vk-defer vk-col vk-cd rdna-defer rdna-tiles rdna-sh rdna-cd adreno-defer adreno-cd))

;;; =================================================================================================
;;; 9. Heterogeneous CPU/GPU placement: discrete PCIe (:rdna) vs unified memory (:rdna-apu) vs :cpu
;;; =================================================================================================

(format t "=== 9. Heterogeneous CPU/GPU placement (discrete vs unified) ===~%")
(let* (;; Tiny 16x16 host-resident HUD pass + heavy 512x512 3D pass in one frame
       (mixed-ops (list
                    (gfx->pass-op 'clear :id 1 :targets '(:hud) :items 256 :bytes 1024
                                  :residency '((:hud . :host)) :label "clear-hud")
                    (gfx->pass-op 'draw  :id 2 :targets '(:hud) :items 512 :bytes 1024
                                  :label "draw-hud")
                    (gfx->pass-op 'clear :id 3 :targets '(:scene) :items 262144 :bytes 1048576
                                  :label "clear-scene")
                    (gfx->pass-op 'draw  :id 4 :targets '(:scene) :items 1000000 :bytes 1048576
                                  :label "draw-scene")))
       (p-rdna (passplan-solve :rdna mixed-ops
                               :initial-residency '((:hud . :host))
                               :final-residency '((:hud . :host) (:scene . :device))))
       (p-cpu  (passplan-solve :cpu mixed-ops)))
  (pp-check-ok "hetero-rdna" mixed-ops p-rdna)
  (pp-check-ok "hetero-cpu"  mixed-ops p-cpu)
  (let ((e1 (getf (find 1 (getf p-rdna :placement) :key (lambda (x) (getf x :id))) :engine))
        (e2 (getf (find 2 (getf p-rdna :placement) :key (lambda (x) (getf x :id))) :engine))
        (e3 (getf (find 3 (getf p-rdna :placement) :key (lambda (x) (getf x :id))) :engine))
        (e4 (getf (find 4 (getf p-rdna :placement) :key (lambda (x) (getf x :id))) :engine)))
    (pp-assert (and (eq e1 :cpu) (eq e2 :cpu))
               "discrete :rdna must keep tiny host-resident HUD pass on :cpu, got ~S/~S" e1 e2)
    (pp-assert (and (eq e3 :graphics) (eq e4 :graphics))
               "discrete :rdna must place heavy 512x512 scene on :graphics, got ~S/~S" e3 e4)
    (format t "  rdna hybrid split: hud=(~(~A~),~(~A~)) scene=(~(~A~),~(~A~))~%" e1 e2 e3 e4))
  ;; Discrete PCIe vs unified memory divergence on a medium host->host draw (16x16 x 2 tris = 512 items)
  (let* ((med-ops (list (gfx->pass-op 'draw :id 1 :targets '(:tmp) :items 512 :bytes 1024
                                      :residency '((:tmp . :host)) :label "med-draw")))
         (p-disc (passplan-solve :rdna med-ops
                                 :initial-residency '((:tmp . :host))
                                 :final-residency '((:tmp . :host))))
         (p-apu  (passplan-solve :rdna-apu med-ops
                                 :initial-residency '((:tmp . :host))
                                 :final-residency '((:tmp . :host))))
         (ed (getf (first (getf p-disc :placement)) :engine))
         (ea (getf (first (getf p-apu  :placement)) :engine)))
    (pp-check-ok "disc-med" med-ops p-disc)
    (pp-check-ok "apu-med"  med-ops p-apu)
    (pp-assert (eq ed :cpu) "discrete :rdna must keep medium host->host op on :cpu, got ~S" ed)
    (pp-assert (eq ea :graphics) "unified :rdna-apu must offload medium host->host op to :graphics, got ~S" ea)
    (format t "  discrete vs unified divergence: rdna=~(~A~) rdna-apu=~(~A~)~%" ed ea))
  ;; Cross-domain RAW chain emits an explicit verified :transfer (CPU prep -> GPU heavy draw)
  (let* ((chain-ops (list (gfx->pass-op 'fill :id 1 :dst :vbuf :items 256 :bytes 4096
                                        :full-overwrite t :label "cpu-prep")
                          (gfx->pass-op 'draw :id 2 :targets '(:fb) :vertex-buffers '(:vbuf)
                                        :items 500000 :bytes 4096 :label "gpu-draw")))
         (p-chain (passplan-solve :rdna chain-ops
                                  :initial-residency '((:vbuf . :host))
                                  :final-residency '((:fb . :device)))))
    (pp-check-ok "cross-mem-chain" chain-ops p-chain)
    (pp-assert (eq (getf (find 1 (getf p-chain :placement) :key (lambda (x) (getf x :id))) :engine) :cpu)
               "small prep fill must run on :cpu")
    (pp-assert (eq (getf (find 2 (getf p-chain :placement) :key (lambda (x) (getf x :id))) :engine) :graphics)
               "heavy draw must run on :graphics")
    (pp-assert (= (length (getf p-chain :transfers)) 1)
               "expected 1 explicit :host -> :device transfer, got ~S" (getf p-chain :transfers))
    ;; Negative check: stripping :transfers must trigger :missing-transfer in passplan-verify
    (let ((bad (copy-list p-chain)))
      (setf (getf bad :transfers) nil)
      (let ((v (passplan-verify chain-ops bad)))
        (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :missing-transfer))
                   "expected :missing-transfer, got ~S" v)
        (format t "  cross-mem transfer verified; stripped caught: ~(~A~)~%" (getf (cdr v) :kind))))))

;;; =================================================================================================
;;; 10. 3-domain asymmetric topology (:ppu / :spu 256 KiB Local Store / :rsx)
;;; =================================================================================================

(format t "=== 10. 3-domain asymmetric topology (ppu / spu 256 KiB / rsx) ===~%")
(define-pass-host :cell-3dom
  :architecture :heterogeneous
  :engines ((:ppu :memory :xdr :pass-capable nil
                  :ops (:dispatch :copy :fill :clear :write-back :flip)
                  :base-cost 10 :launch-cost 0 :per-item-cost 40
                  :switch-cost 0 :async-with (:spu :rsx))
            (:spu :memory :local-store :local-capacity 262144 :pass-capable nil
                  :ops (:dispatch :copy :fill)
                  :base-cost 4 :launch-cost 4000 :per-item-cost 3
                  :switch-cost 0 :async-with (:ppu :rsx))
            (:rsx :memory :gddr3 :pass-capable t
                  :ops (:draw :clear :clear-masked :resolve :flip)
                  :base-cost 4 :launch-cost 18000 :per-item-cost 1
                  :switch-cost 10 :async-with (:ppu :spu)))
  :transfers ((:xdr         :local-store :launch 800  :per-kib 12 :domains (:host :copy))
              (:local-store :xdr         :launch 800  :per-kib 12 :domains (:host :copy))
              (:local-store :gddr3       :launch 2000 :per-kib 30 :domains (:copy :vertex))
              (:xdr         :gddr3       :launch 3000 :per-kib 40 :domains (:host :copy))
              (:gddr3       :xdr         :launch 8000 :per-kib 90 :domains (:host :copy)))
  :pass-cost (:begin 16 :end 16 :load-ram 20 :store-ram 20 :load-clear 4
              :tile-read nil :pixel-interlock nil)
  :barriers ((:cell-mfc-sync   :cost 8  :domains (:copy :shader :vertex))
             (:cell-rsx-sync   :cost 16 :domains (:color :depth :texture))
             (:cell-host-sync  :cost 20 :domains (:host))
             (:cell-all-sync   :cost 90 :domains (:all))))

(let* ((cell-ops (list
                   ;; 1: 64 KiB skinning dispatch (fits 256 KiB SPU Local Store -> :spu!)
                   (gfx->pass-op 'dispatch :id 1 :src :mesh :dst :skinned :full-overwrite t
                                 :items 20000 :bytes 65536 :label "spu-skin")
                   ;; 2: 512 KiB compute job (exceeds 256 KiB SPU Local Store -> must stay on :ppu!)
                   (gfx->pass-op 'dispatch :id 2 :src :big-in :dst :big-out :full-overwrite t
                                 :items 20000 :bytes 524288 :label "ppu-big")
                   ;; 3: raster draw reading skinned verts -> :rsx (with :local-store -> :gddr3 DMA!)
                   (gfx->pass-op 'draw :id 3 :targets '(:fb) :vertex-buffers '(:skinned)
                                 :items 200000 :bytes 65536 :label "rsx-draw")))
       (p-cell (passplan-solve :cell-3dom cell-ops
                               :initial-residency '((:mesh . :xdr) (:big-in . :xdr))
                               :final-residency '((:fb . :gddr3) (:big-out . :xdr)))))
  (pp-check-ok "cell-3dom" cell-ops p-cell)
  (let ((e1 (getf (find 1 (getf p-cell :placement) :key (lambda (x) (getf x :id))) :engine))
        (e2 (getf (find 2 (getf p-cell :placement) :key (lambda (x) (getf x :id))) :engine))
        (e3 (getf (find 3 (getf p-cell :placement) :key (lambda (x) (getf x :id))) :engine)))
    (pp-assert (eq e1 :spu) "64 KiB dispatch must route to :spu, got ~S" e1)
    (pp-assert (eq e2 :ppu) "512 KiB dispatch (>256 KiB LS cap) must route to :ppu, got ~S" e2)
    (pp-assert (eq e3 :rsx) "draw must route to :rsx, got ~S" e3)
    (pp-assert (>= (length (getf p-cell :transfers)) 1) "expected local-store -> gddr3 transfer")
    (format t "  cell-3dom placement: 64K=~(~A~) 512K=~(~A~) draw=~(~A~) transfers=~D~%"
            e1 e2 e3 (length (getf p-cell :transfers)))
    ;; Negative check: forcing 512 KiB op onto :spu must be caught as :capacity-exceeded
    (let* ((bad (copy-list p-cell))
           (st (mapcar (lambda (s)
                         (if (member 2 (getf s :op-ids))
                             (let ((c (copy-list s))) (setf (getf c :engine) :spu) c)
                             s))
                       (getf p-cell :steps))))
      (setf (getf bad :steps) st)
      (let ((v (passplan-verify cell-ops bad)))
        (pp-assert (and (eq (car v) :violation) (eq (getf (cdr v) :kind) :capacity-exceeded))
                   "expected :capacity-exceeded, got ~S" v)
        (format t "  caught capacity violation: ~(~A~)~%" (getf (cdr v) :kind))))))

;;; =================================================================================================
;;; 11. Open-ended specialised accelerators (NPU + userspace crypto) & availability fallback
;;; =================================================================================================

(format t "=== 11. Specialised accelerators (NPU / crypto) & availability fallback ===~%")
(define-pass-host :edge-accel
  :architecture :heterogeneous
  :engines ((:cpu    :memory :host :pass-capable nil
                     :ops (:draw :clear :dispatch :copy :fill :tensor :matmul :crypto-aes :crypto-sha)
                     :base-cost 10 :launch-cost 0 :per-item-cost 20
                     :op-item-cost ((:crypto-aes . 12) (:matmul . 30))
                     :switch-cost 0 :async-with (:npu :crypto :gpu))
            (:npu    :memory :npu-sram :local-capacity 4194304 :min-bytes 4096 :pass-capable nil
                     :ops (:tensor :matmul)
                     :base-cost 5 :launch-cost 20000 :per-item-cost 1
                     :switch-cost 0 :async-with (:cpu :crypto :gpu))
            (:crypto :memory :host :min-bytes 1024 :align-bytes 16 :pass-capable nil
                     :ops (:crypto-aes :crypto-sha)
                     :base-cost 4 :launch-cost 8000 :per-item-cost 1
                     :switch-cost 0 :async-with (:cpu :npu :gpu))
            (:gpu    :memory :host :pass-capable t
                     :ops (:draw :clear :dispatch :copy :fill :flip)
                     :base-cost 4 :launch-cost 16000 :per-item-cost 2
                     :switch-cost 10 :async-with (:cpu :npu :crypto)))
  :transfers ((:host     :npu-sram :launch 2000 :per-kib 10 :domains (:host :copy))
              (:npu-sram :host     :launch 2000 :per-kib 10 :domains (:host :copy)))
  :barriers ((:soc-dma-sync  :cost 10 :domains (:copy :shader))
             (:soc-host-sync :cost 14 :domains (:host))
             (:soc-all-sync  :cost 80 :domains (:all))))

(let* ((accel-ops (list
                    ;; 1: tiny 256-byte AES block -> stays on :cpu (below :min-bytes & ioctl crossover)
                    (gfx->pass-op :crypto-aes :id 1 :src :hdr :dst :hdr-dec :full-overwrite t
                                  :items 256 :bytes 256 :label "aes-small")
                    ;; 2: large 64 KiB AES payload -> dispatches to userspace :crypto engine
                    (gfx->pass-op :crypto-aes :id 2 :src :pkg :dst :pkg-dec :full-overwrite t
                                  :items 65536 :bytes 65536 :label "aes-large")
                    ;; 3: tensor matmul on decrypted buffer -> dispatches to :npu
                    (gfx->pass-op :matmul :id 3 :src :pkg-dec :dst :logits :full-overwrite t
                                  :items 16384 :bytes 65536 :label "npu-matmul")))
       (p-all (passplan-solve :edge-accel accel-ops
                              :initial-residency '((:hdr . :host) (:pkg . :host))
                              :final-residency '((:hdr-dec . :host) (:logits . :host))))
       ;; Same DAG when neither :npu nor :crypto is accessible on the machine -> clean :cpu fallback!
       (p-noacc (passplan-solve :edge-accel accel-ops
                                :available-domains '(:cpu :gpu)
                                :initial-residency '((:hdr . :host) (:pkg . :host))
                                :final-residency '((:hdr-dec . :host) (:logits . :host)))))
  (pp-check-ok "edge-all-avail" accel-ops p-all)
  (let ((v-no (passplan-verify accel-ops p-noacc :available-domains '(:cpu :gpu))))
    (pp-assert (eq (car v-no) :ok) "edge-noacc verify failed: ~S" v-no))
  (let ((a1 (getf (find 1 (getf p-all :placement) :key (lambda (x) (getf x :id))) :engine))
        (a2 (getf (find 2 (getf p-all :placement) :key (lambda (x) (getf x :id))) :engine))
        (a3 (getf (find 3 (getf p-all :placement) :key (lambda (x) (getf x :id))) :engine))
        (b2 (getf (find 2 (getf p-noacc :placement) :key (lambda (x) (getf x :id))) :engine))
        (b3 (getf (find 3 (getf p-noacc :placement) :key (lambda (x) (getf x :id))) :engine)))
    (pp-assert (eq a1 :cpu) "small 256B AES must stay on :cpu, got ~S" a1)
    (pp-assert (eq a2 :crypto) "64 KiB AES must dispatch to :crypto, got ~S" a2)
    (pp-assert (eq a3 :npu) "64 KiB matmul must dispatch to :npu, got ~S" a3)
    (pp-assert (and (eq b2 :cpu) (eq b3 :cpu))
               "unavailable :crypto/:npu must fall back cleanly to :cpu, got ~S/~S" b2 b3)
    (format t "  edge-accel (all): small-aes=~(~A~) large-aes=~(~A~) matmul=~(~A~) | (no-accel): aes=~(~A~) matmul=~(~A~)~%"
            a1 a2 a3 b2 b3)
    ;; Negative check: verifying p-all when :crypto/:npu are unavailable must report :unavailable-domain
    (let ((v-bad (passplan-verify accel-ops p-all :available-domains '(:cpu :gpu))))
      (pp-assert (and (eq (car v-bad) :violation) (eq (getf (cdr v-bad) :kind) :unavailable-domain))
                 "expected :unavailable-domain, got ~S" v-bad)
      (format t "  caught unavailable device: ~(~A~)~%" (getf (cdr v-bad) :kind)))))

;;; =================================================================================================
;;; 12. Static, Dynamic & Hybrid modes + passplan-host-from-slots + runtime table parity
;;; =================================================================================================

(format t "=== 12. Static, Dynamic & Hybrid modes + runtime evaluator parity ===~%")
(let* ((hyb-ops (list
                  (gfx->pass-op 'clear :id 1 :targets '(:fb) :items 262144 :bytes 1048576 :label "static-clear")
                  (gfx->pass-op 'draw  :id 2 :targets '(:fb) :items :dynamic :bytes 65536 :label "dyn-draw")))
       (p-st  (passplan-solve :rdna hyb-ops :mode :static))
       (p-dyn (passplan-solve :rdna hyb-ops :mode :dynamic))
       (p-hyb (passplan-solve :rdna hyb-ops :mode :hybrid)))
  (pp-check-ok "mode-static"  hyb-ops p-st)
  (pp-check-ok "mode-dynamic" hyb-ops p-dyn)
  (pp-check-ok "mode-hybrid"  hyb-ops p-hyb)
  (pp-assert (and (equal (getf p-st :static-op-ids) '(1 2)) (null (getf p-st :dynamic-op-ids)))
             "static mode must mark all ops static")
  (pp-assert (and (null (getf p-dyn :static-op-ids)) (equal (getf p-dyn :dynamic-op-ids) '(1 2)))
             "dynamic mode must mark all ops dynamic")
  (pp-assert (and (equal (getf p-hyb :static-op-ids) '(1)) (equal (getf p-hyb :dynamic-op-ids) '(2)))
             "hybrid mode must partition static (1) and dynamic (2)")
  (format t "  modes: static=~S/~S dynamic=~S/~S hybrid=~S/~S~%"
          (getf p-st :static-op-ids) (getf p-st :dynamic-op-ids)
          (getf p-dyn :static-op-ids) (getf p-dyn :dynamic-op-ids)
          (getf p-hyb :static-op-ids) (getf p-hyb :dynamic-op-ids)))

;; Bridge from gpuslot-style slot specs
(passplan-host-from-slots :from-slots-test
  :slots '((0 :host :sw     :memory :shared)
           (1 :host :amdgpu :memory :local :link-mbps 16000)))
(pp-assert (member :from-slots-test (passplan-hosts)) "passplan-host-from-slots failed to register")
(let* ((sops (list (gfx->pass-op 'draw :id 1 :targets '(:fb) :items 100000 :bytes 65536)))
       (sp (passplan-solve :from-slots-test sops)))
  (pp-check-ok "from-slots" sops sp)
  (format t "  passplan-host-from-slots: engines=~D placed=~(~A~)~%"
          (length (getf (passplan-host :from-slots-test) :engines))
          (getf (first (getf sp :placement)) :engine)))

;; Declarative scratchpad/DMA tiling driven by engine cost properties (no stdout change)
(define-pass-host :scratch-tile-test
  :architecture :heterogeneous
  :engines ((:host    :memory :main :pass-capable nil
                      :ops (:dispatch :copy :fill)
                      :base-cost 10 :launch-cost 0 :per-item-cost 40 :switch-cost 0)
            (:scratch :memory :sram :local-capacity 131072 :usable-capacity 114688
                      :dma-chunk-bytes 8192 :cores 4 :tile-align 32 :pass-capable nil
                      :ops (:dispatch :copy :fill)
                      :base-cost 4 :launch-cost 1000 :per-item-cost 2 :switch-cost 0))
  :transfers ((:main :sram :launch 200 :per-kib 8 :domains (:host :copy))
              (:sram :main :launch 200 :per-kib 8 :domains (:host :copy)))
  :barriers ((:st-dma  :cost 8  :domains (:copy :shader))
             (:st-host :cost 16 :domains (:host))
             (:st-all  :cost 60 :domains (:all))))

(pp-assert (= (passplan-domain-prop :scratch-tile-test :scratch :local-capacity) 131072)
           "scratch local-capacity mismatch")
(pp-assert (= (passplan-engine-usable-capacity :scratch-tile-test :scratch) 114688)
           "scratch usable-capacity mismatch")
(pp-assert (= (passplan-engine-dma-chunk-bytes :scratch-tile-test :scratch) 8192)
           "scratch dma-chunk-bytes mismatch")
(pp-assert (= (passplan-engine-cores :scratch-tile-test :scratch) 4)
           "scratch cores mismatch")
(pp-assert (= (passplan-engine-tile-align :scratch-tile-test :scratch) 32)
           "scratch tile-align mismatch")
(pp-assert (= (passplan-tile-cap :scratch-tile-test :scratch :double-buffer-p nil) 114688)
           "single-buffered tile-cap mismatch")
(pp-assert (= (passplan-tile-cap :scratch-tile-test :scratch :double-buffer-p t) 57344)
           "double-buffered tile-cap mismatch")
(pp-assert (= (passplan-tile-cap :scratch-tile-test :scratch :double-buffer-p t :max-tile-bytes 16384) 16384)
           "clamped tile-cap mismatch")
(pp-assert (null (passplan-tile-partition :scratch-tile-test :scratch 16384 1000 :double-buffer-p t))
           "small buffer fitting tile-cap should return nil")
(let ((parts (passplan-tile-partition :scratch-tile-test :scratch 1048576 100000 :double-buffer-p t)))
  (pp-assert (= (length parts) 4) "expected 4 worker partitions, got ~S" parts)
  (pp-assert (= (reduce #'+ parts :key (lambda (p) (getf p :bytes))) 1048576) "partition bytes must sum to 1 MiB")
  (pp-assert (every (lambda (p) (and (= (getf p :bytes) 262144)
                                     (= (getf p :tile-bytes) 57344)
                                     (= (getf p :tiles) 5)
                                     (= (getf p :items) 25000)))
                    parts)
             "unexpected worker partition plist: ~S" parts))
(let* ((big-op (gfx->pass-op 'dispatch :id 10 :src :in :dst :out :full-overwrite t
                             :items 80000 :bytes 262144 :label "big"))
       (tiled (passplan-tile-ops :scratch-tile-test (list big-op) :engine :scratch :double-buffer-p t)))
  (pp-assert (= (length tiled) 4) "expected 4 parallel worker ops for 256 KiB / 4 cores, got ~D" (length tiled))
  (pp-assert (every (lambda (o) (<= (po-bytes o) 57344)) tiled) "every tiled op must fit tile-cap")
  (pp-assert (null (passplan-dag tiled)) "tiled worker ops must have disjoint byte ranges with zero hazards")
  (let ((plan (passplan-solve :scratch-tile-test tiled
                              :initial-residency '((:in . :main))
                              :final-residency '((:out . :main)))))
    (pp-check-ok "scratch-tiled" tiled plan)
    (pp-assert (every (lambda (p) (eq (getf p :engine) :scratch)) (getf plan :placement))
               "every tiled worker op must route to :scratch, got ~S" (getf plan :placement))))

;; Boundary & validation checks for scratchpad tiling
(pp-assert (null (passplan-tile-partition :scratch-tile-test :scratch 0 0 :double-buffer-p t))
           "zero-byte workload must return nil")
(let ((p-w0 (passplan-tile-partition :scratch-tile-test :scratch 1048576 100000 :workers 0 :double-buffer-p t))
      (p-w9 (passplan-tile-partition :scratch-tile-test :scratch 1048576 100000 :workers 16 :double-buffer-p t)))
  (pp-assert (= (length p-w0) 1) "workers=0 must clamp to 1 worker, got ~D" (length p-w0))
  (pp-assert (= (length p-w9) 4) "workers>cores must clamp to declared cores (4), got ~D" (length p-w9)))
;; raw-cap < dma-chunk-bytes must NOT over-allocate past half-scratchpad
(define-pass-host :scratch-small-chunk-test
  :architecture :heterogeneous
  :engines ((:small :memory :sram :local-capacity 8192 :usable-capacity 8192
                    :dma-chunk-bytes 16384 :cores 2 :tile-align 16 :pass-capable nil
                    :ops (:dispatch) :base-cost 4 :launch-cost 100 :per-item-cost 2 :switch-cost 0))
  :barriers ((:sm-all :cost 10 :domains (:all))))
(pp-assert (= (passplan-tile-cap :scratch-small-chunk-test :small :double-buffer-p t) 4096)
           "raw-cap < dma-chunk-bytes must not exceed half-scratchpad (expected 4096)")
(pp-assert (= (passplan-tile-cap :scratch-small-chunk-test :small :double-buffer-p nil) 8192)
           "single-buffered raw-cap < dma-chunk-bytes must stay 8192")
(pp-assert (= (passplan-tile-cap :scratch-small-chunk-test :small :double-buffer-p t :max-tile-bytes 1) 1)
           "smallest valid :max-tile-bytes (1) must return 1")

(format t "ALL PASSPLAN CHECKS PASSED~%")
