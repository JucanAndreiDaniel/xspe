;; the build model of a test on host threads in an hle build that weakens the
;; machine lock (tests/sched/hostmode.lisp's switches and weak-locks, as
;; cmake/switch.cmake sets them for the PS3)
(in-package :core)

(defmodel build :family build :role :build :machine :test :mode :hle
  :features (:hle :threads-host :a64-cas :ppc-cas :spu-cas :weak-locks))
