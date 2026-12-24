;; the options of a machine are the run's: DEFINE-MACHINE-OPTIONS takes their variables out of its save states, whichever
;; of the two forms comes first, and whatever package holds them; a :setting names no variable, and the variables of a
;; :device (a card of the machine: *OPT-CARD*, *OPT-CARD-IRQ*) stay in the state, for the loaded guest uses the card.
;; So are the variables that DEFINE-CODE-WATCH makes: the recompiler's, in a machine that declares its code memory
(defpackage :stateopts-test (:use :cl :core :lib :run))
(in-package :stateopts-test)
(declaim (type u64 *opt-flag* *opt-n*) (type u32 *opt-file*))
(defparameter *opt-flag* 0)
(defparameter *opt-n* 0)
(defparameter *opt-file* arg-none)
(declaim (type u32 *opt-card* *opt-card-irq*))
(defparameter *opt-card* 0)
(defparameter *opt-card-irq* 5)
(defparameter *machine* 0)
(define-state :packages (:stateopts-test) :except (*machine*))
(define-machine-options "IMAGE: anything (the test machine boots nothing)"
  (:flag "--flag" *opt-flag* "a flag")
  (:number "--n" *opt-n* "N" "a number")
  (:path "--file" *opt-file* "FILE" "a file")
  (:device "-device" "DRIVER[,PROP=VALUE]..." "a card"
   (("card" *opt-card* "a card" (("irq" *opt-card-irq* "its IRQ" :one-of (5 7))))))
  (:setting "--set" "STATEOPTS_SET" "WHAT" "a setting of the platform"))
(format t "left out: ~{~A~^ ~}~%"
        (sort (mapcar #'symbol-name (remove-duplicates *ctil-state-except*)) #'string<))
(define-code-watch :bytes #x1000 :views (0))
(define-state :packages (:stateopts-test))
(format t "and by a define-state after them: ~{~A~^ ~}~%"
        (sort (mapcar #'symbol-name (remove-duplicates *ctil-state-except*)) #'string<))
;; a version: DEFINE-STATE has to have its variable, or no build (stateslips.lisp); with it the state that the machine
;; saves is its own, and one from before it had a version is refused
(define-state :packages (:stateopts-test) :variables (*state-version*))
(define-state-version 3)
(machine-before-save)
(format t "saved as version ~D: ~D~%" *state-version* (machine-state-check 0))
(machine-before-load)
(format t "a file without a version: ~D~%" (machine-state-check 0))
