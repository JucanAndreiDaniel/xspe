;;;; effects.lisp - RSX method effects and derived draw/cache/initial-state order tests (rsx_effects).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Reproduces every real-console command pattern from tests/lv2/ (drawcode, texturecode, pathcode,
;;;; screencode, wholecode) and src/isa/rsx/README.md purely from declared RSX method effects:
;;;;   1. Body-derived MREG read extraction (RSX-REG-READS) and declared method effect coverage;
;;;;   2. Fresh-context first state + scrambled immediate triangle draw (drawcode.lisp), executed live in RSX-RUN;
;;;;   3. Draw + NV0039 plain copy readback (commit c99189e82): automatic ROP flush before NV0039_BUFFER_NOTIFY;
;;;;   4. Textured draw after texture memory update (texturecode.lisp, screencode.lisp): surgical INVALIDATE_L2
;;;;      (60 clk, NOT 6000-clk WAIT_FOR_IDLE), hoisted before SET_BEGIN_END;
;;;;   5. Vertex array + indexed draw after vertex memory update (pathcode.lisp): surgical
;;;;      INVALIDATE_VERTEX_CACHE_FILE (40 clk), VP constant cursor ordering, blending & depth;
;;;;   6. Fragment program constant patching between draws via NV308A_COLOR (pathcode.lisp): automatic
;;;;      WAIT_FOR_IDLE (WAR on :fp-mem) before NV308A_COLOR and automatic SET_SHADER_PROGRAM reload after;
;;;;   7. Real-console safety rules: wait/REF forbidden inside SET_BEGIN_END, flip clobbers 3D state and
;;;;      triggers automatic re-init on next draw while no-flip incremental draws skip redundant setup.

(in-package :isa.rsx)

(defun check (what ok)
  (unless ok (error "rsx_effects FAILED: ~A" what)))

(defun sym= (a b)
  (and (symbolp a) (symbolp b) (string= (symbol-name a) (symbol-name b))))

(defun pos-of (name items)
  (position name items :key #'cmd-item-head :test #'sym=))

(defun all-pos-of (name items)
  (loop for it in items for i from 0
        when (and (cmd-item-head it) (sym= (cmd-item-head it) name))
          collect i))

;;; ---- 1. Body-derived MREG reads + declared method effect table ------------------------------------

(let ((surf-reads (rsx-reg-reads 'NV4097_SET_SURFACE_FORMAT))
      (clr-reads (rsx-reg-reads 'NV4097_CLEAR_SURFACE))
      (cpy-reads (rsx-reg-reads 'NV0039_BUFFER_NOTIFY))
      (eff-draw (rsx-method-effects 'NV4097_DRAW_ARRAYS)))
  (check "SET_SURFACE_FORMAT reads surface pitch/offset/dma via helper"
         (and (member 'NV4097_SET_SURFACE_FORMAT surf-reads :test #'sym=)
              (member 'NV4097_SET_SURFACE_COLOR_TARGET surf-reads :test #'sym=)))
  (check "CLEAR_SURFACE reads clear color & zstencil registers"
         (and (member 'NV4097_SET_COLOR_CLEAR_VALUE clr-reads :test #'sym=)
              (member 'NV4097_SET_ZSTENCIL_CLEAR_VALUE clr-reads :test #'sym=)))
  (check "NV0039_BUFFER_NOTIFY reads offset/pitch/length/count/format"
         (and (member 'NV0039_OFFSET_IN cpy-reads :test #'sym=)
              (member 'NV0039_LINE_COUNT cpy-reads :test #'sym=)))
  (check "DRAW_ARRAYS has declared effect spec" (not (null (getf eff-draw :spec))))
  (format t "rsx effects: ~D commands, ~D caches, reg-reads ok~%"
          (length (cmd-effects-of :rsx)) (length (cmd-caches-of :rsx))))

;;; ---- Helper: minimal draw goal items (surface, viewport, scissor, VP, FP) -------------------------

(defun make-draw-goal (&key (surface #x1000000) (fp #x1100001) (size 128) (inputs 9) (outputs #x4020) (fp-ctrl #x02000440))
  (let ((half (/ size 2.0)) (ext (ash size 16)))
    `((NV4097_SET_SURFACE_FORMAT ,(logior 8 (ash 2 5) (ash 1 8) (ash 7 16) (ash 7 24)))
      (NV4097_SET_SURFACE_PITCH_A ,(* 4 size))
      (NV4097_SET_SURFACE_COLOR_AOFFSET ,surface)
      (NV4097_SET_SURFACE_CLIP_HORIZONTAL ,ext)
      (NV4097_SET_SURFACE_CLIP_VERTICAL ,ext)
      (NV4097_SET_SHADER_WINDOW ,(logior size (ash 1 12)))
      (NV4097_SET_VIEWPORT_HORIZONTAL ,ext)
      (NV4097_SET_VIEWPORT_VERTICAL ,ext)
      (NV4097_SET_SCISSOR_HORIZONTAL ,ext)
      (NV4097_SET_SCISSOR_VERTICAL ,ext)
      (NV4097_SET_VIEWPORT_OFFSET ,half ,half 0.5 0.0)
      (NV4097_SET_VIEWPORT_SCALE ,half ,(- half) 0.5 0.0)
      (NV4097_SET_TRANSFORM_PROGRAM_LOAD 0)
      ((NV4097_SET_TRANSFORM_PROGRAM 0) #x401F9C6C #x0040000D #x8106C083 #x6041FF80)
      (NV4097_SET_VERTEX_ATTRIB_INPUT_MASK ,inputs)
      (NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK ,outputs)
      (NV4097_SET_SHADER_PROGRAM ,fp)
      (NV4097_SET_SHADER_CONTROL ,fp-ctrl))))

;;; ---- 2. Fresh-context first state + scrambled immediate triangle (drawcode.lisp) + live RSX-RUN ---

(let* ((goal (make-draw-goal))
       ;; Deliberately scramble: END before BEGIN, attr 0 before attr 3, FP control before FP program,
       ;; REF before BEGIN, VP upload before LOAD!
       (scrambled
        (append
         '((NV406E_SET_REFERENCE #x1001)
           (NV4097_SET_BEGIN_END 0)
           ((NV4097_SET_VERTEX_DATA4F_M 0) -0.5 0.5 0.0 1.0)
           ((NV4097_SET_VERTEX_DATA4F_M 12) 1.0 0.0 0.0 1.0)
           (NV4097_SET_BEGIN_END 5))
         (reverse goal))))
  (multiple-value-bind (ordered ctx rep)
      (rsx-plan-order scrambled :complete-context t)
    (let ((ver (rsx-verify-order ordered)))
      (check "drawcode scrambled order verifies cleanly" (eq (car ver) :ok))
      (check "no missing state for complete draw goal" (null (getf rep :missing)))
      ;; Every DMA context (including CONTEXT_DMA_A and B) must precede SET_SHADER_PROGRAM & SET_SURFACE_COLOR_AOFFSET
      (let ((p-obj (pos-of 'NV4097_SET_OBJECT ordered))
            (p-da (pos-of 'NV4097_SET_CONTEXT_DMA_A ordered))
            (p-db (pos-of 'NV4097_SET_CONTEXT_DMA_B ordered))
            (p-dca (pos-of 'NV4097_SET_CONTEXT_DMA_COLOR_A ordered))
            (p-sao (pos-of 'NV4097_SET_SURFACE_COLOR_AOFFSET ordered))
            (p-fp (pos-of 'NV4097_SET_SHADER_PROGRAM ordered))
            (p-fc (pos-of 'NV4097_SET_SHADER_CONTROL ordered))
            (p-vpl (pos-of 'NV4097_SET_TRANSFORM_PROGRAM_LOAD ordered))
            (p-vp (pos-of 'NV4097_SET_TRANSFORM_PROGRAM ordered))
            (p-b (first (all-pos-of 'NV4097_SET_BEGIN_END ordered)))
            (p-e (second (all-pos-of 'NV4097_SET_BEGIN_END ordered)))
            (p-ref (pos-of 'NV406E_SET_REFERENCE ordered))
            (p-col (position '((NV4097_SET_VERTEX_DATA4F_M 12) 1.0 0.0 0.0 1.0) ordered :test #'equal))
            (p-pos (position '((NV4097_SET_VERTEX_DATA4F_M 0) -0.5 0.5 0.0 1.0) ordered :test #'equal)))
        (check "SET_OBJECT first before all DMA binds" (< p-obj p-da p-fp p-fc p-b))
        (check "CONTEXT_DMA_B before SET_SHADER_PROGRAM" (< p-db p-fp))
        (check "CONTEXT_DMA_COLOR_A before SURFACE_COLOR_AOFFSET" (< p-dca p-sao p-b))
        (check "VP_LOAD before VP_PROGRAM before BEGIN" (< p-vpl p-vp p-b))
        (check "immediate attr 3 precedes attr 0 inside BEGIN..END" (< p-b p-col p-pos p-e))
        (check "SET_REFERENCE strictly after END (never inside batch)" (< p-e p-ref)))
      ;; Assemble and execute live in our RSX command processor!
      (let* ((r (new-rsx))
             (words (rsx-assemble #x1000 ordered)))
        (load-commands #x1000 words)
        (set-put (+ #x1000 (* 4 (length words))))
        (rsx-run r 500)
        (check "live RSX-RUN reached idle" (= (rsx-status r) +rsx-idle+))
        (check "live RSX-RUN recorded 1 immediate draw" (= (rsx-draws r) 1))
        (check "live RSX-RUN wrote REF #x1001" (= (mem-read 32 (+ +control+ 8)) #x1001))
        (format t "case 2 (drawcode fresh init + scrambled tri): ~D cmds, ~D synthesized, live draws=~D ok~%"
                (length ordered) (length (getf rep :synthesized)) (rsx-draws r))))
    (check "ctx records :rop-color dirty after draw" (member :rop-color (cmd-ctx-dirty ctx)))))

;; 2b. Full 3-vertex coloured immediate triangle (drawcode.lisp draw_triangle_1) preserves winding order
(let* ((tri3 (append (make-draw-goal)
                     '((NV4097_SET_BEGIN_END 5)
                       ((NV4097_SET_VERTEX_DATA4F_M 12) 1.0 0.0 0.0 1.0)
                       ((NV4097_SET_VERTEX_DATA4F_M 0) -0.75 0.80 0.0 1.0)
                       ((NV4097_SET_VERTEX_DATA4F_M 12) 0.0 1.0 0.0 1.0)
                       ((NV4097_SET_VERTEX_DATA4F_M 0) 0.76 0.37 0.0 1.0)
                       ((NV4097_SET_VERTEX_DATA4F_M 12) 0.0 0.0 1.0 1.0)
                       ((NV4097_SET_VERTEX_DATA4F_M 0) -0.37 -0.82 0.0 1.0)
                       (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (ordered ctx rep)
      (rsx-plan-order tri3 :complete-context t)
    (declare (ignore ctx rep))
    (check "3-vertex immediate triangle verifies cleanly" (eq (car (rsx-verify-order ordered)) :ok))
    (let ((p-c0 (position '((NV4097_SET_VERTEX_DATA4F_M 12) 1.0 0.0 0.0 1.0) ordered :test #'equal))
          (p-v0 (position '((NV4097_SET_VERTEX_DATA4F_M 0) -0.75 0.80 0.0 1.0) ordered :test #'equal))
          (p-c1 (position '((NV4097_SET_VERTEX_DATA4F_M 12) 0.0 1.0 0.0 1.0) ordered :test #'equal))
          (p-v1 (position '((NV4097_SET_VERTEX_DATA4F_M 0) 0.76 0.37 0.0 1.0) ordered :test #'equal))
          (p-c2 (position '((NV4097_SET_VERTEX_DATA4F_M 12) 0.0 0.0 1.0 1.0) ordered :test #'equal))
          (p-v2 (position '((NV4097_SET_VERTEX_DATA4F_M 0) -0.37 -0.82 0.0 1.0) ordered :test #'equal)))
      (check "3-vertex winding c0 < v0 < c1 < v1 < c2 < v2 preserved"
             (< p-c0 p-v0 p-c1 p-v1 p-c2 p-v2))
      (let* ((r (new-rsx))
             (words (rsx-assemble #x1000 ordered)))
        (load-commands #x1000 words)
        (set-put (+ #x1000 (* 4 (length words))))
        (rsx-run r 500)
        (check "3-vertex live RSX-RUN draws 3 vertices"
               (and (= (rsx-status r) +rsx-idle+) (= (rsx-draws r) 1) (= (gfx-draw-count (rsx-gfx r)) 3)))
        (format t "case 2b (3-vertex immediate tri): winding preserved, live count=~D ok~%"
                (gfx-draw-count (rsx-gfx r)))))))

;;; ---- 3. Draw + NV0039 plain copy readback (commit c99189e82) --------------------------------------

(let ((stages (list
               ;; Stage 1: clear + draw
               (append (make-draw-goal)
                       '((NV4097_SET_COLOR_CLEAR_VALUE #xFF202040)
                         (NV4097_CLEAR_SURFACE #xF0)
                         (NV4097_SET_BEGIN_END 5)
                         ((NV4097_SET_VERTEX_DATA4F_M 0) 0.0 0.0 0.0 1.0)
                         (NV4097_SET_BEGIN_END 0)))
               ;; Stage 2: NV0039 plain copy reading :color-mem to :host-mem (scrambled setup!)
               '((NV0039_BUFFER_NOTIFY 0)
                 (NV0039_FORMAT #x101)
                 (NV0039_LINE_COUNT 1)
                 (NV0039_LINE_LENGTH_IN 8)
                 (NV0039_PITCH_OUT 8)
                 (NV0039_PITCH_IN 8)
                 (NV0039_OFFSET_OUT #x9000)
                 (NV0039_OFFSET_IN #x01000000)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx))
    (check "draw+copy verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
    (let ((p-end (second (all-pos-of 'NV4097_SET_BEGIN_END all)))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-obj39 (pos-of 'NV0039_SET_OBJECT all))
          (p-notify (pos-of 'NV0039_BUFFER_NOTIFY all)))
      (check "WAIT_FOR_IDLE auto-inserted between draw END and NV0039_BUFFER_NOTIFY"
             (and p-wfi (< p-end p-wfi p-notify)))
      (check "NV0039_SET_OBJECT synthesized before NV0039_BUFFER_NOTIFY"
             (and p-obj39 (< p-obj39 p-notify)))
      (format t "case 3 (c99189e82 draw -> NV0039 copy): auto flush inserted, ~D cmds across ~D stages ok~%"
              (length all) (length reps)))))

;;; ---- 4. Textured draw after texture memory update (texturecode.lisp, screencode.lisp) -------------

(let ((stages (list
               '(:external-write :texture-mem)
               (append (make-draw-goal :size 64)
                       '(((NV4097_SET_TEXTURE_OFFSET 0) #x1300000)
                         ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                         ((NV4097_SET_TEXTURE_CONTROL1 0) #x0000AAE4)
                         ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00080008)
                         ((NV4097_SET_TEXTURE_CONTROL3 0) 64)
                         ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                         ((NV4097_SET_TEXTURE_FILTER 0) #x01012000)
                         ((NV4097_SET_TEXTURE_ADDRESS 0) #x00030303)
                         ((NV4097_SET_TEXTURE_BORDER_COLOR 0) #xFF8040C0)
                         (NV4097_SET_BEGIN_END 5)
                         ((NV4097_SET_VERTEX_DATA4F_M 12) 0.0 0.0 1.0 1.0)
                         ((NV4097_SET_VERTEX_DATA4F_M 0) -0.5 -0.5 0.0 1.0)
                         (NV4097_SET_BEGIN_END 0))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx))
    (check "textured draw verifies cleanly"
           (eq (car (rsx-verify-order (cons '(:external-write :texture-mem) all))) :ok))
    (let ((p-tex (pos-of 'NV4097_SET_TEXTURE_OFFSET all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all))
          (p-beg (first (all-pos-of 'NV4097_SET_BEGIN_END all))))
      (check "surgical INVALIDATE_L2 inserted (not WAIT_FOR_IDLE)"
             (and p-l2 (null (pos-of 'NV4097_WAIT_FOR_IDLE all))))
      (check "INVALIDATE_L2 hoisted before SET_BEGIN_END and after texture setup"
             (< p-tex p-l2 p-beg))
      (check "barrier cost is 60 clocks (RSX-NV47 :tex-inv)" (= (getf (second reps) :barrier-cost) 60))
      (format t "case 4 (texturecode/screencode): surgical INVALIDATE_L2 (60 clk) before BEGIN ok~%"))))

;;; ---- 5. Vertex arrays, index arrays, VP constants, blending & depth (pathcode.lisp) ---------------

(let ((stages (list
               '(:external-write :vertex-mem)
               (append (make-draw-goal)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_FORMAT 0) #x1032)
                         (NV4097_SET_INDEX_ARRAY_ADDRESS #x1300400)
                         (NV4097_SET_INDEX_ARRAY_DMA #x10)
                         ;; Scrambled VP constants: CONSTANT before CONSTANT_LOAD!
                         ((NV4097_SET_TRANSFORM_CONSTANT 0) 0.25 0.0 0.0 0.0)
                         (NV4097_SET_TRANSFORM_CONSTANT_LOAD 0)
                         ;; Blending & depth test enabled
                         (NV4097_SET_BLEND_FUNC_SFACTOR #x03020302)
                         (NV4097_SET_BLEND_FUNC_DFACTOR #x03030303)
                         (NV4097_SET_BLEND_EQUATION #x80068006)
                         (NV4097_SET_BLEND_ENABLE 1)
                         (NV4097_SET_DEPTH_FUNC #x201)
                         (NV4097_SET_DEPTH_MASK 1)
                         (NV4097_SET_DEPTH_TEST_ENABLE 1)
                         (NV4097_SET_BEGIN_END 5)
                         (NV4097_DRAW_INDEX_ARRAY #x17000000)
                         (NV4097_SET_BEGIN_END 0))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (check "pathcode vertex+index+vpconst+blend+depth verifies cleanly"
           (eq (car (rsx-verify-order (cons '(:external-write :vertex-mem) all))) :ok))
    (let ((p-inv (pos-of 'NV4097_INVALIDATE_VERTEX_CACHE_FILE all))
          (p-cl (pos-of 'NV4097_SET_TRANSFORM_CONSTANT_LOAD all))
          (p-cv (pos-of 'NV4097_SET_TRANSFORM_CONSTANT all))
          (p-beg (first (all-pos-of 'NV4097_SET_BEGIN_END all))))
      (check "surgical INVALIDATE_VERTEX_CACHE_FILE (40 clk) inserted before BEGIN"
             (and p-inv (< p-inv p-beg) (= (getf (second reps) :barrier-cost) 40)))
      (check "TRANSFORM_CONSTANT_LOAD ordered before TRANSFORM_CONSTANT before BEGIN"
             (< p-cl p-cv p-beg))
      (check "depth write dirties :rop-depth in ctx" (member :rop-depth (cmd-ctx-dirty ctx)))
      (format t "case 5 (pathcode vtx/idx/vp-const/blend/depth): INVALIDATE_VERTEX_CACHE_FILE (40 clk) ok~%"))))

;;; ---- 6. Fragment program constant patching via NV308A_COLOR between draws (pathcode.lisp) ---------

(let ((stages (list
               ;; Draw 1 binds FP at #x1101001 and draws
               (append (make-draw-goal :fp #x1101001)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 8)
                         (NV4097_DRAW_ARRAYS #x03000000)
                         (NV4097_SET_BEGIN_END 0)))
               ;; Stage 2: NV308A patches FP constant word in :fp-mem (scrambled!)
               '(((NV308A_COLOR 0) #x80003F80)
                 (NV308A_POINT 4 #x10001 #x10001)
                 (NV3062_SET_COLOR_FORMAT 11 #x10001000)
                 (NV3062_SET_OFFSET_DESTIN #x1101000)
                 (NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN #xFEED0000))
               ;; Stage 3: Draw 2 (does NOT manually re-emit SET_SHADER_PROGRAM!)
               '((NV4097_SET_BEGIN_END 8)
                 (NV4097_DRAW_ARRAYS #x03000004)
                 (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (check "FP constant patch sequence verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
    (let* ((begs (all-pos-of 'NV4097_SET_BEGIN_END all))
           (fps (all-pos-of 'NV4097_SET_SHADER_PROGRAM all))
           (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
           (p-308a (pos-of 'NV308A_COLOR all))
           (p-3062 (pos-of 'NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN all)))
      (check "WAIT_FOR_IDLE inserted before NV308A_COLOR (WAR on :fp-mem)"
             (and p-wfi (< (second begs) p-wfi p-308a)))
      (check "NV3062 setup ordered before NV308A_COLOR" (< p-3062 p-308a))
      (check "SET_SHADER_PROGRAM auto-reloaded with #x1101001 between NV308A_COLOR and Draw 2 BEGIN"
             (and (= (length fps) 2)
                  (< p-308a (second fps) (third begs))
                  (equal (nth (second fps) all) '(NV4097_SET_SHADER_PROGRAM #x1101001))))
      (format t "case 6 (pathcode FP constant patch): auto WAIT_FOR_IDLE + auto SET_SHADER_PROGRAM reload ok~%"))))

;;; ---- 7. Real-console safety: wait-in-batch rejected, incremental draw, post-flip re-init ----------

;; 7a. REF inside SET_BEGIN_END must be rejected by RSX-VERIFY-ORDER (real console hang rule!)
(let ((bad-batch '((NV4097_SET_OBJECT #x31337000)
                   (NV4097_SET_BEGIN_END 5)
                   (NV406E_SET_REFERENCE #x999)
                   (NV4097_SET_BEGIN_END 0))))
  (let ((ver (rsx-verify-order bad-batch)))
    (check "RSX-VERIFY-ORDER rejects NV406E_SET_REFERENCE inside SET_BEGIN_END"
           (and (eq (car ver) :error)
                (member :forbidden-in-scope (second ver) :key #'third)))))

;; 7b. No-flip second draw skips redundant SET_OBJECT/DMA; post-flip draw automatically re-emits full state!
(let ((stages (list
               (append (make-draw-goal)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
               ;; Second draw before flip: only change depth func and draw -> zero redundant SET_OBJECT!
               '((NV4097_SET_DEPTH_FUNC #x203)
                 (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0))
               ;; Display flip clobbers all 3D state on real PS3 hardware, followed by cellGcmSetWaitFlip (label 1 == 0)
               '((GCM_FLIP_COMMAND 0))
               '((NV406E_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
                 (NV406E_SEMAPHORE_OFFSET #x10)
                 (NV406E_SEMAPHORE_ACQUIRE 0))
               ;; Third draw after flip: must re-emit SET_OBJECT + all 15 CONTEXT_DMA + neutral state!
               (append (make-draw-goal :surface #x1080000)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx))
    (check "incremental + flip + wait-flip + post-flip re-init verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
    (check "stage 2 (before flip) synthesizes 0 redundant init cmds" (null (getf (second reps) :synthesized)))
    (check "stage 3 (flip) inserts ROP flush before GCM_FLIP_COMMAND"
           (pos-of 'NV4097_WAIT_FOR_IDLE (subseq all 0 (pos-of 'GCM_FLIP_COMMAND all))))
    (check "stage 5 (after flip + wait-flip) re-synthesizes full 3D context state (SET_OBJECT count = 2)"
           (and (> (length (getf (fifth reps) :synthesized)) 20)
                (= (length (all-pos-of 'NV4097_SET_OBJECT all)) 2)))
    (format t "case 7 (wait-in-batch, incremental, post-flip re-init): stage2 synth=0, stage5 synth=~D ok~%"
            (length (getf (fifth reps) :synthesized)))))

;;; ---- 8. Review regressions: live acquire->draw->release, unwaited flip, NV0039 domains, WAR, cross-stage depth

;; 8a. Live rsx-run: wait for label A = 5, draw, BACK_END_WRITE_SEMAPHORE_RELEASE to label B -> idle & B written!
(let ((stages (list
               '((NV406E_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
                 (NV406E_SEMAPHORE_OFFSET #x80)
                 (NV406E_SEMAPHORE_ACQUIRE 5))
               (append (make-draw-goal)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
               '((NV4097_SET_SEMAPHORE_OFFSET #x90)
                 (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE #x77)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    ;; Must NOT synthesize any extra NV406E_SEMAPHORE_ACQUIRE!
    (check "acquire->draw->release has exactly 1 NV406E_SEMAPHORE_ACQUIRE"
           (= (length (all-pos-of 'NV406E_SEMAPHORE_ACQUIRE all)) 1))
    (check "acquire->draw->release verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
    (let* ((r (new-rsx))
           (words (rsx-assemble #x1000 all))
           (lbase (rsx-label-base r)))
      ;; Seed label A (#x80) = 5 and label B (#x90) = 0 in label memory
      (mem-write 32 (+ lbase #x80) 5)
      (mem-write 32 (+ lbase #x90) 0)
      (load-commands #x1000 words)
      (set-put (+ #x1000 (* 4 (length words))))
      (rsx-run r 500)
      (check "live RSX-RUN acquire->draw->release finishes idle (not blocked)" (= (rsx-status r) +rsx-idle+))
      (check "live RSX-RUN wrote release label B (#x77 with RSX bytes 0<->2 swapped)" (= (mem-read 32 (+ lbase #x90)) #x00770000)))))

;; 8b. Draw after flip with NO wait-flip: no auto barrier drains :display (never synthesizes SEMAPHORE_ACQUIRE 0!)
;;     and RSX-VERIFY-ORDER rejects the unwaited post-flip draw!
(multiple-value-bind (bar cost)
    (cmdplan-cache-cover :rsx :need-drains '(:display))
  (declare (ignore cost))
  (check "no auto barrier covers :display drain (NV406E_SEMAPHORE_ACQUIRE has :barrier-p nil)" (null bar)))
(multiple-value-bind (pre-flip ctx0 reps0)
    (rsx-plan-stages
     (list (append (make-draw-goal)
                   '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
           '((GCM_FLIP_COMMAND 0)))
     :complete-context t)
  (declare (ignore reps0))
  (multiple-value-bind (post-draw ctx1 rep1)
      (rsx-plan-order (append (make-draw-goal :surface #x1080000)
                              '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                                (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                      :context ctx0 :complete-context t :insert-barriers nil)
    (declare (ignore ctx1 rep1))
    (let ((ver (rsx-verify-order (append pre-flip post-draw))))
      (check "RSX-VERIFY-ORDER rejects draw after unwaited flip (undrained :DISPLAY)"
             (and (eq (car ver) :error)
                  (some (lambda (e) (and (eq (third e) :cross-queue-war) (member :display (fourth e)))) (second ver)))))))

;; 8c. NV0039 main->local texture upload automatically triggers INVALIDATE_L2 before draw; unknown DMA refused by planner & verifier
(let ((stages (list
               '((NV0039_SET_OBJECT #x31337303)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                 (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x1300000)
                 (NV0039_PITCH_IN 64) (NV0039_PITCH_OUT 64)
                 (NV0039_LINE_LENGTH_IN 64) (NV0039_LINE_COUNT 8)
                 (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))
               (append (make-draw-goal)
                       '(((NV4097_SET_TEXTURE_OFFSET 0) #x1300000)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1301000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all))
          (p-be (pos-of 'NV4097_SET_BEGIN_END all)))
      (check "NV0039 main->local upload synthesizes INVALIDATE_L2 between copy and draw"
             (and p-not p-l2 p-be (< p-not p-l2 p-be)))
      (check "upload + INVALIDATE_L2 + draw verifies cleanly in RSX-VERIFY-ORDER"
             (eq (car (rsx-verify-order all)) :ok))
      (let ((no-l2 (remove 'NV4097_INVALIDATE_L2 all :key #'cmd-item-head :test #'sym=)))
        (check "upload + draw WITHOUT INVALIDATE_L2 is rejected by RSX-VERIFY-ORDER"
               (let ((ver (rsx-verify-order no-l2)))
                 (and (eq (car ver) :error)
                      (some (lambda (v) (and (eq (third v) :stale-cache-read) (member :tex-l2 (fourth v))))
                            (second ver)))))))))
(let ((res (let ((*cmdplan-refuse-tag* 'rsx-refused))
             (catch 'rsx-refused (rsx-plan-order '((NV0039_SET_OBJECT #x31337303) (NV0039_BUFFER_NOTIFY 0)))))))
  (check "rsx-plan-order refuses untagged NV0039_BUFFER_NOTIFY with unknown DMA handles by name"
         (and (consp res) (eq (car res) :refused) (search "NV0039_BUFFER_NOTIFY" (second res))))
  (let ((ver (rsx-verify-order '((NV0039_SET_OBJECT #x31337303) (NV0039_BUFFER_NOTIFY 0)) :check-known nil)))
    (check "rsx-verify-order rejects untagged NV0039_BUFFER_NOTIFY with unknown DMA handles"
           (and (eq (car ver) :error)
                (member :unknown-nv0039-dma (second ver) :key #'third)))))

;; 8d. Single-stage WAR preservation: copy then clear keeps copy before clear; mid-stage SET_CULL_FACE stays between draws
(let* ((stage-cc '((NV0039_SET_OBJECT #x31337303)
                   (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                   (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                   (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x20000)
                   (NV0039_PITCH_IN 512) (NV0039_PITCH_OUT 512)
                   (NV0039_LINE_LENGTH_IN 512) (NV0039_LINE_COUNT 64)
                   (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                   (NV4097_SET_COLOR_CLEAR_VALUE #xFF202040)
                   (NV4097_CLEAR_SURFACE #xF0))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list (make-draw-goal) stage-cc) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-copy (pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "copy then clear in one stage keeps NV0039_BUFFER_NOTIFY before CLEAR_SURFACE"
             (and p-copy p-clr (< p-copy p-clr))))))

(let ((stages-cull (list
                    (append (make-draw-goal)
                            '((NV4097_SET_CULL_FACE #x405)
                              ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)))
                    '((NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                      (NV4097_SET_CULL_FACE #x404)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (ordered ctx reps)
      (rsx-plan-stages stages-cull :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS ordered))
          (culls (all-pos-of 'NV4097_SET_CULL_FACE ordered)))
      (check "SET_CULL_FACE between two draws stays strictly between draw 1 and draw 2"
             (and (= (length draws) 2) (= (length culls) 2)
                  (< (first draws) (second culls) (second draws)))))))

;; 8e. Cross-stage depth state: depth enabled in stage 1 persists into stage 3 draw (dirties :rop-depth -> flush before depth read)
(let ((stages (list
               (append (make-draw-goal)
                       '((NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1) (NV4097_SET_DEPTH_FUNC #x201)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
               ;; Stage 2: unrelated clear/nop or vertex update (depth stays enabled!)
               '((NV4097_SET_COLOR_MASK #x01010101))
               ;; Stage 3: draw without repeating SET_DEPTH_TEST_ENABLE -> must still dirty :rop-depth!
               '((NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0))
               ;; Stage 4: explicit tagged depth readback -> must flush :rop-depth (ZCULL_SYNC or WAIT_FOR_IDLE)!
               (list (list 'NV0039_SET_OBJECT #x31337303)
                     (list 'NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                     (list 'NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                     (list 'NV0039_OFFSET_IN #x1200000)
                     (cmd-tagged '(NV0039_BUFFER_NOTIFY 0) :mem-reads '(:depth-mem) :mem-writes '(:host-mem))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (let* ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
           (p-copy (pos-of 'NV0039_BUFFER_NOTIFY all))
           (after-d2 (subseq all (second draws) p-copy)))
      (check "cross-stage depth persists into stage 3 and triggers :rop-depth flush before depth copy"
             (or (pos-of 'NV4097_ZCULL_SYNC after-d2) (pos-of 'NV4097_WAIT_FOR_IDLE after-d2))))))
(format t "case 8 (review regressions: live acquire/release, unwaited flip, NV0039 domains, WAR, cross-stage depth): ok~%")

;;; ---- 9. Issue #4430 regressions: sequential NV0039/depth/blend, first-stage mid-stage state,
;;;         render-to-texture offset aliasing, verifier parity, single barrier table, unknown refusal

;; 9a. Two NV0039 transfers of one stage in different directions (upload main->local then readback local->main),
;;     followed by textured draw -> upload triggers INVALIDATE_L2, verifier agrees!
(let ((stages (list
               ;; Stage 1: upload (main->local) then readback (local->main) in ONE stage
               '((NV0039_SET_OBJECT #x31337303)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                 (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x1300000)
                 (NV0039_PITCH_IN 64) (NV0039_PITCH_OUT 64)
                 (NV0039_LINE_LENGTH_IN 64) (NV0039_LINE_COUNT 8)
                 (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                 (NV0039_OFFSET_IN #x1400000) (NV0039_OFFSET_OUT #x20000)
                 (NV0039_BUFFER_NOTIFY 0))
               ;; Stage 2: textured draw reading uploaded texture at #x1300000
               (append (make-draw-goal)
                       '(((NV4097_SET_TEXTURE_OFFSET 0) #x1300000)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1301000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (let ((notifies (all-pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all))
          (p-draw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "two-direction NV0039 preserves both notifies and inserts INVALIDATE_L2 before draw"
             (and (= (length notifies) 2) p-l2 (< (first notifies) (second notifies) p-l2 p-draw)))
      (check "two-direction NV0039 + draw verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
      (let ((no-l2 (remove 'NV4097_INVALIDATE_L2 all :key #'cmd-item-head :test #'sym=)))
        (check "two-direction NV0039 without INVALIDATE_L2 fails verifier"
               (eq (car (rsx-verify-order no-l2)) :error))))))

;; 9b. Depth on -> draw -> depth off -> draw in ONE stage dirties :rop-depth from draw 1 -> ZCULL_SYNC before depth copy!
;;     Also tests verifier acceptance of depth copy after ZCULL_SYNC (derived from SET_SURFACE_ZETA_OFFSET).
(let ((stages (list
               (append (make-draw-goal)
                       '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1) (NV4097_SET_DEPTH_FUNC #x201)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_DEPTH_TEST_ENABLE 0)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))
               ;; Stage 2: untagged NV0039 copy whose OFFSET_IN matches SET_SURFACE_ZETA_OFFSET (#x1200000)
               '((NV0039_SET_OBJECT #x31337303)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                 (NV0039_OFFSET_IN #x1200000) (NV0039_OFFSET_OUT #x30000)
                 (NV0039_PITCH_IN 512) (NV0039_PITCH_OUT 512)
                 (NV0039_LINE_LENGTH_IN 512) (NV0039_LINE_COUNT 64)
                 (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-zc (pos-of 'NV4097_ZCULL_SYNC all))
          (p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
          (draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (d-ens (all-pos-of 'NV4097_SET_DEPTH_TEST_ENABLE all)))
      (check "depth on -> draw1 -> depth off -> draw2 keeps toggle order and inserts ZCULL_SYNC before depth copy"
             (and (= (length draws) 2) (>= (length d-ens) 2)
                  p-zc (< (first draws) (second draws) p-zc p-not)))
      (check "depth copy after ZCULL_SYNC verifies cleanly (no false :dirty-cache-read :rop-color)"
             (eq (car (rsx-verify-order all)) :ok)))))

;; 9b-2. Blend on -> draw -> blend off -> draw in ONE stage preserves toggle order cleanly
(let ((st-btog (append (make-draw-goal)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BLEND_ENABLE 1)
                         (NV4097_SET_BLEND_FUNC_SFACTOR #x03020302)
                         (NV4097_SET_BLEND_FUNC_DFACTOR #x03030303)
                         (NV4097_SET_BLEND_EQUATION #x80068006)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_BLEND_ENABLE 0)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (ord ctx reps)
      (rsx-plan-stages (list st-btog) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS ord))
          (p-bon (position '(NV4097_SET_BLEND_ENABLE 1) ord :test #'equal))
          (p-boff (position '(NV4097_SET_BLEND_ENABLE 0) ord :test #'equal)))
      (check "blend on -> draw1 -> blend off -> draw2 keeps exact toggle order and verifies"
             (and (= (length draws) 2) p-bon p-boff
                  (< p-bon (first draws) p-boff (second draws))
                  (eq (car (rsx-verify-order ord)) :ok))))))

;; 9c. First-stage mid-stage state changes stay strictly between draw1 and draw2:
;;     SET_CULL_FACE, SET_ALPHA_FUNC, SET_BLEND_COLOR, SET_STENCIL_FUNC, and second SET_BLEND_FUNC_SFACTOR/DFACTOR
(dolist (mid '((NV4097_SET_CULL_FACE #x404)
               (NV4097_SET_ALPHA_FUNC #x204)
               (NV4097_SET_BLEND_COLOR #x804020FF)
               (NV4097_SET_STENCIL_FUNC #x202)))
  (let* ((st (append (make-draw-goal)
                     `(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       ,mid
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
    (multiple-value-bind (ord ctx reps)
        (rsx-plan-stages (list st) :complete-context t)
      (declare (ignore ctx reps))
      (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS ord))
            (p-mid (position mid ord :test #'equal)))
        (check (format nil "first-stage ~A stays between draw1 and draw2" (car mid))
               (and (= (length draws) 2) p-mid (< (first draws) p-mid (second draws))
                    (eq (car (rsx-verify-order ord)) :ok)))))))

(let* ((st-blend (append (make-draw-goal)
                         '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                           (NV4097_SET_BLEND_ENABLE 1)
                           (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                           (NV4097_SET_BLEND_FUNC_SFACTOR #x03020302)
                           (NV4097_SET_BLEND_FUNC_DFACTOR #x03030303)
                           (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (ord ctx reps)
      (rsx-plan-stages (list st-blend) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS ord))
          (p-sf (position '(NV4097_SET_BLEND_FUNC_SFACTOR #x03020302) ord :test #'equal))
          (p-df (position '(NV4097_SET_BLEND_FUNC_DFACTOR #x03030303) ord :test #'equal)))
      (check "first-stage mid-stage SET_BLEND_FUNC_SFACTOR/DFACTOR pair stays between draw1 and draw2"
             (and (= (length draws) 2) p-sf p-df
                  (< (first draws) p-sf (second draws))
                  (< (first draws) p-df (second draws))
                  (eq (car (rsx-verify-order ord)) :ok))))))

;; 9d. Render-to-texture offset aliasing: colour surface #x1000000 drawn then sampled -> WAIT_FOR_IDLE + INVALIDATE_L2!
;;     Depth surface #x1200000 drawn then sampled -> ZCULL_SYNC + INVALIDATE_L2!
;;     Unknown texture offset with drawn surface -> refused by name!
(let ((stages-rtt (list
                   (append (make-draw-goal :surface #x1000000)
                           '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                   '((NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                     ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                     ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-rtt :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "colour RTT inserts WAIT_FOR_IDLE then INVALIDATE_L2 between draw1 and draw2"
             (and (= (length draws) 2) p-wfi p-l2
                  (< (first draws) p-wfi p-l2 (second draws))))
      (check "colour RTT planned list verifies cleanly" (eq (car (rsx-verify-order all)) :ok))
      (check "colour RTT missing INVALIDATE_L2 is rejected by verifier"
             (eq (car (rsx-verify-order (remove 'NV4097_INVALIDATE_L2 all :key #'cmd-item-head :test #'sym=))) :error))
      (check "colour RTT missing WAIT_FOR_IDLE is rejected by verifier"
             (eq (car (rsx-verify-order (remove 'NV4097_WAIT_FOR_IDLE all :key #'cmd-item-head :test #'sym=))) :error)))))

;; 9d-single-stage: colour surface drawn then sampled in ONE stage -> WAIT_FOR_IDLE + INVALIDATE_L2, verifies cleanly
(let ((st-rtt1 (append (make-draw-goal :surface #x1000000)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                         ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                         ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-rtt1) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "single-stage colour RTT inserts WAIT_FOR_IDLE then INVALIDATE_L2 between draws and verifies"
             (and (= (length draws) 2) p-wfi p-l2
                  (< (first draws) p-wfi p-l2 (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

(let ((stages-zrtt (list
                    (append (make-draw-goal :surface #x1000000)
                            '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                              (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1) (NV4097_SET_DEPTH_FUNC #x201)
                              ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                              (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                    '((NV4097_SET_DEPTH_TEST_ENABLE 0)
                      ((NV4097_SET_TEXTURE_OFFSET 0) #x1200000)
                      ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-zrtt :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "depth RTT inserts surgical ZCULL_SYNC then INVALIDATE_L2 (not WAIT_FOR_IDLE)"
             (and (= (length draws) 2) p-zc p-l2
                  (null (pos-of 'NV4097_WAIT_FOR_IDLE all))
                  (< (first draws) p-zc p-l2 (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

(multiple-value-bind (all ctx reps)
    (rsx-plan-stages
     (list (append (make-draw-goal :surface #x1000000)
                   '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
           '(((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))
     :complete-context t)
  (declare (ignore ctx))
  (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
        (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
        (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
    (check "unknown texture offset after drawn render target plans flush + INVALIDATE_L2 and names missing word"
           (and (= (length draws) 2) p-wfi p-l2
                (< (first draws) p-wfi p-l2 (second draws))
                (member '(:tex-0 NV4097_SET_TEXTURE_OFFSET) (getf (second reps) :assumptions) :test #'equal)
                (eq (car (rsx-verify-order all :ignore-unknown (getf (first reps) :missing))) :ok)))))

;; 9e. Single canonical barrier table: passplan :rsx and cmdplan :rsx agree on every barrier price
(let ((pp-bars (getf (passplan-host :rsx) :barriers)))
  (dolist (pair '((:rsx-inv-vertex    NV4097_INVALIDATE_VERTEX_CACHE_FILE 40)
                  (:rsx-inv-tex-l2    NV4097_INVALIDATE_L2                60)
                  (:rsx-inv-zcull     NV4097_ZCULL_SYNC                   80)
                  (:rsx-be-write-sem  NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE 200)
                  (:rsx-wait-for-idle NV4097_WAIT_FOR_IDLE                6000)))
    (destructuring-bind (bid mname expected) pair
      (let ((pp-c (getf (find bid pp-bars :key (lambda (b) (getf b :name))) :cost))
            (cp-c (core::ces-cost (cmd-effect-of :rsx mname))))
        (check (format nil "passplan and cmdplan agree on ~A cost = ~D" mname expected)
               (and (= pp-c expected) (= cp-c expected)))))))

;; 9f. Explicit no-ops accepted; unmodelled RSX methods refused by name in planner and verifier
(multiple-value-bind (ord ctx rep)
    (rsx-plan-order (append (make-draw-goal)
                            '((NV4097_NO_OPERATION 0)
                              ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                              (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                    :complete-context t)
  (declare (ignore ctx rep))
  (check "explicit NV4097_NO_OPERATION accepted cleanly"
         (and (pos-of 'NV4097_NO_OPERATION ord) (eq (car (rsx-verify-order ord)) :ok))))

(dolist (unmodelled '((NV4097_SET_FOG_MODE 1) (GCM_SET_USER_COMMAND 0)))
  (let ((res (let ((*cmdplan-refuse-tag* 'rsx-refused))
               (catch 'rsx-refused (rsx-plan-order (list unmodelled))))))
    (check (format nil "unmodelled RSX method ~A refused by name in rsx-plan-order" (car unmodelled))
           (and (consp res) (eq (car res) :refused) (search (symbol-name (car unmodelled)) (second res))))
    (let ((ver (rsx-verify-order (list unmodelled) :check-known nil)))
      (check (format nil "unmodelled RSX method ~A rejected as :unknown-command in rsx-verify-order" (car unmodelled))
             (and (eq (car ver) :error)
                  (some (lambda (v) (and (eq (third v) :unknown-command) (sym= (fourth v) (car unmodelled))))
                        (second ver)))))))
(format t "case 9 (#4430: sequential NV0039/depth, first-stage mid-state, RTT alias, single barrier table, unknown refusal): ok~%")

;;; ---- 10. Issue #4470 regressions: state completeness, trailing state, LOAD/PROGRAM interleaving,
;;;          GET_REPORT between draws, B/C/D/depth target spans, covering textures, vertex textures,
;;;          caller INVALIDATE_L2, verifier self-check, and :rsx-nv0039-notify clock cost

;; 10a. Every state written by a registered :rsx method is read or explicitly listed write-only
(let ((unread (rsx-check-effect-completeness)))
  (check (format nil "all written RSX states are read or listed write-only (unread=~S)" unread)
         (null unread)))

;; 10b. Sweep all NV4097 state-writing methods with M 1, draw1, M 2, draw2:
;;      none of the 19 draw-affecting states (or any other draw-read state) may hoist M 2 before draw1
(let ((non-draw-methods
        '(NV4097_SET_COLOR_CLEAR_VALUE NV4097_SET_ZSTENCIL_CLEAR_VALUE
          NV4097_SET_CLEAR_RECT_HORIZONTAL NV4097_SET_CLEAR_RECT_VERTICAL
          NV4097_SET_INDEX_ARRAY_ADDRESS NV4097_SET_INDEX_ARRAY_DMA
          NV4097_SET_TRANSFORM_PROGRAM_LOAD NV4097_SET_TRANSFORM_CONSTANT_LOAD
          NV4097_SET_SEMAPHORE_OFFSET NV4097_SET_BEGIN_END
          NV4097_SET_SURFACE_COLOR_AOFFSET NV4097_SET_SURFACE_PITCH_A
          NV4097_SET_SURFACE_FORMAT NV4097_SET_SURFACE_CLIP_HORIZONTAL NV4097_SET_SURFACE_CLIP_VERTICAL
          NV4097_SET_SHADER_WINDOW NV4097_SET_VIEWPORT_HORIZONTAL NV4097_SET_VIEWPORT_VERTICAL
          NV4097_SET_VIEWPORT_OFFSET NV4097_SET_VIEWPORT_SCALE
          NV4097_SET_SCISSOR_HORIZONTAL NV4097_SET_SCISSOR_VERTICAL
          NV4097_SET_TRANSFORM_PROGRAM NV4097_SET_VERTEX_ATTRIB_INPUT_MASK
          NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK NV4097_SET_SHADER_PROGRAM NV4097_SET_SHADER_CONTROL
          NV4097_SET_VERTEX_DATA_ARRAY_OFFSET NV4097_DRAW_ARRAYS NV4097_DRAW_INDEX_ARRAY
          NV4097_INLINE_ARRAY NV4097_ARRAY_ELEMENT16 NV4097_ARRAY_ELEMENT32))
      (hoisted nil))
  (dolist (spec (cmd-effects-of :rsx))
    (let* ((m (core::ces-name spec))
           (nm (symbol-name m)))
      (when (and (> (length nm) 7) (string= (subseq nm 0 7) "NV4097_")
                 (core::ces-writes spec)
                 (not (member m non-draw-methods :test #'sym=)))
        (let* ((info (rsx-find-method m))
               (item1 (if (> (rmi-count info) 1) (list (list m 0) 1) (list m 1)))
               (item2 (if (> (rmi-count info) 1) (list (list m 0) 2) (list m 2)))
               (st (append (make-draw-goal :surface #x1000000)
                           `(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                             ,item1
                             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                             ,item2
                             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
          ;; Avoid unknown-RTT refusal when M is a texture method by binding a non-aliasing offset & rect first
          (when (or (search "SET_TEXTURE_" nm) (search "SET_VERTEX_TEXTURE_" nm))
            (let ((off-m (if (search "VERTEX_TEXTURE" nm)
                             'NV4097_SET_VERTEX_TEXTURE_OFFSET
                             'NV4097_SET_TEXTURE_OFFSET))
                  (rect-m (if (search "VERTEX_TEXTURE" nm)
                              'NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT
                              'NV4097_SET_TEXTURE_IMAGE_RECT)))
              (unless (sym= m rect-m)
                (setq st (cons (list (list rect-m 0) #x00080008) st)))
              (unless (sym= m off-m)
                (setq st (cons (list (list off-m 0) #x2000000) st)))))
          (multiple-value-bind (ord ctx reps)
              (rsx-plan-stages (list st) :complete-context t)
            (declare (ignore ctx reps))
            (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS ord))
                  (p2 (position item2 ord :test #'equal)))
              (unless (and (= (length draws) 2) p2 (< (first draws) p2 (second draws)))
                (push m hoisted))))))))
  (check (format nil "no NV4097 draw-state method hoists M 2 before draw1 (hoisted=~S)" hoisted)
         (null hoisted)))

;; 10c. Trailing SET_CULL_FACE in first stage stays after draw 1 and before stage 2 draw
(let ((stages (list
               (append (make-draw-goal)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_CULL_FACE #x404)))
               '((NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-cull (position '(NV4097_SET_CULL_FACE #x404) all :test #'equal)))
      (check "first-stage trailing SET_CULL_FACE stays between draw 1 and stage 2 draw 2"
             (and (= (length draws) 2) p-cull (< (first draws) p-cull (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10d. LOAD 0, PROGRAM A, LOAD 16, PROGRAM B keeps exact interleaved cursor order
(let* ((st (append (remove-if (lambda (it)
                                (let ((h (cmd-item-head it)))
                                  (or (sym= h 'NV4097_SET_TRANSFORM_PROGRAM_LOAD)
                                      (sym= h 'NV4097_SET_TRANSFORM_PROGRAM))))
                              (make-draw-goal))
                   '((NV4097_SET_TRANSFORM_PROGRAM_LOAD 0)
                     ((NV4097_SET_TRANSFORM_PROGRAM 0) #x401F9C6C #x0040000D #x8106C083 #x6041FF80)
                     (NV4097_SET_TRANSFORM_PROGRAM_LOAD 16)
                     ((NV4097_SET_TRANSFORM_PROGRAM 0) #x401F9C6C #x0040000D #x8106C083 #x6041FF81)
                     ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-l0 (position '(NV4097_SET_TRANSFORM_PROGRAM_LOAD 0) all :test #'equal))
          (p-pa (position '((NV4097_SET_TRANSFORM_PROGRAM 0) #x401F9C6C #x0040000D #x8106C083 #x6041FF80) all :test #'equal))
          (p-l16 (position '(NV4097_SET_TRANSFORM_PROGRAM_LOAD 16) all :test #'equal))
          (p-pb (position '((NV4097_SET_TRANSFORM_PROGRAM 0) #x401F9C6C #x0040000D #x8106C083 #x6041FF81) all :test #'equal)))
      (check "LOAD 0 < PROGRAM A < LOAD 16 < PROGRAM B preserved"
             (and p-l0 p-pa p-l16 p-pb (< p-l0 p-pa p-l16 p-pb)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10e. draw, GET_REPORT, draw keeps GET_REPORT strictly between draw 1 and draw 2
(let ((st (append (make-draw-goal)
                  '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                    (NV4097_CLEAR_REPORT_VALUE 1)
                    (NV4097_SET_ZPASS_PIXEL_COUNT_ENABLE 1)
                    (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                    (NV4097_GET_REPORT #x01000020)
                    (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-rep (pos-of 'NV4097_GET_REPORT all)))
      (check "GET_REPORT stays strictly between draw 1 and draw 2"
             (and (= (length draws) 2) p-rep (< (first draws) p-rep (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10f. Target B (and depth) interior offset aliasing: texture starting inside target B gets flush + INVALIDATE_L2
(let ((stages-b (list
                 (append (make-draw-goal :surface #x1000000 :size 128)
                         '((NV4097_SET_SURFACE_COLOR_TARGET #x13)
                           (NV4097_SET_SURFACE_PITCH_B 512)
                           (NV4097_SET_SURFACE_COLOR_BOFFSET #x1040000)
                           ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                           (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                 '((NV4097_SET_SURFACE_COLOR_TARGET 1)
                   (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                   ((NV4097_SET_TEXTURE_OFFSET 0) #x1040800) ; interior of target B [#x1040000, #x1050000)
                   ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                   (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-b :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "texture starting inside target B gets WAIT_FOR_IDLE + INVALIDATE_L2"
             (and (= (length draws) 2) p-wfi p-l2 (< (first draws) p-wfi p-l2 (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10g. Texture beginning BEFORE target A and covering it gets flush + INVALIDATE_L2
(let ((stages-cov (list
                   (append (make-draw-goal :surface #x1004000 :size 64)
                           '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                   '((NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                     ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)      ; starts 16 KiB before target A
                     ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)     ; linear A8R8G8B8
                     ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00800080) ; 128x128
                     ((NV4097_SET_TEXTURE_CONTROL3 0) 512)          ; 512 * 128 = 64 KiB -> covers #x1004000!
                     ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-cov :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "texture starting before target A and covering it gets WAIT_FOR_IDLE + INVALIDATE_L2"
             (and (= (length draws) 2) p-wfi p-l2 (< (first draws) p-wfi p-l2 (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10h. Vertex texture at target A's offset gets flush + INVALIDATE_L2
(let ((stages-vtex (list
                    (append (make-draw-goal :surface #x1000000 :size 64)
                            '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                              (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                    '((NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                      ((NV4097_SET_VERTEX_TEXTURE_OFFSET 0) #x1000000)
                      ((NV4097_SET_VERTEX_TEXTURE_CONTROL0 0) #x80000000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-vtex :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "vertex texture at target A gets WAIT_FOR_IDLE + INVALIDATE_L2"
             (and (= (length draws) 2) p-wfi p-l2 (< (first draws) p-wfi p-l2 (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10i. Caller's own INVALIDATE_L2 between two draws is never hoisted before draw 1 and output verifies cleanly
(let ((st-l2 (append (make-draw-goal :surface #x1000000)
                     '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV4097_INVALIDATE_L2 1)
                       (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                       ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                       ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-l2) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (l2s (all-pos-of 'NV4097_INVALIDATE_L2 all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all)))
      (check "caller INVALIDATE_L2 stays after draw 1 and flush + INVALIDATE_L2 precede draw 2"
             (and (= (length draws) 2) l2s p-wfi
                  (every (lambda (p) (> p (first draws))) l2s)
                  (some (lambda (p) (< p-wfi p (second draws))) l2s)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 10j. :rsx-nv0039-notify in passplan :rsx has non-zero clock cost from RSX-NV47 (:dma-copy lat = 20)
(let* ((pp-bars (getf (passplan-host :rsx) :barriers))
       (nv-c (getf (find :rsx-nv0039-notify pp-bars :key (lambda (b) (getf b :name))) :cost)))
  (check (format nil ":rsx-nv0039-notify passplan cost is non-zero (~S)" nv-c)
         (and (integerp nv-c) (= nv-c 20))))

(format t "case 10 (#4470: completeness, 146-method sweep, trailing state, LOAD/PROG, GET_REPORT, B/cover/vtex RTT, caller L2, cost): ok~%")

;;; ---- 11. Issue #4492 regressions: CLEAR_SURFACE zeta/B/C/D/pitch/clear-rect reads, stencil depth-mem,
;;;          GET_REPORT before draw on fresh context, caller WFI+L2 order, partial RTT flush,
;;;          SET_RENDER_ENABLE neutral default, and unknown texture/target size refusal

;; 11a. CLEAR_SURFACE reads zeta offset/pitch and colour targets B/C/D offsets/pitches
(let ((st-zeta (append (make-draw-goal :surface #x1000000)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                         (NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                         (NV4097_CLEAR_SURFACE 3)
                         (NV4097_SET_SURFACE_ZETA_OFFSET #x1280000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-zeta) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-z1 (position '(NV4097_SET_SURFACE_ZETA_OFFSET #x1200000) all :test #'equal))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-z2 (position '(NV4097_SET_SURFACE_ZETA_OFFSET #x1280000) all :test #'equal))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "ZETA_OFFSET Z1 < CLEAR_SURFACE 3 < ZETA_OFFSET Z2 < draw"
             (and p-z1 p-clr p-z2 p-drw (< p-z1 p-clr p-z2 p-drw)
                  (eq (car (rsx-verify-order all)) :ok))))))

(let ((st-b (append (make-draw-goal :surface #x1000000)
                    '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                      (NV4097_SET_COLOR_CLEAR_VALUE #xFF102030)
                      (NV4097_SET_SURFACE_COLOR_TARGET #x13)
                      (NV4097_SET_SURFACE_PITCH_B 512)
                      (NV4097_SET_SURFACE_COLOR_BOFFSET #x1040000)
                      (NV4097_CLEAR_SURFACE #xF0)
                      (NV4097_SET_SURFACE_PITCH_B 1024)
                      (NV4097_SET_SURFACE_COLOR_BOFFSET #x1060000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-b) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-b1 (position '(NV4097_SET_SURFACE_COLOR_BOFFSET #x1040000) all :test #'equal))
          (p-pb1 (position '(NV4097_SET_SURFACE_PITCH_B 512) all :test #'equal))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-b2 (position '(NV4097_SET_SURFACE_COLOR_BOFFSET #x1060000) all :test #'equal))
          (p-pb2 (position '(NV4097_SET_SURFACE_PITCH_B 1024) all :test #'equal))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "target B offset and pitch before CLEAR_SURFACE #xF0 stay before it, updates stay after"
             (and p-b1 p-pb1 p-clr p-b2 p-pb2 p-drw
                  (< p-b1 p-clr p-b2 p-drw) (< p-pb1 p-clr p-pb2 p-drw)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 11b. CLEAR_RECT_VERTICAL r1, CLEAR_SURFACE, CLEAR_RECT_VERTICAL r2, CLEAR_SURFACE preserves order;
;;      :clear-rect is no longer in *rsx-write-only-state-resources*
(check ":clear-rect removed from *rsx-write-only-state-resources*"
       (and (not (member :clear-rect *rsx-write-only-state-resources*))
            (null (rsx-check-effect-completeness))))
(let ((st-rect (append (make-draw-goal :surface #x1000000)
                       '((NV4097_SET_COLOR_CLEAR_VALUE #xFF112233)
                         (NV4097_SET_CLEAR_RECT_VERTICAL #x00400000)
                         (NV4097_CLEAR_SURFACE #xF0)
                         (NV4097_SET_CLEAR_RECT_VERTICAL #x00400040)
                         (NV4097_CLEAR_SURFACE #xF0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-rect) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-r1 (position '(NV4097_SET_CLEAR_RECT_VERTICAL #x00400000) all :test #'equal))
          (p-r2 (position '(NV4097_SET_CLEAR_RECT_VERTICAL #x00400040) all :test #'equal))
          (clrs (all-pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "CLEAR_RECT_VERTICAL r1 < clear1 < CLEAR_RECT_VERTICAL r2 < clear2"
             (and p-r1 p-r2 (= (length clrs) 2)
                  (< p-r1 (first clrs) p-r2 (second clrs))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 11c. Stencil test on with depth test & depth mask off: draw1 < CLEAR_SURFACE 3 < draw2, dirties :rop-depth
(let ((st-sten (append (make-draw-goal :surface #x1000000)
                       '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_DEPTH_TEST_ENABLE 0)
                         (NV4097_SET_DEPTH_MASK 0)
                         (NV4097_SET_STENCIL_TEST_ENABLE 1)
                         (NV4097_SET_ZSTENCIL_CLEAR_VALUE 0)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_CLEAR_SURFACE 3)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-sten) :complete-context t)
    (declare (ignore reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "stencil-only draw1 < CLEAR_SURFACE 3 < draw2 and dirties :rop-depth"
             (and (= (length draws) 2) p-clr (< (first draws) p-clr (second draws))
                  (member :rop-depth (cmd-ctx-dirty ctx))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 11d. GET_REPORT, draw as first list on a fresh context keeps GET_REPORT strictly before draw
(let ((st-rep (append (make-draw-goal :surface #x1000000)
                      '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                        (NV4097_GET_REPORT #x01000020)
                        (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-rep :complete-context t)
    (declare (ignore ctx))
    (let ((p-rep (pos-of 'NV4097_GET_REPORT all))
          (p-beg (first (all-pos-of 'NV4097_SET_BEGIN_END all)))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "fresh-context GET_REPORT, draw keeps GET_REPORT before BEGIN and draw"
             (and p-rep p-beg p-drw (< p-rep p-beg p-drw)
                  (member :report-counter (getf rep :missing))
                  (eq (car (rsx-verify-order all :check-known nil)) :ok))))))

;; 11e. Caller's own draw, WAIT_FOR_IDLE, INVALIDATE_L2, draw sampling target keeps WFI < L2 and verifies
(let ((st-wl2 (append (make-draw-goal :surface #x1000000)
                      '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                        (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                        (NV4097_WAIT_FOR_IDLE 0)
                        (NV4097_INVALIDATE_L2 1)
                        (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                        ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                        ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00800080)
                        ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                        (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-wl2) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (wfis (all-pos-of 'NV4097_WAIT_FOR_IDLE all))
          (l2s (all-pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "caller draw, WFI, L2, RTT draw keeps WFI before L2 with no duplicate barriers"
             (and (= (length draws) 2) (= (length wfis) 1) (= (length l2s) 1)
                  (< (first draws) (first wfis) (first l2s) (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 11f. Draw to colour A and depth Z, sample Z, then sample A: A stays stale after depth-only flush
(let ((st-za (append (make-draw-goal :surface #x1000000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1) (NV4097_SET_DEPTH_FUNC #x201)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       ;; Draw 2: switch colour target & disable depth, sample Z (#x1200000)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                       (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                       ((NV4097_SET_TEXTURE_OFFSET 0) #x1200000)
                       ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                       ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                       ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                       ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)
                       ;; Draw 3: sample colour A (#x1000000) — must still get WFI + second INVALIDATE_L2!
                       ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000006) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-za) :complete-context t)
    (declare (ignore ctx reps))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (l2s (all-pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "draw A+Z, sample Z, sample A gets ZCULL_SYNC+L2 then WFI+L2 and verifies cleanly"
             (and (= (length draws) 3) p-zc p-wfi (= (length l2s) 2)
                  (< (first draws) p-zc (first l2s) (second draws) p-wfi (second l2s) (third draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 11g. SET_RENDER_ENABLE neutral default is #x01000000 (mode 1 unconditional) and restores rsx-render-enabled
(let ((init (core::ces-initial (cmd-effect-of :rsx 'NV4097_SET_RENDER_ENABLE))))
  (check "SET_RENDER_ENABLE neutral initial is (#x01000000)" (equal init '(#x01000000)))
  (let* ((r (new-rsx))
         (words (rsx-assemble #x1000
                              `((NV4097_SET_OBJECT #x31337000)
                                (NV4097_SET_CONTEXT_DMA_REPORT #x66626660)
                                ;; Conditional on zero report disables rendering
                                (NV4097_SET_RENDER_ENABLE #x02000000)
                                ;; Neutral initial re-enables unconditional rendering
                                (NV4097_SET_RENDER_ENABLE ,(first init))))))
    (load-commands #x1000 words)
    (set-put (+ #x1000 (* 4 (length words))))
    (rsx-run r 100)
    (check "live RSX-RUN neutral SET_RENDER_ENABLE restores rsx-render-enabled = 1"
           (= (rsx-render-enabled r) 1))))

;; 11h. Missing texture IMAGE_RECT or missing target CLIP_VERTICAL plans conservatively with flush + INVALIDATE_L2,
;;      names the concrete resource and missing word in :assumptions, and refuses only inside a batch.
(multiple-value-bind (all ctx reps)
    (rsx-plan-stages
     (list (append (make-draw-goal :surface #x1004000 :size 64)
                   '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                     (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
           '((NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
             ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
             ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))
     :complete-context t)
  (declare (ignore ctx))
  (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
        (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
        (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
    (check "texture before drawn target without IMAGE_RECT plans flush + INVALIDATE_L2 and names missing IMAGE_RECT"
           (and (= (length draws) 2) p-wfi p-l2
                (< (first draws) p-wfi p-l2 (second draws))
                (member '(:tex-0 NV4097_SET_TEXTURE_IMAGE_RECT) (getf (second reps) :assumptions) :test #'equal)
                (eq (car (rsx-verify-order all)) :ok)))))

(let ((no-clip (remove-if (lambda (it) (sym= (cmd-item-head it) 'NV4097_SET_SURFACE_CLIP_VERTICAL))
                          (make-draw-goal :surface #x1000000 :size 64))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages
       (list (append no-clip
                     '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
             '((NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
               ((NV4097_SET_TEXTURE_OFFSET 0) #x1000800)
               ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
               ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
               (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))
       :complete-context nil)
    (declare (ignore ctx))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all)))
      (check "drawn target before sampled texture without CLIP_VERTICAL plans flush + INVALIDATE_L2 and names CLIP_VERTICAL"
             (and (= (length draws) 2) p-wfi p-l2
                  (< (first draws) p-wfi p-l2 (second draws))
                  (member '(:surface-color NV4097_SET_SURFACE_CLIP_VERTICAL) (getf (second reps) :assumptions) :test #'equal)
                  (eq (car (rsx-verify-order all :check-known nil)) :ok))))))

(format t "case 11 (#4492: CLEAR_SURFACE zeta/B/rect, stencil depth, fresh GET_REPORT, caller WFI+L2, partial RTT, RENDER_ENABLE, unknown size): ok~%")

;;; ---- Case 12: Issue #4515 regressions (colour/depth at one address, consistent fresh GET_REPORT) --
;; 12a. ZETA_OFFSET X, AOFFSET X, draw1 (depth off), AOFFSET Y, CLEAR_SURFACE 3, draw2:
;;      CLEAR_SURFACE 3 must NOT hoist before draw1, must flush :rop-color first, and reversed order fails verifier
(let ((st-cd (append (make-draw-goal :surface #x1000000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                       (NV4097_CLEAR_SURFACE #x03)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-cd :complete-context t)
    (declare (ignore ctx rep))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "colour at X then depth clear at X keeps draw1 < WAIT_FOR_IDLE < CLEAR_SURFACE 3 < draw2"
             (and (= (length draws) 2) p-wfi p-clr
                  (< (first draws) p-wfi p-clr (second draws))
                  (eq (car (rsx-verify-order all)) :ok)))))
  ;; Direct verifier check: depth clear at X followed by unflushed colour draw at X must fail verifier
  (let* ((bad-list (append (make-draw-goal :surface #x1000000 :size 64)
                           '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                             (NV4097_SET_SURFACE_PITCH_Z 256)
                             (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                             ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                             (NV4097_CLEAR_SURFACE #x03)
                             (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))
         (ver-bad (rsx-verify-order bad-list :check-known nil)))
    (check "rsx-verify-order catches unflushed depth clear at X before colour draw at X"
           (and (eq (car ver-bad) :error)
                (some (lambda (v) (eq (third v) :dirty-cache-read)) (second ver-bad))))))

;; 12b. Fresh-context GET_REPORT, CLEAR_REPORT_VALUE, draw is judged the same as GET_REPORT, draw,
;;      and :ignore-unknown checks all non-missing resources rather than disabling :check-known globally
(let ((st-rcd (append (make-draw-goal :surface #x1000000)
                      '(((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                        (NV4097_GET_REPORT #x01000020)
                        (NV4097_CLEAR_REPORT_VALUE 1)
                        (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-rcd :complete-context t)
    (declare (ignore ctx))
    (let ((p-rep (pos-of 'NV4097_GET_REPORT all))
          (p-clr (pos-of 'NV4097_CLEAR_REPORT_VALUE all))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "fresh-context GET_REPORT, CLEAR_REPORT_VALUE, draw reports :report-counter missing and preserves order"
             (and p-rep p-clr p-drw (< p-rep p-clr p-drw)
                  (member :report-counter (getf rep :missing))
                  (eq (car (rsx-verify-order all :ignore-unknown (getf rep :missing))) :ok)
                  (eq (car (rsx-verify-order all)) :error))))))

(format t "case 12 (#4515: colour/depth same-address overlap, consistent fresh GET_REPORT): ok~%")

;;; ---- Case 13: Issue #4547 regressions (unknown surface size conservative overlap, NV0039 local writes,
;;;               unbound drawn-depth copy-out, coherent depth-tested draws, sampled-texture WAR, dual colour+depth copy)
;; 13a. Unknown surface size (no CLIP_VERTICAL) counts as overlapping: ZETA_OFFSET 0x1001000, AOFFSET 0x1000000,
;;      draw 1, AOFFSET 0x1080000, CLEAR_SURFACE 3, draw 2 keeps draw 1 < flush < CLEAR_SURFACE 3 < draw 2
;;      and records the conservative assumption in report.
(let* ((no-clip (remove-if (lambda (it)
                             (or (sym= (cmd-item-head it) 'NV4097_SET_SURFACE_CLIP_VERTICAL)
                                 (sym= (cmd-item-head it) 'NV4097_SET_SURFACE_PITCH_A)))
                           (make-draw-goal :surface #x1000000 :size 64)))
       (st-unk (append no-clip
                       '((NV4097_SET_SURFACE_ZETA_OFFSET #x1001000)
                         (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                         (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                         (NV4097_CLEAR_SURFACE #x03)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-unk :complete-context nil)
    (declare (ignore ctx))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "unknown surface span keeps draw1 < WAIT_FOR_IDLE < CLEAR_SURFACE 3 < draw2 and notes assumption"
             (and (= (length draws) 2) p-wfi p-clr
                  (< (first draws) p-wfi p-clr (second draws))
                  (not (null (getf rep :assumptions)))
                  (eq (car (rsx-verify-order all :check-known nil)) :ok))))))

;; 13b. NV0039 copy into local memory stays ordered against CLEAR_SURFACE 0xF0 and CLEAR_SURFACE 3,
;;      and CLEAR_SURFACE 3 before copy into local memory flushes :rop-depth first.
(let ((st-c2clr (append (make-draw-goal :surface #x1000000 :size 64)
                        '((NV0039_SET_OBJECT #x31337303)
                          (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                          (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                          (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x1000000)
                          (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                          (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                          (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                          (NV4097_SET_COLOR_CLEAR_VALUE #xFF000000)
                          (NV4097_CLEAR_SURFACE #xF0)
                          ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                          (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-c2clr :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "copy into X before CLEAR_SURFACE 0xF0 keeps copy < clear < draw"
             (and p-not p-clr p-drw (< p-not p-clr p-drw)
                  (eq (car (rsx-verify-order all)) :ok))))))

(let ((st-c2zclr (append (make-draw-goal :surface #x1000000 :size 64)
                         '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                           (NV4097_SET_SURFACE_PITCH_Z 256)
                           (NV0039_SET_OBJECT #x31337303)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                           (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x1200000)
                           (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                           (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                           (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                           (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                           (NV4097_CLEAR_SURFACE #x03)
                           ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                           (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-c2zclr :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "copy into X before CLEAR_SURFACE 3 keeps copy < clear < draw"
             (and p-not p-clr p-drw (< p-not p-clr p-drw)
                  (eq (car (rsx-verify-order all)) :ok))))))

(let ((st-zclr2c (append (make-draw-goal :surface #x1000000 :size 64)
                         '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                           (NV4097_SET_SURFACE_PITCH_Z 256)
                           (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                           (NV4097_CLEAR_SURFACE #x03)
                           (NV0039_SET_OBJECT #x31337303)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                           (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x1200000)
                           (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                           (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                           (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-zclr2c :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-fl (or (pos-of 'NV4097_ZCULL_SYNC all) (pos-of 'NV4097_WAIT_FOR_IDLE all)))
          (p-not (pos-of 'NV0039_BUFFER_NOTIFY all)))
      (check "CLEAR_SURFACE 3 before copy into local memory flushes :rop-depth first"
             (and p-clr p-fl p-not (< p-clr p-fl p-not)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 13c. Copy out of a depth surface that is no longer bound (ZETA_OFFSET X, CLEAR 3, ZETA_OFFSET Y, copy out of X)
(let ((st-ubz (append (make-draw-goal :surface #x1000000 :size 64)
                      '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                        (NV4097_SET_SURFACE_PITCH_Z 256)
                        (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                        (NV4097_CLEAR_SURFACE #x03)
                        (NV4097_SET_SURFACE_ZETA_OFFSET #x1280000)
                        (NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x1200000) (NV0039_OFFSET_OUT #x30000)
                        (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                        (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-ubz :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
          (p-not (pos-of 'NV0039_BUFFER_NOTIFY all)))
      (check "copy out of unbound drawn depth X gets ZCULL_SYNC before copy"
             (and p-clr p-zc p-not (< p-clr p-zc p-not)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 13d. Two draw words in one BEGIN/END with depth test & mask on (and two consecutive depth-tested batches)
;;      verify cleanly with ZERO spurious ZCULL_SYNC.
(let ((st-2d (append (make-draw-goal :surface #x1000000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1) (NV4097_SET_DEPTH_FUNC #x201)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5)
                       (NV4097_DRAW_ARRAYS #x02000000)
                       (NV4097_DRAW_ARRAYS #x02000003)
                       (NV4097_SET_BEGIN_END 0)
                       (NV4097_SET_BEGIN_END 5)
                       (NV4097_DRAW_ARRAYS #x02000006)
                       (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-2d :complete-context t)
    (declare (ignore ctx rep))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "two depth-tested draw words in one BEGIN/END + next batch need zero ZCULL_SYNC and verify cleanly"
             (and (= (length draws) 3)
                  (null (pos-of 'NV4097_ZCULL_SYNC all))
                  (null (pos-of 'NV4097_WAIT_FOR_IDLE all))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 13e. draw 1 samples X (not drawn before), ZETA_OFFSET X, CLEAR_SURFACE 3, draw 2:
;;      CLEAR_SURFACE 3 stays after draw 1 (WAR on :texture-mem) and verifies cleanly.
(let ((st-twar (append (make-draw-goal :surface #x1000000 :size 64)
                       '((NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                         (NV4097_SET_SURFACE_PITCH_Z 256)
                         (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                         ((NV4097_SET_TEXTURE_OFFSET 0) #x1200000)
                         ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                         ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                         ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                         ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_CLEAR_SURFACE #x03)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-twar :complete-context t)
    (declare (ignore ctx rep))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "draw1 sampling X before CLEAR_SURFACE 3 on X keeps draw1 < CLEAR_SURFACE 3 < draw2"
             (and (= (length draws) 2) p-clr
                  (< (first draws) p-clr (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 13f. draw into colour X, bind ZETA_OFFSET X with colour Y, copy out of X:
;;      copy reads BOTH :color-mem and :depth-mem (flushes :rop-color cleanly, no :cross-queue-war).
(let ((st-dual (append (make-draw-goal :surface #x1000000 :size 64)
                       '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_SURFACE_COLOR_AOFFSET #x1080000)
                         (NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                         (NV4097_SET_SURFACE_PITCH_Z 256)
                         (NV0039_SET_OBJECT #x31337303)
                         (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                         (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                         (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x30000)
                         (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                         (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                         (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-dual :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-drw (pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-not (pos-of 'NV0039_BUFFER_NOTIFY all)))
      (check "draw into X, ZETA_OFFSET X with colour Y, copy out of X flushes :rop-color and verifies cleanly"
             (and p-drw p-wfi p-not (< p-drw p-wfi p-not)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 13g. NV0039 copy out of local memory X before CLEAR_SURFACE 3 on X (with no prior depth draw):
;;      preserves copy < drain < CLEAR_SURFACE 3 cross-queue WAR order and verifies cleanly.
(let ((st-c2zclr (append (make-draw-goal :surface #x1000000 :size 64)
                         '((NV0039_SET_OBJECT #x31337303)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                           (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                           (NV0039_OFFSET_IN #x1200000) (NV0039_OFFSET_OUT #x30000)
                           (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                           (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                           (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                           (NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                           (NV4097_SET_SURFACE_PITCH_Z 256)
                           (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                           (NV4097_CLEAR_SURFACE #x03)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-c2zclr :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "copy out of local X before CLEAR_SURFACE 3 on X keeps copy < drain < clear"
             (and p-not p-wfi p-clr (< p-not p-wfi p-clr)
                  (eq (car (rsx-verify-order all)) :ok))))))

(format t "case 13 (#4547: unknown surface overlap, NV0039 local writes, unbound depth copy, coherent depth draws, tex WAR, dual copy): ok~%")

;;; ---- Case 14: Issue #4563 regressions (uncached :sampled-mem WAR, non-integer size reset,
;;;               post-flip cache survival, resource/word :assumptions, in-batch unknown RTT refusal) --
;; 14a. Draw 1 samples X; X becomes colour target; disjoint texture Y; BEGIN, two draw words, END:
;;      WAR order uses uncached :sampled-mem so :tex-l2 is NOT staled between the two draw words.
(let ((st-s2d (append (make-draw-goal :surface #x1080000 :size 64)
                      '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                        ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                        ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                        ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                        ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                        ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                        ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                        (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                        (NV4097_SET_SURFACE_COLOR_AOFFSET #x1000000)
                        ((NV4097_SET_TEXTURE_OFFSET 0) #x1200000)
                        (NV4097_SET_BEGIN_END 5)
                        (NV4097_DRAW_ARRAYS #x02000000)
                        (NV4097_DRAW_ARRAYS #x02000003)
                        (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-s2d :complete-context t)
    (declare (ignore ctx rep))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all)))
      (check "draw1 samples X, X becomes colour target with disjoint texture Y and two draw words plans and verifies cleanly"
             (and (= (length draws) 3)
                  (< (first draws) (second draws) (third draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 14b. Non-integer size word (:patched) clears prior size to unknown:
;;      LINE_COUNT 1, copy, LINE_COUNT :patched, copy out of 0x11FF000, ZETA_OFFSET 0x1200000, CLEAR_SURFACE 3
;;      must keep second copy < drain < CLEAR_SURFACE 3 and name (:nv0039-in NV0039_LINE_COUNT) in :assumptions.
(let ((st-psz (append (make-draw-goal :surface #x1000000 :size 64)
                      '((NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x1080000) (NV0039_OFFSET_OUT #x30000)
                        (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                        (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 1)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)
                        (NV0039_LINE_COUNT :patched)
                        (NV0039_OFFSET_IN #x11FF000)
                        (NV0039_BUFFER_NOTIFY 0)
                        (NV4097_SET_SURFACE_ZETA_OFFSET #x1200000)
                        (NV4097_SET_SURFACE_PITCH_Z 256)
                        (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                        (NV4097_CLEAR_SURFACE #x03)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-psz :complete-context t)
    (declare (ignore ctx))
    (let ((nots (all-pos-of 'NV0039_BUFFER_NOTIFY all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "non-integer LINE_COUNT :patched clears prior size, keeps copy2 < CLEAR_SURFACE 3, and names NV0039_LINE_COUNT"
             (and (= (length nots) 2) p-clr (< (second nots) p-clr)
                  (member '(:nv0039-in NV0039_LINE_COUNT) (getf rep :assumptions) :test #'equal)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 14c. Flip + wait-flip does NOT flush :rop-depth, drain :dma, or invalidate :tex-l2 across stages:
;;      (1) CLEAR_SURFACE 3 on X, flip + wait-flip, colour draw into X -> ZCULL_SYNC before colour draw
(let ((wait-flip '((NV406E_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
                   (NV406E_SEMAPHORE_OFFSET #x10)
                   (NV406E_SEMAPHORE_ACQUIRE 0))))
  (let ((stages (list (append (make-draw-goal :surface #x1080000 :size 64)
                              '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                                (NV4097_SET_SURFACE_PITCH_Z 256)
                                (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                                (NV4097_CLEAR_SURFACE #x03)))
                      '((GCM_FLIP_COMMAND 0))
                      wait-flip
                      (append (make-draw-goal :surface #x1000000 :size 64)
                              '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                                ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                                (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))))
    (multiple-value-bind (all ctx reps)
        (rsx-plan-stages stages :complete-context t)
      (declare (ignore ctx reps))
      (let ((p-flp (pos-of 'GCM_FLIP_COMMAND all))
            (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
            (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
        (check "CLEAR_SURFACE 3 on X, flip, colour draw into X flushes :rop-depth after flip"
               (and p-flp p-zc p-drw (< p-flp p-zc p-drw)
                    (eq (car (rsx-verify-order all)) :ok))))))

  ;;      (2) CLEAR_SURFACE 3 on X, flip + wait-flip, copy out of X -> ZCULL_SYNC before copy
  (let ((stages (list (append (make-draw-goal :surface #x1080000 :size 64)
                              '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                                (NV4097_SET_SURFACE_PITCH_Z 256)
                                (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                                (NV4097_CLEAR_SURFACE #x03)))
                      '((GCM_FLIP_COMMAND 0))
                      wait-flip
                      '((NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x30000)
                        (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                        (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
    (multiple-value-bind (all ctx reps)
        (rsx-plan-stages stages :complete-context t)
      (declare (ignore ctx reps))
      (let ((p-flp (pos-of 'GCM_FLIP_COMMAND all))
            (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
            (p-not (pos-of 'NV0039_BUFFER_NOTIFY all)))
        (check "CLEAR_SURFACE 3 on X, flip, copy out of X flushes :rop-depth after flip"
               (and p-flp p-zc p-not (< p-flp p-zc p-not)
                    (eq (car (rsx-verify-order all)) :ok))))))

  ;;      (3) copy out of X, flip + wait-flip, CLEAR_SURFACE 3 on X -> WAIT_FOR_IDLE drains :dma after flip
  (let ((stages (list '((NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x30000)
                        (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                        (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))
                      '((GCM_FLIP_COMMAND 0))
                      wait-flip
                      (append (make-draw-goal :surface #x1080000 :size 64)
                              '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                                (NV4097_SET_SURFACE_PITCH_Z 256)
                                (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                                (NV4097_CLEAR_SURFACE #x03))))))
    (multiple-value-bind (all ctx reps)
        (rsx-plan-stages stages :complete-context t)
      (declare (ignore ctx reps))
      (let ((p-flp (pos-of 'GCM_FLIP_COMMAND all))
            (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
            (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
        (check "copy out of X, flip, CLEAR_SURFACE 3 on X drains :dma after flip"
               (and p-flp p-wfi p-clr (< p-flp p-wfi p-clr)
                    (eq (car (rsx-verify-order all)) :ok))))))

  ;;      (4) depth drawn into X, flip + wait-flip, X sampled -> ZCULL_SYNC + INVALIDATE_L2 after flip
  (let ((stages (list (append (make-draw-goal :surface #x1080000 :size 64)
                              '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                                (NV4097_SET_SURFACE_PITCH_Z 256)
                                (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                                (NV4097_CLEAR_SURFACE #x03)))
                      '((GCM_FLIP_COMMAND 0))
                      wait-flip
                      (append (make-draw-goal :surface #x1080000 :size 64)
                              '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                                ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                                ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                                ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                                ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                                ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                                ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                                (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))))
    (multiple-value-bind (all ctx reps)
        (rsx-plan-stages stages :complete-context t)
      (declare (ignore ctx reps))
      (let ((p-flp (pos-of 'GCM_FLIP_COMMAND all))
            (p-zc (pos-of 'NV4097_ZCULL_SYNC all))
            (p-l2 (pos-of 'NV4097_INVALIDATE_L2 all))
            (p-drw (pos-of 'NV4097_DRAW_ARRAYS all)))
        (check "depth drawn into X, flip, X sampled flushes :rop-depth and invalidates L2 after flip"
               (and p-flp p-zc p-l2 p-drw (< p-flp p-zc p-l2 p-drw)
                    (eq (car (rsx-verify-order all)) :ok)))))))

;; 14d. Unknown-offset textured draw inside a two-draw batch is still refused (cannot flush/inv mid-BEGIN/END)
;;      and the refusal message names the missing NV4097_SET_TEXTURE_OFFSET word.
(let ((res-inb (let ((*cmdplan-refuse-tag* 'rsx-refused))
                 (catch 'rsx-refused
                   (rsx-plan-order
                    (append (make-draw-goal :surface #x1000000 :size 64)
                            '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                              ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                              ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                              (NV4097_SET_BEGIN_END 5)
                              (NV4097_DRAW_ARRAYS #x02000000)
                              (NV4097_DRAW_ARRAYS #x02000003)
                              (NV4097_SET_BEGIN_END 0)))
                    :complete-context t)))))
  (check "unknown-offset textured draw inside a two-draw BEGIN/END batch is refused naming NV4097_SET_TEXTURE_OFFSET"
         (and (consp res-inb) (eq (car res-inb) :refused)
              (stringp (second res-inb))
              (search "NV4097_SET_TEXTURE_OFFSET" (second res-inb)))))

(format t "case 14 (#4563: uncached :sampled-mem WAR, non-integer size reset, post-flip caches, resource assumptions, in-batch refusal): ok~%")

;;; ---- Case 15: Issue #4577 regressions (caller wait + copy WAR, non-integer depth/stencil/blend,
;;;               caller wait + overlapping clear, captured assumption words + target B..D,
;;;               no :all-local-surfaces when NV0039 out is known, stage-local sampled-tex) --
;; 15a. Caller WAIT_FOR_IDLE or BACK_END_WRITE_SEMAPHORE_RELEASE after copy out of depth X does NOT
;;      clear copied-in-local: CLEAR_SURFACE 3 stays strictly after copy (both with and without prior draw).
(dolist (wait-ops '(((NV4097_WAIT_FOR_IDLE 0))
                    ((NV4097_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
                     (NV4097_SET_SEMAPHORE_OFFSET #x10)
                     (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE 1))))
  (let* ((wname (car (car (last wait-ops))))
         (st (append (make-draw-goal :surface #x1080000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV0039_SET_OBJECT #x31337303)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                       (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x30000)
                       (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                       (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                       (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))
                     wait-ops
                     '((NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                       (NV4097_CLEAR_SURFACE 3)
                       (NV4097_SET_SURFACE_COLOR_AOFFSET #x1000000)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
    (multiple-value-bind (all ctx rep)
        (rsx-plan-order st :complete-context t)
      (declare (ignore ctx rep))
      (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
            (p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
            (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
        (check (format nil "draw < copy < ~S < CLEAR_SURFACE 3 < colour draw keeps copy before clear" wname)
               (and (= (length draws) 2) p-not p-clr
                    (< (first draws) p-not p-clr (second draws))
                    (eq (car (rsx-verify-order all)) :ok))))))
  ;; Without prior draw: copy out of X; wait-op; CLEAR_SURFACE 3 on X plans cleanly with copy < clear
  (let* ((wname (car (car (last wait-ops))))
         (st2 (append (make-draw-goal :surface #x1080000 :size 64)
                      '((NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x30000)
                        (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                        (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))
                      wait-ops
                      '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                        (NV4097_SET_SURFACE_PITCH_Z 256)
                        (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                        (NV4097_CLEAR_SURFACE 3)))))
    (multiple-value-bind (all ctx rep)
        (rsx-plan-order st2 :complete-context t)
      (declare (ignore ctx rep))
      (let ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
            (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
        (check (format nil "copy < ~S < CLEAR_SURFACE 3 (no prior draw) plans with copy before clear" wname)
               (and p-not p-clr (< p-not p-clr)
                    (eq (car (rsx-verify-order all)) :ok)))))))

;; 15b. Non-integer depth/stencil/blend enable or mask words (:patched) count as ON, never keeping prior 0.
(let ((st-pd (append (make-draw-goal :surface #x1080000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0)
                       (NV4097_SET_DEPTH_MASK 0)
                       (NV4097_SET_DEPTH_TEST_ENABLE :patched)
                       (NV4097_SET_DEPTH_MASK :patched)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0)
                       (NV4097_SET_DEPTH_MASK 0)
                       (NV4097_SET_SURFACE_COLOR_AOFFSET #x1000000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-pd :complete-context t)
    (declare (ignore ctx rep))
    (let ((draws (all-pos-of 'NV4097_DRAW_ARRAYS all))
          (p-zc (pos-of 'NV4097_ZCULL_SYNC all)))
      (check "SET_DEPTH_TEST_ENABLE/MASK :patched after 0 counts as ON and inserts ZCULL_SYNC before colour draw into X"
             (and (= (length draws) 2) p-zc (< (first draws) p-zc (second draws))
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 15c. Caller WAIT_FOR_IDLE before overlapping colour+depth clear keeps WAIT_FOR_IDLE before clear (no :dirty-cache-read).
(let ((st-wc (append (make-draw-goal :surface #x1000000 :size 64)
                     '((NV4097_SET_SURFACE_ZETA_OFFSET #x1000000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_DEPTH_TEST_ENABLE 1) (NV4097_SET_DEPTH_MASK 1)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV4097_WAIT_FOR_IDLE 0)
                       (NV4097_SET_COLOR_CLEAR_VALUE #xFF000000)
                       (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                       (NV4097_CLEAR_SURFACE #xF3)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-wc :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-drw (pos-of 'NV4097_DRAW_ARRAYS all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-clr (pos-of 'NV4097_CLEAR_SURFACE all)))
      (check "caller WAIT_FOR_IDLE before overlapping colour+depth clear stays between draw and clear"
             (and p-drw p-wfi p-clr (< p-drw p-wfi p-clr)
                  (eq (car (rsx-verify-order all)) :ok))))))

;; 15d. :assumptions records the word missing at the earlier draw/copy (CLIP_VERTICAL, not PITCH_A),
;;      uses target B..D register names (BOFFSET/PITCH_B), and omits :all-local-surfaces when NV0039 out is known.
(let ((st-clip (append (remove-if (lambda (it) (sym= (cmd-item-head it) 'NV4097_SET_SURFACE_CLIP_VERTICAL))
                                  (make-draw-goal :surface #x1000000 :size 64))
                       '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                         (NV4097_SET_SURFACE_CLIP_VERTICAL #x00400000)
                         (NV4097_SET_SURFACE_ZETA_OFFSET #x1010000)
                         (NV4097_SET_SURFACE_PITCH_Z 256)
                         (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                         (NV4097_CLEAR_SURFACE 3)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-clip :complete-context t)
    (declare (ignore all ctx))
    (let ((assump (getf rep :assumptions)))
      (check "draw without CLIP_VERTICAL followed by CLIP_VERTICAL + clear names CLIP_VERTICAL, not PITCH_A"
             (and (member '(:surface-color NV4097_SET_SURFACE_CLIP_VERTICAL) assump :test #'equal)
                  (not (member '(:surface-color NV4097_SET_SURFACE_PITCH_A) assump :test #'equal)))))))

(let ((st-tb (append (make-draw-goal :surface #x1080000 :size 64)
                     '((NV4097_SET_SURFACE_COLOR_TARGET 2)
                       (NV4097_SET_SURFACE_COLOR_BOFFSET #x1000000)
                       (NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                       ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                       (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)
                       (NV4097_SET_SURFACE_ZETA_OFFSET #x1010000)
                       (NV4097_SET_SURFACE_PITCH_Z 256)
                       (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                       (NV4097_CLEAR_SURFACE 3)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-tb :complete-context t)
    (declare (ignore all ctx))
    (let ((assump (getf rep :assumptions)))
      (check "target B missing pitch names NV4097_SET_SURFACE_PITCH_B, not PITCH_A"
             (and (member '(:surface-color NV4097_SET_SURFACE_PITCH_B) assump :test #'equal)
                  (not (member '(:surface-color NV4097_SET_SURFACE_PITCH_A) assump :test #'equal)))))))

(let ((st-nv (append (make-draw-goal :surface #x1000000 :size 64)
                     '((NV0039_SET_OBJECT #x31337303)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                       (NV0039_OFFSET_IN #x30000) (NV0039_OFFSET_OUT #x1200000)
                       (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                       (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                       (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))))
  (multiple-value-bind (all ctx rep)
      (rsx-plan-order st-nv :complete-context t)
    (declare (ignore all ctx))
    (check "NV0039 copy into local memory with every word known emits no :all-local-surfaces assumption"
           (not (member '(:nv0039-out :all-local-surfaces) (getf rep :assumptions) :test #'equal)))))

;; 15e. sampled-tex does not accumulate across stages (remains empty in persisted context props).
(let ((stages (list (append (make-draw-goal :surface #x1000000 :size 64)
                            '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                              ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                              ((NV4097_SET_TEXTURE_OFFSET 0) #x1200000)
                              ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                              ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                              ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                              ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                              (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0)))
                    '(((NV4097_SET_TEXTURE_OFFSET 0) #x1240000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000003) (NV4097_SET_BEGIN_END 0)))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages :complete-context t)
    (declare (ignore all reps))
    (check "sampled-tex is stage-local and does not accumulate in persisted context props"
           (null (getf (core::cmd-ctx-props ctx) :sampled-tex)))))

(format t "case 15 (#4577: caller wait copy WAR, non-integer depth/stencil/blend, wait+clear, assumptions, stage-local sampled-tex): ok~%")

;; 16. Issue #4603 regressions: copied-in-local cleared on settled WAIT_FOR_IDLE (not semaphore release),
;;     and WAIT_FOR_IDLE inside a single draw batch refuses cleanly instead of signalling raw error.
(let* ((mk-copy (lambda (off)
                  `((NV0039_SET_OBJECT #x31337303)
                    (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                    (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                    (NV0039_OFFSET_IN ,off) (NV0039_OFFSET_OUT #x20000)
                    (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                    (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 16)
                    (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))))
       (stages-wfi (list (append (make-draw-goal :surface #x1000000 :size 64)
                                 (funcall mk-copy #x1000000)
                                 '((NV4097_WAIT_FOR_IDLE 0)))
                         (append (funcall mk-copy #x1010000)
                                 '((NV4097_WAIT_FOR_IDLE 0)))
                         (append (funcall mk-copy #x1020000)
                                 '((NV4097_WAIT_FOR_IDLE 0)))))
       (stages-sem (list (append (make-draw-goal :surface #x1000000 :size 64)
                                 (funcall mk-copy #x1000000)
                                 '((NV4097_SET_SEMAPHORE_OFFSET #x10)
                                   (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE 1))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-wfi :complete-context t)
    (declare (ignore all reps))
    (check "settled WAIT_FOR_IDLE clears copied-in-local so multi-frame copies stay bounded"
           (null (getf (core::cmd-ctx-props ctx) :copied-in-local))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages stages-sem :complete-context t)
    (declare (ignore all reps))
    (check "BACK_END_WRITE_SEMAPHORE_RELEASE preserves copied-in-local (does not drain :dma)"
           (not (null (getf (core::cmd-ctx-props ctx) :copied-in-local))))))

(let* ((st-cyc (append (make-draw-goal :surface #x1000000 :size 64)
                       '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                         ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                         ((NV4097_SET_TEXTURE_OFFSET 0) #x1000000)
                         ((NV4097_SET_TEXTURE_FORMAT 0) #x0001A529)
                         ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00400040)
                         ((NV4097_SET_TEXTURE_CONTROL3 0) 256)
                         ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                         (NV4097_SET_BEGIN_END 5)
                         (NV4097_DRAW_ARRAYS #x02000000)
                         (NV4097_WAIT_FOR_IDLE 0)
                         (NV4097_DRAW_ARRAYS #x02000003)
                         (NV4097_SET_BEGIN_END 0))))
       (res (let ((*cmdplan-refuse-tag* 'rsx-refused))
              (catch 'rsx-refused
                (rsx-plan-order st-cyc :complete-context t)))))
  (check "WAIT_FOR_IDLE between two draws in one batch refuses cleanly through *cmdplan-refuse-tag*"
         (and (consp res)
              (eq (car res) :refused)
              (search "cyclic command dependencies" (second res)))))

(format t "case 16 (#4603: bounded copied-in-local on WAIT_FOR_IDLE, cyclic batch wait refuses): ok~%")

;; 17. (#4643) Main-memory texture (NV4097_SET_TEXTURE_FORMAT location=2) copied over via NV0039:
;;     NV47 texture L2 caches main-memory texels too, so overlapping copy->sample requires INVALIDATE_L2,
;;     verifier rejects missing INVALIDATE_L2 with :stale-cache-read (:tex-l2), and disjoint main-memory copy skips L2.
(let* ((main-fmt (rsx-word NV4097_SET_TEXTURE_FORMAT :location 2 :borderless 1 :dimension 2 :format #xA5 :levels 1))
       (st1 (append (make-draw-goal :surface #x1000000 :size 64)
                    `((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                      ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x1300000)
                      ((NV4097_SET_TEXTURE_OFFSET 0) #x20000)
                      ((NV4097_SET_TEXTURE_FORMAT 0) ,main-fmt)
                      ((NV4097_SET_TEXTURE_IMAGE_RECT 0) #x00080008)
                      ((NV4097_SET_TEXTURE_CONTROL3 0) 32)
                      ((NV4097_SET_TEXTURE_CONTROL0 0) #x80000000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))
       (copy-overlap '((NV0039_SET_OBJECT #x31337303)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                       (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                       (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x20000)
                       (NV0039_PITCH_IN 32) (NV0039_PITCH_OUT 32)
                       (NV0039_LINE_LENGTH_IN 32) (NV0039_LINE_COUNT 8)
                       (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))
       (copy-disjoint '((NV0039_SET_OBJECT #x31337303)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001)
                        (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                        (NV0039_OFFSET_IN #x10000) (NV0039_OFFSET_OUT #x40000)
                        (NV0039_PITCH_IN 32) (NV0039_PITCH_OUT 32)
                        (NV0039_LINE_LENGTH_IN 32) (NV0039_LINE_COUNT 8)
                        (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))
       (st3 '((NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st1 copy-overlap st3) :complete-context t)
    (declare (ignore ctx reps))
    (let* ((p-not (pos-of 'NV0039_BUFFER_NOTIFY all))
           (p-l2 (position-if (lambda (it) (eq (core::cmd-item-head it) 'NV4097_INVALIDATE_L2)) all :start (1+ p-not)))
           (p-dr2 (position-if (lambda (it) (eq (core::cmd-item-head it) 'NV4097_DRAW_ARRAYS)) all :start (1+ p-not)))
           (ver (rsx-verify-order all :check-known t))
           (no-l2 (remove-if (lambda (it) (eq (core::cmd-item-head it) 'NV4097_INVALIDATE_L2)) all))
           (ver-bad (rsx-verify-order no-l2 :check-known t)))
      (check "overlapping main-memory texture copy inserts INVALIDATE_L2 before draw"
             (and p-l2 p-dr2 (< p-not p-l2) (< p-l2 p-dr2)))
      (check "overlapping main-memory texture copy plan verifies :ok" (eq (car ver) :ok))
      (check "missing INVALIDATE_L2 after main-memory texture copy fails with :stale-cache-read (:tex-l2)"
             (and (eq (car ver-bad) :error)
                  (some (lambda (v) (and (eq (third v) :stale-cache-read)
                                         (member :tex-l2 (fourth v))))
                        (second ver-bad))))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st1 copy-disjoint st3) :complete-context t)
    (declare (ignore ctx reps))
    (check "disjoint main-memory copy emits no INVALIDATE_L2"
           (null (pos-of 'NV4097_INVALIDATE_L2 all)))
    (check "disjoint main-memory copy plan verifies :ok"
           (eq (car (rsx-verify-order all :check-known t)) :ok))))

;; 16b. (#4643) Local-to-local NV0039 copy also writes :vertex-mem, so a following draw needs INVALIDATE_VERTEX_CACHE_FILE.
(let* ((st1 (append (make-draw-goal :surface #x1000000 :size 64)
                    '((NV4097_SET_DEPTH_TEST_ENABLE 0) (NV4097_SET_DEPTH_MASK 0)
                      ((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) #x200000)
                      (NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))
       (copy-ll '((NV0039_SET_OBJECT #x31337303)
                  (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                  (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0000)
                  (NV0039_OFFSET_IN #x100000) (NV0039_OFFSET_OUT #x200000)
                  (NV0039_PITCH_IN 96) (NV0039_PITCH_OUT 96)
                  (NV0039_LINE_LENGTH_IN 96) (NV0039_LINE_COUNT 1)
                  (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0)))
       (st3 '((NV4097_SET_BEGIN_END 5) (NV4097_DRAW_ARRAYS #x02000000) (NV4097_SET_BEGIN_END 0))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st1 copy-ll st3) :complete-context t)
    (declare (ignore ctx reps))
    (check "local->local copy inserts INVALIDATE_VERTEX_CACHE_FILE before draw"
           (not (null (pos-of 'NV4097_INVALIDATE_VERTEX_CACHE_FILE all))))
    (check "local->local copy plan verifies :ok"
           (eq (car (rsx-verify-order all :check-known t)) :ok))))

(format t "case 17 (#4643: main-memory texture copy invalidates tex-l2, disjoint skips, local->local copy invalidates vertex cache): ok~%")

;;; ---- Case 18: Issue #4676 regressions (NV0039 notifier DMA, unbroken :m2mf scope, no legacy clear-rect) --
(let* ((st-clr (list
                '(NV4097_SET_SURFACE_FORMAT #x06060148)
                '(NV4097_SET_SURFACE_PITCH_A 256)
                '(NV4097_SET_SURFACE_COLOR_AOFFSET #x1000000)
                '(NV4097_SET_SURFACE_PITCH_Z 256)
                '(NV4097_SET_SURFACE_ZETA_OFFSET #x1010000)
                '(NV4097_SET_SURFACE_COLOR_TARGET 1)
                '(NV4097_SET_SURFACE_CLIP_HORIZONTAL #x00400000)
                '(NV4097_SET_SURFACE_CLIP_VERTICAL #x00400000)
                '(NV4097_SET_SHADER_WINDOW #x1040)
                '(NV4097_SET_SCISSOR_HORIZONTAL #x00400000)
                '(NV4097_SET_SCISSOR_VERTICAL #x00400000)
                '(NV4097_SET_COLOR_CLEAR_VALUE #xFF202040)
                '(NV4097_CLEAR_SURFACE #xF0)))
       (st-cpy '((NV0039_SET_OBJECT #x31337303)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0000)
                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #xFEED0001)
                 (NV0039_OFFSET_IN #x1000000) (NV0039_OFFSET_OUT #x20000)
                 (NV0039_PITCH_IN 256) (NV0039_PITCH_OUT 256)
                 (NV0039_LINE_LENGTH_IN 256) (NV0039_LINE_COUNT 64)
                 (NV0039_FORMAT #x101) (NV0039_BUFFER_NOTIFY 0))))
  (multiple-value-bind (all ctx reps)
      (rsx-plan-stages (list st-clr st-cpy) :complete-context t)
    (declare (ignore ctx reps))
    (let ((p-clr (pos-of 'NV4097_CLEAR_SURFACE all))
          (p-not-dma (pos-of 'NV0039_SET_CONTEXT_DMA_NOTIFIES all))
          (p-wfi (pos-of 'NV4097_WAIT_FOR_IDLE all))
          (p-off (pos-of 'NV0039_OFFSET_IN all))
          (p-buf (pos-of 'NV0039_BUFFER_NOTIFY all)))
      (check "CLEAR_SURFACE synthesizes no legacy 0x1D98/0x1D9C clear-rect methods"
             (and (null (pos-of 'NV4097_SET_CLEAR_RECT_HORIZONTAL all))
                  (null (pos-of 'NV4097_SET_CLEAR_RECT_VERTICAL all))))
      (check "NV0039 copy synthesizes NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200 before OFFSET_IN"
             (and p-not-dma p-off (< p-not-dma p-off)
                  (equal (nth p-not-dma all) '(NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200))))
      (check "NV4097_WAIT_FOR_IDLE is hoisted before NV0039_OFFSET_IN (outside :m2mf scope)"
             (and p-clr p-wfi p-off p-buf (< p-clr p-wfi p-off p-buf)))
      (check "clear + copy plan verifies :ok" (eq (car (rsx-verify-order all :check-known t)) :ok))
      (let* ((no-not (remove 'NV0039_SET_CONTEXT_DMA_NOTIFIES all :key #'cmd-item-head :test #'sym=))
             (ver-no-not (rsx-verify-order no-not :check-known t))
             (split-m2mf (append (subseq all 0 (1+ p-off))
                                 '((NV4097_WAIT_FOR_IDLE 0))
                                 (subseq all (1+ p-off))))
             (ver-split (rsx-verify-order split-m2mf :check-known t)))
        (check "verifier rejects NV0039_BUFFER_NOTIFY without NV0039_SET_CONTEXT_DMA_NOTIFIES"
               (and (eq (car ver-no-not) :error)
                    (some (lambda (v) (and (eq (third v) :unknown-state)
                                           (eq (fourth v) :dma-0039-notifies)))
                          (second ver-no-not))))
        (check "verifier rejects NV4097_WAIT_FOR_IDLE inside :m2mf scope"
               (and (eq (car ver-split) :error)
                    (some (lambda (v) (and (eq (third v) :forbidden-in-scope)
                                           (eq (fourth v) :m2mf)))
                          (second ver-split))))))))

(format t "case 18 (#4676: NV0039 notifier DMA, unbroken :m2mf scope, no legacy clear-rect): ok~%")

(format t "rsx_effects: ok~%")
