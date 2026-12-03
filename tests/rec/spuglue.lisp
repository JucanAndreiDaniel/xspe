;; The SPU as the recompiler's guest, as far as one instruction needs: the
;; glue rec_spuvec (the code run) and rec_spuenc (the bytes decoded) share.
;; Its emitters are isel's plans of the instructions it covers on the x86-64
;; table (isel_spux86). While isel has no plan for stqd, one store is
;; written here so that the space's emitter is checked all the same, on
;; stqd's word: rt's 16 bytes as the host has them, stored at the local
;; store address in ra's preferred word masked to a quadword. That is not
;; stqd's meaning; it is one (:smem form) store with its address computed.
;; With a plan of isel's for stqd (*real-store*) the tests run that instead,
;; against the interpreter.
(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (use-package :isa.spu :rec))

;;; ---- the SPU as the recompiler's guest, as far as one instruction needs ----------

(defmacro rec-state-off (slot)
  `(slot-offset spu ,(intern (symbol-name slot) :isa.spu)))
(defmacro rec-state-width (slot)
  (or (cdr (assoc slot (isel::guest-slots 'isa.spu::spu))) (error "no SPU slot ~S" slot)))

(defun rec-gpr-off (g)
  (declare (type u8 g))
  (+ (slot-offset spu gpr) (* 16 g)))
(defun rec-pc-off () (slot-offset spu pc))
(defun rec-npc-off () (slot-offset spu npc))
(defun rec-step-address (insn)
  (declare (type u32 insn) (ignore insn))
  0)

(define-rec-space spu)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun op-node (op &rest children)
    (let ((tile (or (isel::x86-tile-of op) (error "no x86 tile ~S" op))))
      (list* :op op (getf tile :rkind) (getf tile :okinds) children)))

  (defparameter *store-variant*
    (list 0 nil
          (list (cons '(:store)
                      (op-node '(:smem isa.x86::movdqu.xmm/m128.xmm)
                               '(:leaf (:reg isa.spu::rt))
                               (op-node 'isa.x86::and.r/m64.imm32
                                        (op-node 'isa.x86::extractps.reg/m32.xmm.imm8 '(:leaf (:reg isa.spu::ra)) '(:leaf 3))
                                        '(:leaf #x3FFF0))
                               '(:leaf 18))))
          nil)
    "the store written for this test (the header)")

  (defparameter *real-store* (and (cdr (assoc 'isa.spu::stqd (isel:spu-x86-tilings))) t)
    "does isel cover stqd?")

  (defparameter *unfit*
    (loop for x in (isel:spu-x86-tilings)
          when (and (cdr x) (notany #'variant-fits-p (cdr x))) collect (car x))
    "the instructions isel covers whose plans fit the scratch registers in no variant: not native")

  (defparameter *tilings*
    (append (remove-if-not (lambda (x) (rec-say-unfit (find-insn 'spu (car x)) (cdr x))) (isel:spu-x86-tilings))
            (and (not *real-store*) (list (list 'isa.spu::stqd *store-variant*))))
    "the instructions with an emitter here, each with its variants"))

(defmacro define-spu-emitters ()
  (let ((defs nil) (cases nil))
    (dolist (x *tilings*)
      (destructuring-bind (name &rest variants) x
        (let ((insn (find-insn 'spu name))
              (fn (intern (format nil "REC-NATIVE/~A" (symbol-name name)) :rec)))
          (push (gen-emitter fn insn variants) defs)
          (push `(,(insn-index insn) (,fn insn emit)) cases))))
    `(progn
       ,@(nreverse defs)
       (defun rec-native (insn emit)
         (declare (type u32 insn))
         (case (spu-decode insn)
           ,@(sort cases #'< :key #'car)
           (t nil))))))

(define-spu-emitters)
