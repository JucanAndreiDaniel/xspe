;; the build model of a test in the host mode (XSPE_THREADS_HOST=ON, its
;; runs on host threads): a test loads it right after core, as a build loads
;; <build>/gen/build.lisp; its switches are those XSPE_THREADS_HOST=ON sets
(in-package :core)

(defmodel build :family build :role :build :machine :test :mode :hle
  :features (:threads-host :a64-cas :ppc-cas :spu-cas))
