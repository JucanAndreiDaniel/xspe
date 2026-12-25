;;;; dispatch.lisp - libultra pattern matcher, symbol binding table, and run-loop / recompiler hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded last in src/os/ultra/files.cmake after every DEFULTRA declaration:
;;;; builds the single sigmatch decision tree (ULTRA-TREE), the static dispatch
;;;; tables (+ULTRA-PAT-FN+, +ULTRA-FN-INSTALL+, +ULTRA-FN-PLAN+, +ULTRA-FN-HASH+),
;;;; ULTRA-BODY, symbol-binding hooks for ELF/homebrew/symbol-map sessions, and
;;;; the run-loop and recompiler entrypoints (ULTRA-STEP, ULTRA-ENTER,
;;;; ULTRA-INLINE-SITE, ULTRA-CALL-PLAN, ULTRA-RESET).

(in-package :os.ultra)

;;; ---- decision-tree pattern matcher ---------------------------------------------------------------

(defmacro ultra-rd (a) `(isa.mips::mips-load 32 ,a))
(define-libultra-matcher ultra-tree ultra-rd)

;; Per-word site map over up to 8 MiB of RDRAM (2,097,152 32-bit words):
;;   0       no site
;;   1..254  matched pattern index + 1 (re-verified via ultra-tree-check before use)
;;   255     symbol-bound site (looked up in *ULTRA-SYM-PC* / *ULTRA-SYM-FN*)
(defconstant +ultra-site-sym+ 255)
(defconstant +ultra-sym-cap+ 256)

(declaim (type (simple-array u8 (2097152)) *ultra-at*)
         (type (simple-array u32 (256)) *ultra-sym-pc* *ultra-sym-fn*)
         (type u32 *ultra-sym-count*))
(defparameter *ultra-at* (make-array 2097152 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ultra-sym-pc* (make-array +ultra-sym-cap+ :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ultra-sym-fn* (make-array +ultra-sym-cap+ :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ultra-sym-count* 0)

;;; ---- generated static tables & ULTRA-BODY dispatcher ---------------------------------------------

(defmacro define-ultra-tables ()
  (let ((fns (reverse *libultra-fns*))
        (sigs (reverse *libultra-sigs*)))
    `(progn
       (declaim (type (simple-array u32 (,(max 1 (length sigs)))) +ultra-pat-fn+)
                (type (simple-array u8 (,(max 1 (length fns)))) +ultra-fn-install+)
                (type (simple-array u64 (,(max 1 (length fns)))) +ultra-fn-plan+)
                (type (simple-array u32 (,(max 1 (length fns)))) +ultra-fn-hash+))
       (defparameter +ultra-pat-fn+
         (make-array ,(max 1 (length sigs)) :element-type '(unsigned-byte 32)
                     :initial-contents ',(or (mapcar #'third sigs) '(0))))
       (defparameter +ultra-fn-install+
         (make-array ,(max 1 (length fns)) :element-type '(unsigned-byte 8)
                     :initial-contents ',(or (mapcar (lambda (f) (if (eq (second f) :thunk) 1 2)) fns) '(1))))
       (defparameter +ultra-fn-plan+
         (make-array ,(max 1 (length fns)) :element-type '(unsigned-byte 64)
                     :initial-contents ',(or (mapcar (lambda (f) (ultra-plan-word (third f) (sixth f))) fns) '(0))))
       (defparameter +ultra-fn-hash+
         (make-array ,(max 1 (length fns)) :element-type '(unsigned-byte 32)
                     :initial-contents ',(or (mapcar #'seventh fns) '(0))))
       (defconstant +ultra-fn-count+ ,(length fns))

       (defun ultra-find-by-hash (h)
         "Return function ID (0..+ULTRA-FN-COUNT+-1) whose FNV-1a name hash is H, or #xFFFFFFFF."
         (declare (type u32 h))
         (dotimes (i +ultra-fn-count+ #xFFFFFFFF)
           (when (= (aref +ultra-fn-hash+ i) h) (return i))))

       (defun ultra-body (cpu f)
         "Execute libultra function F on CPU and write its ABI return value."
         (declare (type mips cpu) (type u32 f))
         (case f
           ,@(loop for (name install args ret body plan hash) in fns for k from 0
                   for binds = (ultra-o32-bindings args)
                   for decls = (loop while (and (consp body) (consp (car body)) (eq (caar body) 'declare))
                                     collect (pop body))
                   collect
                   `(,k
                     (let ,binds
                       (declare (ignorable ,@(mapcar #'first args)))
                       ,@decls
                       ,(cond
                          ((eq ret :void)
                           `(when (= *ultra-declined* 0) ,@body))
                          ((eq ret :f32)
                           `(when (= *ultra-declined* 0)
                              (let ((r (progn ,@body)))
                                (when (= *ultra-declined* 0)
                                  (vr4300-fpr-write32 cpu 0 (wrap 32 r))))))
                          ((eq ret :f64)
                           `(when (= *ultra-declined* 0)
                              (let ((r (progn ,@body)))
                                (when (= *ultra-declined* 0)
                                  (vr4300-fpr-write64 cpu 0 (wrap 64 r))))))
                          ((member ret '(:u64 :i64))
                           `(when (= *ultra-declined* 0)
                              (let ((r (progn ,@body)))
                                (when (= *ultra-declined* 0)
                                  (setf (aref (mips-gpr cpu) 2) (wrap 64 (sext 32 (ldb (byte 32 32) r)))
                                        (aref (mips-gpr cpu) 3) (wrap 64 (sext 32 (wrap 32 r))))))))
                          (t
                           `(when (= *ultra-declined* 0)
                              (let ((r (progn ,@body)))
                                (when (= *ultra-declined* 0)
                                  (setf (aref (mips-gpr cpu) 2) (wrap 64 (sext 32 r)))))))))))
           (t nil))
         nil))))

(define-ultra-tables)

;;; ---- symbol binding & direct OS service invocation -----------------------------------------------

(defun ultra-sym-find (pc)
  "Look up symbol-bound function ID for PC, or #xFFFFFFFF."
  (declare (type u32 pc))
  (dotimes (i *ultra-sym-count* #xFFFFFFFF)
    (when (= (aref *ultra-sym-pc* i) pc)
      (return (aref *ultra-sym-fn* i)))))

(defun ultra-bind-symbol (pc fn-id)
  "Bind guest KSEG0/KSEG1 code address PC to libultra function FN-ID -> 1 if bound, 0 on error."
  (declare (type u32 pc fn-id))
  (let ((p (ultra-phys pc 4)))
    (declare (type u32 p))
    (when (or (= p #xFFFFFFFF) (>= fn-id +ultra-fn-count+))
      (return-from ultra-bind-symbol 0))
    ;; Update existing binding if PC already present
    (dotimes (i *ultra-sym-count+)
      (when (= (aref *ultra-sym-pc* i) pc)
        (setf (aref *ultra-sym-fn* i) fn-id
              (aref *ultra-at* (ash p -2)) +ultra-site-sym+)
        (return-from ultra-bind-symbol 1)))
    (when (>= *ultra-sym-count* +ultra-sym-cap+)
      (return-from ultra-bind-symbol 0))
    (let ((idx *ultra-sym-count*))
      (declare (type u32 idx))
      (setf (aref *ultra-sym-pc* idx) pc
            (aref *ultra-sym-fn* idx) fn-id
            *ultra-sym-count* (+ idx 1)
            (aref *ultra-at* (ash p -2)) +ultra-site-sym+)
      (setq *ultra-sites* (+ *ultra-sites* 1))
      1)))

(defun ultra-unbind-symbol (pc)
  "Remove a symbol binding at PC."
  (declare (type u32 pc))
  (let ((p (ultra-phys pc 4)))
    (declare (type u32 p))
    (unless (= p #xFFFFFFFF)
      (when (= (aref *ultra-at* (ash p -2)) +ultra-site-sym+)
        (setf (aref *ultra-at* (ash p -2)) 0)))
    (dotimes (i *ultra-sym-count+)
      (when (= (aref *ultra-sym-pc* i) pc)
        (let ((last (- *ultra-sym-count* 1)))
          (declare (type u32 last))
          (setf (aref *ultra-sym-pc* i) (aref *ultra-sym-pc* last)
                (aref *ultra-sym-fn* i) (aref *ultra-sym-fn* last)
                *ultra-sym-count* last))
        (return))))
  nil)

(defun ultra-call-id (cpu fn-id)
  "Invoke libultra function FN-ID directly on CPU -> instructions charged, or 0 if declined/invalid."
  (declare (type mips cpu) (type u32 fn-id))
  (when (>= fn-id +ultra-fn-count+) (return-from ultra-call-id 0))
  (setq *ultra-declined* 0 *ultra-charge* 1 *ultra-context-switched* 0)
  (ultra-body cpu fn-id)
  (if (= *ultra-declined* 1)
      0
      (progn
        (when (= *ultra-context-switched* 0)
          (let ((ra (wrap 32 (aref (mips-gpr cpu) 31))))
            (declare (type u32 ra))
            (setf (mips-pc cpu) ra
                  (mips-npc cpu) (wrap 32 (+ ra 4))
                  (mips-nnpc cpu) (wrap 32 (+ ra 8))
                  (mips-jmp cpu) 0
                  (mips-bd cpu) 0)))
        (setq *ultra-calls* (+ *ultra-calls* 1))
        *ultra-charge*)))

(defun ultra-call-hash (cpu name-hash)
  "Invoke libultra function by its FNV-1a NAME-HASH on CPU -> instructions charged, or 0."
  (declare (type mips cpu) (type u32 name-hash))
  (let ((id (ultra-find-by-hash name-hash)))
    (declare (type u32 id))
    (if (= id #xFFFFFFFF) 0 (ultra-call-id cpu id))))

;;; ---- run-loop & recompiler interface (100% compatible with sys.n64.libultra) ---------------------

(defconstant +ultra-word+ #x03FFFFCC "SYSCALL 0xFFFFF: recompiled block sentinel at an inline site")

(defun ultra-scan (base bytes)
  "Scan BYTES of RDRAM at physical address BASE and mark matched libultra sites -> hit count."
  (declare (type u32 base bytes))
  (let ((n (ultra-tree-scan base bytes 0)))
    (declare (type u32 n))
    (dotimes (i n)
      (let ((pat (aref *ultra-tree-hit-pat* i))
            (addr (aref *ultra-tree-hit-addr* i)))
        (declare (type u32 pat) (type u64 addr))
        (when (< pat 254)
          (setf (aref *ultra-at* (ash (wrap 32 addr) -2)) (wrap 8 (+ pat 1))))))
    (setq *ultra-sites* (+ *ultra-sites* n))
    n))

(defun ultra-site-fn (pc)
  "Return fn-id + 1 for active site at PC (re-verifying pattern sites against overlays), or 0."
  (declare (type u32 pc))
  (let ((p (ultra-phys pc 4)))
    (declare (type u32 p))
    (if (= p #xFFFFFFFF)
        0
        (let ((s (aref *ultra-at* (ash p -2))))
          (declare (type u8 s))
          (cond ((= s 0) 0)
                ((= s +ultra-site-sym+)
                 (let ((id (ultra-sym-find pc)))
                   (declare (type u32 id))
                   (if (= id #xFFFFFFFF) 0 (+ id 1))))
                ((= (ultra-tree-check (- s 1) p *ultra-ram*) 1)
                 (+ (aref +ultra-pat-fn+ (- s 1)) 1))
                (t
                 (setf (aref *ultra-at* (ash p -2)) 0)
                 0))))))

(defun ultra-site (pc)
  "Pattern index + 1 of matched site at PC (255 for symbol-bound), re-verified; 0 none."
  (declare (type u32 pc))
  (let ((p (ultra-phys pc 4)))
    (declare (type u32 p))
    (if (= p #xFFFFFFFF)
        0
        (let ((s (aref *ultra-at* (ash p -2))))
          (declare (type u8 s))
          (cond ((= s 0) 0)
                ((= s +ultra-site-sym+) +ultra-site-sym+)
                ((= (ultra-tree-check (- s 1) p *ultra-ram*) 1) s)
                (t (setf (aref *ultra-at* (ash p -2)) 0) 0))))))

(defun ultra-inline-site (pc)
  "1 when PC is an active site taken over :inline."
  (declare (type u32 pc))
  (let ((f1 (ultra-site-fn pc)))
    (declare (type u32 f1))
    (if (and (/= f1 0) (= (aref +ultra-fn-install+ (- f1 1)) 2)) 1 0)))

(defun ultra-enter (cpu)
  "Run the HLE of the site at CPU's pc and return to ra (unless context switched) -> charge or 0."
  (declare (type mips cpu))
  (let ((f1 (ultra-site-fn (mips-pc cpu))))
    (declare (type u32 f1))
    (if (= f1 0) 0 (ultra-call-id cpu (- f1 1)))))

(defun ultra-call-plan (target)
  "Return the call-site inline plan word for the site at TARGET, or 0."
  (declare (type u32 target))
  (let ((f1 (ultra-site-fn target)))
    (declare (type u32 f1))
    (if (= f1 0) 0 (aref +ultra-fn-plan+ (- f1 1)))))

(defun ultra-os-reset ()
  "Reset all OS.ULTRA subsystem state (threads, queues, events, timers, IO, GU PRNG)."
  (ultra-thread-reset)
  (ultra-mesg-reset)
  (ultra-io-reset)
  (ultra-gu-reset)
  nil)

(defun ultra-reset (entry ram)
  "At HLE boot: arm boot scan at ENTRY (0: none), set RDRAM size RAM, clear site & OS state."
  (declare (type u32 entry ram))
  (setq *ultra-entry* entry *ultra-ram* ram *ultra-scanned* 0 *ultra-sym-count* 0)
  (dotimes (i 2097152) (setf (aref *ultra-at* i) 0))
  (ultra-os-reset)
  nil)

(defun ultra-site-pending-p (cpu)
  "True when CPU's pc is the unscanned entry point or an active libultra HLE site."
  (declare (type mips cpu))
  (let ((pc (mips-pc cpu)))
    (declare (type u32 pc))
    (or (and (= *ultra-scanned* 0) (/= *ultra-entry* 0) (= pc *ultra-entry*))
        (and (= (mips-bd cpu) 0) (/= (aref *ultra-at* (ash (logand pc #x7FFFFF) -2)) 0)))))

(defun ultra-step (cpu inline)
  "Run-loop hook: scan at entry point on first hit; execute thunk (or any site when INLINE=0) -> charge or 0."
  (declare (type mips cpu) (type u32 inline))
  (let ((pc (mips-pc cpu)))
    (declare (type u32 pc))
    (when (and (= *ultra-scanned* 0) (/= *ultra-entry* 0) (= pc *ultra-entry*))
      (setq *ultra-scanned* 1)
      (let ((p (ultra-phys pc 4)))
        (declare (type u32 p))
        (unless (= p #xFFFFFFFF)
          (ultra-scan p (min (* 1024 1024) (- *ultra-ram* p))))))
    (if (or (/= (mips-bd cpu) 0) (= (aref *ultra-at* (ash (logand pc #x7FFFFF) -2)) 0))
        0
        (if (or (= inline 0) (= (ultra-inline-site pc) 0))
            (ultra-enter cpu)
            0))))
