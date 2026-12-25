;;;; model.lisp - Alpha CPU models: every member of the family from the one description, chosen at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description serves the family: the 21064 (EV4) and 21064A (EV45),
;;;; the 21164 (EV5), 21164A (EV56) and 21164PC (PCA56), the 21264 (EV6)
;;;; and the 21264A/B (EV67, EV68) [AAH] [EV4HRM] [EV5HRM] [EV6HRM]. Each
;;;; is a model (core's defmodel, docs/norm.md topic 9) and, as the
;;;; SuperH's, its own ISA of one state (ALPHA): every model file loaded is
;;;; a model of the build (XSPE_ALPHA_MODELS), and DEFALPHA (defalpha.lisp)
;;;; defines an instruction once per model whose encoding table
;;;; (gen/opcodes.lisp) has it:
;;;;
;;;;   (defmodel ev6 :family alpha :implver 2 :amask #x303 ...)
;;;;   (defisa ev6 :width 32 :endian :little :state alpha)
;;;;
;;;; What differs between the models is a property or a feature, read in a
;;;; body by model-value, model-has and feature-case:
;;;;
;;;;   :implver    IMPLVER's value: 0 the 21064 family, 1 the 21164
;;;;               family, 2 the 21264 family [AAH] D.? *(unverified)*
;;;;   :amask      the AMASK bits of the extensions the model has [AAH]
;;;;               D.? *(unverified)*: bit 0 BWX (byte/word), 1 FIX
;;;;               (square root, ITOFx and FTOIx), 2 CIX (count), 8 MVI
;;;;               (multimedia), 9 precise arithmetic trap reporting, 12
;;;;               prefetch with modify intent
;;;;   :lock-range the bytes of a lock range of LDx_L/STx_C, a power of two
;;;;               of at least 16 [AAH] 5.? *(unverified)*
;;;;   :features   :bwx :fix :cix :mvi as the AMASK; :precise-traps where
;;;;               bit 9 is set
;;;;
;;;; Everything is chosen at transpile time: the generated C has one
;;;; function per model and instruction and tests no model at run time
;;;; (docs/design.md, "Zero cost").

(in-package :isa.alpha)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors alpha)
