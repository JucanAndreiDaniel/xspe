;;;; errata.lisp - tests for src/core/errata.lisp: real CPU/GPU rows, derived refusals, prices,
;;;; substitutions, waits, flushes, interactive safety and Markdown table output.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defvar *et-pass* 0)
(defvar *et-fail* 0)

(defun et-chk (label cond)
  (if cond
      (incf *et-pass*)
      (progn (incf *et-fail*)
             (format t "FAIL: ~A~%" label))))

;; Lightweight model stubs matching the real ISA model names for testing when-erratum-refused / queries
(defmodel gfx902 :family test-gpu :isa test-gfx9)
(defmodel gfx1036 :family test-gpu :isa test-gfx10)
(defmodel toy-wait-chip :family test-cpu :isa test-toy)

;; Synthetic :wait and :flush rows exercising all 5 consequence kinds
(deferrata toy-store-wait
  :model toy-wait-chip
  :steppings "A0"
  :blame :chip
  :worst :wrong-result
  :what "store buffer needs 4 wait cycles before MMIO read on stepping A0"
  :source (:doc "[TOY] erratum E1")
  :effect (:wait :kind :mmio-read :cycles 4 :note "insert 4 nop cycles"))

(deferrata toy-icache-flush
  :models (toy-wait-chip)
  :blame :ours
  :issue 9999
  :worst :wrong-result
  :what "self-modifying sequence requires explicit icache flush until tracked"
  :source (:driver "toy kernel driver")
  :lifts (:run "toy_smc" :card "toy A0" :issue 9999)
  :effect (:flush :kind :icache :note "flush icache after code patch"))

;; 1. Refusal derivation (gfx9-amraster-untried)
(let ((r902 (erratum-refusal-row 'gfx902 :amraster))
      (r90c (erratum-refusal-row 'gfx90c :amraster))
      (r1036 (erratum-refusal-row 'gfx1036 :amraster)))
  (et-chk "gfx902 has :amraster refusal row" (and r902 (same-name-p (erratum-name r902) 'gfx9-amraster-untried)))
  (et-chk "gfx90c has :amraster refusal row" (and r90c (same-name-p (erratum-name r90c) 'gfx9-amraster-untried)))
  (et-chk "gfx1036 has no :amraster refusal" (null r1036))
  (let ((txt (erratum-refusal-text r902 "present")))
    (et-chk "refusal names row [gfx9-amraster-untried]" (not (null (search "[gfx9-amraster-untried]" txt))))
    (et-chk "refusal keeps GFX9 substring" (not (null (search "it does not draw on a GFX9 card yet" txt)))))
  (et-chk "gfx9-amraster-untried is :untried" (eq (erratum-blame r902) :untried))
  (et-chk "gfx9-amraster-untried is unsafe interactive" (not (erratum-safe-interactive-p r902))))

;; Compile-time when-erratum-refused macro on affected vs unaffected model
(defun et-check-refused-gfx9 ()
  (when-erratum-refused (msg (isa-model 'test-gfx9) :amraster)
    (return-from et-check-refused-gfx9 msg))
  "ok")

(defun et-check-refused-gfx10 ()
  (when-erratum-refused (msg (isa-model 'test-gfx10) :amraster)
    (return-from et-check-refused-gfx10 msg))
  "ok")

(et-chk "when-erratum-refused triggers on gfx902"
        (not (null (search "[gfx9-amraster-untried]" (et-check-refused-gfx9)))))
(et-chk "when-erratum-refused expands to nil on gfx1036"
        (string= (et-check-refused-gfx10) "ok"))

;; 2. Price derivation (gen9-wc-readback & cell-ppu-lhs-stall)
(et-chk "kbl :wc-read-factor is 100" (eql (erratum-price 'kbl :wc-read-factor 1) 100))
(et-chk "cfl :wc-read-factor is 100" (eql (erratum-price 'cfl :wc-read-factor 1) 100))
(et-chk "tgl :wc-read-factor defaults to 1" (eql (erratum-price 'tgl :wc-read-factor 1) 1))
(et-chk "kbl :wc-read-factor baseline is 1" (eql (erratum-price-baseline 'kbl :wc-read-factor) 1))
(et-chk "cell :lhs-stall-cycles is 64" (eql (erratum-price 'cell :lhs-stall-cycles 40) 64))
(et-chk "cellhv :lhs-stall-cycles is 64" (eql (model-price-with-errata 'cellhv :lhs-stall-cycles 40) 64))
(et-chk "gekko :lhs-stall-cycles falls back to 40" (eql (model-price-with-errata 'gekko :lhs-stall-cycles 40) 40))
(et-chk "cell :lhs-stall-cycles baseline is 3" (eql (erratum-price-baseline 'cell :lhs-stall-cycles) 3))
(et-chk "gen9-wc-readback is safe interactive" (erratum-safe-interactive-p 'gen9-wc-readback))

;; 3. Substitute derivation (pascal-vtx-oob-read & p2-a61-msr16)
(et-chk "gp107 substitutes :vertex-oob-read"
        (erratum-substitute-p 'gp107 :vertex-oob-read :set-vertex-stream-substitute))
(et-chk "gp108 substitutes :vertex-oob-read"
        (erratum-substitute-p 'gp108 :vertex-oob-read))
(et-chk "gfx1036 does not substitute :vertex-oob-read"
        (not (erratum-substitute-p 'gfx1036 :vertex-oob-read)))
(et-chk "pentium2 substitutes :msr32 -> :msr16"
        (erratum-substitute-p 'pentium2 :msr32 :msr16))
(et-chk "i686 does not substitute :msr32 -> :msr16"
        (not (erratum-substitute-p 'i686 :msr32 :msr16)))

;; 4. Wait & flush derivation (synthetic rows)
(et-chk "toy-wait-chip wait :mmio-read is 4" (eql (erratum-wait-cycles 'toy-wait-chip :mmio-read) 4))
(et-chk "gfx1036 wait :mmio-read is 0" (eql (erratum-wait-cycles 'gfx1036 :mmio-read) 0))
(et-chk "toy-wait-chip flush :icache is t" (erratum-flush-p 'toy-wait-chip :icache))
(et-chk "gfx1036 flush :icache is nil" (not (erratum-flush-p 'gfx1036 :icache)))

;; 5. Idempotent reload of identical row
(deferrata toy-store-wait
  :model toy-wait-chip
  :steppings "A0"
  :blame :chip
  :worst :wrong-result
  :what "store buffer needs 4 wait cycles before MMIO read on stepping A0"
  :source (:doc "[TOY] erratum E1")
  :effect (:wait :kind :mmio-read :cycles 4 :note "insert 4 nop cycles"))
(et-chk "idempotent reload keeps single row" (= (length (model-errata 'toy-wait-chip :kind :wait)) 1))

;; 6. Derived Markdown table contains all 5 real rows in sorted order
(let* ((real-rows (remove-if (lambda (e) (member (erratum-name e) '(toy-store-wait toy-icache-flush) :test #'same-name-p))
                             (all-errata)))
       (md (errata-markdown-table real-rows)))
  (et-chk "5 real rows registered" (= (length real-rows) 5))
  (et-chk "table has header" (not (null (search "| Row | Models | Blame | Worst |" md))))
  (et-chk "table lists cell-ppu-lhs-stall" (not (null (search "| `cell-ppu-lhs-stall` |" md))))
  (et-chk "table lists gen9-wc-readback" (not (null (search "| `gen9-wc-readback` |" md))))
  (et-chk "table lists gfx9-amraster-untried" (not (null (search "| `gfx9-amraster-untried` |" md))))
  (et-chk "table lists p2-a61-msr16" (not (null (search "| `p2-a61-msr16` |" md))))
  (et-chk "table lists pascal-vtx-oob-read" (not (null (search "| `pascal-vtx-oob-read` |" md)))))

(format t "core_errata: ~D passed, ~D failed~%" *et-pass* *et-fail*)
(when (> *et-fail* 0) (error "core_errata: ~D failure(s)" *et-fail*))
