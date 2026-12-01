;; the PowerPC model: the build's (cell, a core defmodel of the ISA ppu)
;; and what core's model-case and feature-case expand to for it and for
;; another model
(in-package :isa.ppc)

(let ((m (isa-model 'ppu)))
  (format t "model ~(~A~) of ~(~A~): ~(~A~)-endian, features~{ ~(~A~)~}, line ~D, reservation ~D, timebase ~D Hz~%"
          m (model-prop m :family) (model-prop m :endian) (model-features m) (model-prop m :cache-line)
          (model-prop m :reservation) (model-prop m :timebase-hz)))

(defun show (form isa)
  "FORM's expansion with ISA in scope (the macro environment WITH-ISA makes)"
  (let ((*print-pretty* nil) (*isa-context* isa)) (format t "~S~%" (macroexpand-1 form))))

(show '(model-case (:cell 1) (t 2)) 'ppu)
(show '(model-case ((:gekko :broadway) 1) (t 2)) 'ppu)
(show '(model-case ((:gekko :broadway) 1)) 'ppu)
(show '(feature-case (:estimate-tables 1) (t 2)) 'ppu)
(show '(feature-case (:paired-singles 1) (t 2)) 'ppu)
(show '(model-value :endian) 'ppu)

;; another model, as a Wii build would have it (here under an ISA of its
;; own, so the build's ppu keeps cell): the same forms, other branches
(defmodel broadway :family ppc :isa wii :endian :big :features (:paired-singles) :cache-line 32)
(show '(model-case (:cell 1) ((:gekko :broadway) 3) (t 2)) 'wii)
(show '(feature-case (:estimate-tables 1) (t 2)) 'wii)
(show '(feature-case (:paired-singles 1) (t 2)) 'wii)
(show '(model-value :cache-line) 'wii)

;; the Cell's own instructions are there, as the cell model has them
(format t "lvlx ~A, fres ~A~%" (if (find-insn 'ppu 'lvlx) "defined" "absent")
        (if (find-insn 'ppu 'fres) "defined" "absent"))
