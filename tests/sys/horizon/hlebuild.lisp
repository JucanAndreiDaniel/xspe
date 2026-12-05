;; The build model of an hle build of the Switch, for the tests of Horizon's choices that differ by mode
;; (cmake/switch.cmake, the maintainer's answers of 2026-12-05): loaded right after core, as <build>/gen/build.lisp
;; is. A test without it has no build model: every switch is off, which is what an mle build gives these choices.
(in-package :core)
(defmodel build :family build :role :build :machine :nx :mode :hle :features (:shm-alias :gpu-thread :nv-short-wait))
