;;;; streambridge.lisp - declarative command-queue bridge into core:stream-exec / core:streamplan.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Generates the zero-allocation Data-Oriented command-stream bridge context,
;;;; host 2-domain cost table initializer, batch lifecycle (reset, configure,
;;;; prepare, flush, next-tag, verify), resource/sync helpers, and declarative
;;;; command recorders (clear, draw, compute, dma/xfer, i2m, blit, signal,
;;;; wait, idle) over CORE:STREAM-EXEC (src/core/gfx/streamexec.lisp).
;;;;
;;;; Two composable macros (package :core, loaded via XSPE_CORE_STREAMBRIDGE):
;;;;   (define-gpu-stream-ctx PREFIX ...)
;;;;     Defines queue constants, the zero-allocation stream context struct,
;;;;     PREFIX-init-table, and CTX-reset. Use standalone when a host embeds
;;;;     the context struct inside a larger state struct defined earlier.
;;;;
;;;;   (define-gpu-stream-bridge PREFIX ...)
;;;;     Defines the full live command-stream bridge (and optionally the context
;;;;     struct via :define-ctx t) for either a global context (:global *VAR*)
;;;;     or a per-instance handle (:handle (VAR TYPE ACCESSOR-FORM)).
;;;;
;;;; Every generated runtime function stays strictly inside the ctil static C99
;;;; subset (zero heap allocation, explicit u32/u64 types, wrap-safe telemetry).

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(define-gpu-stream-ctx define-gpu-stream-bridge))

  (defun sb-sym (pkg &rest parts)
    "Intern the concatenation of PARTS (strings or symbols) in PKG."
    (intern (apply #'concatenate 'string
                   (mapcar (lambda (p)
                             (string-upcase (if (symbolp p) (symbol-name p) p)))
                           parts))
            pkg))

  (defun sb-arg-decls (arg-specs)
    "Convert ((VAR TYPE) ...) into ((type TYPE VAR) ...)."
    (mapcar (lambda (spec) `(type ,(second spec) ,(first spec))) arg-specs))

  (defun sb-expand-op (pkg prefix conc h-params h-decls h-args st-expr
                       q-3d q-dma mem-fn res-fn prepare-fn next-tag-fn spec)
    "Expand one declarative :ops clause into (defun PREFIX-note-NAME ...)."
    (let* ((op-name (first spec))
           (plist (rest spec))
           (kind (or (getf plist :kind) op-name))
           (fn-name (sb-sym pkg prefix "-NOTE-" op-name))
           (arg-specs (getf plist :args))
           (args (mapcar #'first arg-specs))
           (decls (append h-decls (sb-arg-decls arg-specs)))
           (doc (or (getf plist :doc)
                    (format nil "Record a ~A command in ~A." op-name prefix)))
           (st-sym (gensym "ST"))
           (enabled-acc (sb-sym pkg conc "ENABLED"))
           (sx-acc (sb-sym pkg conc "SX"))
           (rt-mask-acc (sb-sym pkg conc "RT-MASK")))
      (ecase kind
        (:alias
         (let ((target (getf plist :target)))
           (unless target
             (error "DEFINE-GPU-STREAM-BRIDGE ~A op ~A (:alias) requires :target" prefix op-name))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              ,target)))

        (:clear
         (let ((w-arg (first args))
               (h-arg (second args))
               (bpp-expr (or (getf plist :bpp) 4))
               (wmask-expr (getf plist :wmask))
               (track-rt (getf plist :track-rt-mask))
               (w64 (gensym "W64")) (h64 (gensym "H64")) (b64 (gensym "B64"))
               (p (gensym "P")) (pixels (gensym "PIXELS")) (bytes (gensym "BYTES")) (wm (gensym "WM")))
           (unless wmask-expr
             (error "DEFINE-GPU-STREAM-BRIDGE ~A op ~A (:clear) requires :wmask" prefix op-name))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (= (,enabled-acc ,st-sym) 1)
                  (,prepare-fn ,@h-args)
                  (let* ((,w64 ,w-arg)
                         (,h64 ,h-arg)
                         (,b64 ,bpp-expr)
                         (,pixels (let ((,p (* ,w64 ,h64)))
                                    (declare (type u64 ,p))
                                    (if (> ,p 0) ,p 1)))
                         (,bytes (* ,pixels ,b64))
                         (,wm ,wmask-expr))
                    (declare (type u64 ,w64 ,h64 ,b64 ,pixels ,bytes ,wm))
                    ,@(when track-rt `((setf (,rt-mask-acc ,st-sym) ,wm)))
                    (sx-rec-clear (,sx-acc ,st-sym) ,q-3d ,pixels ,bytes ,bytes ,wm
                                  (,next-tag-fn ,@h-args)))))
              nil)))

        (:draw
         (let ((vcount-arg (first args))
               (rmask-expr (getf plist :rmask))
               (wmask-expr (getf plist :wmask))
               (track-rt (getf plist :track-rt-mask))
               (items (gensym "ITEMS")) (bytes (gensym "BYTES")) (rm (gensym "RM")) (wm (gensym "WM")))
           (unless (and rmask-expr wmask-expr)
             (error "DEFINE-GPU-STREAM-BRIDGE ~A op ~A (:draw) requires :rmask and :wmask" prefix op-name))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (= (,enabled-acc ,st-sym) 1)
                  (,prepare-fn ,@h-args)
                  (let* ((,items (if (> ,vcount-arg 0) ,vcount-arg 1))
                         (,bytes (* ,items 32))
                         (,rm ,rmask-expr)
                         (,wm ,wmask-expr))
                    (declare (type u64 ,items ,bytes ,rm ,wm))
                    ,@(when track-rt `((when (/= ,wm 0) (setf (,rt-mask-acc ,st-sym) ,wm))))
                    (sx-rec-draw (,sx-acc ,st-sym) ,q-3d ,items ,bytes ,bytes ,rm ,wm
                                 (,next-tag-fn ,@h-args)))))
              nil)))

        (:compute
         (let ((grid-arg (first args))
               (rmask-arg (second args))
               (wmask-arg (third args))
               (items (gensym "ITEMS")) (bytes (gensym "BYTES")))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (= (,enabled-acc ,st-sym) 1)
                  (,prepare-fn ,@h-args)
                  (let* ((,items (if (> ,grid-arg 0) ,grid-arg 1))
                         (,bytes (* ,items 64)))
                    (declare (type u64 ,items ,bytes))
                    (sx-rec-tex-transcode (,sx-acc ,st-sym) ,q-3d ,items ,bytes ,bytes 1 1
                                          ,rmask-arg ,wmask-arg 0 (,next-tag-fn ,@h-args)))))
              nil)))

        (:dma
         (let* ((src-arg (first args))
                (dst-arg (second args))
                (bytes-arg (third args))
                (swiz-var (getf plist :swizzled-var))
                (dst-mem-swiz (getf plist :dst-mem-when-swizzled))
                (src64 (gensym "SRC64")) (dst64 (gensym "DST64"))
                (sm (gensym "SM")) (dm (gensym "DM"))
                (rmask (gensym "RMASK")) (wmask (gensym "WMASK"))
                (items (gensym "ITEMS")) (splittable (gensym "SPLIT")) (vram (gensym "VRAM"))
                (dm-expr (if (and swiz-var dst-mem-swiz)
                             `(if (= ,swiz-var 1) 1 (,mem-fn ,@h-args ,dst64))
                             `(,mem-fn ,@h-args ,dst64)))
                (split-expr (if swiz-var
                                `(if (or (= ,swiz-var 1) (= ,sm 0) (= ,dm 0)) 1 0)
                                `(if (or (= ,sm 0) (= ,dm 0)) 1 0))))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (and (= (,enabled-acc ,st-sym) 1) (> ,bytes-arg 0))
                  (,prepare-fn ,@h-args)
                  (let* ((,src64 ,src-arg)
                         (,dst64 ,dst-arg)
                         (,sm (,mem-fn ,@h-args ,src64))
                         (,dm ,dm-expr)
                         (,rmask (,res-fn ,src64))
                         (,wmask (,res-fn ,dst64))
                         (,items (+ (ash (- ,bytes-arg 1) -10) 1))
                         (,splittable ,split-expr)
                         (,vram (if (or (= ,sm 1) (= ,dm 1)) ,bytes-arg 0)))
                    (declare (type u32 ,sm ,dm ,splittable)
                             (type u64 ,src64 ,dst64 ,rmask ,wmask ,items ,vram))
                    (sx-rec-tex-transcode (,sx-acc ,st-sym) ,q-dma ,items ,bytes-arg ,vram ,sm ,dm
                                          ,rmask ,wmask ,splittable (,next-tag-fn ,@h-args)))))
              nil)))

        (:i2m
         (let ((dst-arg (first args))
               (bytes-arg (second args))
               (bl-arg (third args))
               (dst64 (gensym "DST64"))
               (dm (gensym "DM")) (wmask (gensym "WMASK"))
               (items (gensym "ITEMS")) (vram (gensym "VRAM")))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (and (= (,enabled-acc ,st-sym) 1) (> ,bytes-arg 0))
                  (,prepare-fn ,@h-args)
                  (let* ((,dst64 ,dst-arg)
                         (,dm (if (/= ,bl-arg 0) 1 (,mem-fn ,@h-args ,dst64)))
                         (,wmask (,res-fn ,dst64))
                         (,items (+ (ash (- ,bytes-arg 1) -10) 1))
                         (,vram (if (= ,dm 1) ,bytes-arg 0)))
                    (declare (type u32 ,dm) (type u64 ,dst64 ,wmask ,items ,vram))
                    (sx-rec-tex-transcode (,sx-acc ,st-sym) ,q-dma ,items ,bytes-arg ,vram 0 ,dm
                                          0 ,wmask 1 (,next-tag-fn ,@h-args)))))
              nil)))

        (:blit2d
         (let ((src-arg (first args))
               (dst-arg (second args))
               (w-arg (third args))
               (h-arg (fourth args))
               (bpp-arg (fifth args))
               (swiz-arg (sixth args))
               (src64 (gensym "SRC64")) (dst64 (gensym "DST64"))
               (w64 (gensym "W64")) (h64 (gensym "H64")) (b64 (gensym "B64"))
               (sm (gensym "SM")) (dm (gensym "DM"))
               (bytes (gensym "BYTES")) (items (gensym "ITEMS"))
               (rmask (gensym "RMASK")) (wmask (gensym "WMASK")) (splittable (gensym "SPLIT")))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr))
                (when (and (= (,enabled-acc ,st-sym) 1) (> ,w-arg 0) (> ,h-arg 0))
                  (,prepare-fn ,@h-args)
                  (let* ((,src64 ,src-arg)
                         (,dst64 ,dst-arg)
                         (,w64 ,w-arg)
                         (,h64 ,h-arg)
                         (,b64 (if (> ,bpp-arg 0) ,bpp-arg 1))
                         (,sm (,mem-fn ,@h-args ,src64))
                         (,dm (,mem-fn ,@h-args ,dst64))
                         (,bytes (* (* ,w64 ,h64) ,b64))
                         (,items (if (> ,bytes 0) (+ (ash (- ,bytes 1) -10) 1) 1))
                         (,rmask (,res-fn ,src64))
                         (,wmask (,res-fn ,dst64))
                         (,splittable (if (or (= ,swiz-arg 1) (= ,sm 0) (= ,dm 0)) 1 0)))
                    (declare (type u32 ,sm ,dm ,splittable)
                             (type u64 ,src64 ,dst64 ,w64 ,h64 ,b64 ,bytes ,items ,rmask ,wmask))
                    (sx-rec-tex-transcode (,sx-acc ,st-sym) ,q-dma ,items ,bytes ,bytes ,sm ,dm
                                          ,rmask ,wmask ,splittable (,next-tag-fn ,@h-args)))))
              nil)))

        (:signal
         (let ((q-arg (first args))
               (val-arg (third args))
               (sid-expr (getf plist :sync-id))
               (val64 (gensym "VAL64")))
           (unless sid-expr
             (error "DEFINE-GPU-STREAM-BRIDGE ~A op ~A (:signal) requires :sync-id" prefix op-name))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr)
                    (,val64 ,val-arg))
                (declare (type u64 ,val64))
                (when (= (,enabled-acc ,st-sym) 1)
                  (,prepare-fn ,@h-args)
                  (sx-rec-sync-signal (,sx-acc ,st-sym) ,q-arg ,sid-expr ,val64
                                      (,next-tag-fn ,@h-args))))
              nil)))

        (:wait
         (let* ((q-arg (first args))
                (val-arg (third args))
                (sid-expr (getf plist :sync-id))
                (rmask-opt (getf plist :read-mask))
                (rmask-expr (cond ((eq rmask-opt :rt-mask) `(,rt-mask-acc ,st-sym))
                                  ((null rmask-opt) 0)
                                  (t rmask-opt)))
                (val64 (gensym "VAL64")))
           (unless sid-expr
             (error "DEFINE-GPU-STREAM-BRIDGE ~A op ~A (:wait) requires :sync-id" prefix op-name))
           `(defun ,fn-name (,@h-params ,@args)
              ,doc
              (declare ,@decls)
              (let ((,st-sym ,st-expr)
                    (,val64 ,val-arg))
                (declare (type u64 ,val64))
                (when (= (,enabled-acc ,st-sym) 1)
                  (,prepare-fn ,@h-args)
                  (sx-rec-sync-wait (,sx-acc ,st-sym) ,q-arg ,sid-expr ,val64
                                    ,rmask-expr (,next-tag-fn ,@h-args))))
              nil)))

        (:idle
         `(defun ,fn-name (,@h-params ,@args)
            ,doc
            (declare ,@decls)
            (let ((,st-sym ,st-expr))
              (when (= (,enabled-acc ,st-sym) 1)
                (,prepare-fn ,@h-args)
                (sx-rec-cmd (,sx-acc ,st-sym) +sx-cmd-copy+ +pp-op-copy+ ,q-3d 1 0 0 1 1
                            0 0 0 0 +sx-flag-wide-stall+ (,next-tag-fn ,@h-args))))
            nil))))))

(defmacro define-gpu-stream-ctx (prefix &key ctx conc queues rt-mask defaults cpu-costs gpu-costs xfer-return-delta)
  "Declare queue constants, a zero-allocation stream-exec context struct, its
   2-domain host cost table initializer (PREFIX-init-table), and CTX-reset.
   Pass :RT-MASK T to include a cached 64-bit RT-MASK slot (default NIL so
   serialized host structs stay byte-exact)."
  (let* ((pkg (symbol-package prefix))
         (ctx-name (or ctx (sb-sym pkg prefix "-CTX")))
         (conc-name (or conc (sb-sym pkg prefix "-")))
         (init-fn (sb-sym pkg prefix "-INIT-TABLE"))
         (ctx-reset-fn (sb-sym pkg ctx-name "-RESET"))
         (d-xfer-launch (or (getf defaults :xfer-launch) 2500))
         (d-xfer-kib    (or (getf defaults :xfer-kib) 12))
         (d-cpu-busy    (or (getf defaults :cpu-busy-pm) 50))
         (d-gpu-busy    (or (getf defaults :gpu-busy-pm) 100))
         (d-vram-free   (or (getf defaults :vram-free) 67108864))
         (d-wide-stall  (or (getf defaults :wide-stall-ns) 80000))
         (d-split-ovh   (or (getf defaults :split-overhead) 1500))
         (cpu-launch    (or (getf cpu-costs :launch) 100))
         (cpu-draw      (or (getf cpu-costs :draw) '(60 0)))
         (cpu-clear     (or (getf cpu-costs :clear) '(20 0)))
         (cpu-dispatch  (or (getf cpu-costs :dispatch) '(40 0)))
         (cpu-copy      (or (getf cpu-costs :copy) '(16 0)))
         (gpu-launch    (or (getf gpu-costs :launch) 8000))
         (gpu-draw      (or (getf gpu-costs :draw) '(8 2000)))
         (gpu-clear     (or (getf gpu-costs :clear) '(2 1000)))
         (gpu-dispatch  (or (getf gpu-costs :dispatch) '(12 2000)))
         (gpu-copy      (or (getf gpu-costs :copy) '(4 1000)))
         (ret-launch    (or (first xfer-return-delta) 500))
         (ret-kib       (or (second xfer-return-delta) 2))
         (acc (lambda (s) (sb-sym pkg conc-name s))))
    `(progn
       ,@(mapcar (lambda (q) `(defconstant ,(first q) ,(second q) ,@(cddr q))) queues)
       (defstruct (,ctx-name (:conc-name ,conc-name))
         "Zero-allocation live command-stream -> core:stream-exec context and lifetime telemetry."
         (sx               (make-stream-exec) :type stream-exec)
         (tbl              (make-pp-rt-table) :type pp-rt-table)
         (enabled          1 :type u32)
         (flushed          0 :type u32)
         (next-tag         1 :type u32)
         ,@(when rt-mask `((rt-mask 0 :type u64)))
         (cpu-busy-pm      ,d-cpu-busy   :type u64)
         (gpu-busy-pm      ,d-gpu-busy   :type u64)
         (vram-free        ,d-vram-free  :type u64)
         (wide-stall-ns    ,d-wide-stall :type u64)
         (split-overhead   ,d-split-ovh  :type u64)
         (batches          0 :type u32)
         (cmds-in          0 :type u32)
         (cmds-live        0 :type u32)
         (elided-syncs     0 :type u32)
         (coalesced-syncs  0 :type u32)
         (hoisted-bubbles  0 :type u32)
         (cpu-dispatches   0 :type u32)
         (gpu-dispatches   0 :type u32)
         (split-dispatches 0 :type u32)
         (cpu-items        0 :type u64)
         (gpu-items        0 :type u64)
         (saved-cost-ns    0 :type u64))

       (defun ,init-fn (tbl xfer-launch xfer-kib)
         "Populate a 2-domain (host CPU = 0, host GPU = 1) PP-RT-TABLE for stream multiplexing."
         (declare (type pp-rt-table tbl) (type u64 xfer-launch xfer-kib))
         (let ((ops (logior (ash 1 +pp-op-draw+) (ash 1 +pp-op-clear+)
                            (ash 1 +pp-op-dispatch+) (ash 1 +pp-op-copy+))))
           (declare (type u32 ops))
           (pp-rt-table-reset tbl 2 2)
           (pp-rt-set-domain tbl 0 0 0 0 ops ,cpu-launch 1)
           (pp-rt-set-op-cost tbl 0 +pp-op-draw+     ,(first cpu-draw)     ,(second cpu-draw))
           (pp-rt-set-op-cost tbl 0 +pp-op-clear+    ,(first cpu-clear)    ,(second cpu-clear))
           (pp-rt-set-op-cost tbl 0 +pp-op-dispatch+ ,(first cpu-dispatch) ,(second cpu-dispatch))
           (pp-rt-set-op-cost tbl 0 +pp-op-copy+     ,(first cpu-copy)     ,(second cpu-copy))
           (pp-rt-set-domain tbl 1 1 0 0 ops ,gpu-launch 1)
           (pp-rt-set-op-cost tbl 1 +pp-op-draw+     ,(first gpu-draw)     ,(second gpu-draw))
           (pp-rt-set-op-cost tbl 1 +pp-op-clear+    ,(first gpu-clear)    ,(second gpu-clear))
           (pp-rt-set-op-cost tbl 1 +pp-op-dispatch+ ,(first gpu-dispatch) ,(second gpu-dispatch))
           (pp-rt-set-op-cost tbl 1 +pp-op-copy+     ,(first gpu-copy)     ,(second gpu-copy))
           (pp-rt-set-xfer tbl 0 1 xfer-launch xfer-kib 1)
           (pp-rt-set-xfer tbl 1 0 (+ xfer-launch ,ret-launch) (+ xfer-kib ,ret-kib) 1))
         nil)

       (defun ,ctx-reset-fn (st)
         "Reset stream-exec context, default 2-domain cost table, and lifetime telemetry."
         (declare (type ,ctx-name st))
         (sx-reset (,(funcall acc "SX") st))
         (,init-fn (,(funcall acc "TBL") st) ,d-xfer-launch ,d-xfer-kib)
         (setf (,(funcall acc "ENABLED") st) 1
               (,(funcall acc "FLUSHED") st) 0
               (,(funcall acc "NEXT-TAG") st) 1
               ,@(when rt-mask `((,(funcall acc "RT-MASK") st) 0))
               (,(funcall acc "CPU-BUSY-PM") st) ,d-cpu-busy
               (,(funcall acc "GPU-BUSY-PM") st) ,d-gpu-busy
               (,(funcall acc "VRAM-FREE") st) ,d-vram-free
               (,(funcall acc "WIDE-STALL-NS") st) ,d-wide-stall
               (,(funcall acc "SPLIT-OVERHEAD") st) ,d-split-ovh
               (,(funcall acc "BATCHES") st) 0
               (,(funcall acc "CMDS-IN") st) 0
               (,(funcall acc "CMDS-LIVE") st) 0
               (,(funcall acc "ELIDED-SYNCS") st) 0
               (,(funcall acc "COALESCED-SYNCS") st) 0
               (,(funcall acc "HOISTED-BUBBLES") st) 0
               (,(funcall acc "CPU-DISPATCHES") st) 0
               (,(funcall acc "GPU-DISPATCHES") st) 0
               (,(funcall acc "SPLIT-DISPATCHES") st) 0
               (,(funcall acc "CPU-ITEMS") st) 0
               (,(funcall acc "GPU-ITEMS") st) 0
               (,(funcall acc "SAVED-COST-NS") st) 0)
         nil))))

(defmacro define-gpu-stream-bridge (prefix &key ctx conc define-ctx rt-mask queues global handle
                                                q-3d q-dma defaults cpu-costs gpu-costs xfer-return-delta
                                                mem-of sync-ids gfx-of (color-targets 8) ops)
  "Declare a complete zero-allocation command-queue bridge into CORE:STREAM-EXEC /
   CORE:STREAMPLAN, generating lifecycle (reset, configure, prepare, flush, next-tag,
   verify), address/sync/mask helpers, and all declarative :ops command recorders."
  (let* ((pkg (symbol-package prefix))
         (ctx-name (or ctx (sb-sym pkg prefix "-CTX")))
         (conc-name (or conc (sb-sym pkg prefix "-")))
         (make-ctx-fn (sb-sym pkg "MAKE-" ctx-name))
         (init-fn (sb-sym pkg prefix "-INIT-TABLE"))
         (ctx-reset-fn (sb-sym pkg ctx-name "-RESET"))
         (reset-fn (sb-sym pkg prefix "-RESET"))
         (configure-fn (sb-sym pkg prefix "-CONFIGURE"))
         (res-fn (sb-sym pkg prefix "-RES-BIT"))
         (mem-fn (sb-sym pkg prefix "-MEM-OF"))
         (rt-mask-fn (sb-sym pkg prefix "-RT-WRITE-MASK"))
         (draw-mask-fn (sb-sym pkg prefix "-DRAW-READ-MASK"))
         (flush-fn (sb-sym pkg prefix "-FLUSH"))
         (prepare-fn (sb-sym pkg prefix "-PREPARE"))
         (next-tag-fn (sb-sym pkg prefix "-NEXT-TAG"))
         (verify-fn (sb-sym pkg prefix "-VERIFY"))
         (d-xfer-launch (or (getf defaults :xfer-launch) 2500))
         (d-xfer-kib    (or (getf defaults :xfer-kib) 12))
         (h-params (if handle (list (first handle)) nil))
         (h-decls  (if handle `((type ,(second handle) ,(first handle))) nil))
         (h-args   h-params)
         (st-expr  (if handle (third handle) global))
         (uses-rt-mask (some (lambda (op)
                               (or (getf (rest op) :track-rt-mask)
                                   (eq (getf (rest op) :read-mask) :rt-mask)))
                             ops))
         (has-rt-mask (if define-ctx (or rt-mask uses-rt-mask) rt-mask))
         (cfg-st (gensym "ST"))
         (res-slot (gensym "SLOT"))
         (rt-g (gensym "G")) (rt-m (gensym "M")) (rt-i (gensym "I")) (rt-a (gensym "A")) (rt-za (gensym "ZA"))
         (dr-g (gensym "G")) (dr-m (gensym "M")) (dr-u (gensym "U")) (dr-a (gensym "A")) (dr-ia (gensym "IA"))
         (fl-st (gensym "ST")) (fl-sx (gensym "SX")) (fl-live (gensym "LIVE"))
         (pr-st (gensym "ST")) (pr-sx (gensym "SX"))
         (nt-st (gensym "ST")) (nt-tag (gensym "TAG"))
         (vr-st (gensym "ST")) (vr-prof (gensym "PROF"))
         (acc (lambda (s) (sb-sym pkg conc-name s))))
    (unless (or global handle)
      (error "DEFINE-GPU-STREAM-BRIDGE ~A requires :global or :handle" prefix))
    (when (and global handle)
      (error "DEFINE-GPU-STREAM-BRIDGE ~A cannot specify both :global and :handle" prefix))
    (when (and uses-rt-mask (not has-rt-mask))
      (error "DEFINE-GPU-STREAM-BRIDGE ~A uses :track-rt-mask or :read-mask :rt-mask without :rt-mask t" prefix))
    (when (and (not mem-of)
               (some (lambda (op)
                       (member (or (getf (rest op) :kind) (first op)) '(:dma :i2m :blit2d)))
                     ops))
      (error "DEFINE-GPU-STREAM-BRIDGE ~A requires :mem-of for :dma/:i2m/:blit2d ops" prefix))
    (unless (and (integerp color-targets) (> color-targets 0))
      (error "DEFINE-GPU-STREAM-BRIDGE ~A :color-targets must be a positive integer" prefix))
    `(progn
       ,@(when define-ctx
           `((define-gpu-stream-ctx ,prefix
               :ctx ,ctx-name :conc ,conc-name :queues ,queues :rt-mask ,has-rt-mask
               :defaults ,defaults :cpu-costs ,cpu-costs :gpu-costs ,gpu-costs
               :xfer-return-delta ,xfer-return-delta)))

       ,@(when global
           `((declaim (type ,ctx-name ,global))
             (defvar ,global (,make-ctx-fn))))

       (defun ,reset-fn (,@h-params)
         "Reset live stream-exec context, default cost table, and lifetime telemetry."
         ,@(when h-decls `((declare ,@h-decls)))
         (,ctx-reset-fn ,st-expr)
         nil)

       (defun ,configure-fn (,@h-params cpu-busy-pm gpu-busy-pm vram-free wide-stall-ns split-overhead)
         "Update live host domain temperatures and VRAM headroom for stream multiplexing."
         (declare ,@h-decls (type u64 cpu-busy-pm gpu-busy-pm vram-free wide-stall-ns split-overhead))
         (let ((,cfg-st ,st-expr))
           (setf (,(funcall acc "CPU-BUSY-PM") ,cfg-st) cpu-busy-pm
                 (,(funcall acc "GPU-BUSY-PM") ,cfg-st) gpu-busy-pm
                 (,(funcall acc "VRAM-FREE") ,cfg-st) vram-free
                 (,(funcall acc "WIDE-STALL-NS") ,cfg-st) wide-stall-ns
                 (,(funcall acc "SPLIT-OVERHEAD") ,cfg-st) split-overhead))
         nil)

       (defun ,res-fn (addr)
         "Map a guest address into a 64-bit page-granular resource bitmask (0 when ADDR = 0)."
         (declare (type u64 addr))
         (if (= addr 0)
             0
             (let ((,res-slot (logand (logxor (ash addr -12) (ash addr -20)) 63)))
               (declare (type u64 ,res-slot))
               (ash 1 ,res-slot))))

       ,@(when mem-of
           (destructuring-bind ((addr-var) doc &body body) mem-of
             `((defun ,mem-fn (,@h-params ,addr-var)
                 ,doc
                 (declare ,@h-decls (type u64 ,addr-var))
                 ,@body))))

       ,@(mapcar (lambda (sid-spec)
                   (destructuring-bind (name arg-specs doc &body body) sid-spec
                     `(defun ,name (,@h-params ,@(mapcar #'first arg-specs))
                        ,doc
                        (declare ,@h-decls ,@(sb-arg-decls arg-specs))
                        ,@body)))
                 sync-ids)

       ,@(when gfx-of
           `((defun ,rt-mask-fn (,@h-params)
               "64-bit resource bitmask of currently bound color and depth attachments."
               ,@(when h-decls `((declare ,@h-decls)))
               (let ((,rt-g ,gfx-of)
                     (,rt-m 0))
                 (declare (type u64 ,rt-m))
                 (dotimes (,rt-i ,color-targets)
                   (let ((,rt-a (gfx-ref ,rt-g attachment ,rt-i address)))
                     (declare (type u64 ,rt-a))
                     (when (/= ,rt-a 0)
                       (setq ,rt-m (logior ,rt-m (,res-fn ,rt-a))))))
                 (let ((,rt-za (gfx-ref ,rt-g depth-attachment address)))
                   (declare (type u64 ,rt-za))
                   (when (/= ,rt-za 0)
                     (setq ,rt-m (logior ,rt-m (,res-fn ,rt-za)))))
                 ,rt-m))

             (defun ,draw-mask-fn (,@h-params)
               "64-bit resource bitmask of enabled textures, vertex buffers, and index buffer."
               ,@(when h-decls `((declare ,@h-decls)))
               (let ((,dr-g ,gfx-of)
                     (,dr-m 0))
                 (declare (type u64 ,dr-m))
                 (dotimes (,dr-u 16)
                   (when (= (gfx-ref ,dr-g texture ,dr-u enable) 1)
                     (setq ,dr-m (logior ,dr-m (,res-fn (gfx-ref ,dr-g texture ,dr-u address))))))
                 (dotimes (,dr-a 16)
                   (when (= (gfx-ref ,dr-g vertex-attribute ,dr-a enable) 1)
                     (setq ,dr-m (logior ,dr-m (,res-fn (gfx-ref ,dr-g vertex-buffer ,dr-a address))))))
                 (let ((,dr-ia (gfx-ref ,dr-g index address)))
                   (declare (type u64 ,dr-ia))
                   (when (/= ,dr-ia 0)
                     (setq ,dr-m (logior ,dr-m (,res-fn ,dr-ia)))))
                 ,dr-m))))

       (defun ,flush-fn (,@h-params)
         "Resolve the buffered command batch through core:sx-plan-stream and accumulate telemetry."
         ,@(when h-decls `((declare ,@h-decls)))
         (let* ((,fl-st ,st-expr)
                (,fl-sx (,(funcall acc "SX") ,fl-st)))
           (when (or (= (,(funcall acc "ENABLED") ,fl-st) 0)
                     (= (sxe-count ,fl-sx) 0)
                     (= (,(funcall acc "FLUSHED") ,fl-st) 1))
             (return-from ,flush-fn (sxe-live-count ,fl-sx)))
           (when (= (pprt-ndomains (,(funcall acc "TBL") ,fl-st)) 0)
             (,init-fn (,(funcall acc "TBL") ,fl-st) ,d-xfer-launch ,d-xfer-kib))
           (let ((,fl-live (sx-plan-stream ,fl-sx (,(funcall acc "TBL") ,fl-st) 0 1
                                           (,(funcall acc "CPU-BUSY-PM") ,fl-st)
                                           (,(funcall acc "GPU-BUSY-PM") ,fl-st)
                                           (,(funcall acc "VRAM-FREE") ,fl-st)
                                           (,(funcall acc "WIDE-STALL-NS") ,fl-st)
                                           (,(funcall acc "SPLIT-OVERHEAD") ,fl-st))))
             (declare (type u32 ,fl-live))
             (setf (,(funcall acc "FLUSHED") ,fl-st) 1
                   (,(funcall acc "BATCHES") ,fl-st) (wrap 32 (+ (,(funcall acc "BATCHES") ,fl-st) 1))
                   (,(funcall acc "CMDS-IN") ,fl-st) (wrap 32 (+ (,(funcall acc "CMDS-IN") ,fl-st) (sxe-count ,fl-sx)))
                   (,(funcall acc "CMDS-LIVE") ,fl-st) (wrap 32 (+ (,(funcall acc "CMDS-LIVE") ,fl-st) ,fl-live))
                   (,(funcall acc "ELIDED-SYNCS") ,fl-st) (wrap 32 (+ (,(funcall acc "ELIDED-SYNCS") ,fl-st) (sxe-stat-elided ,fl-sx)))
                   (,(funcall acc "COALESCED-SYNCS") ,fl-st) (wrap 32 (+ (,(funcall acc "COALESCED-SYNCS") ,fl-st) (sxe-stat-coalesced ,fl-sx)))
                   (,(funcall acc "HOISTED-BUBBLES") ,fl-st) (wrap 32 (+ (,(funcall acc "HOISTED-BUBBLES") ,fl-st) (sxe-stat-hoisted ,fl-sx)))
                   (,(funcall acc "CPU-DISPATCHES") ,fl-st) (wrap 32 (+ (,(funcall acc "CPU-DISPATCHES") ,fl-st) (sxe-stat-cpu ,fl-sx)))
                   (,(funcall acc "GPU-DISPATCHES") ,fl-st) (wrap 32 (+ (,(funcall acc "GPU-DISPATCHES") ,fl-st) (sxe-stat-gpu ,fl-sx)))
                   (,(funcall acc "SPLIT-DISPATCHES") ,fl-st) (wrap 32 (+ (,(funcall acc "SPLIT-DISPATCHES") ,fl-st) (sxe-stat-split ,fl-sx)))
                   (,(funcall acc "CPU-ITEMS") ,fl-st) (pp-rt-sat-add (,(funcall acc "CPU-ITEMS") ,fl-st) (sxe-stat-cpu-items ,fl-sx))
                   (,(funcall acc "GPU-ITEMS") ,fl-st) (pp-rt-sat-add (,(funcall acc "GPU-ITEMS") ,fl-st) (sxe-stat-gpu-items ,fl-sx))
                   (,(funcall acc "SAVED-COST-NS") ,fl-st) (pp-rt-sat-add (,(funcall acc "SAVED-COST-NS") ,fl-st) (sxe-stat-saved-cost ,fl-sx)))
             ,fl-live)))

       (defun ,prepare-fn (,@h-params)
         "Ensure SX has room for a new command, lazily resetting after flush or auto-flushing at +SX-MAX-CMDS+."
         ,@(when h-decls `((declare ,@h-decls)))
         (let* ((,pr-st ,st-expr)
                (,pr-sx (,(funcall acc "SX") ,pr-st)))
           (when (= (,(funcall acc "FLUSHED") ,pr-st) 1)
             (sx-reset ,pr-sx)
             (setf (,(funcall acc "FLUSHED") ,pr-st) 0))
           (when (>= (sxe-count ,pr-sx) +sx-max-cmds+)
             (,flush-fn ,@h-args)
             (sx-reset ,pr-sx)
             (setf (,(funcall acc "FLUSHED") ,pr-st) 0)))
         nil)

       (defun ,next-tag-fn (,@h-params)
         "Return and advance the monotonic command tag."
         ,@(when h-decls `((declare ,@h-decls)))
         (let* ((,nt-st ,st-expr)
                (,nt-tag (,(funcall acc "NEXT-TAG") ,nt-st)))
           (declare (type u32 ,nt-tag))
           (setf (,(funcall acc "NEXT-TAG") ,nt-st) (wrap 32 (+ ,nt-tag 1)))
           ,nt-tag))

       ,@(mapcar (lambda (op)
                   (sb-expand-op pkg prefix conc-name h-params h-decls h-args st-expr
                                 q-3d q-dma mem-fn res-fn prepare-fn next-tag-fn op))
                 ops)

       (eval-when (:compile-toplevel :load-toplevel :execute)
         (defun ,verify-fn (,@h-params)
           "Independently verify the last resolved live command batch via core:sx-verify-live-plan."
           ,@(when h-decls `((declare ,@h-decls)))
           (let* ((,vr-st ,st-expr)
                  (,vr-prof (list :cpu-domain :cpu :gpu-domain :gpu
                                  :cpu-busy-permille (,(funcall acc "CPU-BUSY-PM") ,vr-st)
                                  :gpu-busy-permille (,(funcall acc "GPU-BUSY-PM") ,vr-st)
                                  :vram-free-bytes (,(funcall acc "VRAM-FREE") ,vr-st))))
             (sx-verify-live-plan (,(funcall acc "SX") ,vr-st) ,vr-prof)))))))
