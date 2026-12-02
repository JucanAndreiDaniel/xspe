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
;;;;
;;;; The generic CPU model (cost/generic.lisp, GENERIC-CPU, generated from
;;;; ucas's x86-64 cores) prices kinds of operation instead of one ISA's
;;;; classes. A host with no model of its own prices a form by what its
;;;; semantics do: COST-SEM-KINDS reads the kinds of a DEFINSN body's
;;;; operations (*COST-SEM-KINDS*), COST-SEM-ENTRY prices the form as the
;;;; dearest of them other than :alu, or as an :alu when that is all it
;;;; does (a move is one too). One instruction of a RISC host is one
;;;; operation plus operand plumbing (an address add under a load, a compare
;;;; under a branch), which costs nothing of its own there: summing would
;;;; price it twice, and a load is cheaper than an add in throughput.
;;;; x86, whose forms have ucas classes, maps them to kinds by the model's
;;;; :kinds instead (src/isa/x86/cost.lisp).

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

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *cost-sem-kinds*
    '((:alu + - 1+ 1- logand logior logxor lognot logandc1 logandc2 logorc1 logorc2
       lognand lognor logeqv = /= < > <= >= zerop logtest bswap add-overflow carry-out
       borrow-out sub-overflow absdiff avgr saturate sats satu even-parity
       fneg fabs fcopysign)
      (:setcc b2i)
      (:shift ash rotl rotr)
      (:mul *)
      (:mulh mulh)
      (:div truncate floor ceiling round rem mod /)
      (:bitcnt popcnt clz ctz cls bitrev)
      (:load mem mem-read)
      (:store set-mem mem-write)
      (:branch branch-to)
      (:fadd fadd fsub)
      (:fmul fmul)
      (:fma ffma)
      (:fdiv fdiv)
      (:fsqrt fsqrt)
      (:fminmax fmin fmax fminnum fmaxnum)
      (:fcmp feq flt fle funord)
      (:fcvt fcvt)
      (:cvt-f2i fcvt-to-int)
      (:cvt-i2f int-to-f)
      (:fround fround-int)
      (:libm frem))
    "(kind operator...): the generic model's kind of each operator of the core
     vocabulary (docs/lisp.md), by name in any package. :div becomes :div32
     or :div64 by the width it is wrapped to, :fdiv and :fsqrt :fdiv32 ...
     by their format. Others (WRAP, SEXT, REG, SET-REG, IF, WHEN, LET,
     fields) cost nothing of their own.")

  (defun cost-sem-op-kind (op)
    (and (symbolp op)
         (car (find-if (lambda (row) (member (symbol-name op) (cdr row) :key #'symbol-name :test #'string=))
                       *cost-sem-kinds*))))

  (defun cost-sem-kinds (body &optional (width 64))
    "the kinds of the operations BODY (semantics forms, unexpanded) performs,
     without duplicates; WIDTH: the integer width of the value in hand (a
     WRAP or SEXT narrows it), for a division"
    (let ((out nil))
      (labels ((walk (x w)
                 (when (and (consp x) (not (eq (car x) 'quote)))
                   (let* ((op (car x))
                          (name (and (symbolp op) (symbol-name op)))
                          (kind (cost-sem-op-kind op)))
                     (case kind
                       (:div (setq kind (if (<= w 32) :div32 :div64)))
                       ((:fdiv :fsqrt)
                        (setq kind (if (eq (second x) :f32)
                                       (if (eq kind :fdiv) :fdiv32 :fsqrt32)
                                       (if (eq kind :fdiv) :fdiv64 :fsqrt64)))))
                     (when kind (pushnew kind out))
                     (let ((w (if (and (member name '("WRAP" "SEXT") :test #'equal) (integerp (second x)))
                                  (second x)
                                  w)))
                       (dolist (y (cdr x)) (walk y w)))))))
        (dolist (form body) (walk form width)))
      (nreverse out)))

  (defun cost-sem-entry (body &optional (model 'generic-cpu))
    "-> the entry BODY (semantics forms) is priced at under MODEL, a model of
     kinds (GENERIC-CPU): its dearest operation's other than :alu (the
     plumbing), :alu when it has no other; and that kind"
    (let ((best nil) (best-kind nil))
      (dolist (k (or (remove :alu (cost-sem-kinds body)) '(:alu)))
        (let ((e (cost-class-entry model k)))
          (when (and e (or (null best) (> (cost-units e) (cost-units best))))
            (setq best e best-kind k))))
      (values best best-kind))))

(defmacro defcostmodel (name &key isa role unit doc props rows)
  "Define cost model NAME of host ISA (a keyword); ROLE :cpu makes it the
   build's *COST-CPU*, :gpu its *COST-GPU*. See the file's header for ROWS."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-cost-model ',name ,isa ,role ,unit ,doc ',props ',rows)
     ',name))

;;; ---- driver bans -------------------------------------------------------------------------------
;;;
;;; The lines of src/isa/vk/bans.txt that hold for the build's Vulkan driver: cmake/vkdevice.cmake
;;; matches them at configure time (cmake/vkbans.cmake) and writes each into <build>/gen/vklimits.lisp
;;; as (driver-ban line action kind name breaks). An off line makes what it names unavailable to every
;;; model that prices or plans with it, as if the driver lacked it: a SPIR-V or GLSL.std.450
;;; instruction has no cost (spv-op-cost, src/isa/spirv/cost.lisp), so the matchers take another
;;; covering; a Vulkan command or dynamic state is in no plan and a format has no features
;;; (src/isa/vk); a feature, extension or limit is absent or the spec's (src/isa/vk/limits.lisp).
;;; KIND is :extension :feature :limit :format :command :dynamic-state :spirv :glsl or :unmodelled;
;;; NAME is the name the description gives it (a feature's member, an instruction's opname). Warn and
;;; prefer lines are kept for the record and change nothing here.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *driver-bans* nil "(line action kind name breaks) of each line that holds, in the table's order")

  (defun driver-banned (kind name)
    "the line of an off ban on NAME, a KIND, that holds for the build's driver, or nil"
    (let ((b (find-if (lambda (b) (and (eq (second b) :off) (eq (third b) kind) (string= (fourth b) name)))
                      *driver-bans*)))
      (and b (first b)))))

(defmacro driver-ban (line action kind name breaks)
  "a line of the driver bans that holds for the build's driver (vklimits.lisp)"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *driver-bans* (append *driver-bans* (list (list ,line ,action ,kind ,name ,breaks))))
     nil))
