;;;; cmdplan.lisp - host-neutral tests for src/core/cmdplan.lisp (core_cmdplan).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies the declarative command-effect solver on a synthetic command ISA (:test-dev):
;;;;   1. Transitive initial-state synthesis and refusal of missing required state with no default;
;;;;   2. Scrambled command list ordered strictly from state RAW/WAW/cursor dependencies;
;;;;   3. Scope enforcement (:opens/:closes/:inside/:forbids) and barrier hoisting out of open scopes;
;;;;   4. Minimum-cost cache invalidation/flush cover (surgical invalidator vs expensive drain);
;;;;   5. Multi-stage solving with external writes, cross-queue WAR drain, and post-clobber re-init;
;;;;   6. Independent CMDPLAN-VERIFY catches every violation class (unknown state, forbidden-in-scope,
;;;;      outside-scope, stale cache read, dirty write-cache read, cross-queue WAR, unclosed scope).

(in-package :core)

(defun check (what ok)
  (unless ok (error "core_cmdplan FAILED: ~A" what)))

(defun pos-of (name items)
  (position name items :key #'cmd-item-head :test #'same-name-p))

;;; ---- Synthetic host-neutral command ISA (:test-dev) ------------------------------------------------

(define-cmd-isa :test-dev :doc "Synthetic command ISA for testing core:cmdplan.")

(define-cmd-cache :test-dev :v-cache   :memory (:v-mem)   :kind :read)
(define-cmd-cache :test-dev :t-cache   :memory (:t-mem)   :kind :read)
(define-cmd-cache :test-dev :p-cache   :memory (:p-mem)   :kind :read)
(define-cmd-cache :test-dev :wb-color  :memory (:c-mem)   :kind :write)

(define-cmd-effects :test-dev
  (DEV_BIND_OBJ     :queue :gfx :writes (:obj) :forbids (:batch) :cost 1 :initial (1) :role-rank 5)
  (DEV_BIND_DMA     :queue :gfx :reads (:obj) :writes (:dma) :forbids (:batch) :cost 2 :initial (#x100) :role-rank 10)
  (DEV_SET_TARGET   :queue :gfx :reads (:obj :dma) :writes (:target) :forbids (:batch) :cost 2 :role-rank 20)
  (DEV_SET_BLEND    :queue :gfx :reads (:obj) :writes (:blend) :forbids (:batch) :cost 1 :initial (0) :role-rank 25)
  (DEV_PROG_LOAD    :queue :gfx :reads (:obj) :writes (:p-cursor) :forbids (:batch) :cost 1 :initial (0) :role-rank 30)
  (DEV_PROG_WORD    :queue :gfx :reads (:obj :p-cursor) :writes (:p-cursor :prog) :forbids (:batch) :cost 4 :role-rank 32)
  (DEV_INV_V        :queue :gfx :reads (:obj) :cache-invalidates (:v-cache) :forbids (:batch) :cost 30 :barrier-args (0) :barrier-p t :role-rank 50)
  (DEV_INV_T        :queue :gfx :reads (:obj) :cache-invalidates (:t-cache) :forbids (:batch) :cost 50 :barrier-args (1) :barrier-p t :role-rank 50)
  (DEV_INV_ALL      :queue :gfx :reads (:obj) :cache-invalidates (:v-cache :t-cache :p-cache) :forbids (:batch) :cost 900 :barrier-args (0) :barrier-p t :role-rank 50)
  (DEV_FLUSH_WB     :queue :gfx :reads (:obj) :cache-flushes (:wb-color) :forbids (:batch) :cost 120 :barrier-args (0) :barrier-p t :role-rank 82)
  (DEV_WAIT_IDLE    :queue :gfx :reads (:obj) :cache-flushes (:wb-color) :drains (:gfx :dma) :forbids (:batch) :cost 5000 :barrier-args (0) :barrier-p t :role-rank 85)
  (DEV_WAIT_FLIP    :queue :sync :drains (:disp) :forbids (:batch) :cost 20 :barrier-args (0) :barrier-p t :role-rank 87)
  (DEV_BEGIN        :queue :gfx :reads (:obj) :opens :batch :cost 1 :role-rank 60)
  (DEV_END          :queue :gfx :reads (:obj) :closes :batch :cost 1 :role-rank 80)
  (DEV_DRAW         :queue :gfx :reads (:obj :dma :target :blend :prog) :mem-reads (:v-mem :t-mem :p-mem) :mem-writes (:c-mem)
                    :cache-reads (:v-cache :t-cache :p-cache) :cache-dirties (:wb-color) :inside :batch :cost 4 :role-rank 70)
  (DEV_COPY_OUT     :queue :dma :reads (:dma) :mem-reads (:c-mem) :mem-writes (:host-mem) :forbids (:batch) :cost 3 :role-rank 60)
  (DEV_PATCH_PROG   :queue :dma :reads (:dma) :mem-writes (:p-mem) :forbids (:batch) :cost 3 :role-rank 60)
  (DEV_SET_FENCE    :queue :sync :mem-writes (:fence-mem) :forbids (:batch) :post-op t :cost 10 :role-rank 90)
  (DEV_FLIP         :queue :disp :mem-reads (:c-mem) :forbids (:batch) :clobbers (:obj :dma :target :blend :prog :p-cursor) :cost 40 :role-rank 95))

;; 1. Transitive initial-state synthesis + missing required state reporting
(multiple-value-bind (synth missing)
    (cmdplan-initial-state :test-dev '((DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0)))
  (check "initial-state synthesizes OBJ, DMA, BLEND"
         (and (pos-of 'DEV_BIND_OBJ synth) (pos-of 'DEV_BIND_DMA synth) (pos-of 'DEV_SET_BLEND synth)))
  (check "initial-state reports missing :target and :prog"
         (and (member :target missing) (member :prog missing)))
  (format t "init-state: synthesized ~D defaults, missing ~(~S~)~%" (length synth) missing))

;; 2. Scrambled command list ordered strictly from effects + scope enforcement
(let ((scrambled '((DEV_SET_FENCE 7)
                   (DEV_END 0)
                   (DEV_DRAW 6)
                   (DEV_PROG_WORD #x2222)
                   (DEV_PROG_WORD #x1111)
                   (DEV_BEGIN 1)
                   (DEV_SET_TARGET #x8000)
                   (DEV_PROG_LOAD 0))))
  (multiple-value-bind (ordered ctx rep)
      (cmdplan-solve :test-dev scrambled :complete-context t)
    (let ((ver (cmdplan-verify :test-dev ordered)))
      (check "scrambled solve verifies cleanly" (eq (car ver) :ok))
      (check "no missing state when target & prog supplied" (null (getf rep :missing)))
      (check "OBJ < DMA < TARGET < BEGIN < DRAW < END < FENCE"
             (< (pos-of 'DEV_BIND_OBJ ordered) (pos-of 'DEV_BIND_DMA ordered)
                (pos-of 'DEV_SET_TARGET ordered) (pos-of 'DEV_BEGIN ordered)
                (pos-of 'DEV_DRAW ordered) (pos-of 'DEV_END ordered)
                (pos-of 'DEV_SET_FENCE ordered)))
      (check "PROG_LOAD precedes both PROG_WORDs and preserves chunk order"
             (let* ((lp (pos-of 'DEV_PROG_LOAD ordered))
                    (w1 (position '(DEV_PROG_WORD #x2222) ordered :test #'equal))
                    (w2 (position '(DEV_PROG_WORD #x1111) ordered :test #'equal)))
               (< lp w1 w2 (pos-of 'DEV_BEGIN ordered))))
      (check "ctx tracks dirty :wb-color after draw" (member :wb-color (cmd-ctx-dirty ctx)))
      (format t "scrambled solve: ~D cmds ordered, verified ok~%" (length ordered)))))

;; 3. Minimum-cost cache cover solver
(multiple-value-bind (b1 c1) (cmdplan-cache-cover :test-dev :need-invalidates '(:t-cache))
  (check "single :t-cache picks surgical DEV_INV_T (cost 50, not 900)"
         (and (equal b1 '((DEV_INV_T 1))) (= c1 50))))
(multiple-value-bind (b2 c2) (cmdplan-cache-cover :test-dev :need-invalidates '(:v-cache :t-cache))
  (check "both :v-cache + :t-cache picks DEV_INV_V + DEV_INV_T (cost 80, not 900)"
         (and (= c2 80) (= (length b2) 2))))
(multiple-value-bind (b3 c3) (cmdplan-cache-cover :test-dev :need-flushes '(:wb-color))
  (check "dirty :wb-color picks DEV_FLUSH_WB (cost 120, not 5000 WAIT_IDLE)"
         (and (equal b3 '((DEV_FLUSH_WB 0))) (= c3 120))))
(multiple-value-bind (b4 c4) (cmdplan-cache-cover :test-dev :need-drains '(:gfx))
  (check "cross-queue drain :gfx picks DEV_WAIT_IDLE (cost 5000)"
         (and (equal b4 '((DEV_WAIT_IDLE 0))) (= c4 5000))))
(format t "cache cover: surgical costs verified (50, 80, 120, 5000)~%")

;; 4. Multi-stage solve: external write -> draw (hoisted invalidation) -> copy (flush) -> patch prog (WAR drain) -> flip (clobber) -> draw 2 (re-init)
(let ((stages '((:external-write :t-mem)
                ((DEV_SET_TARGET #x8000) (DEV_PROG_LOAD 0) (DEV_PROG_WORD #xAA) (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0))
                ((DEV_COPY_OUT 0))
                ((DEV_PATCH_PROG 0))
                ((DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0))
                ((DEV_FLIP 0))
                ((DEV_SET_TARGET #x9000) (DEV_PROG_LOAD 0) (DEV_PROG_WORD #xBB) (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0)))))
  (multiple-value-bind (all ctx reps)
      (cmdplan-solve-stages :test-dev stages :complete-context t)
    (declare (ignore ctx))
    (let ((ver (cmdplan-verify :test-dev (cons '(:external-write :t-mem) all))))
      (check "multi-stage solve verifies cleanly" (eq (car ver) :ok))
      ;; Stage 2 (draw 1): DEV_INV_T hoisted BEFORE DEV_BEGIN
      (let ((p-inv (pos-of 'DEV_INV_T all))
            (p-beg (pos-of 'DEV_BEGIN all)))
        (check "DEV_INV_T inserted and hoisted before DEV_BEGIN" (and p-inv p-beg (< p-inv p-beg))))
      ;; Stage 3 (copy): DEV_FLUSH_WB inserted before DEV_COPY_OUT
      (let ((p-fl (pos-of 'DEV_FLUSH_WB all))
            (p-cp (pos-of 'DEV_COPY_OUT all)))
        (check "DEV_FLUSH_WB inserted before DEV_COPY_OUT" (and p-fl p-cp (< p-fl p-cp))))
      ;; Stage 4 (patch prog on :dma after :gfx read :p-mem): DEV_WAIT_IDLE inserted before DEV_PATCH_PROG
      (let ((p-wi (pos-of 'DEV_WAIT_IDLE all))
            (p-pa (pos-of 'DEV_PATCH_PROG all)))
        (check "DEV_WAIT_IDLE inserted before cross-queue WAR DEV_PATCH_PROG" (and p-wi p-pa (< p-wi p-pa))))
      ;; Stage 5 (draw 2 after :p-mem patched): DEV_INV_ALL inserted before second DEV_BEGIN
      (check "DEV_INV_ALL inserted for stale :p-cache" (pos-of 'DEV_INV_ALL all))
      ;; Stage 7 (draw 3 after flip clobbered all 3D state): DEV_BIND_OBJ synthesized again!
      (let ((objs (count 'DEV_BIND_OBJ all :key #'cmd-item-head :test #'same-name-p)))
        (check "post-flip stage re-synthesizes DEV_BIND_OBJ (count = 2)" (= objs 2)))
      (format t "multi-stage: ~D total cmds across ~D stages, verified ok~%" (length all) (length reps)))))

;; 5. Negative verification: CMDPLAN-VERIFY must catch every violation class
(let* ((v-unk (cmdplan-verify :test-dev '((DEV_SET_TARGET 0))))
       (v-forb (cmdplan-verify :test-dev '((DEV_BIND_OBJ 1) (DEV_BEGIN 1) (DEV_SET_FENCE 1) (DEV_END 0))))
       (v-out (cmdplan-verify :test-dev '((DEV_BIND_OBJ 1) (DEV_BIND_DMA 1) (DEV_SET_TARGET 1) (DEV_SET_BLEND 0)
                                          (DEV_PROG_LOAD 0) (DEV_PROG_WORD 1) (DEV_DRAW 3))))
       (v-stale (cmdplan-verify :test-dev '((:external-write :t-mem)
                                            (DEV_BIND_OBJ 1) (DEV_BIND_DMA 1) (DEV_SET_TARGET 1) (DEV_SET_BLEND 0)
                                            (DEV_PROG_LOAD 0) (DEV_PROG_WORD 1) (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0))))
       (v-dirty (cmdplan-verify :test-dev '((DEV_BIND_OBJ 1) (DEV_BIND_DMA 1) (DEV_SET_TARGET 1) (DEV_SET_BLEND 0)
                                            (DEV_PROG_LOAD 0) (DEV_PROG_WORD 1) (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0)
                                            (DEV_COPY_OUT 0))))
       (v-war (cmdplan-verify :test-dev '((DEV_BIND_OBJ 1) (DEV_BIND_DMA 1) (DEV_SET_TARGET 1) (DEV_SET_BLEND 0)
                                          (DEV_PROG_LOAD 0) (DEV_PROG_WORD 1) (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0)
                                          (DEV_PATCH_PROG 0))))
       (v-uncl (cmdplan-verify :test-dev '((DEV_BIND_OBJ 1) (DEV_BEGIN 1)))))
  (check "catches :unknown-state" (and (eq (car v-unk) :error) (member :unknown-state (second v-unk) :key #'third)))
  (check "catches :forbidden-in-scope" (and (eq (car v-forb) :error) (member :forbidden-in-scope (second v-forb) :key #'third)))
  (check "catches :outside-scope" (and (eq (car v-out) :error) (member :outside-scope (second v-out) :key #'third)))
  (check "catches :stale-cache-read" (and (eq (car v-stale) :error) (member :stale-cache-read (second v-stale) :key #'third)))
  (check "catches :dirty-cache-read" (and (eq (car v-dirty) :error) (member :dirty-cache-read (second v-dirty) :key #'third)))
  (check "catches :cross-queue-war" (and (eq (car v-war) :error) (member :cross-queue-war (second v-war) :key #'third)))
  (check "catches :unclosed-scopes" (and (eq (car v-uncl) :error) (member :unclosed-scopes (second v-uncl) :key #'third)))
  (format t "negative verify: all 7 violation classes caught~%"))

;; 6. Multi-hazard joint barrier cover (50 + 50 vs 80 -> picks 80), >16 barriers exact DP, mid-stage first-stage state, and unknown command refusal (#4430)
(define-cmd-isa :test-joint :doc "Synthetic command ISA for joint multi-hazard cover & >16 barrier DP tests.")
(define-cmd-cache :test-joint :v-cache :memory (:v-mem) :kind :read)
(define-cmd-cache :test-joint :t-cache :memory (:t-mem) :kind :read)
(define-cmd-effects :test-joint
  (JT_OBJ      :queue :gfx :writes (:obj) :cost 1 :initial (1) :role-rank 5)
  (JT_MODE     :queue :gfx :reads (:obj) :writes (:mode) :cost 1 :initial (0) :role-rank 20)
  (JT_INV_V    :queue :gfx :reads (:obj) :cache-invalidates (:v-cache) :cost 50 :barrier-args (0) :barrier-p t :role-rank 50)
  (JT_INV_T    :queue :gfx :reads (:obj) :cache-invalidates (:t-cache) :cost 50 :barrier-args (0) :barrier-p t :role-rank 50)
  (JT_INV_BOTH :queue :gfx :reads (:obj) :cache-invalidates (:v-cache :t-cache) :cost 80 :barrier-args (0) :barrier-p t :role-rank 50)
  (JT_DRAW_V   :queue :gfx :reads (:obj :mode) :mem-reads (:v-mem) :cache-reads (:v-cache) :cost 4 :role-rank 70)
  (JT_DRAW_V_WR_T :queue :gfx :reads (:obj :mode) :mem-reads (:v-mem) :mem-writes (:t-mem) :cache-reads (:v-cache) :cost 4 :role-rank 70)
  (JT_DRAW_T   :queue :gfx :reads (:obj :mode) :mem-reads (:t-mem) :cache-reads (:t-cache) :cost 4 :role-rank 70)
  (JT_BEGIN    :queue :gfx :reads (:obj) :opens :batch :cost 1 :role-rank 60)
  (JT_END      :queue :gfx :reads (:obj) :closes :batch :cost 1 :role-rank 80)
  (JT_DRAW_CNT :queue :gfx :reads (:obj :mode) :writes (:cnt) :mem-writes (:v-mem) :inside :batch :cost 4 :role-rank 70)
  (JT_CLR_CNT  :queue :gfx :reads (:obj) :writes (:cnt) :forbids (:batch) :cost 1 :role-rank 48)
  (JT_GET_CNT  :queue :gfx :reads (:obj :cnt) :mem-writes (:rep-mem) :forbids (:batch) :post-op t :cost 4 :role-rank 84))

;; Register 18 extra decoy barriers (total > 16 candidates) to verify exact bitmask DP over requirement bits
(dotimes (i 18)
  (core::register-cmd-effect :test-joint (intern (format nil "JT_DECOY_~D" i) :core)
    :queue :gfx :reads '(:obj) :cache-invalidates '(:v-cache :t-cache)
    :cost (+ 200 i) :barrier-args (list i) :barrier-p t :role-rank 50))

;; 6a. Two separate hazards (50 + 50 = 100) coalesce to single JT_INV_BOTH (80)!
(multiple-value-bind (all ctx reps)
    (cmdplan-solve-stages :test-joint '((:external-write :v-mem :t-mem)
                                        ((JT_DRAW_V 1) (JT_DRAW_T 2)))
                          :complete-context t)
  (declare (ignore ctx))
  (check "joint cover verifies cleanly" (eq (car (cmdplan-verify :test-joint (cons '(:external-write :v-mem :t-mem) all))) :ok))
  (check "joint cover emits JT_INV_BOTH (cost 80, not 50+50=100)"
         (and (pos-of 'JT_INV_BOTH all)
              (null (pos-of 'JT_INV_V all))
              (null (pos-of 'JT_INV_T all))
              (= (getf (second reps) :barrier-cost) 80))))

;; 6b. If first draw re-stales :t-mem, do NOT merge before first draw (emit JT_INV_V then JT_INV_T, cost 100)
(multiple-value-bind (all ctx reps)
    (cmdplan-solve-stages :test-joint '((:external-write :v-mem :t-mem)
                                        ((JT_DRAW_V_WR_T 1) (JT_DRAW_T 2)))
                          :complete-context t)
  (declare (ignore ctx))
  (check "re-staled draw does not merge barriers"
         (and (pos-of 'JT_INV_V all) (pos-of 'JT_INV_T all)
              (null (pos-of 'JT_INV_BOTH all))
              (= (getf (second reps) :barrier-cost) 100)
              (eq (car (cmdplan-verify :test-joint (cons '(:external-write :v-mem :t-mem) all))) :ok))))

;; 6c. Mid-stage state change in a first stage stays strictly between draw1 and draw2 (never hoisted before draw1)
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-joint '((JT_DRAW_V 1) (JT_MODE 7) (JT_DRAW_T 2)) :complete-context t)
  (declare (ignore ctx rep))
  (let ((p-m0 (position '(JT_MODE 0) ord :test #'equal))
        (p-d1 (pos-of 'JT_DRAW_V ord))
        (p-m7 (position '(JT_MODE 7) ord :test #'equal))
        (p-d2 (pos-of 'JT_DRAW_T ord)))
    (check "first-stage mid-stage JT_MODE synthesizes default before draw1 and keeps JT_MODE 7 between draws"
           (and p-m0 p-d1 p-m7 p-d2 (< p-m0 p-d1 p-m7 p-d2)
                (eq (car (cmdplan-verify :test-joint ord)) :ok)))))

;; 6d. Unregistered command refused by name in solver and flagged by verifier
(let ((res (let ((*cmdplan-refuse-tag* 'test-refused))
             (catch 'test-refused (cmdplan-solve :test-joint '((JT_MYSTERY_OP 42)))))))
  (check "unregistered command refused by name in cmdplan-solve"
         (and (consp res) (eq (car res) :refused) (search "JT_MYSTERY_OP" (second res))))
  (let ((ver (cmdplan-verify :test-joint '((JT_MYSTERY_OP 42)))))
    (check "unregistered command flagged as :unknown-command in cmdplan-verify"
           (and (eq (car ver) :error)
                (some (lambda (v) (and (eq (third v) :unknown-command) (same-name-p (fourth v) 'JT_MYSTERY_OP)))
                      (second ver))))))
(format t "joint cover (80 vs 100, >16 barriers), mid-stage state, unknown refusal: ok~%")

;; 7. Issue #4470 regressions: trailing state write in first stage, interleaved cursor LOAD/WORD,
;;    and caller-supplied cache invalidator between two draws
;; 7a. Trailing state change (draw, MODE 7) in stage 1 followed by stage 2 draw: MODE 7 must NOT hoist before draw 1
(multiple-value-bind (all ctx reps)
    (cmdplan-solve-stages :test-joint '(((JT_DRAW_V 1) (JT_MODE 7))
                                        ((JT_DRAW_T 2)))
                          :complete-context t)
  (declare (ignore ctx reps))
  (let ((p-m0 (position '(JT_MODE 0) all :test #'equal))
        (p-d1 (pos-of 'JT_DRAW_V all))
        (p-m7 (position '(JT_MODE 7) all :test #'equal))
        (p-d2 (pos-of 'JT_DRAW_T all)))
    (check "first-stage trailing JT_MODE 7 stays after draw 1 and before stage 2 draw 2"
           (and p-m0 p-d1 p-m7 p-d2 (< p-m0 p-d1 p-m7 p-d2)
                (eq (car (cmdplan-verify :test-joint all)) :ok)))))

;; 7b. Interleaved cursor pure-writers and read-modify-writers: LOAD 0, WORD A, LOAD 16, WORD B
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-dev '((DEV_SET_TARGET #x8000)
                               (DEV_PROG_LOAD 0) (DEV_PROG_WORD #x1111)
                               (DEV_PROG_LOAD 16) (DEV_PROG_WORD #x2222)
                               (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0))
                   :complete-context t)
  (declare (ignore ctx rep))
  (let ((p-l0 (position '(DEV_PROG_LOAD 0) ord :test #'equal))
        (p-wa (position '(DEV_PROG_WORD #x1111) ord :test #'equal))
        (p-l16 (position '(DEV_PROG_LOAD 16) ord :test #'equal))
        (p-wb (position '(DEV_PROG_WORD #x2222) ord :test #'equal)))
    (check "LOAD 0 < WORD A < LOAD 16 < WORD B order preserved"
           (and p-l0 p-wa p-l16 p-wb (< p-l0 p-wa p-l16 p-wb)
                (eq (car (cmdplan-verify :test-dev ord)) :ok)))))

;; 7c. Caller's own cache invalidator between two draws stays between draw 1 and draw 2
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-joint '((JT_DRAW_V_WR_T 1) (JT_INV_T 0) (JT_DRAW_T 2))
                   :complete-context t)
  (declare (ignore ctx rep))
  (let ((p-d1 (pos-of 'JT_DRAW_V_WR_T ord))
        (p-inv (pos-of 'JT_INV_T ord))
        (p-d2 (pos-of 'JT_DRAW_T ord)))
    (check "caller JT_INV_T stays between writer draw 1 and reader draw 2"
           (and p-d1 p-inv p-d2 (< p-d1 p-inv p-d2)
                (eq (car (cmdplan-verify :test-joint ord)) :ok)))))
(format t "issue #4470 core regressions (trailing state, interleaved cursor, caller inv): ok~%")

;; 8. Issue #4492 core regressions: reader before sink writer on fresh context, consecutive caller barriers
;; 8a. JT_GET_CNT before JT_DRAW_CNT on a fresh context must never hoist the draw before the reader
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-joint '((JT_GET_CNT 0) (JT_BEGIN 1) (JT_DRAW_CNT 1) (JT_END 0))
                   :complete-context t)
  (declare (ignore ctx))
  (let ((p-get (pos-of 'JT_GET_CNT ord))
        (p-beg (pos-of 'JT_BEGIN ord))
        (p-drw (pos-of 'JT_DRAW_CNT ord)))
    (check "fresh-context reader before sink writer keeps JT_GET_CNT before JT_BEGIN and JT_DRAW_CNT"
           (and p-get p-beg p-drw (< p-get p-beg p-drw)
                (member :cnt (getf rep :missing))
                (eq (car (cmdplan-verify :test-joint ord :check-known nil)) :ok)))))

;; 8a-2. Multi-writer sink: JT_GET_CNT before two JT_DRAW_CNT batches stays before both draws
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-joint '((JT_GET_CNT 0)
                                 (JT_BEGIN 1) (JT_DRAW_CNT 1) (JT_END 0)
                                 (JT_BEGIN 1) (JT_DRAW_CNT 2) (JT_END 0))
                   :complete-context t)
  (declare (ignore ctx rep))
  (let ((p-get (pos-of 'JT_GET_CNT ord))
        (drws (loop for it in ord for i from 0 when (same-name-p (cmd-item-head it) 'JT_DRAW_CNT) collect i)))
    (check "fresh-context reader before two sink writers stays before both draws"
           (and p-get (= (length drws) 2) (< p-get (first drws) (second drws))))))

;; 8b. Consecutive caller barriers (DEV_WAIT_IDLE rank 85 then DEV_INV_T rank 50) preserve input order between draws
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-dev '((DEV_SET_TARGET #x8000)
                               (DEV_PROG_LOAD 0) (DEV_PROG_WORD #x1111)
                               (DEV_BEGIN 1) (DEV_DRAW 3) (DEV_END 0)
                               (DEV_WAIT_IDLE 0) (DEV_INV_T 1)
                               (DEV_BEGIN 1) (DEV_DRAW 4) (DEV_END 0))
                   :complete-context t)
  (declare (ignore ctx rep))
  (let ((drws (loop for it in ord for i from 0 when (same-name-p (cmd-item-head it) 'DEV_DRAW) collect i))
        (p-fl (pos-of 'DEV_WAIT_IDLE ord))
        (p-in (pos-of 'DEV_INV_T ord)))
    (check "consecutive caller barriers keep DEV_WAIT_IDLE strictly before DEV_INV_T between draws"
           (and (= (length drws) 2) p-fl p-in (< (first drws) p-fl p-in (second drws))
                (eq (car (cmdplan-verify :test-dev ord)) :ok)))))
(format t "issue #4492 core regressions (fresh reader before sink, consecutive caller barriers): ok~%")

;; 9. Issue #4515 core regressions: reader before pure setter + sink writer on fresh context,
;;    and :ignore-unknown only exempting listed missing states (not disabling :check-known globally)
(multiple-value-bind (ord ctx rep)
    (cmdplan-solve :test-joint '((JT_GET_CNT 0) (JT_CLR_CNT 1) (JT_BEGIN 1) (JT_DRAW_CNT 1) (JT_END 0))
                   :complete-context t)
  (declare (ignore ctx))
  (let ((p-get (pos-of 'JT_GET_CNT ord))
        (p-clr (pos-of 'JT_CLR_CNT ord))
        (p-drw (pos-of 'JT_DRAW_CNT ord)))
    (check "fresh-context JT_GET_CNT, JT_CLR_CNT, JT_DRAW_CNT reports :cnt in :missing and preserves order"
           (and p-get p-clr p-drw (< p-get p-clr p-drw)
                (member :cnt (getf rep :missing))
                (eq (car (cmdplan-verify :test-joint ord :ignore-unknown (getf rep :missing))) :ok)
                (eq (car (cmdplan-verify :test-joint ord)) :error)))))

;; :ignore-unknown exempts :cnt alone and still catches an unrelated unknown state (:mode)
(let ((ver-bad (cmdplan-verify :test-joint '((JT_OBJ 1) (JT_GET_CNT 0) (JT_BEGIN 1) (JT_DRAW_CNT 1) (JT_END 0))
                               :ignore-unknown '(:cnt))))
  (check ":ignore-unknown '(:cnt) still catches unrelated :unknown-state :mode"
         (and (eq (car ver-bad) :error)
              (some (lambda (v) (and (eq (third v) :unknown-state) (eq (fourth v) :mode)))
                    (second ver-bad))
              (notany (lambda (v) (and (eq (third v) :unknown-state) (eq (fourth v) :cnt)))
                      (second ver-bad)))))
(format t "issue #4515 core regressions (multi-writer fresh counter, per-resource ignore-unknown): ok~%")

;; 10. Issue #4547 core regression: :cache-uses marks a reader coherent with a dirty write-back cache
(let* ((setup '((DEV_BIND_OBJ 1) (DEV_BIND_DMA #x100) (DEV_SET_TARGET #x8000) (DEV_SET_BLEND 0)
                (DEV_PROG_LOAD 0) (DEV_PROG_WORD #x1111)))
       (items-ok (append setup
                         (list
                          '(DEV_BEGIN 1)
                          (cmd-tagged '(DEV_DRAW 1) :mem-reads '(:c-mem) :mem-writes '(:c-mem)
                                      :cache-dirties '(:wb-color) :cache-uses '(:wb-color))
                          (cmd-tagged '(DEV_DRAW 2) :mem-reads '(:c-mem) :mem-writes '(:c-mem)
                                      :cache-dirties '(:wb-color) :cache-uses '(:wb-color))
                          '(DEV_END 0))))
       (items-bad (append setup
                          (list
                           '(DEV_BEGIN 1)
                           (cmd-tagged '(DEV_DRAW 1) :mem-reads '(:c-mem) :mem-writes '(:c-mem)
                                       :cache-dirties '(:wb-color))
                           (cmd-tagged '(DEV_DRAW 2) :mem-reads '(:c-mem) :mem-writes '(:c-mem)
                                       :cache-dirties '(:wb-color))
                           '(DEV_END 0)))))
  (multiple-value-bind (ord ctx rep)
      (cmdplan-solve :test-dev items-ok :complete-context t)
    (declare (ignore ctx))
    (check "two :cache-uses (:wb-color) draws inside one scope need zero flushes and stay in order"
           (and (null (getf rep :inserted-barriers))
                (= (count 'DEV_DRAW ord :key #'cmd-item-head :test #'same-name-p) 2))))
  (check "cmdplan-verify accepts coherent :cache-uses (:wb-color) read inside scope"
         (eq (car (cmdplan-verify :test-dev items-ok)) :ok))
  (let ((ver-bad (cmdplan-verify :test-dev items-bad)))
    (check "cmdplan-verify rejects dirty :wb-color read inside scope without :cache-uses"
           (and (eq (car ver-bad) :error)
                (some (lambda (v) (eq (third v) :dirty-cache-read)) (second ver-bad))))))
(format t "issue #4547 core regressions (:cache-uses coherent write-back cache reads): ok~%")

;; 11. Issue #4563 core regression: synthesized barrier after a clobbering op gets its missing neutral init
(let ((ctx (make-cmd-context :dirty '(:wb-color))))
  (multiple-value-bind (ord next-ctx rep)
      (cmdplan-solve :test-dev '((DEV_COPY_OUT 1)) :context ctx :complete-context t)
    (declare (ignore next-ctx rep))
    (let ((p-obj (pos-of 'DEV_BIND_OBJ ord))
          (p-fl (pos-of 'DEV_FLUSH_WB ord))
          (p-cpy (pos-of 'DEV_COPY_OUT ord)))
      (check "synthesized DEV_FLUSH_WB on a context lacking :obj prepends DEV_BIND_OBJ before barrier"
             (and p-obj p-fl p-cpy (< p-obj p-fl p-cpy)
                  (eq (car (cmdplan-verify :test-dev ord :context ctx)) :ok))))))
(format t "issue #4563 core regressions (synthesized barrier initial state): ok~%")

;; 12. Issue #4603 core regression: cyclic command dependencies refuse through *cmdplan-refuse-tag* (not raw error)
;;     DEV_FLUSH_WB sits inside one DEV_BEGIN..DEV_END scope between a writer draw and a reader draw:
;;     dependencies force DEV_DRAW 1 < DEV_FLUSH_WB < DEV_DRAW 2 while scope atomicity forces DEV_FLUSH_WB
;;     outside the scope, forming a cycle that must go through cmdplan-refuse.
(let* ((cyclic-items
        (list '(DEV_BIND_OBJ 1) '(DEV_BIND_DMA #x100) '(DEV_SET_TARGET #x8000) '(DEV_SET_BLEND 0)
              '(DEV_PROG_LOAD 0) '(DEV_PROG_WORD #x1111)
              '(DEV_BEGIN 1)
              (cmd-tagged '(DEV_DRAW 1) :mem-writes '(:c-mem) :cache-dirties '(:wb-color))
              '(DEV_FLUSH_WB 0)
              (cmd-tagged '(DEV_DRAW 2) :mem-reads '(:c-mem))
              '(DEV_END 0)))
       (res (let ((*cmdplan-refuse-tag* 'test-refused))
              (catch 'test-refused
                (cmdplan-solve :test-dev cyclic-items :complete-context t)))))
  (check "cyclic command dependencies refuse cleanly through *cmdplan-refuse-tag*"
         (and (consp res)
              (eq (car res) :refused)
              (search "cyclic command dependencies" (second res)))))
(format t "issue #4603 core regressions (cyclic dependencies go through cmdplan-refuse): ok~%")

;; 13. Issue #4676 core regression: two distinct mutually-forbidding scopes (:xfer and :sc2) in one stage
;;     where :xfer's closer feeds an op inside :sc2 must order without spurious cross-scope cycles.
(define-cmd-effects :test-dev
  (DEV_XFER_OPEN  :queue :dma :reads (:dma) :writes (:xfer-a) :opens :xfer :forbids (:sc2) :cost 1 :role-rank 50)
  (DEV_XFER_CFG   :queue :dma :reads (:dma) :writes (:xfer-b) :inside :xfer :forbids (:sc2) :cost 1 :role-rank 52)
  (DEV_XFER_GO    :queue :dma :reads (:dma :xfer-a :xfer-b) :mem-writes (:c-mem) :closes :xfer :forbids (:sc2) :cost 2 :role-rank 58)
  (DEV_SC2_OPEN   :queue :gfx :reads (:obj) :opens :sc2 :forbids (:xfer) :cost 1 :role-rank 60)
  (DEV_SC2_BODY   :queue :gfx :reads (:obj :dma) :mem-reads (:c-mem) :inside :sc2 :forbids (:xfer) :cost 2 :role-rank 70)
  (DEV_SC2_CLOSE  :queue :gfx :reads (:obj) :closes :sc2 :forbids (:xfer) :cost 1 :role-rank 80))
(let* ((items (list '(DEV_XFER_OPEN 0) '(DEV_XFER_CFG 1) '(DEV_XFER_GO 0)
                    '(DEV_SC2_OPEN 1) '(DEV_SC2_BODY 1) '(DEV_SC2_CLOSE 0))))
  (multiple-value-bind (ord ctx rep)
      (cmdplan-solve :test-dev items :complete-context t)
    (declare (ignore ctx rep))
    (let ((p-xo (pos-of 'DEV_XFER_OPEN ord))
          (p-xc (pos-of 'DEV_XFER_CFG ord))
          (p-xg (pos-of 'DEV_XFER_GO ord))
          (p-so (pos-of 'DEV_SC2_OPEN ord))
          (p-sb (pos-of 'DEV_SC2_BODY ord))
          (p-sc (pos-of 'DEV_SC2_CLOSE ord)))
      (check "two mutually-forbidding scopes in one stage stay strictly disjoint and preserve :xfer < :sc2"
             (and p-xo p-xc p-xg p-so p-sb p-sc
                  (< p-xo p-xc p-xg p-so p-sb p-sc)
                  (eq (car (cmdplan-verify :test-dev ord)) :ok))))))
(format t "issue #4676 core regressions (two distinct scopes in one stage stay acyclic): ok~%")

(format t "core_cmdplan: ok~%")
