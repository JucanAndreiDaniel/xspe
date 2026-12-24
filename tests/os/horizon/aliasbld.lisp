;; The build model of a Switch build whose host shows a page twice, for codealias.lisp: loaded right after core, as
;; <build>/gen/build.lisp is (cmake/switch.cmake, codemem-alias, on in every mode there)
(in-package :core)
(defmodel build :family build :role :build :machine :nx :mode :mle :features (:codemem-alias))
