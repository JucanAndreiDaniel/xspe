;;;; cost.lisp - cost models: what a host instruction class costs on one machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The matcher (docs/isel.md) picks the cheapest host translation of a
;;;; guest operation, so it needs a price for every host instruction form.
;;;; A cost model prices the instruction classes of one host ISA on one
;;;; machine; each target maps its own forms to classes (x86-form-cost in
;;;; src/isa/x86/cost.lisp, spv-op-cost in src/isa/spirv/cost.lisp).
;;;; The models are generated from ucas (tools/costgen, docs/cost.md), and the
;;;; build loads one per host ISA (XSPE_COST_CPU, XSPE_COST_GPU), which is the
;;;; one *COST-CPU* / *COST-GPU* name: a model's :ROLE says which (:cpu for a
;;;; CPU host such as x86-64, :gpu for a GPU one such as SPIR-V), so a new
;;;; host ISA's models need nothing here (docs/isa.md).
;;;;
;;;;   (defcostmodel znver4 :isa :x86 :role :cpu :unit :cycle :doc "..." :props (...)
;;;;     :rows ((:alu (:x 1 0.25 1 "ALU0 ALU1 ALU2 ALU3" :d)) ...))
;;;;
;;;; A row is (class (width latency reciprocal-throughput uops ports source)
;;;; ...); width :x is a scalar or 128-bit form, :y 256-bit, :z 512-bit.
;;;; Latency and uops may be nil (not known). The numbers are in the model's
;;;; :unit: cycles for a CPU, fadd issues for a GPU.
;;;;
;;;; COST-UNITS turns an entry into the one integer the matcher sums:
;;;;
;;;;   units = round(1000 * reciprocal throughput) + round(latency)
;;;;
;;;; Throughput decides (a thousandth of a unit is the resolution), and the
;;;; latency, worth a thousandth as much a cycle, breaks ties: of two forms
;;;; with the same throughput the one with the shorter dependency chain
;;;; wins. An unknown latency adds nothing.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (cost-entry (:conc-name cost-))
    lat            ; latency (nil: not known)
    rtp            ; reciprocal throughput: the model's unit per instruction
    uops           ; fused-domain uops (nil: not known)
    ports          ; the execution ports, a string ("" or nil: not known)
    src)           ; where the numbers come from (the model file's legend)

  (defstruct (cost-model (:conc-name costm-))
    name           ; "ZNVER4"
    isa            ; the host ISA: :x86 :spirv ...
    role           ; :cpu or :gpu: the *COST-CPU* or *COST-GPU* it becomes
    unit           ; :cycle :fadd
    doc props
    (classes (make-hash-table :test 'eq)))   ; class -> ((width . cost-entry) ...)

  (defvar *cost-models* nil "every cost model loaded, the last defined first")
  (defvar *cost-cpu* nil "the CPU host's model the build selected (XSPE_COST_CPU), a symbol")
  (defvar *cost-gpu* nil "the GPU host's model the build selected (XSPE_COST_GPU), a symbol")

  (defun cost-key (name)
    (string-upcase (if (symbolp name) (symbol-name name) name)))

  (defun find-cost-model (name &optional (errorp t))
    "the model NAME (a symbol or a string, any case); a model passes through"
    (if (cost-model-p name)
        name
        (or (find (cost-key name) *cost-models* :key #'costm-name :test #'string=)
            (and errorp (error "no cost model ~A is loaded" name)))))

  (defun register-cost-model (name isa role unit doc props rows)
    (unless (member role '(:cpu :gpu))
      (error "cost model ~A of ~S: :role must be :cpu or :gpu, not ~S" name isa role))
    (let ((m (make-cost-model :name (cost-key name) :isa isa :role role :unit unit :doc doc :props props)))
      (dolist (row rows)
        (setf (gethash (car row) (costm-classes m))
              (mapcar (lambda (w)
                        (destructuring-bind (width lat rtp uops ports src) w
                          (cons width (make-cost-entry :lat lat :rtp rtp :uops uops
                                                       :ports ports :src src))))
                      (cdr row))))
      (setq *cost-models*
            (cons m (remove (costm-name m) *cost-models* :key #'costm-name :test #'string=)))
      (case role
        (:cpu (setq *cost-cpu* name))
        (:gpu (setq *cost-gpu* name)))
      ;; a model of its host ISA, as every model is (model.lisp, docs/norm.md topic 9)
      (register-model name (list* :family isa :role :cost :cost-role role :doc doc props))
      m))

  (defun cost-class-entry (model class &optional (width :x))
    "the entry of CLASS at WIDTH in MODEL, or nil if the model lacks it"
    (cdr (assoc width (gethash class (costm-classes (find-cost-model model))))))

  (defun cost-model-classes (model)
    "the classes MODEL prices, in no particular order"
    (let ((out nil))
      (maphash (lambda (k v) (declare (ignore v)) (push k out)) (costm-classes (find-cost-model model)))
      out))

  (defun cost-units (entry)
    "the integer the matcher sums: 1000 per unit of reciprocal throughput, plus
     the latency in units as the tie-break (nil for no entry)"
    (and entry
         (+ (round (* 1000 (cost-rtp entry)))
            (if (cost-lat entry) (round (cost-lat entry)) 0)))))

(defmacro defcostmodel (name &key isa role unit doc props rows)
  "Define cost model NAME of host ISA (a keyword); ROLE :cpu makes it the
   build's *COST-CPU*, :gpu its *COST-GPU*. See the file's header for ROWS."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-cost-model ',name ,isa ,role ,unit ,doc ',props ',rows)
     ',name))
