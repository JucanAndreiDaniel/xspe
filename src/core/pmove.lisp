;;;; pmove.lisp - parallel-move solver and DEFABI thunk frame planner (#3674).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; Register shuffles and C-to-guest thunks are derived from DEFABI and a
;;;; parallel move, with no register list or frame layout written by hand:
;;;;
;;;;   (plan-parallel-move MOVES &key scratch allow-swap)
;;;;       Given ((dst . src) ...) simultaneous transfers, emit an ordered list of
;;;;       (:move dst src) and (when ALLOW-SWAP) (:swap a b) steps that achieves
;;;;       the exact parallel assignment, handling chains, fan-out, and cycles.
;;;;       Refuses by name when SCRATCH appears as a source or destination in MOVES.
;;;;
;;;;   (plan-thunk-frame ABI &key (max-int 6) (max-float 8) (save-base 16)
;;;;                              int-stride float-stride align-stack-link)
;;;;       Derive a host C-to-guest thunk's saved argument slots, zero-padded
;;;;       slots, consecutive register pairs, aligned frame size, call argument
;;;;       registers, and return registers directly from DEFABI.
;;;;
;;;;   (plan-abi-bridge SRC-ABI DST-ABI SIG &key scratch float-scratch allow-swap (ret :int))
;;;;       Derive a cross-ABI call transfer plan between any two DEFABIs:
;;;;       parallel register moves (cycles broken via :scratch or :allow-swap),
;;;;       cross-class/stack-arg loads, spilled stack arguments, and return
;;;;       register transfer.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun pmove-round-up (n align)
    (let ((a (if (and align (> align 0)) align 1)))
      (* a (ceiling n a))))

  (defun abi-float-reg-number (reg-name)
    "extract the trailing decimal register number from a float/vector ABI register name (e.g. \"V0\" -> 0)"
    (let* ((s (if (symbolp reg-name) (symbol-name reg-name) reg-name))
           (len (length s))
           (i len))
      (loop while (and (> i 0) (digit-char-p (char s (1- i))))
            do (decf i))
      (when (= i len)
        (error "abi-float-reg-number: no register index in ~S" reg-name))
      (parse-integer s :start i)))

  (defun pmove-validate (moves)
    (let ((seen nil))
      (dolist (m moves)
        (let* ((dst (car m)) (src (cdr m))
               (prev (assoc dst seen :test #'equal)))
          (when prev
            (unless (equal (cdr prev) src)
              (error "plan-parallel-move: conflicting sources ~S and ~S for destination ~S"
                     (cdr prev) src dst)))
          (unless prev (push (cons dst src) seen))))
      (nreverse seen)))

  (defun plan-parallel-move (moves &key scratch allow-swap)
    "order simultaneous transfers ((dst . src) ...) into sequential (:move dst src) / (:swap a b) ops.
     Cycles are broken with :swap when ALLOW-SWAP is true, else through SCRATCH (which must not appear in MOVES)."
    (let ((valid (pmove-validate moves)))
      (when (and (not (null scratch))
                 (some (lambda (m) (or (equal (car m) scratch) (equal (cdr m) scratch))) valid))
        (error "plan-parallel-move: scratch register ~S appears in moves ~S" scratch moves))
      (let ((pending (remove-if (lambda (m) (equal (car m) (cdr m))) valid))
            (ops nil))
        (loop while pending do
          ;; 1. Greedily emit any move whose destination is not read by any remaining move
          (let ((ready (find-if (lambda (m)
                                  (not (find (car m) pending :key #'cdr :test #'equal)))
                                pending)))
            (if ready
                (progn
                  (push (list :move (car ready) (cdr ready)) ops)
                  (setq pending (remove ready pending :test #'eq)))
                ;; 2. All remaining destinations are also sources -> at least one permutation cycle.
                (let ((head (first pending)))
                  (cond
                    (allow-swap
                     ;; Break cycle starting at (a . b): swap(a, b) puts b into a and a into b,
                     ;; so drop (a . b) and redirect any remaining read of b to a.
                     (let ((a (car head)) (b (cdr head)))
                       (push (list :swap a b) ops)
                       (setq pending (remove head pending :test #'eq))
                       (setq pending
                             (remove-if (lambda (m) (equal (car m) (cdr m)))
                                        (mapcar (lambda (m)
                                                  (cond ((equal (cdr m) b) (cons (car m) a))
                                                        ((equal (cdr m) a) (cons (car m) b))
                                                        (t m)))
                                                pending)))))
                    ((not (null scratch))
                     ;; Break cycle by saving a's old value in SCRATCH, then replacing all
                     ;; remaining reads of a with SCRATCH so (a . b) becomes immediately ready.
                     (let ((a (car head)))
                       (push (list :move scratch a) ops)
                       (setq pending
                             (mapcar (lambda (m)
                                       (if (equal (cdr m) a) (cons (car m) scratch) m))
                                     pending))))
                    (t
                     (error "plan-parallel-move: cycle at ~S with neither :scratch nor :allow-swap"
                            head)))))))
        (nreverse ops))))

  (defun pmove-pair-slots (slots word-bytes)
    "group adjacent (reg . offset) entries into ((r1 r2 off) ...) when offsets differ by WORD-BYTES"
    (let ((out nil) (rem slots))
      (loop while rem do
        (let ((a (first rem)) (b (second rem)))
          (if (and b (= (cdr b) (+ (cdr a) word-bytes)))
              (progn (push (list (car a) (car b) (cdr a)) out)
                     (setq rem (cddr rem)))
              (progn (push (list (car a) nil (cdr a)) out)
                     (setq rem (cdr rem))))))
      (nreverse out)))

  (defun abi-thunk-save-base (abi-name)
    "default byte offset of the saved argument buffer in a C-to-guest thunk frame, derived from DEFABI ABI-NAME"
    (let* ((wb (floor (or (abi abi-name :word-bits) 64) 8))
           (align (or (abi abi-name :align) wb))
           (linkage (or (abi-frame abi-name :linkage) 0))
           (param-save (or (abi-frame abi-name :param-save) 0))
           (call-area (+ linkage param-save))
           (lr-caller (abi-frame abi-name :lr-caller-off))
           (fp-pair (abi-frame abi-name :fp-pair))
           (link (abi abi-name :link))
           (link-local (and link (not (eq link :stack)) (not lr-caller))))
      (cond (fp-pair (+ call-area (* 2 wb)))
            (link-local (pmove-round-up (+ call-area wb) (min align (* 2 wb))))
            (t call-area))))

  (defun plan-thunk-frame (abi-name &key (max-int 6) (max-float 8) (save-base 16)
                                         int-stride float-stride align-stack-link)
    "derive a host C-to-guest thunk's save layout, zero-padded slots, pair groupings, aligned frame size,
     call arg registers, and return registers directly from DEFABI ABI-NAME"
    (let* ((wb (floor (or (abi abi-name :word-bits) 64) 8))
           (align (or (abi abi-name :align) 16))
           (sbase (if (eq save-base :abi) (abi-thunk-save-base abi-name) save-base))
           (int-names (abi-args abi-name :int))
           (flt-names (abi-args abi-name :float))
           (n-int (min max-int (length int-names)))
           (n-flt (min max-float (length flt-names)))
           (i-stride (if int-stride (max n-int int-stride) n-int))
           (f-stride (if float-stride (max n-flt float-stride) n-flt))
           (int-regs (loop for i below n-int collect (abi-reg-number abi-name (nth i int-names))))
           (flt-regs (loop for i below n-flt collect (abi-float-reg-number (nth i flt-names))))
           (int-slots (loop for r in int-regs for i from 0 collect (cons r (+ sbase (* wb i)))))
           (zero-slots (loop for i from n-int below i-stride collect (+ sbase (* wb i))))
           (flt-base (+ sbase (* wb i-stride)))
           (flt-slots (loop for r in flt-regs for i from 0 collect (cons r (+ flt-base (* wb i)))))
           (raw-end (+ flt-base (* wb f-stride)))
           (stack-link (and align-stack-link (eq (abi abi-name :link) :stack)))
           (frame-bytes (if stack-link
                            (- (pmove-round-up (+ raw-end wb) align) wb)
                            (pmove-round-up raw-end align)))
           (sp-name (abi abi-name :sp))
           (fp-name (abi abi-name :fp))
           (lk-name (abi abi-name :link))
           (res-i (first (abi-results abi-name :int)))
           (res-f (first (abi-results abi-name :float))))
      (list :abi abi-name
            :word-bytes wb
            :align align
            :save-base sbase
            :float-base flt-base
            :frame-bytes frame-bytes
            :int-regs int-regs
            :float-regs flt-regs
            :int-slots int-slots
            :zero-slots zero-slots
            :float-slots flt-slots
            :int-pairs (pmove-pair-slots int-slots wb)
            :float-pairs (pmove-pair-slots flt-slots wb)
            :call-arg0 (and (>= (length int-names) 1) (abi-reg-number abi-name (first int-names)))
            :call-arg1 (and (>= (length int-names) 2) (abi-reg-number abi-name (second int-names)))
            :ret-int (and res-i (abi-reg-number abi-name res-i))
            :ret-float (and res-f (abi-float-reg-number res-f))
            :sp (and (stringp sp-name) (abi-reg-number abi-name sp-name))
            :fp (and (stringp fp-name) (abi-reg-number abi-name fp-name))
            :link (and (stringp lk-name) (abi-reg-number abi-name lk-name)))))

  (defun abi-bridge-facts (src-abi dst-abi)
    "static calling-convention facts of a call from SRC-ABI to DST-ABI, derived purely from DEFABI"
    (let* ((si (abi-arg-numbers src-abi :int))
           (sf (mapcar #'abi-float-reg-number (abi-args src-abi :float)))
           (di (abi-arg-numbers dst-abi :int))
           (df (mapcar #'abi-float-reg-number (abi-args dst-abi :float)))
           (s-va (abi src-abi :stack-args))
           (s-sret (abi src-abi :struct-result))
           (s-ri (first (abi-results src-abi :int)))
           (s-rf (first (abi-results src-abi :float)))
           (d-ri (first (abi-results dst-abi :int)))
           (d-rf (first (abi-results dst-abi :float))))
      (list :src-abi src-abi
            :dst-abi dst-abi
            :src-int-regs si
            :src-float-regs sf
            :src-unified-fp (null sf)
            :src-positional (eq (abi src-abi :arg-slots) :positional)
            :src-fp-consumes-int (and (abi src-abi :fp-consumes-int-slot) t)
            :src-stack-args (and s-va (abi-reg-number src-abi s-va))
            :src-struct-result (and s-sret (abi-reg-number src-abi s-sret))
            :src-ret-int (and s-ri (abi-reg-number src-abi s-ri))
            :src-ret-float (and s-rf (abi-float-reg-number s-rf))
            :dst-int-regs di
            :dst-float-regs df
            :dst-positional (eq (abi dst-abi :arg-slots) :positional)
            :dst-fp-shadow-int (and (abi dst-abi :fp-shadow-int) t)
            :dst-fp-consumes-int (and (abi dst-abi :fp-consumes-int-slot) t)
            :dst-linkage (or (abi-frame dst-abi :linkage) 0)
            :dst-word-bytes (floor (or (abi dst-abi :word-bits) 64) 8)
            :dst-align (or (abi dst-abi :align) 16)
            :dst-ret-int (and d-ri (abi-reg-number dst-abi d-ri))
            :dst-ret-float (and d-rf (abi-float-reg-number d-rf)))))

  (defun plan-abi-bridge (src-abi dst-abi sig &key scratch float-scratch allow-swap (ret :int))
    "derive a two-ABI call transfer plan from SRC-ABI to DST-ABI for signature list SIG
     (each element :int, :float, :double, :i64, or (:deref bytes)). Returns a plist with
     :int-moves and :float-moves (ordered by PLAN-PARALLEL-MOVE), :cross-moves (cross-class,
     deref, shadowed-FP, or indirect stack-arg loads), :spills (right-to-left stack arguments),
     :stack-words, :stack-pad, :home-space, and :ret."
    (let* ((f (abi-bridge-facts src-abi dst-abi))
           (si (getf f :src-int-regs))
           (sf (getf f :src-float-regs))
           (s-uni (getf f :src-unified-fp))
           (s-pos (getf f :src-positional))
           (s-fpi (getf f :src-fp-consumes-int))
           (s-va (getf f :src-stack-args))
           (di (getf f :dst-int-regs))
           (df (getf f :dst-float-regs))
           (d-pos (getf f :dst-positional))
           (d-shd (getf f :dst-fp-shadow-int))
           (d-fpi (getf f :dst-fp-consumes-int))
           (d-wb (getf f :dst-word-bytes))
           (d-align (getf f :dst-align))
           (s-ni 0) (s-nf 0) (s-sp 0)
           (d-ni 0) (d-nf 0) (d-words 0)
           (int-raw nil) (flt-raw nil) (cross nil) (spills nil))
      (loop for arg in sig for idx from 0 do
        (let* ((is-flt (or (eq arg :float) (eq arg :double)))
               (is-i64 (eq arg :i64))
               (deref (if (and (consp arg) (eq (first arg) :deref)) (second arg) 0))
               (src-loc
                 (cond
                   (s-pos
                    (if (< idx (length si))
                        (if is-flt (list :float-reg (nth idx sf)) (list :int-reg (nth idx si)))
                        (prog1 (list :stack-in s-sp) (incf s-sp))))
                   ((and is-flt (not s-uni))
                    (if (and (< s-nf (length sf)) (or (not s-fpi) (< s-ni (length si))))
                        (prog1 (list :float-reg (nth s-nf sf))
                          (incf s-nf)
                          (when s-fpi (incf s-ni)))
                        (prog1 (list :stack-in s-sp) (incf s-sp))))
                   (t
                    (if (< s-ni (length si))
                        (prog1 (list :int-reg (nth s-ni si)) (incf s-ni))
                        (prog1 (if s-va (list :va-slot s-va s-sp) (list :stack-in s-sp))
                          (incf s-sp)))))))
          (cond
            (d-pos
             (if (< idx (length di))
                 (let ((dr (nth idx di)))
                   (cond
                     (is-flt
                      (let ((dfr (nth idx df)))
                        (if (eq (first src-loc) :float-reg)
                            (progn (push (cons dfr (second src-loc)) flt-raw)
                                   (when d-shd (push (list :fp-shadow arg dr dfr) cross)))
                            (push (list :load-fp arg dfr src-loc (and d-shd dr)) cross))))
                     ((> deref 0)
                      (push (list :load-deref deref dr src-loc) cross))
                     ((eq (first src-loc) :int-reg)
                      (push (cons dr (second src-loc)) int-raw))
                     (t
                      (push (list :load-int dr src-loc) cross))))
                 (progn
                   (push (list :spill idx arg src-loc d-words 1) spills)
                   (incf d-words))))
            ((and is-i64 (= d-wb 4) (null di))
             (push (list :spill idx arg src-loc d-words 2) spills)
             (incf d-words 2))
            (is-flt
             (if (and (< d-nf (length df)) (or (not d-fpi) (< d-ni (length di))))
                 (let ((dfr (nth d-nf df)))
                   (incf d-nf)
                   (when d-fpi (incf d-ni))
                   (if (eq (first src-loc) :float-reg)
                       (push (cons dfr (second src-loc)) flt-raw)
                       (push (list :load-fp arg dfr src-loc nil) cross)))
                 (progn
                   (push (list :spill idx arg src-loc d-words 1) spills)
                   (incf d-words))))
            (t
             (if (< d-ni (length di))
                 (let ((dr (nth d-ni di)))
                   (incf d-ni)
                   (cond
                     ((> deref 0) (push (list :load-deref deref dr src-loc) cross))
                     ((eq (first src-loc) :int-reg) (push (cons dr (second src-loc)) int-raw))
                     (t (push (list :load-int dr src-loc) cross))))
                 (progn
                   (push (list :spill idx arg src-loc d-words 1) spills)
                   (incf d-words)))))))
      (let* ((raw-bytes (* d-words d-wb))
             (aligned-bytes (if (> raw-bytes 0) (pmove-round-up raw-bytes d-align) 0))
             (ret-fp (or (eq ret :float) (eq ret :double)))
             (flt-list (nreverse flt-raw))
             (flt-sc (or float-scratch
                         (and (not (null scratch))
                              (not (some (lambda (m) (or (equal (car m) scratch) (equal (cdr m) scratch)))
                                         flt-list))
                              scratch))))
        (list :src-abi src-abi
              :dst-abi dst-abi
              :int-moves (plan-parallel-move (nreverse int-raw) :scratch scratch :allow-swap allow-swap)
              :float-moves (plan-parallel-move flt-list :scratch flt-sc :allow-swap allow-swap)
              :cross-moves (nreverse cross)
              :spills spills
              :stack-words d-words
              :stack-pad (- aligned-bytes raw-bytes)
              :home-space (getf f :dst-linkage)
              :ret (list :kind ret
                         :src (cond ((eq ret :void) nil)
                                    (ret-fp (list :float-reg (getf f :dst-ret-float)))
                                    (t (list :int-reg (getf f :dst-ret-int))))
                         :dst (cond ((eq ret :void) nil)
                                    ((and ret-fp (not s-uni)) (list :float-reg (getf f :src-ret-float)))
                                    (t (list :int-reg (getf f :src-ret-int))))
                         :struct-result-reg (getf f :src-struct-result)))))))
