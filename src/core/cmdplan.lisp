;;;; cmdplan.lisp - declarative command-effect solver: ordering, cache invalidation, initial state, and verification.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A command-list device or GPU ISA describes each command by its effects in four domains:
;;;;
;;;;   1. state   (:reads, :writes, :clobbers, :initial, :initial-items)
;;;;              hardware registers or state groups read, written, or clobbered (e.g. a flip clobbering 3D state);
;;;;              neutral initial values for a fresh or clobbered context.
;;;;   2. memory  (:mem-reads, :mem-writes)
;;;;              memory domains read or written (colour target, depth target, vertex/index buffers, textures,
;;;;              shader memory, DMA buffers, labels, reports).
;;;;   3. caches  (:cache-reads, :cache-dirties, :cache-flushes, :cache-invalidates)
;;;;              hardware read caches (marked stale when their backing memory is written) and write-back caches
;;;;              (marked dirty until flushed), each with a declarative cost for minimum-cost barrier cover.
;;;;   4. queue   (:queue, :opens, :closes, :inside, :forbids)
;;;;              which engine queue executes the command, scoped command pairs (begin/end batches), commands that
;;;;              must lie inside a scope, and commands (waits, fences, invalidations) forbidden inside an open scope.
;;;;
;;;; From those declared effects alone, without hardcoding any command order:
;;;;
;;;;   - CMDPLAN-INITIAL-STATE  computes the transitive closure of unknown state required by a goal and synthesizes
;;;;                            the cheapest default initializers (refusing by name any required state with none);
;;;;   - CMDPLAN-CACHE-COVER    solves the minimum-cost set of flush/invalidation commands covering dirty write
;;;;                            caches, stale read caches, and cross-queue WAR hazards;
;;;;   - CMDPLAN-SOLVE          builds the effect dependency DAG, schedules a valid topological order, inserts
;;;;                            minimum-cost cache flushes/invalidations (hoisting scope-forbidden barriers before
;;;;                            the enclosing scope opener), and advances the context state;
;;;;   - CMDPLAN-SOLVE-STAGES   solves a multi-stage command sequence (e.g. clear -> draw -> upload -> draw -> copy
;;;;                            -> flip -> draw) preserving inter-stage causal order and post-clobber re-init;
;;;;   - CMDPLAN-VERIFY         independently simulates any command list against the declared effect model and
;;;;                            reports every ordering, scope, unknown-state, dirty-cache, stale-cache, or
;;;;                            cross-queue hazard violation.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(define-cmd-isa define-cmd-cache define-cmd-effect define-cmd-effects
            cmd-isa cmd-caches-of cmd-effects-of cmd-effect-of cmd-writers-of
            cmd-tagged cmd-tagged-p cmd-strip-item cmd-item-head cmd-item-index cmd-item-args
            cmd-context make-cmd-context copy-cmd-context
            cmd-ctx-known cmd-ctx-dirty cmd-ctx-stale cmd-ctx-in-flight cmd-ctx-scopes
            cmd-ctx-mark-mem-written cmd-ctx-clobber
            cmdplan-initial-state cmdplan-cache-cover cmdplan-solve cmdplan-solve-stages cmdplan-verify
            *cmdplan-refuse-tag* cmdplan-refuse)
          :core))

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;;; ---- Registry & data structures -------------------------------------------------------------------

  (defstruct (cmd-cache-spec (:conc-name ccs-))
    name          ; keyword naming the cache (e.g. :tex-l2, :rop-color)
    memory        ; list of memory domain keywords backed by this cache
    (kind :read)) ; :read (stale on mem write -> needs invalidate) or :write (dirty on write -> needs flush)

  (defstruct (cmd-effect-spec (:conc-name ces-))
    name               ; symbol naming the command
    (queue :default)   ; queue keyword
    reads              ; list of state resource keywords read
    writes             ; list of state resource keywords written
    mem-reads          ; list of memory domain keywords read
    mem-writes         ; list of memory domain keywords written
    cache-reads        ; list of cache keywords read
    cache-dirties      ; list of :write cache keywords dirtied
    cache-flushes      ; list of :write cache keywords flushed (also drains in-flight reads on queues in drains)
    cache-invalidates  ; list of :read cache keywords invalidated
    drains             ; list of queue keywords whose in-flight reads this command drains
    opens              ; scope keyword opened, or nil
    closes             ; scope keyword closed, or nil
    inside             ; scope keyword required to be open, or nil
    forbids            ; list of scope keywords that must NOT be open
    clobbers           ; list of state resource keywords reset to unknown after this command
    (cost 1)           ; declarative cost (integer >= 0) for minimum-cost selection
    (has-initial nil)  ; t when :initial or :initial-items was supplied
    initial            ; default argument list when synthesizing (NAME . initial)
    initial-items      ; explicit list of items to synthesize (overrides initial; for arrayed commands)
    barrier-args       ; argument list when synthesizing this command as a cache barrier/invalidator
    (barrier-p nil)    ; t when this command may be synthesized automatically as a cache flush/invalidation
    (no-effect nil)    ; t when this command is an explicitly declared no-op
    (post-op nil)      ; t when this :forbids command is a post-scope fence/release (ordered after scope close)
    (role-rank 50))    ; tie-break rank ONLY between DAG-independent commands

  (defstruct (cmd-isa-spec (:conc-name cis-))
    name               ; keyword naming the command ISA
    caches             ; list of cmd-cache-spec
    effects            ; list of cmd-effect-spec
    (effect-map (make-hash-table :test #'equal)) ; uppercased string -> cmd-effect-spec
    resolve-op         ; optional (lambda (isa item base-effect) -> plist) for argument-dependent effects
    doc)

  (defstruct (cmd-context (:conc-name cmd-ctx-)
                          (:copier %copy-cmd-context))
    (known nil)        ; list of state resource keywords currently known on hardware
    (dirty nil)        ; list of :write cache keywords holding unflushed writes
    (stale nil)        ; list of :read cache keywords whose backing memory changed
    (in-flight nil)    ; alist ((mem-domain . queue) ...) of active reads not yet drained
    (scopes nil)       ; stack (list) of currently open scope keywords
    (props nil))       ; optional ISA-specific persistent mode plist threaded across stages

  (defun copy-cmd-context (ctx)
    (make-cmd-context :known (copy-list (cmd-ctx-known ctx))
                      :dirty (copy-list (cmd-ctx-dirty ctx))
                      :stale (copy-list (cmd-ctx-stale ctx))
                      :in-flight (mapcar (lambda (p) (cons (car p) (cdr p))) (cmd-ctx-in-flight ctx))
                      :scopes (copy-list (cmd-ctx-scopes ctx))
                      :props (copy-list (cmd-ctx-props ctx))))

  (defvar *cmdplan-isas* nil "((name . cmd-isa-spec) ...)")

  (defun cmd-key-name (x)
    (cond ((stringp x) (string-upcase x))
          ((symbolp x) (symbol-name x))
          (t (error "cmdplan: invalid command name ~S" x))))

  (defun cmd-isa (name &optional (errorp t))
    (or (cdr (assoc name *cmdplan-isas*))
        (and errorp (error "cmdplan: unknown command ISA ~S (DEFINE-CMD-ISA)" name))))

  (defun register-cmd-isa (name &key resolve-op doc)
    (let ((old (cmd-isa name nil)))
      (if old
          (progn
            (when resolve-op (setf (cis-resolve-op old) resolve-op))
            (when doc (setf (cis-doc old) doc))
            old)
          (let ((spec (make-cmd-isa-spec :name name :resolve-op resolve-op :doc doc)))
            (push (cons name spec) *cmdplan-isas*)
            spec))))

  (defun register-cmd-cache (isa-name cache-name &key memory (kind :read))
    (unless (member kind '(:read :write))
      (error "cmdplan: cache ~S kind ~S must be :read or :write" cache-name kind))
    (let* ((isa (cmd-isa isa-name))
           (spec (make-cmd-cache-spec :name cache-name :memory memory :kind kind)))
      (setf (cis-caches isa)
            (append (remove cache-name (cis-caches isa) :key #'ccs-name) (list spec)))
      spec))

  (defun register-cmd-effect (isa-name cmd-name &key (queue :default) reads writes mem-reads mem-writes
                                                 cache-reads cache-dirties cache-flushes cache-invalidates
                                                 drains opens closes inside forbids clobbers (cost 1)
                                                 (initial nil initial-p) (initial-items nil initial-items-p)
                                                 (barrier-args nil barrier-args-p) (barrier-p nil barrier-p-set)
                                                 (no-effect nil) (post-op nil) (role-rank 50))
    (let* ((isa (cmd-isa isa-name))
           (key (cmd-key-name cmd-name))
           (forb (if (listp forbids) forbids (list forbids)))
           (bp (if barrier-p-set barrier-p (or barrier-args-p (not (null (or cache-flushes cache-invalidates drains))))))
           (spec (make-cmd-effect-spec
                  :name cmd-name :queue queue
                  :reads reads :writes writes
                  :mem-reads mem-reads :mem-writes mem-writes
                  :cache-reads cache-reads :cache-dirties cache-dirties
                  :cache-flushes cache-flushes :cache-invalidates cache-invalidates
                  :drains drains
                  :opens opens :closes closes :inside inside :forbids forb
                  :clobbers clobbers :cost cost
                  :has-initial (or initial-p initial-items-p)
                  :initial initial :initial-items initial-items
                  :barrier-args (if barrier-args-p barrier-args '(0))
                  :barrier-p bp
                  :no-effect no-effect
                  :post-op post-op
                  :role-rank role-rank)))
      (setf (gethash key (cis-effect-map isa)) spec
            (cis-effects isa)
            (append (remove key (cis-effects isa) :key (lambda (e) (cmd-key-name (ces-name e))) :test #'string=)
                    (list spec)))
      spec))

  (defun cmd-caches-of (isa-name)
    (cis-caches (cmd-isa isa-name)))

  (defun cmd-effects-of (isa-name)
    (cis-effects (cmd-isa isa-name)))

  (defun cmd-effect-of (isa-name cmd-name)
    (gethash (cmd-key-name cmd-name) (cis-effect-map (cmd-isa isa-name))))

  (defun cmd-writers-of (isa-name state-res)
    "All cmd-effect-specs in ISA-NAME that write STATE-RES."
    (remove-if-not (lambda (e) (member state-res (ces-writes e) :test #'equal))
                   (cis-effects (cmd-isa isa-name))))

  ;;; ---- Item helpers & tagging -----------------------------------------------------------------------

  (defun cmd-tagged (item &rest overrides)
    "Attach effect overrides (:mem-reads, :mem-writes, :reads, :writes, :cache-reads, ...) to ITEM.
     CMD-STRIP-ITEM recovers plain ITEM for emission."
    (list* :cmd-op item overrides))

  (defun cmd-tagged-p (x)
    (and (consp x) (eq (car x) :cmd-op)))

  (defun cmd-strip-item (x)
    (if (cmd-tagged-p x) (second x) x))

  (defun cmd-item-overrides (x)
    (if (cmd-tagged-p x) (cddr x) nil))

  (defun cmd-item-head (x)
    (let ((it (cmd-strip-item x)))
      (when (consp it)
        (let ((h (car it)))
          (cond ((eq h :ni)
                 (let ((t2 (second it)))
                   (if (consp t2) (car t2) t2)))
                ((consp h) (car h))
                (t h))))))

  (defun cmd-item-index (x)
    (let ((it (cmd-strip-item x)))
      (when (consp it)
        (let ((h (car it)))
          (cond ((eq h :ni)
                 (let ((t2 (second it)))
                   (if (consp t2) (second t2) nil)))
                ((consp h) (second h))
                (t nil))))))

  (defun cmd-item-args (x)
    (let ((it (cmd-strip-item x)))
      (when (consp it)
        (if (eq (car it) :ni) (cddr it) (cdr it)))))

  (defun cmd-effect-to-plist (e)
    (if e
        (list :name (ces-name e) :queue (ces-queue e)
              :reads (ces-reads e) :writes (ces-writes e)
              :mem-reads (ces-mem-reads e) :mem-writes (ces-mem-writes e)
              :cache-reads (ces-cache-reads e) :cache-dirties (ces-cache-dirties e)
              :cache-flushes (ces-cache-flushes e) :cache-invalidates (ces-cache-invalidates e)
              :drains (ces-drains e)
              :opens (ces-opens e) :closes (ces-closes e) :inside (ces-inside e) :forbids (ces-forbids e)
              :clobbers (ces-clobbers e) :cost (ces-cost e) :post-op (ces-post-op e) :role-rank (ces-role-rank e))
        (list :name nil :queue :default :reads nil :writes nil :mem-reads nil :mem-writes nil
              :cache-reads nil :cache-dirties nil :cache-flushes nil :cache-invalidates nil :drains nil
              :opens nil :closes nil :inside nil :forbids nil :clobbers nil :cost 1 :post-op nil :role-rank 50)))

  (defun cmd-merge-plist (base over)
    (let ((out (copy-list base)))
      (loop for (k v) on over by #'cddr do
        (setf (getf out k) v))
      out))

  (defvar *cmdplan-refuse-tag* nil
    "When non-nil, CMDPLAN-REFUSE throws (:refused msg) to this CATCH tag instead of signaling ERROR.")

  (defun cmdplan-refuse (fmt &rest args)
    "Refuse an invalid or unmodelled command-list case by name (ERROR by default, or THROW when *CMDPLAN-REFUSE-TAG* is bound)."
    (let ((msg (apply #'format nil fmt args)))
      (if *cmdplan-refuse-tag*
          (throw *cmdplan-refuse-tag* (list :refused msg))
          (error "~A" msg))))

  (defun cmd-resolve-item (isa item &key (errorp t))
    "Resolve ITEM in ISA to its effective plist, applying ISA's :resolve-op and any CMD-TAGGED overrides.
     Refuses unregistered commands by name when ERRORP is true (unless explicitly tagged with CMD-TAGGED)."
    (let* ((head (cmd-item-head item))
           (spec (and head (not (keywordp head)) (gethash (cmd-key-name head) (cis-effect-map isa)))))
      (when (and head (not (keywordp head)) (null spec) (not (cmd-tagged-p item)))
        (if errorp
            (cmdplan-refuse "cmdplan ~S: command ~S has no declared effects; register it or tag with cmd-tagged"
                            (cis-name isa) head)
            (return-from cmd-resolve-item
              (append (cmd-effect-to-plist nil) (list :unknown-command head)))))
      (let ((eff (cmd-effect-to-plist spec)))
        (when (cis-resolve-op isa)
          (let ((refined (funcall (cis-resolve-op isa) isa (cmd-strip-item item) eff)))
            (when refined (setq eff refined))))
        (let ((ov (cmd-item-overrides item)))
          (when ov (setq eff (cmd-merge-plist eff ov))))
        eff)))

  ;;; ---- Context helpers ------------------------------------------------------------------------------

  (defun cmd-caches-for-mem (isa mem kind)
    "All caches of KIND (:read or :write) in ISA that cover memory domain MEM."
    (loop for c in (cis-caches isa)
          when (and (eq (ccs-kind c) kind) (member mem (ccs-memory c) :test #'equal))
            collect (ccs-name c)))

  (defun cmd-ctx-mark-mem-written (isa-name ctx &rest mems)
    "Record an external (e.g. CPU) write to MEMS in CTX: marks every :read cache covering MEMS stale."
    (let ((isa (cmd-isa isa-name)))
      (dolist (m mems ctx)
        (dolist (c (cmd-caches-for-mem isa m :read))
          (pushnew c (cmd-ctx-stale ctx) :test #'equal)))))

  (defun cmd-ctx-clobber (ctx &rest states)
    "Drop STATES from CTX's known set (e.g. after a context switch or flip)."
    (setf (cmd-ctx-known ctx) (set-difference (cmd-ctx-known ctx) states :test #'equal))
    ctx)

  ;;; ---- 1. Context initial-state solver --------------------------------------------------------------

  (defun cmd-spec-initial-items (spec)
    (cond ((ces-initial-items spec) (copy-list (ces-initial-items spec)))
          ((ces-has-initial spec) (list (cons (ces-name spec) (ces-initial spec))))
          (t nil)))

  (defun cmd-sink-writer-p (eff)
    "T when EFF performs a memory read/write (a real GPU/DMA op such as a draw, never a scrambled state setter)."
    (or (getf eff :mem-writes) (getf eff :mem-reads)))

  (defun cmd-sink-effect-p (eff)
    "T when EFF performs a memory read/write or runs inside a scope (an effectful GPU/DMA op, not a pure state setter)."
    (or (getf eff :mem-writes) (getf eff :mem-reads) (getf eff :inside)))

  (defun cmdplan-initial-state (isa-name wanted-items &key context)
    "Derive the missing initial-state commands required before WANTED-ITEMS on CONTEXT (default: empty).
     Computes the transitive closure of every state resource read by WANTED-ITEMS and by any synthesized
     initializers, choosing the cheapest initializer for each unknown state.
     A state written ONLY between two readers (R1 < W < R2) is NOT considered provided for R1, so its
     neutral initializer is synthesized before R1 rather than hoisting W before R1.
     -> (values synthesized-items missing-states)"
    (let* ((isa (cmd-isa isa-name))
           (known (if context (copy-list (cmd-ctx-known context)) nil))
           (provided (copy-list known))
           (effs (mapcar (lambda (it) (cmd-resolve-item isa it)) wanted-items))
           (first-read (make-hash-table :test #'equal))
           (last-read (make-hash-table :test #'equal))
           (first-write (make-hash-table :test #'equal))
           (has-sink-writer (make-hash-table :test #'equal))
           (synth nil)
           (missing nil)
           (work nil))
      (loop for eff in effs for idx from 0 do
        (dolist (r (getf eff :reads))
          (unless (gethash r first-read) (setf (gethash r first-read) idx))
          (setf (gethash r last-read) idx))
        (let ((sink-w (cmd-sink-writer-p eff)))
          (dolist (w (getf eff :writes))
            (when sink-w (setf (gethash w has-sink-writer) t))
            (unless (or (gethash w first-write)
                        (member w (getf eff :reads) :test #'equal))
              (setf (gethash w first-write) idx)))))
      ;; A state is provided by WANTED-ITEMS only if its first writer precedes (or is on) its first reader,
      ;; OR (scrambled setup) no writer of it is a sink/draw op, no reader appears after its first writer,
      ;; AND the state either has no neutral default or its first reader is a setup/RMW op rather than a
      ;; draw/sink op.
      ;; Otherwise synthesize the neutral initializer before the first reader (or report missing) so a
      ;; trailing state write or draw-written counter (e.g. GET_REPORT, draw or GET_REPORT, CLEAR_REPORT_VALUE,
      ;; draw) is never hoisted ahead and is judged consistently with the DAG.
      (let ((evec (coerce effs 'vector)))
        (maphash (lambda (w fw)
                   (let* ((fr (gethash w first-read))
                          (lr (gethash w last-read))
                          (fr-eff (and fr (aref evec fr)))
                          (fr-sink (and fr-eff
                                        (not (member w (getf fr-eff :writes) :test #'equal))
                                        (cmd-sink-effect-p fr-eff)))
                          (any-w-sink (gethash w has-sink-writer))
                          (has-def (some #'ces-has-initial (cmd-writers-of isa-name w))))
                     (unless (and fr (< fr fw)
                                  (or any-w-sink
                                      (and lr (< fw lr))
                                      (and has-def fr-sink)))
                       (pushnew w provided :test #'equal))))
                 first-write))
      (dolist (eff effs)
        (dolist (r (getf eff :reads)) (pushnew r work :test #'equal)))
      (flet ((note-synth (it)
               (let ((eff (cmd-resolve-item isa it)))
                 (dolist (w (getf eff :writes)) (pushnew w provided :test #'equal))
                 (dolist (r (getf eff :reads)) (pushnew r work :test #'equal)))))
        (loop while work do
          (let ((req (pop work)))
            (unless (or (member req provided :test #'equal) (member req missing :test #'equal))
              (let ((cands (remove-if-not #'ces-has-initial (cmd-writers-of isa-name req))))
                (if (null cands)
                    (push req missing)
                    (let* ((best (car (stable-sort (copy-list cands) #'< :key #'ces-cost)))
                           (items (cmd-spec-initial-items best)))
                      (dolist (it items)
                        (push it synth)
                        (note-synth it)))))))))
      (values (nreverse synth) (nreverse missing))))

  ;;; ---- 2. Minimum-cost cache flush/invalidation/drain cover solver (shared WEIGHTED-SET-COVER) ------

  (defun cmd-barrier-emit-rank (spec)
    "Flushes and drains precede pure read-cache invalidations so write-back buffers hit memory before L2 invalidation."
    (if (or (ces-cache-flushes spec) (ces-drains spec)) 0 1))

  (defun cmdplan-cache-cover (isa-name &key need-flushes need-invalidates need-drains forbidden-scopes allow-filter)
    "Find the minimum-cost set of barrier commands in ISA-NAME that covers:
       - NEED-FLUSHES      (:write caches that must be flushed)
       - NEED-INVALIDATES  (:read caches that must be invalidated)
       - NEED-DRAINS       (queues whose in-flight reads must drain)
     Delegates to core's shared exact bitmask-DP WEIGHTED-SET-COVER (src/core/passplan.lisp), which is
     exact for any number of candidate barriers when the combined requirement count <= 16.
     Excludes barriers whose :forbids intersects FORBIDDEN-SCOPES (pass nil when hoisting out of scopes).
     ALLOW-FILTER, when non-nil, is (lambda (cmd-effect-spec) -> bool).
     -> (values items total-cost) or (values nil nil) if uncovered."
    (let* ((isa (cmd-isa isa-name))
           (nf (remove-duplicates need-flushes :test #'equal))
           (ni (remove-duplicates need-invalidates :test #'equal))
           (nd (remove-duplicates need-drains :test #'equal)))
      (when (and (null nf) (null ni) (null nd))
        (return-from cmdplan-cache-cover (values nil 0)))
      (let* ((reqs (append (mapcar (lambda (x) (cons :flush x)) nf)
                           (mapcar (lambda (x) (cons :inv x)) ni)
                           (mapcar (lambda (x) (cons :drain x)) nd)))
             (k (length reqs))
             (full-mask (1- (ash 1 k)))
             (cands nil))
        (dolist (e (cis-effects isa))
          (when (and (ces-barrier-p e)
                     (null (intersection forbidden-scopes (ces-forbids e) :test #'equal))
                     (or (null allow-filter) (funcall allow-filter e)))
            (let ((mask 0))
              (loop for req in reqs for bit from 0 do
                (let ((ok (ecase (car req)
                            (:flush (member (cdr req) (ces-cache-flushes e) :test #'equal))
                            (:inv   (member (cdr req) (ces-cache-invalidates e) :test #'equal))
                            (:drain (member (cdr req) (ces-drains e) :test #'equal)))))
                  (when ok (setq mask (logior mask (ash 1 bit))))))
              (when (/= mask 0)
                (push (list e mask (ces-cost e)) cands)))))
        (multiple-value-bind (chosen total-cost cov)
            (weighted-set-cover full-mask (nreverse cands))
          (declare (ignore cov))
          (if chosen
              (let ((ordered (stable-sort (copy-list chosen) #'< :key #'cmd-barrier-emit-rank)))
                (values (mapcar (lambda (e) (cons (ces-name e) (ces-barrier-args e))) ordered)
                        total-cost))
              (values nil nil))))))

  ;;; ---- 3. Effect-driven DAG construction & topological schedule -------------------------------------

  (defun cmd-apply-effect (isa ctx eff)
    "Advance CTX by applying resolved effect EFF (assumes hazards already satisfied)."
    (let ((q (getf eff :queue)))
      ;; Memory reads recorded before drains so a self-draining wait/acquire leaves no stale read in flight
      (dolist (mr (getf eff :mem-reads))
        (pushnew (cons mr q) (cmd-ctx-in-flight ctx) :test #'equal))
      ;; Drains & flushes & invalidations (effect takes place before subsequent ops)
      (dolist (dq (getf eff :drains))
        (setf (cmd-ctx-in-flight ctx) (remove dq (cmd-ctx-in-flight ctx) :key #'cdr :test #'equal)))
      (dolist (fc (getf eff :cache-flushes))
        (setf (cmd-ctx-dirty ctx) (remove fc (cmd-ctx-dirty ctx) :test #'equal)))
      (dolist (ic (getf eff :cache-invalidates))
        (setf (cmd-ctx-stale ctx) (remove ic (cmd-ctx-stale ctx) :test #'equal)))
      ;; Scopes
      (when (getf eff :opens)
        (push (getf eff :opens) (cmd-ctx-scopes ctx)))
      (when (getf eff :closes)
        (setf (cmd-ctx-scopes ctx) (remove (getf eff :closes) (cmd-ctx-scopes ctx) :count 1 :test #'equal)))
      ;; State writes & clobbers
      (dolist (w (getf eff :writes))
        (pushnew w (cmd-ctx-known ctx) :test #'equal))
      (when (getf eff :clobbers)
        (setf (cmd-ctx-known ctx) (set-difference (cmd-ctx-known ctx) (getf eff :clobbers) :test #'equal)))
      ;; Memory writes -> mark every :read cache covering that memory domain stale
      (dolist (mw (getf eff :mem-writes))
        (dolist (rc (cmd-caches-for-mem isa mw :read))
          (pushnew rc (cmd-ctx-stale ctx) :test #'equal)))
      ;; Dirty write caches
      (dolist (dc (getf eff :cache-dirties))
        (pushnew dc (cmd-ctx-dirty ctx) :test #'equal)))
    ctx)

  (defun cmd-hazards-for (isa ctx eff)
    "Check what cache flushes, cache invalidations, and queue drains EFF needs on CTX.
     -> (values need-flushes need-invalidates need-drains)"
    (let ((nf nil) (ni nil) (nd nil) (q (getf eff :queue)))
      ;; 1. Reading a stale :read cache (or alias-flagged :force-stale) requires invalidation
      (dolist (cr (getf eff :cache-reads))
        (when (or (member cr (cmd-ctx-stale ctx) :test #'equal)
                  (member cr (getf eff :force-stale) :test #'equal))
          (pushnew cr ni :test #'equal)))
      ;; 2. Reading memory backed by a dirty write-back cache requires flushing that cache,
      ;;    unless the op accesses that memory coherently through the same write-back cache (:cache-uses).
      (dolist (mr (getf eff :mem-reads))
        (dolist (wc (cmd-caches-for-mem isa mr :write))
          (when (and (member wc (cmd-ctx-dirty ctx) :test #'equal)
                     (not (member wc (getf eff :cache-uses) :test #'equal)))
            (pushnew wc nf :test #'equal))))
      ;; 3. Writing memory that has an active in-flight read on ANOTHER queue requires draining that queue
      (dolist (mw (getf eff :mem-writes))
        (dolist (pair (cmd-ctx-in-flight ctx))
          (when (and (equal (car pair) mw) (not (equal (cdr pair) q)))
            (pushnew (cdr pair) nd :test #'equal)))
        ;; Also flush dirty write cache on a cross-queue WAW
        (dolist (wc (cmd-caches-for-mem isa mw :write))
          (when (and (member wc (cmd-ctx-dirty ctx) :test #'equal)
                     (not (member wc (getf eff :cache-dirties) :test #'equal)))
            (pushnew wc nf :test #'equal))))
      ;; 4. Reading memory whose write cache is dirty AND whose read cache is stale: if flushing makes
      ;;    new data visible to the read cache, ensure read cache is invalidated too
      (dolist (mr (getf eff :mem-reads))
        (when (some (lambda (wc) (member wc nf :test #'equal)) (cmd-caches-for-mem isa mr :write))
          (dolist (rc (cmd-caches-for-mem isa mr :read))
            (when (member rc (getf eff :cache-reads) :test #'equal)
              (pushnew rc ni :test #'equal)))))
      (values (nreverse nf) (nreverse ni) (nreverse nd))))

  (defun cmd-build-dag (items effs &optional ctx (synth-count 0) isa)
    "Build adjacency list ADJ (vector of index lists) and INDEG (vector of ints) over ITEMS/EFFS.
     Indices < SYNTH-COUNT are synthesized initial-state commands whose internal order is pure RAW
     and which precede all user commands (>= SYNTH-COUNT)."
    (let* ((n (length items))
           (adj (make-array n :initial-element nil))
           (indeg (make-array n :initial-element 0))
           (edge-set (make-hash-table :test #'equal)))
      (flet ((add-edge (u v)
               (when (and (/= u v) (not (gethash (cons u v) edge-set)))
                 (setf (gethash (cons u v) edge-set) t)
                 (push v (aref adj u))
                 (incf (aref indeg v)))))
        ;; 1. State dependencies (RAW, cursor init -> cursor step, WAW, and multi-write/read interleaving)
        (let ((states (make-hash-table :test #'equal)))
          (dotimes (i n)
            (let ((e (aref effs i)))
              (dolist (w (getf e :writes)) (setf (gethash w states) t))
              (dolist (r (getf e :reads)) (setf (gethash r states) t))))
          (maphash
           (lambda (st _)
             (declare (ignore _))
             (let ((pure-w nil) (rw nil) (pure-r nil) (all-w nil))
               (dotimes (i n)
                 (let* ((e (aref effs i))
                        (w (member st (getf e :writes) :test #'equal))
                        (r (member st (getf e :reads) :test #'equal)))
                   (cond ((and w r) (push i rw) (push i all-w))
                         (w (push i pure-w) (push i all-w))
                         (r (push i pure-r)))))
               (setq pure-w (nreverse pure-w) rw (nreverse rw) pure-r (nreverse pure-r) all-w (nreverse all-w))
               ;; Pure writers vs read-modify-writers (e.g. LOAD 0, PROGRAM A, LOAD 16, PROGRAM B):
               ;; Synthesized pure writers (< synth-count) precede all RMWs. User pure writers are
               ;; hoisted before RMWs ONLY for scrambled initial setup (no prior writer and ST unknown
               ;; in CTX); otherwise preserve exact sequential interleaving across all user writers.
               (when rw
                 (let* ((synth-pw (remove-if-not (lambda (w) (< w synth-count)) pure-w))
                        (user-pw (remove-if (lambda (w) (< w synth-count)) pure-w))
                        (known-in-ctx (and ctx (member st (cmd-ctx-known ctx) :test #'equal)))
                        (first-rw (first rw))
                        (any-before-rw (or synth-pw (some (lambda (w) (< w first-rw)) user-pw))))
                   (dolist (w synth-pw)
                     (dolist (m rw) (add-edge w m)))
                   (if (and user-pw (not any-before-rw) (not known-in-ctx))
                       (progn
                         (loop for (a b) on user-pw while b do (add-edge a b))
                         (dolist (w user-pw) (dolist (m rw) (add-edge w m)))
                         (loop for (a b) on rw while b do (add-edge a b)))
                       (let ((user-all-w (remove-if (lambda (w) (< w synth-count)) all-w)))
                         (loop for (a b) on user-all-w while b do (add-edge a b))))))
               ;; Writers vs pure readers
               (cond
                 ((null all-w) nil)
                 ((= (length all-w) 1)
                  ;; Single writer of ST: synthesized initializers (< synth-count) always precede every reader.
                  ;; For a user writer (>= synth-count), if user readers appear BOTH before and after W
                  ;; (mid-stage state change such as draw1 -> SET_CULL_FACE -> draw2), NEVER hoist W before R1.
                  ;; If all user readers precede W and W is a sink/effectful op (e.g. GET_REPORT, draw), OR
                  ;; ST was already known in CTX, OR ST has a neutral default and every reader is a sink op,
                  ;; preserve R -> W; only reorder W before R for scrambled pure-setter setup of unknown state.
                  (let* ((w (first all-w))
                         (user-r (remove-if (lambda (r) (< r synth-count)) pure-r))
                         (has-before (and (>= w synth-count) (some (lambda (r) (< r w)) user-r)))
                         (has-after (and (>= w synth-count) (some (lambda (r) (> r w)) user-r)))
                         (w-sink (and (>= w synth-count) (cmd-sink-writer-p (aref effs w))))
                         (all-r-sink (and user-r
                                          (every (lambda (r) (cmd-sink-effect-p (aref effs r))) user-r)))
                         (has-def (and isa (some #'ces-has-initial (cmd-writers-of (cis-name isa) st)))))
                    (cond
                      ((< w synth-count)
                       (dolist (r pure-r) (add-edge w r)))
                      ((and has-before has-after)
                       (dolist (r pure-r)
                         (if (< r w) (add-edge r w) (add-edge w r))))
                      ((and has-before (not has-after)
                            (or w-sink
                                (and ctx (member st (cmd-ctx-known ctx) :test #'equal))
                                (and has-def all-r-sink)))
                       (dolist (r pure-r) (add-edge r w)))
                      (t
                       (dolist (r pure-r) (add-edge w r))))))
                 ((and (null rw) (> (length pure-w) 1) (null pure-r))
                  ;; Multiple pure writers, no readers: preserve WAW order
                  (loop for (a b) on pure-w while b do (add-edge a b)))
                 (t
                  ;; Multiple writers AND readers: distinguish interleaved or mid-stage writes from a
                  ;; scrambled initial setup group (all user writers are pure setters after all user readers
                  ;; when ST is unknown). Never hoist sink writers (e.g. draws) ahead of earlier readers.
                  (let* ((user-r (remove-if (lambda (r) (< r synth-count)) pure-r))
                         (has-r-before-w (and user-r
                                              (some (lambda (r) (some (lambda (w) (and (>= w synth-count) (> w r))) all-w)) user-r)))
                         (has-w-before-r (and user-r
                                              (some (lambda (w) (some (lambda (r) (> r w)) user-r)) all-w)))
                         (any-w-sink (some (lambda (w) (and (>= w synth-count) (cmd-sink-writer-p (aref effs w)))) all-w))
                         (known-in-ctx (and ctx (member st (cmd-ctx-known ctx) :test #'equal))))
                    (when (null rw)
                      (loop for (a b) on pure-w while b do (add-edge a b)))
                    (if (or (not has-r-before-w)
                            (and (not has-w-before-r) (not known-in-ctx) (not any-w-sink)))
                        (dolist (w all-w)
                          (dolist (r pure-r) (add-edge w r)))
                        ;; Interleaved writes/reads (e.g. attr3 -> attr0 -> attr3 -> attr0, synth-init +
                        ;; draw1 -> w -> draw2, or draw1 -> GET_REPORT -> draw2): synthesized readers (< synth-count)
                        ;; depend on the synthesized writer (or first writer) regardless of BFS order in SYNTH;
                        ;; user readers depend on their nearest preceding writer and precede subsequent writers.
                        (dolist (r pure-r)
                          (if (< r synth-count)
                              (let ((sw (find-if (lambda (w) (< w synth-count)) all-w)))
                                (add-edge (or sw (first all-w)) r))
                              (let ((prev (car (last (remove-if (lambda (w) (> w r)) all-w))))
                                    (next (find-if (lambda (w) (> w r)) all-w)))
                                (when prev (add-edge prev r))
                                (when next (add-edge r next)))))))))))
           states))

        ;; 2. Memory dependencies within a single unordered stage
        ;;    A memory writer precedes a memory reader on the same domain unless already ordered by state/input
        (let ((mems (make-hash-table :test #'equal)))
          (dotimes (i n)
            (let ((e (aref effs i)))
              (dolist (w (getf e :mem-writes)) (setf (gethash w mems) t))
              (dolist (r (getf e :mem-reads)) (setf (gethash r mems) t))))
          (maphash
           (lambda (m _)
             (declare (ignore _))
             (let ((ws nil) (rs nil))
               (dotimes (i n)
                 (let ((e (aref effs i)))
                   (when (member m (getf e :mem-writes) :test #'equal) (push i ws))
                   (when (member m (getf e :mem-reads) :test #'equal) (push i rs))))
               (setq ws (nreverse ws) rs (nreverse rs))
               (loop for (a b) on ws while b do (add-edge a b))
               (dolist (w ws)
                 (dolist (r rs)
                   (when (/= w r)
                     ;; Preserve explicit input order for memory hazards (both RAW w < r and WAR r < w,
                     ;; e.g. copy surface then clear it in one stage never flips clear before copy).
                     (if (< w r) (add-edge w r) (add-edge r w)))))))
           mems))

        ;; 2b. Caller-supplied pure cache invalidators / flushes / drains (no state writes) preserve
        ;;     causal position between preceding writers/dirties, consecutive caller barriers (e.g.
        ;;     WAIT_FOR_IDLE -> INVALIDATE_L2), and subsequent readers (e.g. draw1 -> INVALIDATE_L2 -> draw2).
        (let ((prev-b nil))
          (loop for b from synth-count below n do
            (let* ((eb (aref effs b))
                   (invs (getf eb :cache-invalidates))
                   (fls (getf eb :cache-flushes))
                   (drs (getf eb :drains)))
              (when (and (null (getf eb :writes)) (or invs fls drs))
                (when prev-b (add-edge prev-b b))
                (setq prev-b b)
                ;; Preceding writers/dirties/in-flight reads stay before B
                (loop for u from synth-count below b do
                  (let ((eu (aref effs u)))
                    (unless (getf eu :post-op)
                      (when (or (and fls (intersection fls (getf eu :cache-dirties) :test #'equal))
                                (and invs (or (getf eu :cache-dirties)
                                              (and isa
                                                   (some (lambda (mw)
                                                           (intersection invs (cmd-caches-for-mem isa mw :read) :test #'equal))
                                                         (getf eu :mem-writes)))))
                                (and drs (getf eu :mem-reads) (member (getf eu :queue) drs :test #'equal)))
                        (add-edge u b)))))
                ;; Subsequent cache/memory readers (and cross-queue writers) stay after B
                (loop for v from (+ b 1) below n do
                  (let ((ev (aref effs v)))
                    (when (or (and invs (intersection invs (getf ev :cache-reads) :test #'equal))
                              (and fls isa
                                   (some (lambda (mr)
                                           (intersection fls (cmd-caches-for-mem isa mr :write) :test #'equal))
                                         (getf ev :mem-reads)))
                              (and drs (getf ev :mem-writes)
                                   (not (member (getf ev :queue) drs :test #'equal))))
                      (add-edge b v))))))))

        ;; 3. Scope constraints (:opens, :closes, :inside, :forbids)
        (let ((scopes (make-hash-table :test #'equal))
              (scope-info nil))
          (dotimes (i n)
            (let ((e (aref effs i)))
              (when (getf e :opens) (setf (gethash (getf e :opens) scopes) t))
              (when (getf e :closes) (setf (gethash (getf e :closes) scopes) t))))
          (labels ((reaches-p (src targets)
                     (let ((seen (make-hash-table :test #'eql))
                           (stack (list src)))
                       (loop while stack do
                         (let ((u (pop stack)))
                           (unless (gethash u seen)
                             (setf (gethash u seen) t)
                             (dolist (v (aref adj u))
                               (when (member v targets) (return-from reaches-p t))
                               (push v stack)))))
                       nil)))
            ;; 3a. Wire every scope's pairs and :inside edges before resolving cross-scope :forbids
            (maphash
             (lambda (sc _)
               (declare (ignore _))
               (let ((opens nil) (closes nil) (insides nil) (forbids nil))
                 (dotimes (i n)
                   (let ((e (aref effs i)))
                     (when (equal (getf e :opens) sc) (push i opens))
                     (when (equal (getf e :closes) sc) (push i closes))
                     (when (equal (getf e :inside) sc) (push i insides))
                     (when (member sc (getf e :forbids) :test #'equal) (push i forbids))))
                 (setq opens (nreverse opens) closes (nreverse closes)
                       insides (nreverse insides) forbids (nreverse forbids))
                 (unless (= (length opens) (length closes))
                   (error "cmdplan: unmatched scope ~S (~D opens, ~D closes)" sc (length opens) (length closes)))
                 (let ((pairs (mapcar #'cons opens closes)))
                   ;; Sequential scope pairs: close_k -> open_{k+1}
                   (loop for (p1 p2) on pairs while p2 do (add-edge (cdr p1) (car p2)))
                   (dolist (p pairs) (add-edge (car p) (cdr p)))
                   ;; Assign each :inside op to its enclosing pair (last opener <= i, else first pair)
                   (dolist (x insides)
                     (let* ((pair (or (car (last (remove-if (lambda (p) (> (car p) x)) pairs))) (first pairs)))
                            (op (car pair))
                            (cl (cdr pair)))
                       (add-edge op x)
                       (add-edge x cl)))
                   (push (list sc pairs insides forbids) scope-info))))
             scopes)
            (setq scope-info (nreverse scope-info))
            ;; 3b. Hoist every non-inside predecessor of an :inside op or scope closer to precede its opener
            (dolist (info scope-info)
              (destructuring-bind (sc pairs insides forbids) info
                (declare (ignore forbids))
                (dolist (p pairs)
                  (let* ((op (car p)) (cl (cdr p))
                         (in-p (remove-if-not (lambda (x) (member cl (aref adj x))) insides))
                         (targets (cons cl in-p)))
                    (dotimes (u n)
                      (when (and (/= u op) (/= u cl)
                                 (not (equal (getf (aref effs u) :inside) sc))
                                 (not (reaches-p op (list u)))
                                 (reaches-p u targets))
                        (add-edge u op)))))))
            ;; 3c. Keep :forbids ops strictly outside every (OP, CL) pair without creating cycles
            (dolist (info scope-info)
              (destructuring-bind (sc pairs insides forbids) info
                (declare (ignore sc))
                (dolist (f forbids)
                  (dolist (p pairs)
                    (let* ((op (car p)) (cl (cdr p))
                           (in-p (remove-if-not (lambda (x) (member cl (aref adj x))) insides))
                           (scope-nodes (list* op cl in-p)))
                      (cond
                        ;; F directly or transitively feeds OP, an :inside op, or CL -> must precede OP
                        ((reaches-p f scope-nodes)
                         (add-edge f op))
                        ;; OP or an :inside op or CL feeds F -> must follow CL
                        ((reaches-p op (list f))
                         (add-edge cl f))
                        ;; Pure cache invalidator (no drain/flush): preserve position relative to scope pair
                        ((and (getf (aref effs f) :cache-invalidates) (not (getf (aref effs f) :drains)))
                         (if (> f cl) (add-edge cl f) (add-edge f op)))
                        ;; Drain, flush, or declared :post-op fence/release -> after CL
                        ((or (getf (aref effs f) :drains)
                             (getf (aref effs f) :cache-flushes)
                             (getf (aref effs f) :post-op))
                         (add-edge cl f))
                        ;; Otherwise any independent setup op precedes OP
                        (t (add-edge f op)))))))))))
      (values adj indeg)))

  (defun cmd-topo-sort (n adj indeg effs)
    "Deterministic topological sort of 0..N-1. Breaks ties between DAG-independent nodes by role-rank, then index.
     Refuses through cmdplan-refuse naming the cycle if the dependency graph has a cycle."
    (let ((deg (copy-seq indeg))
          (ready nil)
          (order nil))
      (dotimes (i n)
        (when (= (aref deg i) 0) (push i ready)))
      (loop while ready do
        (setq ready (sort ready (lambda (a b)
                                  (let ((ra (getf (aref effs a) :role-rank 50))
                                        (rb (getf (aref effs b) :role-rank 50)))
                                    (if (/= ra rb) (< ra rb) (< a b))))))
        (let ((u (pop ready)))
          (push u order)
          (dolist (v (aref adj u))
            (decf (aref deg v))
            (when (= (aref deg v) 0) (push v ready)))))
      (unless (= (length order) n)
        (let ((stuck (loop for i below n when (> (aref deg i) 0) collect (getf (aref effs i) :name))))
          (cmdplan-refuse "cmdplan: cyclic command dependencies among ~S" stuck)))
      (nreverse order)))

  (defun cmd-insert-at (lst pos new-items)
    "Return LST with NEW-ITEMS spliced at index POS."
    (append (subseq lst 0 pos) new-items (subseq lst pos)))

  (defun cmd-collect-precoverable-hazards (isa ctx cur-eff order-tail evec)
    "Scan ORDER-TAIL (scheduled indices after CUR-EFF) to find future hazards that are ALREADY live in CTX
     right now and not re-dirtied, re-staled, or already cleared by CUR-EFF or any intervening command.
     Returns a list of distinct (nf ni nd) hazard triples coverable right now."
    (let ((live-dirty (copy-list (cmd-ctx-dirty ctx)))
          (live-stale (copy-list (cmd-ctx-stale ctx)))
          (live-in-flight (mapcar (lambda (p) (cons (car p) (cdr p))) (cmd-ctx-in-flight ctx)))
          (bundles nil))
      (flet ((kill-by (eff)
               (let ((q (getf eff :queue)))
                 (dolist (fc (getf eff :cache-flushes))
                   (setq live-dirty (remove fc live-dirty :test #'equal)))
                 (dolist (ic (getf eff :cache-invalidates))
                   (setq live-stale (remove ic live-stale :test #'equal)))
                 (dolist (dq (getf eff :drains))
                   (setq live-in-flight (remove dq live-in-flight :key #'cdr :test #'equal)))
                 (dolist (dc (getf eff :cache-dirties))
                   (setq live-dirty (remove dc live-dirty :test #'equal)))
                 (dolist (mw (getf eff :mem-writes))
                   (dolist (rc (cmd-caches-for-mem isa mw :read))
                     (setq live-stale (remove rc live-stale :test #'equal))))
                 (dolist (mr (getf eff :mem-reads))
                   (setq live-in-flight (remove (cons mr q) live-in-flight :test #'equal))))))
        (kill-by cur-eff)
        (dolist (idx order-tail (nreverse bundles))
          (let* ((eff (aref evec idx))
                 (q (getf eff :queue))
                 (nf nil) (ni nil) (nd nil))
            (dolist (cr (getf eff :cache-reads))
              (when (member cr live-stale :test #'equal) (pushnew cr ni :test #'equal)))
            (dolist (mr (getf eff :mem-reads))
              (dolist (wc (cmd-caches-for-mem isa mr :write))
                (when (and (member wc live-dirty :test #'equal)
                           (not (member wc (getf eff :cache-uses) :test #'equal)))
                  (pushnew wc nf :test #'equal))))
            (dolist (mw (getf eff :mem-writes))
              (dolist (pair live-in-flight)
                (when (and (equal (car pair) mw) (not (equal (cdr pair) q)))
                  (pushnew (cdr pair) nd :test #'equal)))
              (dolist (wc (cmd-caches-for-mem isa mw :write))
                (when (and (member wc live-dirty :test #'equal)
                           (not (member wc (getf eff :cache-dirties) :test #'equal)))
                  (pushnew wc nf :test #'equal))))
            (when (or nf ni nd)
              (let ((b (list (nreverse nf) (nreverse ni) (nreverse nd))))
                (unless (member b bundles :test #'equal)
                  (push b bundles))))
            (kill-by eff))))))

  (defun cmd-pick-joint-cover (isa-name nf0 ni0 nd0 future-bundles allow-barrier)
    "Compare covering (NF0 NI0 ND0) alone vs jointly with subsets of FUTURE-BUNDLES already live in CTX.
     Merges a future bundle S whenever cost(cover(H0 U S)) < cost(cover(H0)) + sum_{b in S} cost(cover(b)),
     or equal total cost with strictly fewer barriers (e.g. 50 + 50 vs 80 picks 80).
     -> (values bitems bcost merged-nf merged-ni merged-nd)"
    (multiple-value-bind (b0 c0)
        (cmdplan-cache-cover isa-name :need-flushes nf0 :need-invalidates ni0 :need-drains nd0
                             :allow-filter allow-barrier)
      (unless b0 (return-from cmd-pick-joint-cover (values nil nil nf0 ni0 nd0)))
      (let* ((extras (loop for fb in future-bundles
                           for (ff fi fd) = fb
                           for df = (set-difference ff nf0 :test #'equal)
                           for di = (set-difference fi ni0 :test #'equal)
                           for dd = (set-difference fd nd0 :test #'equal)
                           when (or df di dd)
                             collect (list df di dd)))
             (m (length extras)))
        (when (= m 0)
          (return-from cmd-pick-joint-cover (values b0 c0 nf0 ni0 nd0)))
        (let ((indiv-cost (make-array m :initial-element 0))
              (indiv-cnt (make-array m :initial-element 0)))
          (loop for fb in extras for i from 0 do
            (multiple-value-bind (bi ci)
                (cmdplan-cache-cover isa-name :need-flushes (first fb) :need-invalidates (second fb)
                                     :need-drains (third fb) :allow-filter allow-barrier)
              (when bi
                (setf (aref indiv-cost i) ci (aref indiv-cnt i) (length bi)))))
          (let ((best-items b0) (best-cost c0) (best-saving 0) (best-cnt-saved 0)
                (best-nf nf0) (best-ni ni0) (best-nd nd0)
                (limit (min m 10)))
            (loop for mask from 1 below (ash 1 limit) do
              (let ((unf (copy-list nf0)) (uni (copy-list ni0)) (und (copy-list nd0))
                    (sep-cost c0) (sep-cnt (length b0)) (valid t))
                (loop for i below limit when (logbitp i mask) do
                  (if (= (aref indiv-cnt i) 0)
                      (setq valid nil)
                      (let ((fb (nth i extras)))
                        (incf sep-cost (aref indiv-cost i))
                        (incf sep-cnt (aref indiv-cnt i))
                        (dolist (x (first fb)) (pushnew x unf :test #'equal))
                        (dolist (x (second fb)) (pushnew x uni :test #'equal))
                        (dolist (x (third fb)) (pushnew x und :test #'equal)))))
                (when valid
                  (multiple-value-bind (bj cj)
                      (cmdplan-cache-cover isa-name :need-flushes unf :need-invalidates uni :need-drains und
                                           :allow-filter allow-barrier)
                    (when bj
                      (let ((saving (- sep-cost cj))
                            (cnt-saved (- sep-cnt (length bj))))
                        (when (or (> saving best-saving)
                                  (and (= saving best-saving) (> saving 0) (> cnt-saved best-cnt-saved))
                                  (and (= saving 0) (= best-saving 0) (> cnt-saved best-cnt-saved)))
                          (setq best-items bj best-cost cj best-saving saving best-cnt-saved cnt-saved
                                best-nf unf best-ni uni best-nd und))))))))
            (values best-items best-cost best-nf best-ni best-nd))))))

  (defun cmdplan-solve (isa-name items &key context (complete-context nil) (insert-barriers t) allow-barrier)
    "Solve a valid command order, missing initial context state (when COMPLETE-CONTEXT is true), and
     minimum-cost cache flushes/invalidations (when INSERT-BARRIERS is true, with multi-hazard joint
     barrier coalescing across scheduled commands) for ITEMS in ISA-NAME.
     -> (values ordered-plain-items final-context report)"
    (let* ((isa (cmd-isa isa-name))
           (ctx (if context (copy-cmd-context context) (make-cmd-context)))
           (synth nil)
           (missing nil))
      (when complete-context
        (multiple-value-setq (synth missing)
          (cmdplan-initial-state isa-name items :context ctx)))
      (let* ((all-items (append synth items))
             (n (length all-items))
             (ivec (coerce all-items 'vector))
             (evec (make-array n)))
        (dotimes (i n) (setf (aref evec i) (cmd-resolve-item isa (aref ivec i))))
        (multiple-value-bind (adj indeg) (cmd-build-dag all-items evec ctx (length synth) isa)
          (let* ((order (cmd-topo-sort n adj indeg evec))
                 (out nil)
                 (open-pos nil)        ; alist ((scope pos dirty stale in-flight) ...)
                 (barriers-log nil)
                 (barrier-cost 0))
            (loop for tail on order do
              (let* ((idx (car tail))
                     (rest-order (cdr tail))
                     (it (aref ivec idx))
                     (eff (aref evec idx)))
                ;; Check cache / cross-queue hazards before executing IT
                (when insert-barriers
                  (multiple-value-bind (nf ni nd) (cmd-hazards-for isa ctx eff)
                    (when (or nf ni nd)
                      ;; Collect future hazards already live right now (using scope-entry snapshot if inside a scope)
                      (let* ((look-ctx (if (cmd-ctx-scopes ctx)
                                           (let ((top (car (last open-pos))))
                                             (make-cmd-context :dirty (copy-list (third top))
                                                               :stale (copy-list (fourth top))
                                                               :in-flight (mapcar (lambda (p) (cons (car p) (cdr p)))
                                                                                  (fifth top))))
                                           ctx))
                             (future (cmd-collect-precoverable-hazards isa look-ctx eff rest-order evec)))
                        (multiple-value-bind (bitems bcost mnf mni mnd)
                            (cmd-pick-joint-cover isa-name nf ni nd future allow-barrier)
                          (unless bitems
                            (cmdplan-refuse "cmdplan: no barrier covers flushes=~S invalidates=~S drains=~S before ~S"
                                            nf ni nd (cmd-strip-item it)))
                          (incf barrier-cost bcost)
                          ;; If a synthesized barrier reads state clobbered earlier (e.g. :object-3d after a flip),
                          ;; synthesize its missing neutral initializers right before the barrier.
                          (let* ((binit (when complete-context
                                          (multiple-value-bind (bs bm)
                                              (cmdplan-initial-state isa-name bitems :context ctx)
                                            (declare (ignore bm))
                                            bs)))
                                 (emit (append binit bitems))
                                 (splice-at (length out)))
                            (when binit (setq synth (append synth binit)))
                            (dolist (bi emit)
                              (let ((beff (cmd-resolve-item isa bi)))
                                (dolist (sc (cmd-ctx-scopes ctx))
                                  (when (member sc (getf beff :forbids) :test #'equal)
                                    (let ((entry (assoc sc open-pos :test #'equal)))
                                      (when (and entry (< (second entry) splice-at))
                                        (setq splice-at (second entry))))))))
                            (setq out (cmd-insert-at out splice-at emit))
                            ;; Adjust recorded open-pos entries shifted right by splice
                            (let ((delta (length emit)))
                              (dolist (p open-pos)
                                (when (>= (second p) splice-at) (incf (second p) delta))))
                            ;; Apply initializer and barrier effects to CTX
                            (dolist (bi binit)
                              (cmd-apply-effect isa ctx (cmd-resolve-item isa bi)))
                            (dolist (bi bitems)
                              (cmd-apply-effect isa ctx (cmd-resolve-item isa bi))
                              (push (list :item bi :before (cmd-strip-item it)
                                          :flushes mnf :invalidates mni :drains mnd :cost bcost)
                                    barriers-log))))))))
                ;; Record opener position + context snapshot before appending IT
                (when (getf eff :opens)
                  (push (list (getf eff :opens) (length out)
                              (copy-list (cmd-ctx-dirty ctx))
                              (copy-list (cmd-ctx-stale ctx))
                              (mapcar (lambda (p) (cons (car p) (cdr p))) (cmd-ctx-in-flight ctx)))
                        open-pos))
                (when (getf eff :closes)
                  (setq open-pos (remove (getf eff :closes) open-pos :key #'car :count 1 :test #'equal)))
                (setq out (append out (list (cmd-strip-item it))))
                (cmd-apply-effect isa ctx eff)))
            (values out ctx
                    (list :synthesized (mapcar #'cmd-strip-item synth)
                          :missing missing
                          :inserted-barriers (nreverse barriers-log)
                          :barrier-cost barrier-cost)))))))

  (defun cmdplan-solve-stages (isa-name stages &key context (complete-context nil) (insert-barriers t) allow-barrier)
    "Solve an ordered list of STAGES (each a list of items, or (:external-write mem ...) to model CPU memory
     writes between GPU stages), threading context state, post-clobber re-init, and cache invalidations across them.
     -> (values all-items final-context stage-reports)"
    (let ((ctx (if context (copy-cmd-context context) (make-cmd-context)))
          (all-items nil)
          (reports nil))
      (dolist (st stages)
        (if (and (consp st) (eq (car st) :external-write))
            (progn
              (apply #'cmd-ctx-mark-mem-written isa-name ctx (cdr st))
              (push (list :external-write (cdr st)) reports))
            (multiple-value-bind (items next-ctx rep)
                (cmdplan-solve isa-name st :context ctx :complete-context complete-context
                               :insert-barriers insert-barriers :allow-barrier allow-barrier)
              (setq all-items (append all-items items)
                    ctx next-ctx)
              (push rep reports))))
      (values all-items ctx (nreverse reports))))

  ;;; ---- 4. Independent verifier ----------------------------------------------------------------------

  (defun cmdplan-verify (isa-name items &key context (check-known t) (ignore-unknown nil))
    "Independently simulate ITEMS in ISA-NAME starting from CONTEXT and verify every effect rule:
       - no unknown state read (when CHECK-KNOWN is true, except states listed in IGNORE-UNKNOWN);
       - scope rules (:opens not already open, :closes matches open scope, :inside requires open scope,
         :forbids rejects open scope, no unclosed scopes at end);
       - no read of a stale :read cache;
       - no read of memory backed by a dirty :write cache;
       - no cross-queue write to memory with an undrained in-flight read on another queue.
     -> (:ok :context final-ctx) or (:error violations)."
    (let* ((isa (cmd-isa isa-name))
           (ctx (if context (copy-cmd-context context) (make-cmd-context)))
           (violations nil)
           (idx 0))
      (dolist (it items)
        (if (and (consp it) (eq (car it) :external-write))
            (apply #'cmd-ctx-mark-mem-written isa-name ctx (cdr it))
            (let ((eff (cmd-resolve-item isa it :errorp nil))
                  (plain (cmd-strip-item it)))
              (when (getf eff :unknown-command)
                (push (list idx plain :unknown-command (getf eff :unknown-command)) violations))
              (when (getf eff :verify-error)
                (push (list idx plain (first (getf eff :verify-error)) (rest (getf eff :verify-error))) violations))
              ;; 1. Scope checks
              (let ((op (getf eff :opens)) (cl (getf eff :closes)) (in (getf eff :inside)))
                (when (and op (member op (cmd-ctx-scopes ctx) :test #'equal))
                  (push (list idx plain :scope-already-open op) violations))
                (when (and cl (not (member cl (cmd-ctx-scopes ctx) :test #'equal)))
                  (push (list idx plain :scope-not-open cl) violations))
                (when (and in (not (member in (cmd-ctx-scopes ctx) :test #'equal)))
                  (push (list idx plain :outside-scope in) violations))
                (dolist (fb (getf eff :forbids))
                  (when (member fb (cmd-ctx-scopes ctx) :test #'equal)
                    (push (list idx plain :forbidden-in-scope fb) violations))))
              ;; 2. Known-state checks
              (when check-known
                (dolist (r (getf eff :reads))
                  (unless (or (member r (cmd-ctx-known ctx) :test #'equal)
                              (member r ignore-unknown :test #'equal))
                    (push (list idx plain :unknown-state r) violations))))
              ;; 3. Cache & cross-queue memory hazard checks
              (multiple-value-bind (nf ni nd) (cmd-hazards-for isa ctx eff)
                (when nf (push (list idx plain :dirty-cache-read nf) violations))
                (when ni (push (list idx plain :stale-cache-read ni) violations))
                (when nd (push (list idx plain :cross-queue-war nd) violations)))
              (cmd-apply-effect isa ctx eff)))
        (incf idx))
      (when (cmd-ctx-scopes ctx)
        (push (list idx nil :unclosed-scopes (copy-list (cmd-ctx-scopes ctx))) violations))
      (if violations
          (list :error (nreverse violations))
          (list :ok :context ctx))))

  ;;; ---- Declarative macros ---------------------------------------------------------------------------

  (defmacro define-cmd-isa (name &key resolve-op doc)
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (register-cmd-isa ',name :resolve-op ,resolve-op :doc ,doc)
       ',name))

  (defmacro define-cmd-cache (isa name &key memory (kind :read))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (register-cmd-cache ',isa ',name :memory ',memory :kind ,kind)
       ',name))

  (defun cmd-quote-effect-props (props)
    "Quote list-valued properties in DEFINE-CMD-EFFECT / DEFINE-CMD-EFFECTS so callers write (:obj) cleanly."
    (loop for (k v) on props by #'cddr
          append (list k (if (member k '(:reads :writes :mem-reads :mem-writes :cache-reads :cache-dirties
                                         :cache-flushes :cache-invalidates :drains :forbids :clobbers
                                         :initial :initial-items :barrier-args))
                             `',v
                             v))))

  (defmacro define-cmd-effect (isa name &rest props)
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (register-cmd-effect ',isa ',name ,@(cmd-quote-effect-props props))
       ',name))

  (defmacro define-cmd-effects (isa &rest entries)
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       ,@(mapcar (lambda (e) `(register-cmd-effect ',isa ',(first e) ,@(cmd-quote-effect-props (rest e)))) entries)
       ',isa)))
