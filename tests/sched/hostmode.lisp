;; the build model of a test in the host mode (XSPE_THREADS=host): a test
;; loads it right after core, as a build loads <build>/gen/build.lisp; its
;; switches are those XSPE_THREADS=host sets
(in-package :core)

(defmodel build :family build :role :build :machine :test :mode :hle :threads :host
  :features (:threads-host :a64-cas :ppc-cas :spu-cas))
